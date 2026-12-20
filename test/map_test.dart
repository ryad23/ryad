import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_color_map/core/models/region.dart';
import 'package:travel_color_map/core/storage/map_prefs.dart';
import 'package:travel_color_map/core/storage/photo_store.dart';
import 'package:travel_color_map/core/storage/visit_store.dart';
import 'package:travel_color_map/features/korea_map/korea_map_screen.dart';
import 'package:travel_color_map/features/map/coloring_map_page.dart';
import 'package:travel_color_map/features/map/map_painter.dart';
import 'package:travel_color_map/features/map/region_shape.dart';
import 'package:travel_color_map/features/world_map/world_map_screen.dart';

RegionMap loadMap(String asset) =>
    RegionMap.fromJson(jsonDecode(File(asset).readAsStringSync()) as Map<String, dynamic>);

/// 경계 상자 안 격자에서 지역 안쪽 점 하나.
Offset insidePoint(RegionShape r) {
  if (r.path.contains(r.label)) return r.label;
  final b = r.bounds;
  for (var i = 1; i < 40; i++) {
    for (var j = 1; j < 40; j++) {
      final p = Offset(b.left + b.width * i / 40, b.top + b.height * j / 40);
      if (r.path.contains(p)) return p;
    }
  }
  throw StateError('no inside point for ${r.name}');
}

Future<void> waitFor(WidgetTester tester, Finder f) async {
  for (var i = 0; i < 100 && f.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
    await tester.pump();
  }
}

Future<void> tapRegion(WidgetTester tester, RegionMap map, String code) async {
  final finder = find.byKey(const Key('coloring-map'));
  await waitFor(tester, finder);
  final fit = MapFit(tester.getSize(finder), map.size);
  final m = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!.value;
  final local = fit.toLocal(insidePoint(map[code]!));
  final screen = local * m.getMaxScaleOnAxis() + Offset(m.storage[12], m.storage[13]);
  await tester.tapAt(tester.getTopLeft(find.byType(InteractiveViewer)) + screen);
  await tester.pump();
}

