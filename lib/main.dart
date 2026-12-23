import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/storage/map_prefs.dart';
import 'core/storage/visit_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await VisitStore.load();
  await MapPrefs.load();
  runApp(TravelColorMapApp(store: store));
}
