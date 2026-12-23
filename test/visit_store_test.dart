import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' show Key, MaterialApp, Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_color_map/core/text/korean.dart';
import 'package:travel_color_map/core/widgets/square_switch.dart';
import 'package:travel_color_map/app.dart';
import 'package:travel_color_map/features/settings/settings_screen.dart';
import 'package:travel_color_map/features/guide/tour.dart';
import 'package:travel_color_map/core/storage/map_prefs.dart';
import 'package:travel_color_map/core/storage/photo_store.dart';
import 'package:travel_color_map/core/storage/visit_store.dart';
import 'package:travel_color_map/core/theme/app_theme.dart';

void main() {
  // 앞 시험이 읽던 자산을 붙들고 있으면 다음 시험이 멈춘다
  tearDown(rootBundle.clear);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('toggle saves and reloads', () async {
    final store = await VisitStore.load();
    await store.toggle('korea:11');
    expect(store.isVisited('korea:11'), isTrue);

    final reloaded = await VisitStore.load();
    expect(reloaded.isVisited('korea:11'), isTrue);

    await reloaded.toggle('korea:11');
    expect(reloaded.isVisited('korea:11'), isFalse);
  });

  testWidgets('app opens on the Korea map tab', (tester) async {
    PhotoStore.setInstanceForTest(await PhotoStore.forTest(Directory.systemTemp.createTempSync('p')));
    final store = await VisitStore.load();
    await tester.pumpWidget(TravelColorMapApp(store: store));
    // 지도 자산 로딩을 기다린다 (탭 동작은 map_test.dart에서 확인).
    for (var i = 0; i < 50 && find.byKey(const Key('map-summary')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.text('국내 지역 찾기'), findsOneWidget);
    expect(find.byKey(const Key('map-summary')), findsOneWidget);
  });

  testWidgets('국내에 없는 이름은 버튼 하나로 해외에서 이어 찾고, 아주 작은 비율도 수로 보인다', (tester) async {
    expect(percent(1, 12557), '0.008%');
    expect(percent(0, 256), '0%');
    expect(percent(2, 3559), '0.06%');
    expect(percent(256, 256), '100%');
    PhotoStore.setInstanceForTest(await PhotoStore.forTest(Directory.systemTemp.createTempSync('p')));
    SharedPreferences.setMockInitialValues({'guide_seen_v1': true});
    MapPrefs.resetForTest();
    await MapPrefs.load();
    await tester.pumpWidget(TravelColorMapApp(store: await VisitStore.load()));
    Future<void> until(Finder f) async {
      for (var i = 0; i < 150 && f.evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(f, findsWidgets);
    }

    await until(find.byKey(const Key('map-summary')));
    await tester.tap(find.byKey(const Key('region-find')));
    await until(find.byKey(const Key('region-search')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byKey(const Key('region-search')), '오사카');
    await until(find.byKey(const Key('search-other')));
    await tester.tap(find.byKey(const Key('search-other')));
    await until(find.text('오사카부', findRichText: true));
  });

  testWidgets('다녀온 곳에서 국내와 해외를 바꾸면 목록과 지도가 함께 바뀐다', (tester) async {
    PhotoStore.setInstanceForTest(await PhotoStore.forTest(Directory.systemTemp.createTempSync('p')));
    SharedPreferences.setMockInitialValues({'guide_seen_v1': true});
    MapPrefs.resetForTest();
    await MapPrefs.load();
    final store = await VisitStore.load();
    await store.toggle('korea:11110');
    await store.toggle('world:FRA');
    await tester.pumpWidget(TravelColorMapApp(store: store));
    Future<void> until(Finder f) async {
      for (var i = 0; i < 150 && f.evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(f, findsWidgets);
    }

    await until(find.byKey(const Key('map-summary')));
    await tester.tap(find.byKey(const Key('visit-list')));
    await until(find.text('종로구', findRichText: true));
    await tester.tap(find.byKey(const Key('list-world')));
    await until(find.text('나라 1'));
    expect(find.text('종로구', findRichText: true), findsNothing);
    expect(HomeShell.currentIndex, 1); // 뒤의 지도와 하단 메뉴도 해외로
    await tester.tap(find.text('나라 1'));
    await until(find.text('프랑스', findRichText: true));
    await tester.tap(find.text('프랑스', findRichText: true).last);
    await until(find.byKey(const Key('selection-panel'))); // 고르면 해외 지도에서 그곳으로 간다
    expect(HomeShell.currentIndex, 1);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  });

  testWidgets('뒤로가기는 두 번 눌러야 꺼지고, 설정에서 한 번으로 바꾼다', (tester) async {
    PhotoStore.setInstanceForTest(await PhotoStore.forTest(Directory.systemTemp.createTempSync('p')));
    SharedPreferences.setMockInitialValues({'guide_seen_v1': true});
    MapPrefs.resetForTest();
    await MapPrefs.load();
    var pops = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') pops++;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final store = await VisitStore.load();
    await tester.pumpWidget(TravelColorMapApp(store: store));
    for (var i = 0; i < 50 && find.byKey(const Key('map-summary')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(pops, 0);
    expect(find.text('뒤로 가기를 한 번 더 누르면 앱이 닫혀요.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(pops, 1);

    // 2초가 지나면 다시 처음부터 센다
    await tester.pump(const Duration(seconds: 3));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 2100)));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(pops, 1);

    await tester.tap(find.text('설정'));
    // 설정 화면으로 바뀌는 사이 다른 탭 지도가 자산을 읽으므로 pumpAndSettle 대신 시간을 정해 넘긴다
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // 설정 목록이 길어 화면 밖일 수 있으니 내려서 찾은 뒤 줄의 스위치를 바로 켠다.
    await tester.scrollUntilVisible(
      find.byKey(const Key('exit-once')),
      200,
      scrollable: find.descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable)).first,
    );
    tester
        .widget<SquareSwitch>(
          find.descendant(of: find.byKey(const Key('exit-once')), matching: find.byType(SquareSwitch)),
        )
        .onChanged!(true);
    await tester.pump(const Duration(milliseconds: 500));
    expect(MapPrefs.current.exitOnce, isTrue);
    expect((await SharedPreferences.getInstance()).getBool('exit_once_v1'), isTrue);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(pops, 2);
  });

  testWidgets('처음 켜면 실제 화면 위에서 사용 안내를 넘겨 보고, 설정에서 다시 본다', (tester) async {
    PhotoStore.setInstanceForTest(await PhotoStore.forTest(Directory.systemTemp.createTempSync('p')));
    MapPrefs.resetForTest();
    await MapPrefs.load();
    final store = await VisitStore.load();
    Future<void> wait([int n = 25]) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(TravelColorMapApp(store: store));
    await wait();
    expect(find.byKey(const Key('tour')), findsOneWidget);
    final total = Tour.steps.length;
    expect(find.text('1 / $total'), findsOneWidget);
    var big = false;
    for (var i = 1; i < total; i++) {
      await tester.tap(find.byKey(const Key('tour-next')));
      for (var k = 0; k < 30 && find.text('${i + 1} / $total').evaluate().isEmpty; k++) {
        await wait(10);
      }
      expect(find.text('${i + 1} / $total'), findsOneWidget, reason: '$i');
      if (Tour.instance.current.target == const Key('photo-thumb')) {
        // 안내 중에도 사진을 눌러 크게 보고, 다시 눌러 돌아온다
        await tester.tapAt(tester.getCenter(find.byKey(const Key('photo-thumb'))));
        await tester.pump();
        expect(find.byKey(const Key('tour-photo')), findsOneWidget);
        await tester.tap(find.byKey(const Key('tour-photo')));
        await tester.pump();
        expect(find.byKey(const Key('tour-photo')), findsNothing);
        big = true;
      }
    }
    expect(big, isTrue);
    expect(find.text('마치기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tour-next')));
    await wait(10);
    expect(find.byKey(const Key('tour')), findsNothing);
    expect(store.visitedKeys, isEmpty); // 안내 중 색은 저장되지 않는다
    expect(MapPrefs.current.guideSeen, isTrue);
    expect((await SharedPreferences.getInstance()).getBool('guide_seen_v1'), isTrue);

    await tester.tap(find.text('설정'));
    await wait(10);
    await tester.scrollUntilVisible(
      find.byKey(const Key('guide-again')),
      200,
      scrollable: find.descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable)).first,
    );
    await tester.tap(find.byKey(const Key('guide-again')));
    await wait();
    expect(find.byKey(const Key('tour')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tour-skip')));
    await wait(5);
    expect(find.byKey(const Key('tour')), findsNothing);
  });

  testWidgets('소속을 바로잡은 지역의 옛 기록은 새 코드로 옮긴다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'visited_regions_v1': '["world:JPN-1-1-29","world:JPN-1-1-1"]',
      'region_colors_v1': '{"world:JPN-1-1-29":3}',
    });
    final store = (await tester.runAsync(VisitStore.load))!;
    expect(store.isVisited('world:JPN-1-1-29'), isFalse); // 교토부 안의 히라카타시(잘못된 소속)
    expect(store.isVisited('world:JPN-1-5-39'), isTrue); // 오사카부 히라카타시
    expect(store.colorOf('world:JPN-1-5-39'), 3);
    expect(store.isVisited('world:JPN-1-1-1'), isTrue); // 그대로인 곳은 그대로
  });

  testWidgets('설정에서 어둡게를 고르면 설정 화면에 머문 채 어두운 화면이 된다', (tester) async {
    PhotoStore.setInstanceForTest(await PhotoStore.forTest(Directory.systemTemp.createTempSync('p')));
    SharedPreferences.setMockInitialValues({'guide_seen_v1': true});
    MapPrefs.resetForTest();
    await MapPrefs.load();
    final store = await VisitStore.load();
    await tester.pumpWidget(TravelColorMapApp(store: store));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('설정'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(AppColors.dark, isFalse);
    await tester.tap(find.byKey(const Key('theme-2')));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(AppColors.dark, isTrue);
    expect(MapPrefs.current.themeMode, 2);
    expect(find.byKey(const Key('theme-2')), findsOneWidget); // 설정 화면 그대로
    await tester.tap(find.byKey(const Key('theme-1')));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(AppColors.dark, isFalse);
    expect(find.byKey(const Key('theme-1')), findsOneWidget);
    await tester.tap(find.text('국내'));
    await tester.pump(const Duration(milliseconds: 100));
  });

  test('색 번호는 그대로이고 이름과 색이 겹치지 않는다', () {
    final all = AppColors.accents;
    expect(all.length, AppColors.accentSets.length * AppColors.setSize);
    expect(all.map((a) => a.name).toSet().length, all.length);
    expect(all.map((a) => a.color).toSet().length, all.length);
    // 예전 기록이 쓰는 번호
    expect(all.take(6).map((a) => a.name), ['주황', '빨강', '초록', '파랑', '보라', '분홍']);
  });

  testWidgets('다른 색 조합을 고르면 칠한 곳을 함께 바꾸고, 되돌리면 처음 색으로 온다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'visited_regions_v1': '["korea:11110","korea:26110","korea:27110","korea:28110"]',
      'region_colors_v1': '{"korea:26110":2,"korea:27110":3,"korea:28110":20}',
    });
    final store = await VisitStore.load();
    final prefs = await MapPrefs.load();
    await tester.pumpWidget(MaterialApp(home: SettingsScreen(store: store)));
    Future<void> pick(int set, String apply) async {
      await tester.tap(find.byKey(const Key('accent-sets')));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getTopRight(find.byKey(Key('color-set-$set'))) + const Offset(-130, 12)); // 점 밖 빈 곳
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(apply)));
      await tester.pumpAndSettle();
    }

    await pick(1, 'accent-all');
    expect(prefs.accentIndex, 6); // 같은 자리
    expect(store.colorOf('korea:11110'), isNull);
    expect(store.colorOf('korea:26110'), 8);
    expect(store.colorOf('korea:27110'), 9);
    expect(store.colorOf('korea:28110'), 20); // 다른 조합에서 따로 고른 색은 그대로
    await pick(0, 'accent-all');
    expect(store.colors, {'korea:26110': 2, 'korea:27110': 3, 'korea:28110': 20});
    await pick(1, 'accent-new-only');
    expect(store.colors, {'korea:11110': 0, 'korea:26110': 2, 'korea:27110': 3, 'korea:28110': 20});
    expect((await VisitStore.load()).colors, store.colors);
  });
}
