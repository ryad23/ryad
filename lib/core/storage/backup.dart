import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../theme/app_theme.dart';
import 'code_moves.dart';
import 'map_prefs.dart';
import 'photo_store.dart';
import 'visit_note.dart';
import 'visit_store.dart';

/// 휴대폰의 파일 저장, 열기 창. 시험에서는 가짜로 바꾼다.
class BackupFiles {
  const BackupFiles();

  static const _ch = MethodChannel('travel_color_map/files');

  /// 저장할 곳을 고르게 하고 [path] 파일을 그곳에 쓴다. 그만두면 false.
  Future<bool> save(String path, String name) async =>
      await _ch.invokeMethod<bool>('save', {'path': path, 'name': name, 'mime': 'application/zip'}) ?? false;

  /// 파일을 고르게 하고 앱의 임시 폴더로 복사해 그 경로를 준다. 그만두면 null.
  Future<String?> open() => _ch.invokeMethod<String>('open');

  Future<Directory> temp() => getTemporaryDirectory();
}

/// 이 앱의 백업 파일이 아니거나 깨진 파일.
class BadBackup implements Exception {}

/// 되돌린 결과: 새로 생긴 기록과 사진 수.
typedef Restored = ({int records, int photos});

/// 기록, 색, 날짜와 메모, 사진, 즐겨찾기를 zip 파일 하나로 내보내고 다시 더한다.
abstract final class Backup {
  static BackupFiles files = const BackupFiles();
  static const _entry = 'records.json';
  static const _format = 'travel_color_map';

  static String fileName(DateTime t) =>
      'travel-map-${t.year}${'${t.month}'.padLeft(2, '0')}${'${t.day}'.padLeft(2, '0')}.zip';

  /// 백업 파일을 임시 폴더에 만들어 돌려준다.
  static Future<File> write(VisitStore store, PhotoStore? photos, MapPrefs prefs, {DateTime? now}) async {
    final t = now ?? DateTime.now();
    final names = {for (final k in photos?.keys ?? const <String>{}) k: photos!.namesOf(k)};
    final json = jsonEncode({
      'app': _format,
      'version': 1,
      'created': t.toIso8601String(),
      'visited': store.visitedKeys.toList()..sort(),
      'colors': store.colors,
      'notes': store.notes,
      'photos': names,
      'favorites': prefs.favorites.toList()..sort(),
      'accent': prefs.accentIndex,
    });
    final out = '${(await files.temp()).path}/${fileName(t)}';
    final dir = photos?.dir.path;
    final all = [for (final l in names.values) ...l];
    await _runZip(out, json, dir, all);
    return File(out);
  }

  // 아래 세 가지는 화면을 막지 않게 따로 돌린다. 화면이 듣고 있는 저장소가 딸려 가면 보낼 수 없으므로
  // 글자와 경로만 받는 함수로 나눠 둔다.
  static Future<void> _runZip(String out, String json, String? dir, List<String> names) =>
      Isolate.run(() => _zip(out, json, dir, names));
  static Future<String?> _runJson(String path) => Isolate.run(() => _json(path));
  static Future<Set<String>> _runExtract(String path, String dir, Set<String> want) =>
      Isolate.run(() => _extract(path, dir, want));

  /// 사진은 이미 압축돼 있어 그대로 담는다.
  static Future<void> _zip(String out, String json, String? dir, List<String> names) async {
    final zip = ZipFileEncoder()..create(out);
    try {
      zip.addArchiveFile(ArchiveFile.string(_entry, json));
      for (final n in names) {
        final f = File('$dir/$n');
        if (f.existsSync()) zip.addFileSync(f, 'photos/$n', ZipFileEncoder.store);
      }
    } finally {
      await zip.close();
    }
  }

