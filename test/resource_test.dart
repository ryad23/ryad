// 메모리와 배터리: 안 연 탭은 만들지 않고, 사진과 안쪽 지도를 끝없이 들고 있지 않고, 가만히 있을 때 다시 그리지 않는다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_color_map/app.dart';
import 'package:travel_color_map/core/storage/map_prefs.dart';
import 'package:travel_color_map/core/storage/photo_store.dart';
import 'package:travel_color_map/core/storage/visit_store.dart';
import 'package:travel_color_map/features/map/coloring_map_page.dart';
import 'package:travel_color_map/features/map/map_painter.dart';
import 'package:travel_color_map/features/map/region_shape.dart';

Future<void> spin(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 150 && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

void main() {
  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('res');
    SharedPreferences.setMockInitialValues({'guide_seen_v1': true});
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<File> picture(int w, int h) async {
    final r = ui.PictureRecorder();
    Canvas(r).drawColor(const Color(0xFF336699), BlendMode.src);
    final img = await r.endRecording().toImage(w, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return File('${tmp.path}/src.png')..writeAsBytesSync(data!.buffer.asUint8List());
  }

  testWidgets('사진이 많아도 작은 것만 두고, 큰 것은 최근에 본 몇 장만 둔다', (tester) async {
    await tester.runAsync(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final src = await picture(1200, 900);
      final store = await PhotoStore.forTest(Directory('${tmp.path}/p')..createSync());
      for (var i = 0; i < 40; i++) {
        await store.addPhotos('korea:$i', [src]);
      }
      Future<void> until(bool Function() f) async {
        for (var i = 0; i < 400 && !f(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }

      var told = 0;
      store.addListener(() => told++);
      for (var i = 0; i < 40; i++) {
        store.imageFor('korea:$i');
      }
      await until(() => store.heldForTest.$1 == 40);
      expect(store.heldForTest, (40, 0));
      expect(store.imageFor('korea:3')!.width, PhotoStore.smallSize);
      expect(told, lessThan(15)); // 한 장마다 지도를 다시 그리지 않는다

      // 큰 사진: 처음엔 작은 것을 주고, 읽은 뒤 큰 것으로 바뀐다. 오래 안 본 것은 내려놓는다.
      expect(store.imageFor('korea:0', large: true)!.width, PhotoStore.smallSize);
      await until(() => store.heldForTest.$2 == 1);
      expect(store.imageFor('korea:0', large: true)!.width, PhotoStore.largeSize);
      for (var i = 1; i <= PhotoStore.largeLimit - 1; i++) {
        store.imageFor('korea:$i', large: true);
      }
      await until(() => store.heldForTest.$2 == PhotoStore.largeLimit);
      await Future<void>.delayed(const Duration(milliseconds: 3200));
      for (var i = 20; i < 25; i++) {
        store.imageFor('korea:$i', large: true);
      }
      await until(() => store.imageFor('korea:24', large: true)?.width == PhotoStore.largeSize);
      expect(store.heldForTest.$2, lessThanOrEqualTo(PhotoStore.largeLimit));
      store.trimMemory();
      expect(store.heldForTest.$2, 0);

      // 사진을 바꾸면 새 사진이 나온다.
      await store.addPhotos('korea:0', [await picture(600, 1200)]);
      await store.makeFirst('korea:0', 1);
      await until(() => store.imageFor('korea:0') != null);
      expect(store.imageFor('korea:0')!.height, PhotoStore.smallSize);
    });
  });

  testWidgets('같은 지도를 동시에 불러도 한 번만 푼다', (tester) async {
    await tester.runAsync(() async {
      final both = await Future.wait([
        RegionMap.loadAsset('assets/maps/korea_sido.json'),
        RegionMap.loadAsset('assets/maps/korea_sido.json'),
      ]);
      expect(identical(both[0], both[1]), isTrue);
    });
  });

  testWidgets('해외 탭은 처음 열 때 만들고, 가만히 있으면 다시 그리지 않으며, 메모리가 모자라면 안쪽 지도를 내려놓는다', (tester) async {
    await MapPrefs.load();
    final photos = await PhotoStore.forTest(Directory('${tmp.path}/q')..createSync());
    PhotoStore.setInstanceForTest(photos);
    addTearDown(() => PhotoStore.setInstanceForTest(null));
    final store = await VisitStore.load();
    await tester.pumpWidget(TravelColorMapApp(store: store));
    await spin(tester, () => find.byKey(const Key('coloring-map')).evaluate().isNotEmpty);
    expect(find.byType(ColoringMapPage, skipOffstage: false), findsOneWidget);

    await tester.tap(find.text('읍면동').last);
    MapPainter painter() =>
        tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<MapPainter>().first;
    await spin(tester, () => painter().detailOf!('50130') != null && painter().detailOf!('11110') != null);
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100)); // 누른 자국 같은 짧은 움직임은 끝나게 시간을 흘린다
    }
    expect(tester.binding.hasScheduledFrame, isFalse); // 가만히 두면 새 화면을 그리지 않는다

    // 서울 쪽으로 확대한 뒤 메모리가 모자라면 제주 지도는 내려놓고 서울은 남긴다.
    final jeju = painter().detailOf!('50130');
    final seoul = painter().detailOf!('11110');
    final t = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!;
    final size = tester.getSize(find.byKey(const Key('coloring-map')));
    final map = painter().map;
    final p = MapFit(size, map.size).toLocal(map['11110']!.label);
    t.value = Matrix4.identity()
      ..translateByDouble(size.width / 2 - p.dx * 40, size.height / 2 - p.dy * 40, 0, 1)
      ..scaleByDouble(40, 40, 1, 1);
    await tester.pump();
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.system.name,
      SystemChannels.system.codec.encodeMessage(<String, dynamic>{'type': 'memoryPressure'}),
      (_) {},
    );
    await tester.pump();
    expect(identical(painter().detailOf!('11110'), seoul), isTrue);
    t.value = Matrix4.identity();
    await tester.pump();
    await spin(tester, () => painter().detailOf!('50130') != null); // 다시 보면 돌아온다
    expect(painter().detailOf!('50130'), isNotNull);
    expect(identical(painter().detailOf!('50130'), jeju), isFalse); // 내려놓았다가 새로 읽은 지도

    await tester.tap(find.text('해외'));
    await tester.pump();
    expect(find.byType(ColoringMapPage, skipOffstage: false), findsNWidgets(2));
    await spin(tester, () => find.text('세계 지도').evaluate().isNotEmpty);
  });
}
