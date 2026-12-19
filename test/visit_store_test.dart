import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_color_map/app.dart';
import 'package:travel_color_map/core/storage/photo_store.dart';
import 'package:travel_color_map/core/storage/visit_store.dart';

void main() {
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
    PhotoStore.setInstanceForTest(
        await PhotoStore.forTest(Directory.systemTemp.createTempSync('p')));
    final store = await VisitStore.load();
    await tester.pumpWidget(TravelColorMapApp(store: store));
    // 지도 자산 로딩을 기다린다 (탭 동작은 map_test.dart에서 확인).
    for (var i = 0; i < 50 && find.text('다녀온 시·군·구를 눌러 칠해 보세요', findRichText: true).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.text('국내 여행'), findsOneWidget);
    expect(find.text('다녀온 시·군·구를 눌러 칠해 보세요', findRichText: true), findsOneWidget);
  });
}
