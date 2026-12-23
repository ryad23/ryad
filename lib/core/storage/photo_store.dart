import 'dart:collection';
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
/// 한 곳에 여러 장을 넣을 수 있고, 첫 장이 지도에 채워진다.
class PhotoStore extends ChangeNotifier {
  PhotoStore._(this._prefs, this._dir, this._files, this._more);

  static const _prefsKey = 'region_photos_v1';
  static const _moreKey = 'region_photos_more_v1';

  /// 그릴 때 쓰는 이미지의 긴 변(px). 지도에서 작게 보일 때는 작은 것(장당 약 0.3MB),
  /// 크게 확대했을 때만 큰 것(장당 약 2.4MB)을 쓴다.
  static const smallSize = 320;
  static const largeSize = 900;

  /// 들고 있을 사진 수. 넘치면 오래 안 쓴 것부터 내려놓는다.
  static const smallLimit = 120;
  static const largeLimit = 12;

  final SharedPreferences _prefs;
  final Directory _dir;
  final Map<String, String> _files;

  /// 둘째 장부터의 파일 이름.
  final Map<String, List<String>> _more;
  final _small = <String, _Held>{};
  final _large = <String, _Held>{};
  final _loading = <(String, bool)>{};
  final _queue = Queue<(String, bool)>();
  int _working = 0;
  int _unseen = 0;

  static Future<PhotoStore>? _instance;

  /// 앱 전체에서 하나만 쓴다. 테스트에서는 [forTest]를 쓴다.
  static Future<PhotoStore> instance() => _instance ??= _load();

  @visibleForTesting
  static void setInstanceForTest(PhotoStore? store) => _instance = store == null ? null : Future.value(store);

  @visibleForTesting
  static Future<PhotoStore> forTest(Directory dir) async =>
      PhotoStore._(await SharedPreferences.getInstance(), dir, {}, {});

