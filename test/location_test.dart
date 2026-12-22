// 현재 위치: 버튼을 누를 때만 묻고, 그곳을 고르기만 하며, 끄면 버튼과 점이 사라진다.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_color_map/app.dart';
import 'package:travel_color_map/core/location/my_location.dart';
import 'package:travel_color_map/core/models/region.dart';
import 'package:travel_color_map/core/storage/map_prefs.dart';
import 'package:travel_color_map/core/storage/photo_store.dart';
import 'package:travel_color_map/core/storage/visit_store.dart';
import 'package:travel_color_map/features/map/map_painter.dart';
import 'package:travel_color_map/features/map/region_shape.dart';

class FakeSource extends LocationSource {
  FakeSource(this.lat, this.lon);

  double lat, lon;
  LocateResult result = LocateResult.ok;
  int asked = 0;

  @override
  Future<(LocateResult, GeoFix?)> fix() async {
    asked++;
    return (result, result == LocateResult.ok ? GeoFix(lat, lon, 40, DateTime.now()) : null);
  }
}

RegionMap load(String a) =>
    RegionMap.fromJson(jsonDecode(File('assets/maps/$a.json').readAsStringSync()) as Map<String, dynamic>);

void main() {
  test('위도와 경도가 그곳이 든 지역에 떨어진다', () {
    final sgg = load('korea_sgg'), world = load('world_regions');
    String? at(RegionScope s, RegionMap m, double lat, double lon) => m.hitTest(GeoProjection.toMap(s, lat, lon))?.name;
    expect(at(RegionScope.korea, sgg, 37.5663, 126.9779), '중구');
    expect(at(RegionScope.korea, sgg, 35.1631, 129.1635), '해운대구');
    expect(at(RegionScope.korea, sgg, 33.4996, 126.5312), '제주시');
    expect(at(RegionScope.korea, sgg, 37.4844, 130.9057), '울릉군');
    expect(at(RegionScope.world, world, 35.6896, 139.6917), '간토');
    expect(at(RegionScope.world, world, -33.8688, 151.2093), '뉴사우스웨일스');
    expect(at(RegionScope.world, world, -22.9068, -43.1729), '리우데자네이루');
  });

  testWidgets('버튼을 누르면 그곳을 고르고 점을 찍는다. 끄면 사라진다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final tmp = Directory.systemTemp.createTempSync('loc');
    addTearDown(() => tmp.deleteSync(recursive: true));
    SharedPreferences.setMockInitialValues({'guide_seen_v1': true});
    await MapPrefs.load();
    PhotoStore.setInstanceForTest(await PhotoStore.forTest(tmp));
    addTearDown(() => PhotoStore.setInstanceForTest(null));
    final src = FakeSource(37.7643, 128.8996); // 강릉역
    MyLocation.instance.source = src;
    addTearDown(() {
      MyLocation.instance
        ..source = const LocationSource()
        ..clear();
    });
    final store = await VisitStore.load();
    await tester.pumpWidget(TravelColorMapApp(store: store));
    Future<void> spin(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    final button = find.byKey(const Key('my-location'));
    final panel = find.byKey(const Key('selection-panel'));
    MapPainter painter() =>
        tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<MapPainter>().first;
    await spin(() => button.evaluate().isNotEmpty);
    expect(src.asked, 0); // 켜기만 해서는 묻지 않는다
    expect(painter().me, isNull);

    await tester.tap(button);
    await spin(() => panel.evaluate().isNotEmpty);
    expect(find.descendant(of: panel, matching: find.textContaining('강릉시', findRichText: true)), findsWidgets);
    expect(painter().me, isNotNull);
    expect(store.visitedKeys, isEmpty); // 칠하지는 않는다
    await spin(() => false);
    expect(src.asked, 1);

    // 읍면동 탭에서는 읍면동을 고른다
    await tester.tap(find.byTooltip('닫기'));
    await tester.tap(find.text('읍면동').last);
    await spin(() => painter().detailOf != null && painter().detailOf!('51150') != null);
    await tester.tap(button);
    await spin(() => panel.evaluate().isNotEmpty);
    expect(find.descendant(of: panel, matching: find.textContaining('교2동', findRichText: true)), findsWidgets);
    await tester.tap(find.byTooltip('닫기'));

    src.result = LocateResult.deniedForever;
    await tester.tap(button);
    await spin(() => find.text('위치 권한이 필요해요.').evaluate().isNotEmpty);
    expect(find.text('설정 열기'), findsOneWidget);

    // 국내 밖
    src
      ..result = LocateResult.ok
      ..lat = 35.6896
      ..lon = 139.6917;
    await tester.tap(button);
    await spin(() => find.text('지금은 국내 지도 밖에 있어요.').evaluate().isNotEmpty);
    expect(find.text('지금은 국내 지도 밖에 있어요.'), findsOneWidget);

    await tester.tap(find.text('설정'));
    await spin(() => find.byKey(const Key('show-location')).evaluate().isNotEmpty);
    await tester.ensureVisible(find.byKey(const Key('show-location')));
    await tester.tap(find.byKey(const Key('show-location')));
    await tester.pump();
    expect(find.text('사용 안 함'), findsOneWidget);
    expect(MyLocation.instance.fix, isNull);
    await tester.tap(find.text('국내'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(button, findsNothing);
    await MapPrefs.load();
    expect(MapPrefs.current.showLocation, isFalse); // 다음에 켜도 꺼진 채
  });
}
