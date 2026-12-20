import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'code_moves.dart';

/// 지역에 넣은 사진을 기기에 저장한다.
///
/// 키는 VisitStore와 같은 `Region.key` 형식(`korea:11`, `world:JPN`).
/// 사진 파일은 앱 문서 폴더의 photos/ 에 복사해 두고, 키 → 파일 이름만
/// shared_preferences 에 저장한다. 그릴 때 쓰는 디코딩된 이미지도 들고 있다.
class PhotoStore extends ChangeNotifier {
  PhotoStore._(this._prefs, this._dir, this._files);

  static const _prefsKey = 'region_photos_v1';

  /// 그릴 때 쓰는 이미지의 긴 변(px). 메모리를 아끼려고 줄여서 디코딩한다.
  static const decodeSize = 900;

  final SharedPreferences _prefs;
  final Directory _dir;
  final Map<String, String> _files;
  final Map<String, ui.Image> _images = {};
  final Set<String> _loading = {};

  static Future<PhotoStore>? _instance;

  /// 앱 전체에서 하나만 쓴다. 테스트에서는 [forTest]를 쓴다.
  static Future<PhotoStore> instance() => _instance ??= _load();

  @visibleForTesting
  static void setInstanceForTest(PhotoStore? store) => _instance = store == null ? null : Future.value(store);

  @visibleForTesting
  static Future<PhotoStore> forTest(Directory dir) async =>
      PhotoStore._(await SharedPreferences.getInstance(), dir, {});

  static Future<PhotoStore> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/photos');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final raw = prefs.getString(_prefsKey);
    final files = raw == null ? <String, String>{} : (jsonDecode(raw) as Map<String, dynamic>).cast<String, String>();
    files.removeWhere((_, f) => !File('${dir.path}/$f').existsSync());
    // 자료를 바로잡아 코드가 바뀐 지역은 사진도 새 코드로 옮긴다.
    final moves = await CodeMoves.load();
    var moved = false;
    for (final k in files.keys.toList()) {
      final n = CodeMoves.moved(moves, k);
      if (n == null) continue;
      final f = files.remove(k)!;
      files.putIfAbsent(n, () => f);
      moved = true;
    }
    if (moved) await prefs.setString(_prefsKey, jsonEncode(files));
    return PhotoStore._(prefs, dir, files);
  }

  bool hasPhoto(String key) => _files.containsKey(key);

  /// 원본 크기로 볼 때 쓰는 사진 파일
  File? fileFor(String key) => _files.containsKey(key) ? File('${_dir.path}/${_files[key]}') : null;

  Set<String> get keys => Set.unmodifiable(_files.keys);

  /// 디코딩된 사진. 아직 없으면 null을 주고 뒤에서 읽은 다음 알린다.
  ui.Image? imageFor(String key) {
    final img = _images[key];
    if (img != null || !_files.containsKey(key) || _loading.contains(key)) return img;
    _loading.add(key);
    _decode(File('${_dir.path}/${_files[key]}')).then((img) {
      _loading.remove(key);
      if (img != null && _files.containsKey(key)) {
        _images[key] = img;
        notifyListeners();
      }
    });
    return null;
  }

  /// [source] 파일을 복사해 [key] 지역의 사진으로 쓴다.
  Future<void> setPhoto(String key, File source) async {
    final ext = source.path.contains('.') ? source.path.split('.').last.toLowerCase() : 'jpg';
    final name =
        '${key.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_')}_'
        '${DateTime.now().millisecondsSinceEpoch}.$ext';
    await source.copy('${_dir.path}/$name');
    await _deleteFile(key);
    _files[key] = name;
    _images.remove(key)?.dispose();
    notifyListeners();
    await _save();
  }

  Future<void> removePhoto(String key) async {
    if (!_files.containsKey(key)) return;
    await _deleteFile(key);
    _files.remove(key);
    _images.remove(key)?.dispose();
    notifyListeners();
    await _save();
  }

  /// [prefix]로 시작하는 지역의 사진 사본만 지운다. 기기 갤러리의 원본은 건드리지 않는다.
  Future<void> clearPrefix(String prefix) async {
    for (final k in _files.keys.where((k) => k.startsWith(prefix)).toList()) {
      await _deleteFile(k);
      _files.remove(k);
      _images.remove(k)?.dispose();
    }
    notifyListeners();
    await _save();
  }

  int countWithPrefix(String prefix) => _files.keys.where((k) => k.startsWith(prefix)).length;

  Future<void> clear() async {
    for (final k in _files.keys.toList()) {
      await _deleteFile(k);
    }
    _files.clear();
    for (final i in _images.values) {
      i.dispose();
    }
    _images.clear();
    notifyListeners();
    await _save();
  }

  Future<void> _deleteFile(String key) async {
    final f = _files[key];
    if (f == null) return;
    final file = File('${_dir.path}/$f');
    if (file.existsSync()) await file.delete();
  }

  Future<void> _save() => _prefs.setString(_prefsKey, jsonEncode(_files));

  static Future<ui.Image?> _decode(File f) async {
    try {
      final bytes = await f.readAsBytes();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final desc = await ui.ImageDescriptor.encoded(buffer);
      final w = desc.width, h = desc.height;
      final s = w >= h ? decodeSize / w : decodeSize / h;
      final codec = await desc.instantiateCodec(
        targetWidth: s < 1 ? (w * s).round() : w,
        targetHeight: s < 1 ? (h * s).round() : h,
      );
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (_) {
      return null;
    }
  }
}