  static Future<PhotoStore> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/photos');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final raw = prefs.getString(_prefsKey);
    final files = raw == null ? <String, String>{} : (jsonDecode(raw) as Map<String, dynamic>).cast<String, String>();
    final rawMore = prefs.getString(_moreKey);
    final more = <String, List<String>>{};
    if (rawMore != null) {
      (jsonDecode(rawMore) as Map<String, dynamic>).forEach((k, v) => more[k] = (v as List).cast<String>().toList());
    }
    bool gone(String f) => !File('${dir.path}/$f').existsSync();
    files.removeWhere((_, f) => gone(f));
    more.removeWhere((k, l) => (l..removeWhere(gone)).isEmpty);
    // 첫 장 파일만 없어졌으면 다음 장을 앞으로 당긴다.
    for (final k in more.keys.where((k) => !files.containsKey(k)).toList()) {
      files[k] = more[k]!.removeAt(0);
      if (more[k]!.isEmpty) more.remove(k);
    }
    // 자료를 바로잡아 코드가 바뀐 지역은 사진도 새 코드로 옮긴다.
    final moves = await CodeMoves.load();
    var moved = false;
    for (final k in files.keys.toList()) {
      final n = CodeMoves.moved(moves, k);
      if (n == null) continue;
      final f = files.remove(k)!;
      final rest = [if (files.containsKey(n)) f, ...?more.remove(k)];
      files.putIfAbsent(n, () => f);
      if (rest.isNotEmpty) (more[n] ??= []).addAll(rest);
      moved = true;
    }
    final store = PhotoStore._(prefs, dir, files, more);
    if (moved) await store._save();
    return store;
  }

  bool hasPhoto(String key) => _files.containsKey(key);

  /// 원본 크기로 볼 때 쓰는 사진 파일
  File? fileFor(String key) => _files.containsKey(key) ? File('${_dir.path}/${_files[key]}') : null;

  /// 이 지역의 사진 수와 파일들(첫 장이 지도에 채워지는 사진).
  int count(String key) => _files.containsKey(key) ? 1 + (_more[key]?.length ?? 0) : 0;
  List<String> namesOf(String key) => [?_files[key], ...?_more[key]];
  List<File> filesOf(String key) => [for (final n in namesOf(key)) File('${_dir.path}/$n')];
  Directory get dir => _dir;

  Set<String> get keys => Set.unmodifiable(_files.keys);

  /// 디코딩된 사진. 아직 없으면 null을 주고 뒤에서 읽은 다음 알린다.
  /// [large]면 큰 사진을 읽되, 그동안은 작은 사진을 준다.
  ui.Image? imageFor(String key, {bool large = false}) {
    if (!_files.containsKey(key)) return null;
    final now = DateTime.now();
    final big = large ? _large[key] : null;
    if (big != null) return (big..used = now).image;
    final small = _small[key]?..used = now;
    if (small == null) _request(key, false);
    if (large) _request(key, true);
    return (small ?? _large[key])?.image;
  }

  void _request(String key, bool large) {
    if (!_loading.add((key, large))) return;
    _queue.add((key, large));
    _work();
  }

  /// 사진 푸는 일은 두 장씩만 한다(한꺼번에 풀면 메모리가 치솟는다).
  void _work() {
    while (_working < 2 && _queue.isNotEmpty) {
      final (key, large) = _queue.removeFirst();
      final name = _files[key];
      if (name == null) {
        _loading.remove((key, large));
        continue;
      }
      _working++;
      _decode(File('${_dir.path}/$name'), large ? largeSize : smallSize).then((img) {
        _working--;
        // 푸는 사이에 지우거나 바꾼 사진이면 버린다.
        final current = _files[key] == name;
        if (img != null && current) {
          final held = large ? _large : _small;
          held[key] = _Held(img);
          _trim(held, large ? largeLimit : smallLimit);
          _unseen++;
        } else {
          img?.dispose();
        }
        // 못 읽는 파일은 다시 풀지 않는다(그릴 때마다 되풀이하지 않게).
        if (img != null || !current) _loading.remove((key, large));
        _work();
        // 여러 장을 읽을 때 한 장마다 지도를 다시 그리지 않고 묶어서 알린다.
        if ((_working == 0 && (_unseen > 0 || !current)) || _unseen >= 6) {
          _unseen = 0;
          notifyListeners();
        }
      });
    }
  }

  /// 오래 안 쓴 사진부터 내려놓는다. 방금 그린 것은 화면에 있는 것이므로 두어, 지우고 다시 읽기를 되풀이하지 않는다.
  /// 화면이 아직 들고 있을 수 있어 dispose 하지 않고 놓기만 한다.
  static void _trim(Map<String, _Held> held, int limit) {
    if (held.length <= limit) return;
    final recent = DateTime.now().subtract(const Duration(seconds: 3));
    final old = held.entries.where((e) => e.value.used.isBefore(recent)).toList()
      ..sort((a, b) => a.value.used.compareTo(b.value.used));
    for (final e in old.take(held.length - limit)) {
      held.remove(e.key);
    }
  }

  /// 메모리가 모자랄 때 큰 사진과 안 쓰는 작은 사진을 내려놓는다.
  void trimMemory() {
    _large.clear();
    _trim(_small, 20);
  }

  @visibleForTesting
  (int small, int large) get heldForTest => (_small.length, _large.length);

  void _forget(String key) {
    _small.remove(key);
    _large.remove(key);
    _loading.removeWhere((e) => e.$1 == key && !_queue.contains(e));
  }

  int _serial = 0;

  /// [sources] 파일들을 복사해 [key] 지역의 사진 뒤에 더한다. 처음이면 첫 장이 지도에 채워진다.
  Future<void> addPhotos(String key, Iterable<File> sources) async {
    for (final source in sources) {
      final ext = source.path.contains('.') ? source.path.split('.').last.toLowerCase() : 'jpg';
      final name =
          '${key.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_')}_'
          '${DateTime.now().millisecondsSinceEpoch}_${_serial++}.$ext';
      await source.copy('${_dir.path}/$name');
      _attach(key, name);
    }
    notifyListeners();
    await _save();
  }

  void _attach(String key, String name) {
    if (_files.containsKey(key)) {
      (_more[key] ??= []).add(name);
    } else {
      _files[key] = name;
      _forget(key);
    }
  }

  void _setNames(String key, List<String> names) {
    final first = _files[key];
    if (names.isEmpty) {
      _files.remove(key);
    } else {
      _files[key] = names.first;
    }
    names.length > 1 ? _more[key] = names.sublist(1) : _more.remove(key);
    if (first != _files[key]) _forget(key);
  }

  /// [index]째 사진을 지운다. 첫 장을 지우면 다음 장이 지도에 채워진다.
  Future<void> removeAt(String key, int index) async {
    final names = namesOf(key);
    if (index < 0 || index >= names.length) return;
    final name = names.removeAt(index);
    _setNames(key, names);
    notifyListeners();
    await _save();
    await _delete(name);
  }

  /// [index]째 사진을 맨 앞으로 옮겨 지도에 채운다.
  Future<void> makeFirst(String key, int index) async {
    final names = namesOf(key);
    if (index <= 0 || index >= names.length) return;
    names.insert(0, names.removeAt(index));
    _setNames(key, names);
    notifyListeners();
    await _save();
  }

  /// 이 지역의 사진을 모두 지운다.
  Future<void> removePhotos(String key) async {
    final names = namesOf(key);
    if (names.isEmpty) return;
    _setNames(key, []);
    notifyListeners();
    await _save();
    for (final n in names) {
      await _delete(n);
    }
  }

  /// [prefix]로 시작하는 지역의 사진 사본만 지운다. 기기 갤러리의 원본은 건드리지 않는다.
  Future<void> clearPrefix(String prefix) async {
    final gone = <String>[];
    for (final k in _files.keys.where((k) => k.startsWith(prefix)).toList()) {
      gone.addAll(namesOf(k));
      _setNames(k, []);
    }
    notifyListeners();
    await _save();
    for (final n in gone) {
      await _delete(n);
    }
  }

  /// 백업에서 푼 사진 파일(이미 [dir] 안에 있다)을 붙인다.
  Future<void> attachRestored(Map<String, List<String>> names) async {
    for (final MapEntry(key: k, value: l) in names.entries) {
      for (final n in l) {
        _attach(k, n);
      }
    }
    notifyListeners();
    await _save();
  }

  int countWithPrefix(String prefix) => _files.keys.where((k) => k.startsWith(prefix)).fold(0, (n, k) => n + count(k));

  Future<void> _delete(String name) async {
    final file = File('${_dir.path}/$name');
    if (file.existsSync()) await file.delete();
  }

  Future<void> _save() async {
    await _prefs.setString(_prefsKey, jsonEncode(_files));
    await _prefs.setString(_moreKey, jsonEncode(_more));
  }

  static Future<ui.Image?> _decode(File f, int target) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? desc;
    ui.Codec? codec;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(await f.readAsBytes());
      desc = await ui.ImageDescriptor.encoded(buffer);
      final w = desc.width, h = desc.height;
      final s = w >= h ? target / w : target / h;
      codec = await desc.instantiateCodec(
        targetWidth: s < 1 ? (w * s).round() : w,
        targetHeight: s < 1 ? (h * s).round() : h,
      );
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    } finally {
      codec?.dispose();
      desc?.dispose();
      buffer?.dispose();
    }
  }
}

/// 들고 있는 사진과 마지막으로 쓴 때.
class _Held {
  _Held(this.image);

  final ui.Image image;
  DateTime used = DateTime.now();
}
