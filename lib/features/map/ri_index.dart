import 'dart:convert';

import 'package:flutter/services.dart';

/// 리 하나 (지도에 모양은 없고 목록으로만 고른다).
class Ri {
  const Ri(this.code, this.name);

  /// "L" + 법정동코드 10자리.
  final String code;
  final String name;
}

/// 읍면(행정동 코드 "H...") → 그 안의 리 목록. assets/maps/ri.json.
class RiIndex {
  RiIndex._(this._byEmd, this._emdOfRi);

  final Map<String, List<Ri>> _byEmd;
  final Map<String, String> _emdOfRi;

  static const asset = 'assets/maps/ri.json';
  static RiIndex? _cache;

  static Future<RiIndex> load() async {
    final hit = _cache;
    if (hit != null) return hit;
    final data = jsonDecode(await rootBundle.loadString(asset, cache: false)) as Map<String, dynamic>;
    return _cache = RiIndex.fromJson(data);
  }

  /// 형식: {sgg: {읍면코드: [[리코드, 이름], ...]}}
  factory RiIndex.fromJson(Map<String, dynamic> data) {
    final byEmd = <String, List<Ri>>{};
    final emdOf = <String, String>{};
    for (final sgg in data.values) {
      (sgg as Map<String, dynamic>).forEach((emd, list) {
        final ris = [for (final e in list as List) Ri(e[0] as String, e[1] as String)];
        byEmd[emd] = ris;
        for (final r in ris) {
          emdOf[r.code] = emd;
        }
      });
    }
    return RiIndex._(byEmd, emdOf);
  }

  List<Ri> risOf(String emdCode) => _byEmd[emdCode] ?? const [];

  /// 리 이름.
  /// 리 전체 수.
  int get total => _emdOfRi.length;

  /// 시도(법정동 코드 앞 두 자리)마다 리 수.
  Map<String, int> countBySido() {
    final out = <String, int>{};
    for (final c in _emdOfRi.keys) {
      final s = c.substring(1, 3);
      out[s] = (out[s] ?? 0) + 1;
    }
    return out;
  }

  String? nameOf(String riCode) {
    final emd = _emdOfRi[riCode];
    if (emd == null) return null;
    for (final r in risOf(emd)) {
      if (r.code == riCode) return r.name;
    }
    return null;
  }

  /// 리가 속한 읍면 코드.
  String? emdOf(String riCode) => _emdOfRi[riCode];
}
