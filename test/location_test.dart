// 현재 위치: GPS 버튼을 누르면 그곳을 고르고 따라간다. 끄면 버튼과 점이 사라지고 위치를 받지 않는다.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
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

  /// 지금 위치를 받고 있는 수.
  int live = 0;
  StreamController<GeoFix>? _c;

  @override
  Future<LocateResult> check() async {
    asked++;
    return result;
  }

  @override
  Stream<GeoFix> watch() {
    final c = _c = StreamController<GeoFix>(onCancel: () => live--);
    live++;
    c.add(GeoFix(lat, lon, 40, DateTime.now()));
    return c.stream;
  }

  void move(double la, double lo) {
    lat = la;
    lon = lo;
    _c!.add(GeoFix(la, lo, 20, DateTime.now()));
  }
}

RegionMap load(String a) =>
    RegionMap.fromJson(jsonDecode(File('assets/maps/$a.json').readAsStringSync()) as Map<String, dynamic>);

void main() {
  // 앞 시험의 가짜 시간에 묶인 자산 읽기를 물려받지 않게 한다.
  setUp(() {
    rootBundle.clear();
    RegionMap.evict((_) => true);
  });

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
        ..stop();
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
    expect(src.live, 1);
    // 점이 화면 가운데 세로선에 온다
    Offset dot() {
      final v = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first);
      final box = tester.getSize(find.byType(InteractiveViewer).first);
      final p = painter();
      final fit = MapFit(box, p.map.size);
      return MatrixUtils.transformPoint(v.transformationController!.value, fit.toLocal(p.me!.$1));
    }

    final mid = tester.getSize(find.byType(InteractiveViewer).first).width / 2;
    expect(dot().dx, closeTo(mid, 2));

    // 움직이지 않으면 따라가는 중에도 화면을 다시 그리지 않는다
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isFalse);

    // 옆 시군구(동해시)로 움직이면 지도와 고른 곳이 따라온다
    src.move(37.5247, 129.1143);
    await spin(
      () =>
          find.descendant(of: panel, matching: find.textContaining('동해시', findRichText: true)).evaluate().isNotEmpty &&
          (dot().dx - mid).abs() < 2,
    );
    expect(find.descendant(of: panel, matching: find.textContaining('동해시', findRichText: true)), findsWidgets);
    expect(dot().dx, closeTo(mid, 2));
    expect(store.visitedKeys, isEmpty);

    // 손으로 밀면 지도는 그대로 두고 점만 움직인다. 다시 누르면 돌아온다.
    await tester.tap(find.byTooltip('닫기'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.drag(find.byType(InteractiveViewer).first, const Offset(-90, 0));
    await spin(() => false);
    src.move(37.5250, 129.1150);
    await spin(() => false);
    expect((dot().dx - mid).abs(), greaterThan(40));
    expect(panel, findsNothing);
    await tester.tap(button);
    await spin(() => panel.evaluate().isNotEmpty && (dot().dx - mid).abs() < 2);
    expect(dot().dx, closeTo(mid, 2));

    // 앱을 안 보거나 설정 탭을 보면 위치를 받지 않는다
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(src.live, 0);
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(src.live, 1);
    await tester.tap(find.text('설정'));
    await tester.pump();
    expect(src.live, 0);
    await tester.tap(find.text('국내'));
    await tester.pump();
    expect(src.live, 1);

    // GPS 끄기: 버튼과 점이 사라지고 켜기 버튼만 남는다
    await tester.tap(find.byKey(const Key('gps-off')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(button, findsNothing);
    expect(painter().me, isNull);
    expect(src.live, 0);
    expect(find.byKey(const Key('gps-on')), findsOneWidget);
    await MapPrefs.load();
    expect(MapPrefs.current.showLocation, isFalse); // 다음에 켜도 꺼진 채
  });

  testWidgets('켜기를 누르면 바로 따라가고, 못 찾으면 까닭을 알린다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final tmp = Directory.systemTemp.createTempSync('loc2');
    addTearDown(() => tmp.deleteSync(recursive: true));
    SharedPreferences.setMockInitialValues({'guide_seen_v1': true, 'show_location_v1': false});
    await MapPrefs.load();
    PhotoStore.setInstanceForTest(await PhotoStore.forTest(tmp));
    addTearDown(() => PhotoStore.setInstanceForTest(null));
    final src = FakeSource(37.7643, 128.8996);
    MyLocation.instance.source = src;
    addTearDown(() {
      MyLocation.instance
        ..source = const LocationSource()
        ..stop();
    });
    await tester.pumpWidget(TravelColorMapApp(store: await VisitStore.load()));
    Future<void> spin(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    final button = find.byKey(const Key('my-location')), on = find.byKey(const Key('gps-on'));
    final off = find.byKey(const Key('gps-off'));
    final panel = find.byKey(const Key('selection-panel'));
    MapPainter painter() =>
        tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<MapPainter>().first;
    await spin(() => on.evaluate().isNotEmpty);
    expect(button, findsNothing);
    await tester.tap(find.text('읍면동').last);
    await spin(() => painter().detailOf != null && painter().detailOf!('51150') != null);
    await tester.tap(on);
    await spin(() => panel.evaluate().isNotEmpty);
    // 읍면동 탭에서는 읍면동을 고른다
    expect(find.descendant(of: panel, matching: find.textContaining('교2동', findRichText: true)), findsWidgets);
    expect(src.live, 1);
    await tester.tap(find.byTooltip('닫기'));
    await tester.tap(off);
    await tester.pump(const Duration(milliseconds: 100));

    src.result = LocateResult.deniedForever;
    await tester.tap(on);
    await spin(() => find.text('위치 권한이 필요해요.').evaluate().isNotEmpty);
    expect(find.text('설정 열기'), findsOneWidget);
    expect(src.live, 0);

    // 국내 밖
    src
      ..result = LocateResult.ok
      ..lat = 35.6896
      ..lon = 139.6917;
    await tester.tap(button);
    await spin(() => find.text('지금은 국내 지도 밖에 있어요.').evaluate().isNotEmpty);
    expect(find.text('지금은 국내 지도 밖에 있어요.'), findsOneWidget);
  });
}