  /// 백업 파일의 기록을 지금 기록에 더한다. 지금 있는 기록은 지우거나 바꾸지 않는다.
  static Future<Restored> read(String path, VisitStore store, PhotoStore? photos, MapPrefs prefs) async {
    final json = await _runJson(path);
    final Map<String, dynamic> m;
    final List<String> keys, favorites;
    final colors = <String, int>{};
    final notes = <String, VisitNote>{};
    final names = <String, List<String>>{};
    final int accent;
    try {
      m = jsonDecode(json ?? '') as Map<String, dynamic>;
      if (m['app'] != _format) throw BadBackup();
      final moves = await CodeMoves.load();
      // 옛 백업의 바뀐 지역 코드는 지금 코드로 읽는다. 모르는 꼴의 키는 버린다.
      final ok = RegExp(r'^(korea|world):[A-Za-z0-9-]+$');
      String key(String k) => CodeMoves.moved(moves, k) ?? k;
      keys = [
        for (final k in (m['visited'] as List).cast<String>())
          if (ok.hasMatch(k)) key(k),
      ];
      favorites = [
        for (final k in (m['favorites'] as List? ?? const []).cast<String>())
          if (ok.hasMatch(k)) key(k),
      ];
      accent = ((m['accent'] as num?) ?? 0).toInt().clamp(0, AppColors.accents.length - 1);
      (m['colors'] as Map? ?? const {}).forEach((k, v) {
        final c = (v as num).toInt();
        if (c >= 0 && c < AppColors.accents.length) colors[key(k as String)] = c;
      });
      (m['notes'] as Map? ?? const {}).forEach((k, v) => notes[key(k as String)] = VisitNote.fromJson(v));
      final safe = RegExp(r'^[A-Za-z0-9_]+\.[a-z0-9]+$'); // 폴더를 벗어나는 이름은 받지 않는다
      (m['photos'] as Map? ?? const {}).forEach((k, v) {
        if (!ok.hasMatch(k as String)) return;
        (names[key(k)] ??= []).addAll((v as List).cast<String>().where(safe.hasMatch));
      });
    } catch (_) {
      throw BadBackup();
    }

    // 기본 색으로 칠한 기록: 처음 쓰는 휴대폰이면 기본 색까지 되돌리고, 아니면 그 색으로 굳힌다.
    if (store.visitedKeys.isEmpty) {
      await prefs.setAccent(accent);
    } else if (accent != prefs.accentIndex) {
      for (final k in keys) {
        colors.putIfAbsent(k, () => accent);
      }
    }

    var photoCount = 0;
    if (photos != null) {
      // 이미 있는 사진(같은 파일 이름)은 다시 넣지 않는다.
      names.updateAll((k, l) {
        final have = photos.namesOf(k).toSet();
        return l.where((n) => !have.contains(n)).toSet().toList();
      });
      final want = {for (final l in names.values) ...l};
      final dir = photos.dir.path;
      final got = want.isEmpty ? <String>{} : await _runExtract(path, dir, want);
      names.updateAll((k, l) => l.where(got.contains).toList());
      names.removeWhere((k, l) => l.isEmpty);
      await photos.attachRestored(names);
      photoCount = names.values.fold(0, (n, l) => n + l.length);
    }
    final added = await store.merge({...keys, ...names.keys}, colors, notes);
    for (final f in favorites) {
      if (!prefs.isFavorite(f)) await prefs.toggleFavorite(f);
    }
    return (records: added, photos: photoCount);
  }

  static Future<String?> _json(String path) async {
    final input = InputFileStream(path);
    try {
      final f = ZipDecoder().decodeStream(input).findFile(_entry);
      final bytes = f?.readBytes();
      return bytes == null ? null : utf8.decode(bytes);
    } catch (_) {
      return null;
    } finally {
      await input.close();
    }
  }

  /// [want]에 든 사진만 [dir]에 푼다. 푼 파일 이름을 돌려준다.
  static Future<Set<String>> _extract(String path, String dir, Set<String> want) async {
    final input = InputFileStream(path);
    final got = <String>{};
    try {
      for (final f in ZipDecoder().decodeStream(input).files) {
        if (!f.isFile || !f.name.startsWith('photos/')) continue;
        final n = f.name.substring(7);
        if (!want.contains(n)) continue;
        final out = OutputFileStream('$dir/$n');
        try {
          f.writeContent(out);
          got.add(n);
        } finally {
          await out.close();
        }
      }
    } finally {
      await input.close();
    }
    return got;
  }
}
