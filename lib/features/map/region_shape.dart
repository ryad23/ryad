import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart';

/// 지도 위 한 지역(시도, 시군구, 나라)의 모양.
class RegionShape {
  RegionShape({
    required this.code,
    required this.name,
    required this.path,
    required this.label,
    this.room = 0,
    this.group,
  }) : bounds = path.getBounds();

  /// 국내는 법정동코드 앞자리(시도 2자리, 시군구 5자리), 해외는 ISO alpha-3.
  final String code;
  final String name;
  final Path path;

  /// 지역명을 그릴 위치(가장 큰 조각 안에서 경계와 가장 먼 점).
  final Offset label;

  /// [label]에서 경계까지 거리(이름이 들어갈 여유).
  final double room;

  /// 상위 묶음(시군구의 시도 코드, 나라의 대륙).
  final String? group;

  final Rect bounds;
}

/// assets/maps/*.json 을 읽은 지도 한 장. 좌표는 긴 변 1000 단위.
class RegionMap {
  RegionMap({required this.size, required this.regions, this.source = ''})
    : _byCode = {for (final r in regions) r.code: r};

  final Size size;
  final List<RegionShape> regions;
  final Map<String, RegionShape> _byCode;

  /// 경계 데이터 출처 문구.
  final String source;

  RegionShape? operator [](String code) => _byCode[code];
  RegionShape? byCode(String code) => _byCode[code];

  /// 지도 좌표 [p]의 지역. 겹치면 작은 지역을 먼저 고른다.
  /// 안에 든 지역이 없으면 [tolerance] 안에서 가장 가까운 작은 지역
  /// (작은 섬나라처럼 손가락으로 누르기 힘든 곳)을 고른다.
  RegionShape? hitTest(Offset p, {double tolerance = 0}) {
    RegionShape? best;
    for (final r in regions) {
      if (!r.bounds.contains(p) || !r.path.contains(p)) continue;
      if (best == null || _area(r.bounds) < _area(best.bounds)) best = r;
    }
    if (tolerance > 0 && best != null) {
      // 큰 지역에 둘러싸인 아주 작은 지역(이탈리아 안의 바티칸 등)은 가까이 누르면 작은 쪽을 고른다.
      // 둘러싸인 경우만 보므로, 이웃한 작은 지역(종로구 옆 중구)이 누른 곳을 가로채지 않는다.
      final near = tolerance / 2;
      final outer = best.bounds;
      RegionShape? tiny;
      for (final r in regions) {
        final side = r.bounds.width > r.bounds.height ? r.bounds.width : r.bounds.height;
        if (side >= near || _distToRect(p, r.bounds) > near) continue;
        if (!outer.contains(r.bounds.topLeft) || !outer.contains(r.bounds.bottomRight)) continue;
        if (tiny == null || _area(r.bounds) < _area(tiny.bounds)) tiny = r;
      }
      if (tiny != null) return tiny;
    }
    if (best != null || tolerance <= 0) return best;
    // 바다를 눌렀을 때: 가까운 지역 중 가장 작은 곳(섬·작은 나라)을 고른다.
    // 큰 지역은 경계 상자가 바다까지 넓게 덮으므로(대한민국 상자가 서해 건너까지 닿는 등) 화면에서 작게 보이는 곳만 본다.
    for (final r in regions) {
      final side = r.bounds.width > r.bounds.height ? r.bounds.width : r.bounds.height;
      if (side > tolerance * 3 || _distToRect(p, r.bounds) > tolerance) continue;
      if (best == null || _area(r.bounds) < _area(best.bounds)) best = r;
    }
    return best;
  }

  static double _area(Rect r) => r.width * r.height;

  static double _distToRect(Offset p, Rect r) {
    final dx = p.dx < r.left ? r.left - p.dx : (p.dx > r.right ? p.dx - r.right : 0.0);
    final dy = p.dy < r.top ? r.top - p.dy : (p.dy > r.bottom ? p.dy - r.bottom : 0.0);
    return Offset(dx, dy).distance;
  }

  static final _cache = <String, RegionMap>{};
  static final _loading = <String, Future<RegionMap>>{};

  /// 같은 자산은 한 번만 읽는다. 읽는 중에 또 부르면 같은 읽기를 함께 기다린다(큰 지도를 두 번 풀지 않게).
  static Future<RegionMap> loadAsset(String asset) async {
    final hit = _cache[asset];
    if (hit != null) return hit;
    return _loading[asset] ??= _read(asset);
  }

  static Future<RegionMap> _read(String asset) async {
    try {
      // 푼 지도만 들고 있고 원문 글자는 남기지 않는다(cache: false).
      final raw = await rootBundle.loadString(asset, cache: false);
      return _cache[asset] = RegionMap.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } finally {
      _loading.remove(asset);
    }
  }

  /// 메모리가 모자랄 때: [drop]에 맞는 지도를 내려놓는다. 다시 필요하면 자산에서 읽는다.
  static void evict(bool Function(String asset) drop) => _cache.removeWhere((a, _) => drop(a));

  /// 형식: {source, width, height, regions:[{code, name, group?, label:[x,y], room, rings:[[x0,y0,...]]}]}
  factory RegionMap.fromJson(Map<String, dynamic> data) {
    final regions = <RegionShape>[];
    for (final r in data['regions'] as List) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in r['rings'] as List) {
        final v = (ring as List).cast<num>();
        if (v.length < 6) continue;
        path.moveTo(v[0].toDouble(), v[1].toDouble());
        for (var i = 2; i + 1 < v.length; i += 2) {
          path.lineTo(v[i].toDouble(), v[i + 1].toDouble());
        }
        path.close();
      }
      final l = (r['label'] as List?)?.cast<num>();
      final b = path.getBounds();
      regions.add(
        RegionShape(
          code: r['code'] as String,
          name: r['name'] as String,
          group: r['group'] as String?,
          path: path,
          label: l == null ? b.center : Offset(l[0].toDouble(), l[1].toDouble()),
          room: (r['room'] as num?)?.toDouble() ?? 0,
        ),
      );
    }
    return RegionMap(
      size: Size((data['width'] as num).toDouble(), (data['height'] as num).toDouble()),
      regions: regions,
      source: data['source'] as String? ?? '',
    );
  }
}
