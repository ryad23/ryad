import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';

/// 지도 설정: 어느 시·군·구를 읍·면·동까지 나눠 칠할지, 색칠 색.
class MapPrefs extends ChangeNotifier {
  MapPrefs._(this._prefs, this._detailed, this._accent);

  static const _detailKey = 'detailed_regions_v1';
  static const _accentKey = 'accent_v1';

  final SharedPreferences? _prefs;
  final Set<String> _detailed;
  int _accent;

  static MapPrefs? _current;

  /// 불러온 설정. 아직이면 기본값(저장 안 됨)을 준다.
  static MapPrefs get current => _current ??= MapPrefs._(null, {}, 0);

  static Future<MapPrefs> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_detailKey);
    final set = raw == null ? <String>{} : (jsonDecode(raw) as List).cast<String>().toSet();
    return _current = MapPrefs._(p, set, (p.getInt(_accentKey) ?? 0).clamp(0, AppColors.accents.length - 1));
  }

  @visibleForTesting
  static void resetForTest() => _current = null;

  /// [code](시·군·구 5자리)를 읍·면·동까지 나눠 칠하는지.
  bool isDetailed(String code) => _detailed.contains(code);
  Set<String> get detailed => Set.unmodifiable(_detailed);

  Future<void> setDetailed(String code, bool on) async {
    if (on ? !_detailed.add(code) : !_detailed.remove(code)) return;
    notifyListeners();
    await _prefs?.setString(_detailKey, jsonEncode(_detailed.toList()..sort()));
  }

  int get accentIndex => _accent;
  AccentOption get accent => AppColors.accents[_accent];

  Future<void> setAccent(int i) async {
    if (i == _accent) return;
    _accent = i;
    notifyListeners();
    await _prefs?.setInt(_accentKey, i);
  }
}
