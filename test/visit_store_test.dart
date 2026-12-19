import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_color_map/app.dart';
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

  testWidgets('tapping a province colors it', (tester) async {
    final store = await VisitStore.load();
    await tester.pumpWidget(TravelColorMapApp(store: store));
    expect(find.text('0 / 16 곳 색칠함'), findsOneWidget);

    await tester.tap(find.text('서울특별시'));
    await tester.pump();
    expect(find.text('1 / 16 곳 색칠함'), findsOneWidget);
    expect(store.isVisited('korea:11'), isTrue);
  });
}
