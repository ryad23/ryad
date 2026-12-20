import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/nav/back_guard.dart';

import 'core/storage/map_prefs.dart';
import 'core/storage/visit_store.dart';
import 'core/theme/app_theme.dart';
import 'features/guide/tour.dart';
import 'features/korea_map/korea_map_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/world_map/world_map_screen.dart';

class TravelColorMapApp extends StatelessWidget {
  const TravelColorMapApp({super.key, required this.store});

  final VisitStore store;

  @override
  Widget build(BuildContext context) {
    final prefs = MapPrefs.current;
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => MaterialApp(
        title: '여행 색칠지도',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(prefs.accent.color),
        home: HomeShell(store: store),
      ),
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
  DateTime? _lastBack;
  final _root = GlobalKey();
  final _tour = Tour.instance;

  @override
  void initState() {
    super.initState();
    _tour.addListener(_onTour);
    // 처음 켜면 실제 화면 위에서 사용 안내를 한다(설정에서 다시 볼 수 있다).
    if (!MapPrefs.current.guideSeen) {
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (mounted) _tour.start();
      });
    }
  }

  @override
  void dispose() {
    _tour.removeListener(_onTour);
    super.dispose();
  }

  void _onTour() {
    if (_tour.active && _tour.homeTab != _index) setState(() => _index = _tour.homeTab);
  }

  /// 뒤로가기: 열린 창을 먼저 닫고, 아니면 두 번 눌러야(설정에 따라 한 번) 앱을 끈다.
  void _onBack() {
    if (_tour.active) {
      _tour.end();
      return;
    }
    if (BackGuard.handle(_index)) return;
    final now = DateTime.now();
    final last = _lastBack;
    if (MapPrefs.current.exitOnce || (last != null && now.difference(last) < const Duration(seconds: 2))) {
      SystemNavigator.pop();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          key: Key('exit-hint'),
          content: Text('뒤로 가기를 한 번 더 누르면 앱이 닫혀요.'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      KoreaMapScreen(store: widget.store),
      WorldMapScreen(store: widget.store),
      SettingsScreen(store: widget.store),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Stack(
        children: [
          Scaffold(
            key: _root,
            resizeToAvoidBottomInset: false,
            body: IndexedStack(
              index: _index,
              children: [
                for (var i = 0; i < pages.length; i++) KeyedSubtree(key: ValueKey('home-$i'), child: pages[i]),
              ],
            ),
            bottomNavigationBar: DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.line)),
              ),
              child: NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: (i) => setState(() => _index = i),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: '국내'),
                  NavigationDestination(
                    icon: Icon(Icons.public_outlined),
                    selectedIcon: Icon(Icons.public),
                    label: '해외',
                  ),
                  NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: '설정'),
                ],
              ),
            ),
          ),
          TourOverlay(root: _root),
        ],
      ),
    );
  }
}
