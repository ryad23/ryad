import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';
import 'code_moves.dart';

/// 지도 설정: 어느 시군구를 읍면동까지 나눠 칠할지, 색칠 색.
class MapPrefs extends ChangeNotifier {
  MapPrefs._(
    this._prefs,
    this._detailed,
    this._accent, [
    this._exitOnce = false,
    this._guideSeen = true,
    this._showPhotos = true,
    this._themeMode = 0,
    Set<String>? favorites,
    this._lastBackup = '',
    this._countries = const [],
  ]) : _favorites = favorites ?? {};

  static const _detailKey = 'detailed_regions_v1';
  static const _accentKey = 'accent_v1';
  static const _exitOnceKey = 'exit_once_v1';
  static const _guideKey = 'guide_seen_v1';
  static const _photosKey = 'show_photos_v1';
  static const _themeKey = 'theme_mode_v1';
  static const _backupKey = 'last_backup_v1';
  static const _countryKey = 'world_country_v1';
  static const _favoritesKey = 'favorites_v1';

  final SharedPreferences? _prefs;
  final Set<String> _detailed;
  int _accent;
  bool _exitOnce;
  bool _guideSeen;
  bool _showPhotos;
  int _themeMode;
  String _lastBackup;
  List<String> _countries;
  final Set<String> _favorites;

  static MapPrefs? _current;

  /// 불러온 설정. 아직이면 기본값(저장 안 됨)을 준다.
  static MapPrefs get current => _current ??= MapPrefs._(null, {}, 0);

  static Future<MapPrefs> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_detailKey);
    final set = raw == null ? <String>{} : (jsonDecode(raw) as List).cast<String>().toSet();
    _current = MapPrefs._(
      p,
      set,
      (p.getInt(_accentKey) ?? 0).clamp(0, AppColors.accents.length - 1),
      p.getBool(_exitOnceKey) ?? false,
      p.getBool(_guideKey) ?? false,
      p.getBool(_photosKey) ?? true,
      (p.getInt(_themeKey) ?? 0).clamp(0, 2),
      (p.getStringList(_favoritesKey) ?? const []).toSet(),
      p.getString(_backupKey) ?? '',
      (p.getString(_countryKey) ?? '').split(',').where((c) => c.isNotEmpty).toList(),
    );
    // 자료를 바로잡아 코드가 바뀐 지역은 즐겨찾기도 새 코드로 옮긴다(기록, 사진과 같게).
    final moves = await CodeMoves.load();
    final favs = _current!._favorites;
    var moved = false;
    for (final k in favs.toList()) {
      final n = CodeMoves.moved(moves, k);
      if (n == null) continue;
      favs
        ..remove(k)
        ..add(n);
      moved = true;
    }
    if (moved) await p.setStringList(_favoritesKey, favs.toList()..sort());
    return _current!;
  }

  @visibleForTesting
  static void resetForTest() => _current = null;

  /// 즐겨찾기한 지역(저장 키, korea:11110 같은 꼴). 안 가 본 곳 목록 맨 위에 모은다.
  bool isFavorite(String key) => _favorites.contains(key);
  Set<String> get favorites => Set.unmodifiable(_favorites);

  Future<void> toggleFavorite(String key) async {
    if (!_favorites.remove(key)) _favorites.add(key);
    notifyListeners();
    await _prefs?.setStringList(_favoritesKey, _favorites.toList()..sort());
  }

  /// [code](시군구 5자리)를 읍면동까지 나눠 칠하는지.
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

  /// 뒤로가기 한 번에 앱을 끌지(기본은 두 번).
  bool get exitOnce => _exitOnce;

  Future<void> setExitOnce(bool on) async {
    if (on == _exitOnce) return;
    _exitOnce = on;
    notifyListeners();
    await _prefs?.setBool(_exitOnceKey, on);
  }

  /// 처음 켤 때 보는 사용 안내를 이미 봤는지(설정을 불러오지 않은 시험에서는 본 것으로 둔다).
  bool get guideSeen => _guideSeen;

  Future<void> setGuideSeen(bool on) async {
    if (on == _guideSeen) return;
    _guideSeen = on;
    notifyListeners();
    await _prefs?.setBool(_guideKey, on);
  }

  /// 지도에 사진을 보여 줄지(끄면 사진을 넣은 곳도 색으로 보인다. 사진은 그대로 남는다).
  bool get showPhotos => _showPhotos;

  Future<void> setShowPhotos(bool on) async {
    if (on == _showPhotos) return;
    _showPhotos = on;
    notifyListeners();
    await _prefs?.setBool(_photosKey, on);
  }

  /// 마지막으로 백업 파일을 저장한 날(2026.12.23). 없으면 빈 글자.
  String get lastBackup => _lastBackup;

  Future<void> setLastBackup(String day) async {
    _lastBackup = day;
    notifyListeners();
    await _prefs?.setString(_backupKey, day);
  }

  /// 세계 지도에서 골라 둔 나라들(JPN 같은 코드, 고른 순서). 비면 모든 나라. 쉼표로 이어 저장한다.
  List<String> get countries => _countries;
  late Set<String> countrySet = _countries.toSet();

  Future<void> setCountries(Iterable<String> codes) async {
    final next = List<String>.unmodifiable({...codes});
    if (listEquals(next, _countries)) return;
    _countries = next;
    countrySet = next.toSet();
    notifyListeners();
    next.isEmpty ? await _prefs?.remove(_countryKey) : await _prefs?.setString(_countryKey, next.join(','));
  }

  /// 화면 모드: 0 휴대폰 설정 따르기, 1 밝게, 2 어둡게.
  int get themeMode => _themeMode;

  Future<void> setThemeMode(int m) async {
    if (m == _themeMode) return;
    _themeMode = m;
    notifyListeners();
    await _prefs?.setInt(_themeKey, m);
  }
}
