import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_color_map/core/models/region.dart';
import 'package:travel_color_map/core/nav/back_guard.dart';
import 'package:travel_color_map/core/storage/map_prefs.dart';
import 'package:travel_color_map/core/storage/photo_store.dart';
import 'package:travel_color_map/core/storage/visit_store.dart';
import 'package:travel_color_map/core/text/korean.dart';
import 'package:travel_color_map/core/theme/app_theme.dart';
import 'package:travel_color_map/features/guide/tour.dart';
import 'package:travel_color_map/features/korea_map/korea_map_screen.dart';
import 'package:travel_color_map/features/map/coloring_map_page.dart';
import 'package:travel_color_map/features/map/map_painter.dart';
import 'package:travel_color_map/features/map/mini_map.dart';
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

/// 지도에 그려지는 칠하기 양(1이면 꽉 찬 색, 그보다 작으면 빗금).
RegionFill painterFill(WidgetTester tester, String code) {
  final paint = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).firstWhere((c) => c.painter is MapPainter);
  return (paint.painter! as MapPainter).fillOf(code);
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

/// 지도를 [code] 지역 가운데로 [z]배 확대한다(확대하면 안쪽 지역이 저절로 보인다).
Future<void> zoomAt(WidgetTester tester, RegionMap map, String code, double z) async {
  final view = find.byKey(const Key('coloring-map'));
  final fit = MapFit(tester.getSize(view), map.size);
  final target = fit.toLocal(map[code]!.label);
  final center = tester.getSize(view).center(Offset.zero);
  tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!.value = Matrix4.identity()
    ..translateByDouble(center.dx - target.dx * z, center.dy - target.dy * z, 0, 1)
    ..scaleByDouble(z, z, 1, 1);
  for (var i = 0; i < 50; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

/// 하단 '다녀온 곳'과 같은 길로 목록을 연다.
void openList(WidgetTester tester) => (tester.state(find.byType(ColoringMapPage).first) as TourPage).openList();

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
      final wr = loadMap(WorldMapScreen.regionsAsset);
      expect(nested, containsAll(['JPN-1-5', 'JPN-9'])); // 오사카부, 홋카이도의 시정촌
      for (final c in nested) {
        final parts = c.split('-');
        if (parts.length == 2) {
          expect(wr[c], isNotNull, reason: c);
        } else {
          // 세 번째 단계 지역은 위 지역 파일에 있다
          final up = loadMap('assets/maps/adm1/${parts.take(parts.length - 1).join('-')}.json');
          expect(up[c], isNotNull, reason: c);
        }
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

    test('해외 지역 이름은 모두 한국어다', () {
      final hangul = RegExp('[가-힣]');
      final files = Directory('assets/maps/adm1')
          .listSync()
          .whereType<File>()
          .where((f) => !f.path.endsWith('index.json') && !f.path.endsWith('grouped.json'));
      for (final f in [...files, File(WorldMapScreen.regionsAsset)]) {
        for (final r in loadMap(f.path).regions) {
          expect(hangul.hasMatch(r.name), isTrue, reason: '${r.code} ${r.name}');
        }
      }
      final osaka = loadMap('assets/maps/adm1/JPN-1-5.json');
      expect(osaka.regions.map((r) => r.name), containsAll(['오사카시', '사카이시']));
    });

    test('해외 바탕 지도는 나라 안 지역들로 나뉘어 있다', () {
      final wr = loadMap(WorldMapScreen.regionsAsset);
      expect(wr.size, world.size); // 세계 지도와 같은 좌표 틀
      final byCountry = <String, List<String>>{};
      for (final r in wr.regions) {
        expect(world[r.group!], isNotNull, reason: r.code);
        byCountry.putIfAbsent(r.group!, () => []).add(r.name);
      }
      expect(byCountry.keys.toSet(), world.regions.map((r) => r.code).toSet()); // 모든 나라가 있다
      for (final e in byCountry.entries) {
        expect(e.value.length, inInclusiveRange(1, 90), reason: e.key);
        expect(e.value.toSet().length, e.value.length, reason: '${e.key} 이름 중복');
      }
      expect(wr.regions.map((r) => r.code).toSet().length, wr.regions.length);
      expect(byCountry['KOR'], hasLength(1)); // 국내 탭이 따로 있어서 나누지 않는다
      expect(byCountry['JPN'], contains('간토'));
      for (final r in wr.regions) {
        expect(wr.hitTest(insidePoint(r))?.code, r.code, reason: r.name);
      }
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
    tearDown(() {
      tmp.deleteSync(recursive: true);
      // 앞 시험의 시계에 묶인 읽기를 다음 시험이 이어받으면 끝나지 않는다.
      rootBundle.clear();
    });

    Future<VisitStore> pumpKorea(WidgetTester tester, {Future<File?> Function()? pick}) async {
      final store = await VisitStore.load();
      // 확대하면 읽는 자산을 미리 캐시한다(테스트 시계 안에서 큰 파일 읽기가 멈추지 않게).
      await tester.runAsync(() async {
        for (final a in ['index', '11110', '41820']) {
          await rootBundle.loadString('assets/maps/emd/$a.json');
        }
      });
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

    testWidgets('시군구를 누르면 고르기만 하고, 칠하기 버튼으로 칠해 저장한다', (tester) async {
      final store = await pumpKorea(tester);
      // 탭은 시군구, 읍면동 둘(리는 읍면 판에서 고른다). 머리글에는 시군구, 읍면동, 리 방문 수가 한 줄씩.
      final tabs = find.byKey(const Key('layer-tabs'));
      expect(find.descendant(of: tabs, matching: find.text('시군구')), findsOneWidget);
      expect(find.descendant(of: tabs, matching: find.text('읍면동')), findsOneWidget);
      expect(find.descendant(of: tabs, matching: find.text('리')), findsNothing);
      expect(find.descendant(of: find.byKey(const Key('map-summary')), matching: find.text('리')), findsOneWidget);
      expect(find.byKey(const Key('map-summary')), findsOneWidget);
      await tapRegion(tester, sgg, '11110');
      expect(store.isVisited('korea:11110'), isFalse); // 누르기만 해서는 안 칠한다
      expect(find.textContaining(RegExp(r'^리 \d')), findsNothing); // 시군구 탭에는 리 버튼이 없다
      expect(find.byKey(const Key('sub-regions')), findsOneWidget); // 읍면동으로 들어가는 길
      await tester.tap(find.textContaining(RegExp(r'칠하기$')));
      await tester.pump();
      expect(store.isVisited('korea:11110'), isTrue);
      final line = find.text('1 / 256', findRichText: true);
      await waitFor(tester, line);
      expect(line, findsOneWidget);
      expect(find.text('0.39%'), findsOneWidget); // 칸 위에 비율
      final reopened = await tester.runAsync(VisitStore.load);
      expect(reopened!.isVisited('korea:11110'), isTrue);
    });

    testWidgets('안 칠한 곳에서 색 점은 고르기만 하고, 칠하기 버튼이 그 색으로 칠한다', (tester) async {
      final store = await pumpKorea(tester);
      await tapRegion(tester, sgg, '11110');
      final other = AppColors.accents[1];
      await tester.tap(find.bySemanticsLabel('${other.name} 색'));
      await tester.pump();
      expect(store.isVisited('korea:11110'), isFalse);
      await tester.tap(find.byKey(const Key('paint-button')));
      await tester.pump();
      expect(store.isVisited('korea:11110'), isTrue);
      expect(store.colorOf('korea:11110'), 1);
      // 다른 조합의 색도 그 자리에서 고른다
      await tester.tap(find.byKey(const Key('more-colors')));
      await tester.pumpAndSettle();
      final sea = AppColors.accents[12];
      await tester.tapAt(tester.getTopRight(find.byKey(const Key('color-set-2'))) + const Offset(-130, 12)); // 점 밖 빈 곳
      await tester.pumpAndSettle();
      expect(store.colorOf('korea:11110'), 1); // 조합만 펼치고 색은 아직 그대로
      await tester.tap(find.bySemanticsLabel('${sea.name} 색'));
      await tester.pump();
      expect(store.colorOf('korea:11110'), 12);
      expect(find.bySemanticsLabel('${AppColors.accents[17].name} 색'), findsOneWidget); // 점도 그 조합으로 바뀐다
    });

    testWidgets('아래 창은 뒤로가기나 끌어내리기로 닫힌다', (tester) async {
      await pumpKorea(tester);
      final panel = find.byKey(const Key('selection-panel'));
      await tapRegion(tester, sgg, '11110');
      expect(panel, findsOneWidget);
      expect(BackGuard.handle(RegionScope.korea.index), isTrue);
      await tester.pump();
      expect(panel, findsNothing);
      expect(BackGuard.handle(RegionScope.korea.index), isFalse); // 닫을 창이 없으면 앱이 받는다

      await tapRegion(tester, sgg, '11110');
      await tester.drag(find.byKey(const Key('selection-panel')), const Offset(0, 30)); // 조금만 끌면 돌아온다
      await tester.pumpAndSettle();
      expect(panel, findsOneWidget);
      await tester.drag(find.byKey(const Key('selection-panel')), const Offset(0, 160));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
    });

    testWidgets('머리글의 리 칸을 누르면 리 목록이 열린다', (tester) async {
      await pumpKorea(tester);
      await tester.tap(find.descendant(of: find.byKey(const Key('map-summary')), matching: find.text('리')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mode-visited')), findsOneWidget);
      await tester.tap(find.byKey(const Key('mode-unvisited')));
      await waitFor(tester, find.textContaining(RegExp(r'^리 [\d,]+곳 남음'), findRichText: true));
      expect(find.textContaining(RegExp(r'^리 [\d,]+곳 남음'), findRichText: true), findsOneWidget);
    });

    testWidgets('다녀온 곳 목록과 찾기로 시군구를 고른다', (tester) async {
      final store = await pumpKorea(tester);
      await tapRegion(tester, sgg, '11110');
      await tester.tap(find.textContaining(RegExp(r'칠하기$')));
      await tester.pump();
      expect(store.isVisited('korea:11110'), isTrue);

      // 다녀온 곳 목록에서 누르면 그곳이 골라진다
      await tapRegion(tester, sgg, '11110'); // 선택 풀기
      expect(find.byKey(const Key('selection-panel')), findsNothing);
      openList(tester);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('다녀온 곳'), findsWidgets);
      expect(find.text('시군구 1'), findsOneWidget); // 단계마다 탭, 시도로 묶는다
      expect(find.text('읍면동 0'), findsOneWidget);
      expect(find.text('리 0'), findsOneWidget);
      expect(find.text('서울특별시'), findsOneWidget);
      expect(find.text('1 / 25   4%'), findsOneWidget);
      expect(find.byType(MiniMap), findsOneWidget); // 묶음 줄에 방문 수와 비율
      // 안 가 본 곳: 처음엔 시도별로 접혀 있고, 별을 누르면 맨 위로 모인다
      await tester.tap(find.byKey(const Key('mode-unvisited')));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.textContaining('곳 남음'), findsWidgets); // 시도 줄마다 남은 수
      expect(find.text('중구'), findsNothing);
      await tester.tap(find.byKey(const Key('fold-all'))); // 모두 펼치기
      await tester.pump();
      await tester.tap(find.byTooltip('즐겨찾기 추가').first);
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('즐겨찾기 1곳'), findsOneWidget);
      await tester.tap(find.byKey(const Key('mode-visited')));
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      // 시도 하나를 고르면 몇 곳 중 몇 곳인지 보인다
      await tester.tap(find.byKey(const Key('visit-top')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('서울특별시').last);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('1 / 25   4%'), findsOneWidget);
      await tester.tap(find.text('종로구', findRichText: true).last);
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
      await tester.tap(find.widgetWithText(InkWell, '강남구').first);
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byKey(const Key('region-search')), findsNothing);
      expect(find.textContaining('강남구', findRichText: true), findsWidgets);
    });

    testWidgets('읍면동 탭에서는 읍면동 단위로 칠한다', (tester) async {
      final store = await pumpKorea(tester);
      await tester.tap(find.text('읍면동').last);
      await waitFor(tester, find.byKey(const Key('map-summary')));
      await zoomAt(tester, sgg, '11110', 30);
      final emd = loadMap('assets/maps/emd/11110.json');
      await tapRegion(tester, emd, 'H1111053000'); // 사직동
      await tester.tap(find.textContaining(RegExp(r'칠하기$')));
      await tester.pump();
      expect(store.isVisited('korea:H1111053000'), isTrue);
      expect(find.textContaining('사직동', findRichText: true), findsWidgets);
      final line = find.text('1 / 3,559', findRichText: true);
      await waitFor(tester, line);
      expect(line, findsOneWidget);

      // 목록도 지도와 같은 기준: 안에 읍면동 기록이 있는 시군구는 다녀온 시군구로 센다
      openList(tester);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('시군구 1'), findsOneWidget);
      expect(find.text('읍면동 1'), findsOneWidget);
      await tester.tap(find.text('시군구 1'));
      await tester.pump();
      expect(find.text('사직동'), findsOneWidget); // 안쪽에서 다녀온 곳 이름
    });

    testWidgets('읍면을 누르면 리를 고르고, 리를 다 고르면 그 읍면은 꽉 찬 색이 된다', (tester) async {
      final store = await pumpKorea(tester);
      await tester.tap(find.text('읍면동').last);
      await waitFor(tester, find.textContaining('읍면동', findRichText: true));
      await zoomAt(tester, sgg, '41820', 8); // 가평군
      final emd = loadMap('assets/maps/emd/41820.json');
      await tapRegion(tester, emd, 'H4182025000'); // 가평읍: 고르기만
      expect(store.isVisited('korea:H4182025000'), isFalse);
      await tester.tap(find.text('리 14곳 보기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('읍내리'));
      await tester.pump();
      expect(find.text('14곳 중 1곳 선택'), findsOneWidget);
      expect(store.isVisited('korea:L4182025021'), isFalse); // 저장을 눌러야 남는다
      await tester.tap(find.byKey(const Key('ri-save')));
      await tester.pumpAndSettle();
      expect(store.isVisited('korea:L4182025021'), isTrue);
      expect(find.text('다녀온 리 수정'), findsOneWidget);
      expect(find.textContaining('리 14곳 중 1곳 방문'), findsOneWidget);
      expect(painterFill(tester, 'H4182025000').amount, lessThan(1)); // 일부만: 빗금

      await tester.tap(find.text('다녀온 리 수정'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('전체 선택'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('ri-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('리 14곳 모두 방문'), findsOneWidget);
      expect(painterFill(tester, 'H4182025000').amount, 1); // 다 다녀왔으면 꽉 찬 색
      expect(store.isVisited('korea:H4182025000'), isFalse); // 읍면 자체를 칠한 기록은 아니다
    });

    testWidgets('나라를 고르면 그 나라의 단계와 수로 바뀌고, 다시 켜도 남는다', (tester) async {
      final prefs = (await tester.runAsync(MapPrefs.load))!;
      final store = await VisitStore.load();
      await store.toggle('world:USA-5');
      await store.toggle('world:JPN-1-5'); // 간사이 안 오사카부
      Future<void> open() async {
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: ColoringMapPage(
              title: '세계 지도',
              scope: RegionScope.world,
              layers: WorldMapScreen.layers,
              initialLayer: 2,
              store: store,
              photos: photos,
              prefs: prefs,
            ),
          ),
        );
        await waitFor(tester, find.byKey(const Key('coloring-map')));
      }

      final tabs = find.byKey(const Key('layer-tabs'));
      Finder cell(String t) => find.descendant(of: tabs, matching: find.text(t, findRichText: true));
      await open();
      await waitFor(tester, cell('2 / 249'));
      await tester.tap(find.byKey(const Key('country-pick')));
      await waitFor(tester, find.byKey(const Key('country-list')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('country-KOR')), findsNothing);
      await tester.enterText(find.byKey(const Key('country-search')), '일본');
      await tester.pump();
      await tester.tap(find.byKey(const Key('country-JPN')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('country-done')));
      await tester.pumpAndSettle();
      await waitFor(tester, cell('1 / 47'));
      expect(cell('1 / 47'), findsOneWidget);
      expect(cell('나라'), findsNothing);
      expect(prefs.countries, ['JPN']);

      // 목록도 그 나라 것만
      openList(tester);
      await waitFor(tester, find.text('지역 1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('visit-top')), findsNothing);
      await tester.tap(find.text('지역 1'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-USA')), findsNothing);
      await tester.tapAt(const Offset(100, 10));
      await tester.pumpAndSettle();

      // 앱을 다시 켜도 그 나라로 열린다
      final again = await tester.runAsync(MapPrefs.load);
      expect(again!.countries, ['JPN']);
      await open();
      await waitFor(tester, cell('1 / 47'));
      expect(cell('1 / 47'), findsOneWidget);

      // 한 나라를 더 고르면 두 나라를 더한 수가 되고, 나라 단계도 생긴다
      await tester.tap(find.byKey(const Key('country-pick')));
      await waitFor(tester, find.byKey(const Key('country-list')));
      await tester.pumpAndSettle();
      expect(find.text('고른 나라'), findsOneWidget);
      await tester.tap(find.byKey(const Key('country-USA')));
      await tester.pump();
      expect(find.text('나라 2곳 보기'), findsOneWidget);
      await tester.tapAt(const Offset(100, 10)); // 그냥 닫아도 체크한 대로 바뀐다
      await tester.pumpAndSettle();
      expect(prefs.countries, ['JPN', 'USA']);
      await waitFor(tester, cell('2 / 98'));
      expect(cell('2 / 98'), findsOneWidget); // 47 + 51
      expect(cell('2 / 2'), findsOneWidget);
      expect(find.text('일본 외 1곳'), findsOneWidget);
      final both = await tester.runAsync(MapPrefs.load);
      expect(both!.countries, ['JPN', 'USA']);

      // 세부가 없는 나라는 있는 단계만, 모든 나라로 돌아가면 세 단계
      prefs.setCountries(['VAT']);
      await tester.pump();
      await waitFor(tester, cell('나라'));
      expect(cell('세부'), findsNothing);
      prefs.setCountries([]);
      await waitFor(tester, cell('2 / 249'));
      expect(cell('세부'), findsOneWidget);
      // 읽던 지도를 끝까지 읽는다(시험이 먼저 끝나면 다음 시험이 같은 읽기를 끝없이 기다린다)
      await waitFor(tester, find.byKey(const Key('coloring-map')));
    });

    testWidgets('해외는 나라, 지역, 세부 탭으로 나눠 칠한다', (tester) async {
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
      Future<void> settle([int n = 40]) async {
        for (var i = 0; i < n; i++) {
          await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
        }
      }

      // 나라 탭: 나라 전체를 칠한다
      await tapRegion(tester, world, 'JPN');
      await tester.tap(find.textContaining(RegExp(r'칠하기$')));
      await tester.pump();
      expect(store.isVisited('world:JPN'), isTrue);
      await tester.tap(find.text('기록 삭제'));
      await tester.pumpAndSettle();
      expect(find.text('일본 기록을 삭제할까요?'), findsOneWidget); // 삭제는 확인을 받는다
      await tester.tap(find.byKey(const Key('confirm-action')));
      await tester.pumpAndSettle();
      expect(store.isVisited('world:JPN'), isFalse);

      // 지역 탭: 묶어 둔 지방(간토) 안의 도도부현을 바로 고른다
      await tester.tap(find.text('지역').last);
      await settle();
      final wr = loadMap(WorldMapScreen.regionsAsset);
      final kanto = wr.regions.firstWhere((r) => r.group == 'JPN' && r.name == '간토');
      await tester.runAsync(() => rootBundle.loadString('assets/maps/adm1/${kanto.code}.json'));
      await zoomAt(tester, wr, kanto.code, 3);
      await settle();
      final kantoIn = loadMap('assets/maps/adm1/${kanto.code}.json');
      final tochigi = kantoIn.regions.firstWhere((r) => r.name == '도치기현');
      await tapRegion(tester, kantoIn, tochigi.code);
      expect(find.textContaining(keepWords('일본 간토'), findRichText: true), findsWidgets);
      await tester.tap(find.textContaining(RegExp(r'칠하기$')));
      await tester.pump();
      expect(store.isVisited('world:${tochigi.code}'), isTrue);
      // 칠한 뒤에도 칠하기가 있던 첫 자리에 기록 삭제가 오지 않는다. 다른 색도 고를 수 있다
      expect(tester.getTopLeft(find.text('기록 삭제')).dx, greaterThan(tester.getTopLeft(find.text('사진 추가')).dx));
      await tester.tap(find.bySemanticsLabel('파랑 색'));
      await tester.pump();
      expect(store.colorOf('world:${tochigi.code}'), 3);
      await tester.tap(find.byTooltip('닫기').first);
      await tester.pump();

      // 세부 탭: 탭을 바꿔도 보던 곳(확대)은 그대로, 크게 확대하면 시정촌까지 고른다
      Matrix4 view() =>
          tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!.value;
      final before = view().clone();
      expect(before.getMaxScaleOnAxis(), greaterThan(1.5));
      await tester.tap(find.text('세부').last);
      await settle();
      expect(view().getMaxScaleOnAxis(), closeTo(before.getMaxScaleOnAxis(), 0.01));
      expect(view().storage[12], closeTo(before.storage[12], 1));
      final inTochigi = loadMap('assets/maps/adm1/${tochigi.code}.json');
      await tester.runAsync(() => rootBundle.loadString('assets/maps/adm1/${tochigi.code}.json'));
      final city = inTochigi.regions.firstWhere((r) => r.name == '우쓰노미야시');
      await zoomAt(tester, inTochigi, city.code, 150);
      await settle(60);
      await zoomAt(tester, inTochigi, city.code, 150);
      await settle(60);
      await tapRegion(tester, inTochigi, city.code);
      expect(find.textContaining('도치기현', findRichText: true), findsWidgets);
      // 위 단계(도치기현) 색이 보이는 곳: 누구의 색인지 알려 주고, 따로 칠할 수 있다
      expect(find.text('도치기현 색으로 표시 중'), findsOneWidget);
      await tester.tap(find.text('우쓰노미야시 따로 칠하기'));
      await tester.pump();
      expect(store.isVisited('world:${city.code}'), isTrue);
      // 시를 따로 칠해도 도치기현 기록은 그대로
      expect(store.isVisited('world:${tochigi.code}'), isTrue);
    });

    testWidgets('해외 나라 탭: 안쪽만 다녀온 나라만 빗금, 다른 나라는 비어 있다', (tester) async {
      final store = await VisitStore.load();
      await store.toggle('world:JPN-1-1-6');
      await store.toggle('world:CHN-8');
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
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(painterFill(tester, 'RUS').amount, 0);
      expect(painterFill(tester, 'USA').amount, 0);
      expect(painterFill(tester, 'JPN').amount, inInclusiveRange(0.01, 0.99));
      await tapRegion(tester, world, 'JPN');
      expect(find.text('지역 1곳 방문'), findsOneWidget);
      // 어느 곳을 다녀왔는지 이름이 함께 보인다.
      expect(find.byKey(const Key('visited-names')), findsOneWidget);
      await store.toggle('world:JPN-1-1-6'); // 다음 테스트에 기록을 남기지 않는다
      await store.toggle('world:CHN-8');
    });

    testWidgets('사진을 넣으면 저장되고, 다시 누르면 선택만 풀린다', (tester) async {
      final src = File('${tmp.path}/pick.png')
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
          ),
        );
      final store = await pumpKorea(tester, pick: () async => src);
      await tapRegion(tester, sgg, '11110'); // 종로구 고르기
      await tester.tap(find.text('사진 추가'));
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(photos.hasPhoto('korea:11110'), isTrue);
      expect(find.text('다녀왔어요, 사진 1장'), findsOneWidget);

      // 작은 사진을 누르면 크게 본다
      for (var i = 0; i < 10 && find.byKey(const Key('photo-thumb')).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('photo-thumb')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('photo-view')), findsOneWidget);
      await tester.tap(find.byTooltip('닫기').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('photo-view')), findsNothing);

      await tapRegion(tester, sgg, '11110'); // 다시 누르면 선택만 풀리고 기록은 그대로
      expect(find.byKey(const Key('selection-panel')), findsNothing);
      expect(store.isVisited('korea:11110'), isTrue);
      await tapRegion(tester, sgg, '11110');

      // 한 장 더 넣고, 둘째 장을 지도에 표시한다
      await tester.tap(find.text('사진 추가'));
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(find.text('다녀왔어요, 사진 2장'), findsOneWidget);
      final second = photos.namesOf('korea:11110')[1];
      await tester.tap(find.byKey(const Key('photo-thumb')));
      await tester.pumpAndSettle();
      expect(find.text('종로구  1 / 2'), findsOneWidget);
      await tester.drag(find.byKey(const Key('photo-view')), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(find.text('종로구  2 / 2'), findsOneWidget);
      await tester.tap(find.byKey(const Key('photo-first')));
      await tester.pumpAndSettle();
      expect(photos.namesOf('korea:11110').first, second);
      expect(find.text('종로구  1 / 2'), findsOneWidget);

      // 한 장씩 지운다. 마지막 장을 지우면 사진 화면이 닫히고 방문 기록은 남는다
      for (var left = 1; left >= 0; left--) {
        await tester.tap(find.byKey(const Key('photo-delete')));
        await tester.pumpAndSettle();
        expect(find.text('이 사진을 삭제할까요?'), findsOneWidget);
        await tester.tap(find.byKey(const Key('confirm-action')));
        await tester.pumpAndSettle();
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
          await tester.pumpAndSettle();
        }
        expect(photos.count('korea:11110'), left);
      }
      expect(find.byKey(const Key('photo-view')), findsNothing);
      expect(photos.hasPhoto('korea:11110'), isFalse);
      expect(store.isVisited('korea:11110'), isTrue);
    });
  });
}
