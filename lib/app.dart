import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/models/region.dart';
import 'core/nav/back_guard.dart';

import 'core/storage/map_prefs.dart';
import 'core/storage/visit_store.dart';
import 'core/theme/app_theme.dart';
import 'features/guide/tour.dart';
import 'features/korea_map/korea_map_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/world_map/world_map_screen.dart';

class TravelColorMapApp extends StatefulWidget {
  const TravelColorMapApp({super.key, required this.store});

  final VisitStore store;

  @override
  State<TravelColorMapApp> createState() => _TravelColorMapAppState();
}

class _TravelColorMapAppState extends State<TravelColorMapApp> with WidgetsBindingObserver {
  bool? _lastDark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 휴대폰을 어두운 모드로 바꾸면 따라간다(설정이 '휴대폰 설정 따르기'일 때).
  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final prefs = MapPrefs.current;
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) {
        final system = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
        final dark = switch (prefs.themeMode) {
          1 => false,
          2 => true,
          _ => system,
        };
        if (_lastDark != null && _lastDark != dark) HomeShell.restoreIndex = HomeShell.currentIndex;
        _lastDark = dark;
        AppColors.dark = dark;
        final overlay = dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
        // 색은 [AppColors]에서 바로 읽으므로 모드가 바뀌면 앱 화면을 통째로 다시 만든다(보던 탭은 유지).
        return MaterialApp(
          key: ValueKey(dark),
          title: '사진 색칠지도',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(prefs.accent.color),
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlay.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: AppColors.card,
              systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            ),
            child: child!,
          ),
          home: HomeShell(store: widget.store),
        );
      },
    );
  }
}

/// 하단 메뉴: 국내 / 해외 / 다녀온 곳(지도 위로 열리는 목록) / 설정.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store});

  final VisitStore store;

  /// 지금 보고 있는 하단 탭. 화면 모드를 바꿔 화면을 다시 만들 때 같은 탭으로 돌아온다.
  static int currentIndex = 0;
  static int? restoreIndex;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _i = HomeShell.restoreIndex ?? 0;
  int get _index => _i;
  set _index(int v) {
    HomeShell.currentIndex = _i = v;
    if (v < 2) _lastMap = v;
  }

  int _lastMap = 0;
  DateTime? _lastBack;
  final _root = GlobalKey();
  final _tour = Tour.instance;

  /// 한 번이라도 연 탭. 안 연 탭은 만들지 않아 켤 때 세계지도까지 읽지 않는다.
  final _opened = <int>{};

  @override
  void initState() {
    super.initState();
    HomeShell.restoreIndex = null;
    HomeShell.currentIndex = _i;
    _tour.addListener(_onTour);
    _tour.showScope = _showScope;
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
    if (_tour.showScope == _showScope) _tour.showScope = null;
    super.dispose();
  }

  void _onTour() {
    // 안내는 세 탭을 모두 보여 주므로 미리 만들어 둔다.
    if (_tour.active && _opened.length < 3) setState(() => _opened.addAll(const [0, 1, 2]));
    if (_tour.active && _tour.homeTab != _index) setState(() => _index = _tour.homeTab);
  }

  void _showScope(RegionScope scope) => setState(() => _index = scope == RegionScope.korea ? 0 : 1);

  /// '다녀온 곳': 보던 지도(설정에서 누르면 마지막에 본 지도) 위로 목록을 연다.
  Future<void> _openList() async {
    if (_index == 2) {
      setState(() => _index = _lastMap);
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted) _tour.pages[_index == 0 ? RegionScope.korea : RegionScope.world]?.openList();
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
    _opened.add(_index);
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
                for (var i = 0; i < pages.length; i++)
                  KeyedSubtree(
                    key: ValueKey('home-$i'),
                    child: _opened.contains(i) ? pages[i] : const SizedBox.shrink(),
                  ),
              ],
            ),
            bottomNavigationBar: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.line)),
              ),
              child: NavigationBar(
                selectedIndex: _index == 2 ? 3 : _index,
                onDestinationSelected: (i) => i == 2 ? _openList() : setState(() => _index = i == 3 ? 2 : i),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: '국내'),
                  NavigationDestination(
                    icon: Icon(Icons.public_outlined),
                    selectedIcon: Icon(Icons.public),
                    label: '해외',
                  ),
                  NavigationDestination(
                    key: Key('visit-list'),
                    icon: Icon(Icons.where_to_vote_outlined),
                    label: '다녀온 곳',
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
