import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart';

/// 지도 위 한 지역(예: 시도)의 모양.
/// [code]는 법정동코드 앞자리(시도는 2자리)로, VisitStore의 키로 쓴다.
class RegionShape {
  RegionShape({required this.code, required this.name, required this.path});

  final String code;
  final String name;
  final Path path;

  Rect get bounds => path.getBounds();
}

/// assets/maps/*.json 을 읽은 지도 한 장.
class RegionMap {
  RegionMap({required this.size, required this.regions, this.source = ''});

  final Size size;

  /// 경계 데이터 출처 문구(앱 안에 표시해야 함).
  final String source;
  final List<RegionShape> regions;

  /// 지도 좌표 [p]에 있는 지역. 겹치면 작은 지역을 먼저 고른다.
  RegionShape? hitTest(Offset p) {
    RegionShape? best;
    for (final r in regions) {
      if (!r.bounds.contains(p) || !r.path.contains(p)) continue;
      if (best == null || _area(r.bounds) < _area(best.bounds)) best = r;
    }
    return best;
  }

  static double _area(Rect r) => r.width * r.height;

  static Future<RegionMap> loadAsset(String asset) async {
    final data = jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>;
    return RegionMap.fromJson(data);
  }

  /// 형식: {width, height, regions:[{code, name, rings:[[x0,y0,x1,y1,...], ...]}]}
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
      regions.add(RegionShape(code: r['code'] as String, name: r['name'] as String, path: path));
    }
    return RegionMap(
      size: Size((data['width'] as num).toDouble(), (data['height'] as num).toDouble()),
      regions: regions,
      source: data['source'] as String? ?? '',
    );
  }
}