void main() {
  final sido = loadMap(KoreaMapScreen.sidoAsset);
  final sgg = loadMap(KoreaMapScreen.sggAsset);
  final world = loadMap(WorldMapScreen.asset);

  group('지도 자산', () {
    test('시도 16개가 2026 법정동 2자리 코드로 있다', () {
      expect(sido.regions.map((r) => r.code).toSet(), {
        '11',
        '12',
        '26',
        '27',
        '28',
        '30',
        '31',
        '36',
        '41',
        '43',
        '44',
        '47',
        '48',
        '50',
        '51',
        '52',
      });
    });

    test('시군구는 5자리 코드이고 상위 시도가 있다', () {
      expect(sgg.regions.length, 256);
      for (final r in sgg.regions) {
        expect(r.code.length, 5, reason: r.name);
        expect(sido[r.group!], isNotNull, reason: r.name);
        expect(r.code.substring(0, 2), r.group, reason: r.name);
      }
    });

    test('세계 지도에 주요 나라가 한국어 이름으로 있다', () {
      expect(world.regions.length, greaterThan(200));
      expect(world['KOR']!.name, '대한민국');
      expect(world['JPN']!.name, '일본');
    });

    test('모든 지역의 안쪽 점을 누르면 그 지역이 잡힌다', () {
      for (final m in [sido, sgg]) {
        for (final r in m.regions) {
          expect(m.hitTest(insidePoint(r))?.code, r.code, reason: r.name);
        }
      }
    });

    test('세계 지도는 남극을 빼고, 바티칸처럼 둘러싸인 작은 나라도 누를 수 있다', () {
      expect(world['ATA'], isNull);
      expect(world.regions.length, 249);
      final vat = world['VAT']!;
      final tol = vat.bounds.longestSide * 3;
      expect(world.hitTest(vat.bounds.center + Offset(tol / 3, 0), tolerance: tol)?.code, 'VAT');
      // 이웃한 작은 지역은 누른 곳을 가로채지 않는다
      final jongno = sgg['11110']!;
      expect(sgg.hitTest(insidePoint(jongno), tolerance: sgg['11140']!.bounds.longestSide * 3)?.code, '11110');
    });

    test('나라 안 지역을 한 번 더 나눈 파일은 그 지역에 속한다', () {
      final counts = (jsonDecode(File('assets/maps/adm1/index.json').readAsStringSync()) as Map).cast<String, int>();
      final nested = counts.keys.where((c) => c.contains('-')).toList();
      expect(nested, containsAll(['JPN-1', 'USA-43'])); // 간사이, 캘리포니아
      for (final c in nested) {
        final up = loadMap('assets/maps/adm1/${c.substring(0, c.lastIndexOf('-'))}.json');
        expect(up[c], isNotNull, reason: c);
        final m = loadMap('assets/maps/adm1/$c.json');
        expect(m.size, world.size, reason: c);
        expect(m.regions.length, counts[c], reason: c);
        expect(m.regions.map((r) => r.name).toSet().length, m.regions.length, reason: '$c 이름 중복');
        for (final r in m.regions) {
          expect(r.group, c);
          expect(r.code.startsWith('$c-'), isTrue, reason: r.code);
        }
      }
    });

    test('나라 안 지역 파일은 그 나라에 속하고 크게 나뉘어 있다', () {
      final counts = (jsonDecode(File('assets/maps/adm1/index.json').readAsStringSync()) as Map).cast<String, int>();
      final index = counts.keys.where((c) => !c.contains('-')).toList();
      expect(index, containsAll(['USA', 'JPN', 'CHN', 'FRA', 'THA', 'VNM']));
      expect(index, isNot(contains('KOR'))); // 국내 탭이 따로 있어서 나누지 않는다
      for (final c in index) {
        expect(world[c], isNotNull, reason: c);
        final m = loadMap('assets/maps/adm1/$c.json');
        expect(m.size, world.size, reason: c); // 세계 지도와 같은 좌표 틀
        expect(m.regions.length, inInclusiveRange(2, 90), reason: c);
        expect(m.regions.length, counts[c], reason: c);
        expect(m.regions.map((r) => r.name).toSet().length, m.regions.length, reason: '$c 이름 중복');
        for (final r in m.regions) {
          expect(r.group, c);
          expect(r.code.startsWith('$c-'), isTrue);
        }
      }
      expect(loadMap('assets/maps/adm1/JPN.json').regions.map((r) => r.name), contains('간토'));
    });

    test('작은 지역은 살짝 빗나가도 잡힌다', () {
      final r = world['SGP']!; // 싱가포르
      final near = r.bounds.bottomCenter + const Offset(0, 0.5);
      expect(world.hitTest(near), isNull);
      expect(world.hitTest(near, tolerance: 2)?.code, 'SGP');
    });
  });

  group('화면', () {
    late Directory tmp;
    late PhotoStore photos;
    late MapPrefs prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      tmp = Directory.systemTemp.createTempSync('photos');
      photos = await PhotoStore.forTest(tmp);
      MapPrefs.resetForTest();
      prefs = MapPrefs.current;
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    Future<VisitStore> pumpKorea(WidgetTester tester, {Future<File?> Function()? pick}) async {
      final store = await VisitStore.load();
      await tester.pumpWidget(
        MaterialApp(
          home: ColoringMapPage(
            title: '국내',
            scope: RegionScope.korea,
            layers: KoreaMapScreen.layers,
            store: store,
            photos: photos,
            prefs: prefs,
            pickImage: pick,
          ),
        ),
      );
      await waitFor(tester, find.byKey(const Key('coloring-map')));
      return store;
    }

    testWidgets('시도를 누르면 고르기만 하고, 칠하기 버튼으로 칠해 저장한다', (tester) async {
      final store = await pumpKorea(tester);
      expect(find.text('지도에서 시도를 골라 칠해 보세요', findRichText: true), findsOneWidget);
      await tapRegion(tester, sido, '11');
      expect(store.isVisited('korea:11'), isFalse); // 누르기만 해서는 안 칠한다
      await tester.tap(find.text('칠하기'));
      await tester.pump();
      expect(store.isVisited('korea:11'), isTrue);
      expect(find.text('시도 16곳 중 1곳을 다녀왔어요', findRichText: true), findsOneWidget);
      expect(find.text('서울특별시', findRichText: true), findsWidgets); // 선택 패널
      final reopened = await tester.runAsync(VisitStore.load);
      expect(reopened!.isVisited('korea:11'), isTrue);
    });

    testWidgets('시군구로 바꾸면 시군구 단위로 칠한다', (tester) async {
      final store = await pumpKorea(tester);
      await tester.tap(find.text('시군구'));
      await tester.pump();
      await waitFor(tester, find.text('지도에서 시군구를 골라 칠해 보세요', findRichText: true));
      await tapRegion(tester, sgg, '11110');
      await tester.tap(find.text('칠하기'));
      await tester.pump();
      expect(store.isVisited('korea:11110'), isTrue);

      // 다녀온 곳 목록에서 누르면 그곳이 골라진다
      await tapRegion(tester, sgg, '11110'); // 선택 풀기
      expect(find.byKey(const Key('selection-panel')), findsNothing);
      await tester.tap(find.byKey(const Key('visit-list')));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('국내 방문 기록 1건'), findsOneWidget);
      await tester.tap(find.text('종로구').last);
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byKey(const Key('selection-panel')), findsOneWidget);
      expect(find.textContaining('종로구', findRichText: true), findsWidgets);

      // 지역 찾기: 이름을 치고 누르면 그곳으로 간다
      await tester.tap(find.byKey(const Key('region-find')));
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.enterText(find.byKey(const Key('region-search')), '강남구');
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.tap(find.text('강남구').last);
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byKey(const Key('region-search')), findsNothing);
      expect(find.textContaining('강남구', findRichText: true), findsWidgets);
    });

    testWidgets('읍면동으로 나누면 그 안을 따로 칠한다', (tester) async {
      final store = await pumpKorea(tester);
      await tester.tap(find.text('시군구'));
      await waitFor(tester, find.text('지도에서 시군구를 골라 칠해 보세요', findRichText: true));
      await tapRegion(tester, sgg, '11110');
      await tester.tap(find.byKey(const Key('detail-switch')));
      await tester.pump();
      expect(prefs.isDetailed('11110'), isTrue);
      final emd = loadMap('assets/maps/emd/11110.json');
      for (var i = 0; i < 50; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tapRegion(tester, emd, 'H1111053000'); // 사직동
      await tester.tap(find.text('칠하기'));
      await tester.pump();
      expect(store.isVisited('korea:H1111053000'), isTrue);
      expect(find.textContaining('사직동', findRichText: true), findsWidgets);
      expect(find.text('종로구 전체 보기'), findsOneWidget);
    });

    testWidgets('읍면에서 리를 고르면 기록된다', (tester) async {
      final store = await pumpKorea(tester);
      await prefs.setDetailed('41820', true); // 가평군
      await tester.tap(find.text('시군구'));
      for (var i = 0; i < 60; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      final emd = loadMap('assets/maps/emd/41820.json');
      await tapRegion(tester, emd, 'H4182025000'); // 가평읍: 고르기만
      expect(store.isVisited('korea:H4182025000'), isFalse);
      await tester.tap(find.text('리 고르기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('읍내리'));
      await tester.pump();
      expect(store.isVisited('korea:L4182025021'), isTrue);
      expect(find.text('14곳 중 1곳을 골랐어요'), findsOneWidget);
    });

    testWidgets('해외도 나라를 지역으로 나눠 칠한다', (tester) async {
      final store = await VisitStore.load();
      await tester.pumpWidget(
        MaterialApp(
          home: ColoringMapPage(
            title: '해외',
            scope: RegionScope.world,
            layers: WorldMapScreen.layers,
            store: store,
            photos: photos,
            prefs: prefs,
          ),
        ),
      );
      await waitFor(tester, find.byKey(const Key('coloring-map')));
      await tapRegion(tester, world, 'JPN');
      await tester.pump();
      await waitFor(tester, find.byKey(const Key('detail-switch')));
      expect(find.text('지역별로 칠하기'), findsOneWidget);
      await tester.tap(find.byKey(const Key('detail-switch')));
      await tester.pump();
      expect(prefs.isDetailed('JPN'), isTrue);
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      final jp = loadMap('assets/maps/adm1/JPN.json');
      final kanto = jp.regions.firstWhere((r) => r.name == '간토');
      await tapRegion(tester, jp, kanto.code);
      expect(find.textContaining('간토', findRichText: true), findsWidgets);
      await tester.tap(find.text('칠하기'));
      await tester.pump();
      expect(store.isVisited('world:${kanto.code}'), isTrue);
      expect(find.text('일본 전체 보기'), findsOneWidget);

      // 간토 안을 도도부현으로 한 번 더 나눈다
      await tester.tap(find.byKey(const Key('detail-switch')));
      await tester.pump();
      expect(prefs.isDetailed(kanto.code), isTrue);
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      // 크게 확대해서 누른다
      final view = find.byKey(const Key('coloring-map'));
      final fit = MapFit(tester.getSize(view), world.size);
      final target = fit.toLocal(kanto.label);
      final center = tester.getSize(view).center(Offset.zero);
      tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!.value =
          Matrix4.identity()
            ..translateByDouble(center.dx - target.dx * 20, center.dy - target.dy * 20, 0, 1)
            ..scaleByDouble(20, 20, 1, 1);
      await tester.pump();
      await tester.tap(find.byTooltip('닫기').first, warnIfMissed: false);
      await tester.pump();
      final kantoIn = loadMap('assets/maps/adm1/${kanto.code}.json');
      final tochigi = kantoIn.regions.firstWhere((r) => r.name == '도치기현');
      await tapRegion(tester, kantoIn, tochigi.code);
      expect(find.text('간토 전체 보기'), findsOneWidget);
      expect(find.textContaining('일본 간토', findRichText: true), findsWidgets);
      await tester.tap(find.text('칠하기'));
      await tester.pump();
      expect(store.isVisited('world:${tochigi.code}'), isTrue);
    });

    testWidgets('사진을 넣으면 저장되고, 다시 누르면 선택만 풀린다', (tester) async {
      final src = File('${tmp.path}/pick.png')
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
          ),
        );
      final store = await pumpKorea(tester, pick: () async => src);
      await tapRegion(tester, sido, '11'); // 서울 고르기
      await tester.tap(find.text('사진 넣기'));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      expect(photos.hasPhoto('korea:11'), isTrue);
      expect(find.text('사진 바꾸기'), findsOneWidget);

      await tapRegion(tester, sido, '11'); // 다시 누르면 선택만 풀리고 기록은 그대로
      expect(find.byKey(const Key('selection-panel')), findsNothing);
      expect(store.isVisited('korea:11'), isTrue);
      await tapRegion(tester, sido, '11');

      await tester.tap(find.text('사진만 빼기'));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(photos.hasPhoto('korea:11'), isFalse);
      expect(store.isVisited('korea:11'), isTrue);
    });
  });
}
