import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_color_map/core/storage/visit_store.dart';
import 'package:travel_color_map/features/korea_map/korea_map_painter.dart';
import 'package:travel_color_map/features/korea_map/korea_map_screen.dart';
import 'package:travel_color_map/features/korea_map/region_shape.dart';

RegionMap loadMap() => RegionMap.fromJson(
    jsonDecode(File('assets/maps/korea_sido.json').readAsStringSync()) as Map<String, dynamic>);

void main() {
  test('지도 자산에 16개 시도가 법정동 2자리 코드로 있다', () {
    final map = loadMap();
    expect(map.regions.map((r) => r.code).toSet(), {
      '11', '12', '26', '27', '28', '30', '31', '36', '41', '43', '44', '47', '48', '50', '51', '52'
    });
  });

  test('각 시도의 내부 점을 누르면 그 시도가 잡힌다', () {
    final map = loadMap();
    for (final r in map.regions) {
      Offset? inside;
      final b = r.bounds;
      for (var i = 1; i < 30 && inside == null; i++) {
        for (var j = 1; j < 30 && inside == null; j++) {
          final p = Offset(b.left + b.width * i / 30, b.top + b.height * j / 30);
          if (r.path.contains(p)) inside = p;
        }
      }
      expect(inside, isNotNull, reason: r.name);
      expect(map.hitTest(inside!)?.code, r.code, reason: r.name);
    }
  });

  testWidgets('지역을 탭하면 칠해지고 저장된다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await VisitStore.load();
    await tester.pumpWidget(MaterialApp(home: KoreaMapScreen(store: store)));
    final finder = find.byKey(const Key('korea-map'));
    for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    final map = loadMap();
    final seoul = map.regions.firstWhere((r) => r.code == '11');
    final size = tester.getSize(finder);
    final c = seoul.bounds.center;
    final s = (size.width / map.size.width).clamp(0.0, size.height / map.size.height);
    final local = Offset((size.width - map.size.width * s) / 2 + c.dx * s,
        (size.height - map.size.height * s) / 2 + c.dy * s);
    expect(map.hitTest(KoreaMapPainter.toMap(local, size, map))?.code, '11');

    await tester.tapAt(tester.getTopLeft(finder) + local);
    await tester.pump();
    expect(store.isVisited('korea:11'), isTrue);
    expect(find.text('1 / 16'), findsOneWidget);

    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    final reopened = await VisitStore.load();
    expect(reopened.isVisited('korea:11'), isTrue);
  });
}
