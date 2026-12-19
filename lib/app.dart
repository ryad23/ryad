import 'package:material_ui/material_ui.dart';

import 'core/storage/visit_store.dart';
import 'features/korea_map/korea_map_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/world_map/world_map_screen.dart';

class TravelColorMapApp extends StatelessWidget {
  const TravelColorMapApp({super.key, required this.store});

  final VisitStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '여행 색칠지도',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF2E7D6B),
        useMaterial3: true,
      ),
      home: HomeShell(store: store),
    );
  }
}

/// 하단 탭: 국내 / 해외 / 설정.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store});

  final VisitStore store;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      KoreaMapScreen(store: widget.store),
      WorldMapScreen(store: widget.store),
      SettingsScreen(store: widget.store),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.map_outlined), label: '국내'),
          NavigationDestination(icon: Icon(Icons.public), label: '해외'),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: '설정',
          ),
        ],
      ),
    );
  }
}
