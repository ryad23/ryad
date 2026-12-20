import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 방문(색칠)한 지역을 기기에 저장한다.
///
/// 키는 `Region.key` 형식(`korea:11`, `world:JPN`)의 문자열이다.
class VisitStore extends ChangeNotifier {
  VisitStore._(this._prefs, this._visited);

  static const _prefsKey = 'visited_regions_v1';

  final SharedPreferences _prefs;
  final Set<String> _visited;

  static Future<VisitStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    final codes = raw == null ? <String>{} : (jsonDecode(raw) as List<dynamic>).cast<String>().toSet();
    return VisitStore._(prefs, codes);
  }

  Set<String> get visitedKeys => Set.unmodifiable(_visited);

  bool isVisited(String key) => _visited.contains(key);

  int countWithPrefix(String prefix) => _visited.where((k) => k.startsWith(prefix)).length;

  Future<void> toggle(String key) async {
    if (!_visited.remove(key)) _visited.add(key);
    notifyListeners();
    await _save();
  }

  /// [prefix]로 시작하는 기록만 지운다(예: 'korea:'만 지우고 해외는 남김).
  Future<void> clearPrefix(String prefix) async {
    _visited.removeWhere((k) => k.startsWith(prefix));
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    _visited.clear();
    notifyListeners();
    await _save();
  }

  Future<void> _save() => _prefs.setString(_prefsKey, jsonEncode(_visited.toList()..sort()));
}
