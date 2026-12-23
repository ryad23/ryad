import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'code_moves.dart';
import 'visit_note.dart';

/// 방문(색칠)한 지역을 기기에 저장한다.
///
/// 키는 `Region.key` 형식(`korea:11`, `world:JPN`)의 문자열이다.
class VisitStore extends ChangeNotifier {
  VisitStore._(this._prefs, this._visited, this._colors, this._notes);

  static const _prefsKey = 'visited_regions_v1';
  static const _colorKey = 'region_colors_v1';
  static const _noteKey = 'visit_notes_v1';

  final SharedPreferences _prefs;
  final Set<String> _visited;

  /// 지역마다 고른 색(AppColors.accents 번호). 없으면 기본 지도 색.
  final Map<String, int> _colors;

  /// 방문 날짜와 메모.
  final Map<String, VisitNote> _notes;

  static Future<VisitStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    final rawColors = prefs.getString(_colorKey);
    var codes = <String>{};
    var colors = <String, int>{};
    try {
      if (raw != null) codes = (jsonDecode(raw) as List<dynamic>).cast<String>().toSet();
      if (rawColors != null) {
        colors = (jsonDecode(rawColors) as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as num).toInt()));
      }
    } catch (_) {
      // 저장 내용이 깨져도 앱은 켜진다. 원래 글은 따로 남겨 두어 되살릴 수 있게 한다.
      if (raw != null) await prefs.setString('${_prefsKey}_broken', raw);
      if (rawColors != null) await prefs.setString('${_colorKey}_broken', rawColors);
    }
    final notes = <String, VisitNote>{};
    final rawNotes = prefs.getString(_noteKey);
    try {
      if (rawNotes != null) {
        (jsonDecode(rawNotes) as Map<String, dynamic>).forEach((k, v) => notes[k] = VisitNote.fromJson(v));
      }
    } catch (_) {
      await prefs.setString('${_noteKey}_broken', rawNotes!);
    }
    final store = VisitStore._(prefs, codes, colors, notes);
    // 자료를 바로잡아 코드가 바뀐 지역은 기록과 색을 새 코드로 옮긴다.
    final moves = await CodeMoves.load();
    var changed = false;
    for (final k in codes.toList()) {
      final n = CodeMoves.moved(moves, k);
      if (n == null) continue;
      codes.remove(k);
      codes.add(n);
      final c = colors.remove(k);
      if (c != null) colors.putIfAbsent(n, () => c);
      final m = notes.remove(k);
      if (m != null) notes.putIfAbsent(n, () => m);
      changed = true;
    }
    if (changed) await store._save();
    return store;
  }

  int? colorOf(String key) => _colors[key];

  VisitNote noteOf(String key) => _notes[key] ?? const VisitNote();

  /// 날짜와 메모를 적는다. 둘 다 비었으면 지운다.
  Future<void> setNote(String key, VisitNote note) async {
    if (note.isEmpty) {
      _notes.remove(key);
    } else {
      _notes[key] = note;
    }
    notifyListeners();
    await _save();
  }

  /// 백업에서 읽은 기록을 더한다. 이미 있는 곳의 색과 메모는 그대로 둔다. 새로 생긴 기록 수를 돌려준다.
  Future<int> merge(Iterable<String> keys, Map<String, int> colors, Map<String, VisitNote> notes) async {
    var added = 0;
    for (final k in keys) {
      final fresh = _visited.add(k);
      if (fresh) added++;
      final c = colors[k], n = notes[k];
      if (fresh && c != null) _colors[k] = c;
      if (n != null && !n.isEmpty) _notes.putIfAbsent(k, () => n);
    }
    notifyListeners();
    await _save();
    return added;
  }

  Map<String, int> get colors => Map.unmodifiable(_colors);
  Map<String, VisitNote> get notes => Map.unmodifiable(_notes);

  /// 이 지역의 색을 정한다. 아직 안 칠했으면 함께 칠한다. null이면 기본 색으로 돌린다.
  Future<void> setColor(String key, int? color) async {
    if (color == null) {
      _colors.remove(key);
    } else {
      _colors[key] = color;
    }
    _visited.add(key);
    notifyListeners();
    await _save();
  }

  /// 여러 기록의 색을 한 번에 정한다(기본 색을 바꾸기 전에 지금 색으로 굳혀 둘 때).
  Future<void> setColors(Iterable<String> keys, int color) async {
    for (final k in keys) {
      if (_visited.contains(k)) _colors[k] = color;
    }
    notifyListeners();
    await _save();
  }

  /// 기록마다 다른 색으로 한 번에 바꾼다(색 조합을 통째로 바꿀 때). null이면 기본 색.
  Future<void> recolor(Map<String, int?> to) async {
    to.forEach((k, c) {
      if (!_visited.contains(k)) return;
      c == null ? _colors.remove(k) : _colors[k] = c;
    });
    notifyListeners();
    await _save();
  }

  Set<String> get visitedKeys => Set.unmodifiable(_visited);

  bool isVisited(String key) => _visited.contains(key);

  int countWithPrefix(String prefix) => _visited.where((k) => k.startsWith(prefix)).length;

  Future<void> toggle(String key) async {
    if (_visited.remove(key)) {
      _colors.remove(key);
      _notes.remove(key);
    } else {
      _visited.add(key);
    }
    notifyListeners();
    await _save();
  }

  /// [prefix]로 시작하는 기록만 지운다(예: 'korea:'만 지우고 해외는 남김).
  Future<void> clearPrefix(String prefix) async {
    _visited.removeWhere((k) => k.startsWith(prefix));
    _colors.removeWhere((k, _) => k.startsWith(prefix));
    _notes.removeWhere((k, _) => k.startsWith(prefix));
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    _visited.clear();
    _colors.clear();
    _notes.clear();
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    await _prefs.setString(_prefsKey, jsonEncode(_visited.toList()..sort()));
    await _prefs.setString(_colorKey, jsonEncode(_colors));
    await _prefs.setString(_noteKey, jsonEncode(_notes));
  }
}
