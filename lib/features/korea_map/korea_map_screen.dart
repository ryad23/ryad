import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/visit_store.dart';
import 'korea_map_painter.dart';
import 'region_shape.dart';

/// 국내 색칠지도 첫 화면: 지역을 탭하면 방문으로 칠해지고 기기에 저장된다.
class KoreaMapScreen extends StatefulWidget {
  const KoreaMapScreen({super.key, required this.store});

  final VisitStore store;

  static const asset = 'assets/maps/korea_sido.json';

  /// VisitStore 키(Region.key 형식, 예: "korea:11").
  static String storeKey(String code) =>
      Region(scope: RegionScope.korea, code: code, name: '').key;

  @override
  State<KoreaMapScreen> createState() => _KoreaMapScreenState();
}

class _KoreaMapScreenState extends State<KoreaMapScreen> {
  late final Future<RegionMap> _map = RegionMap.loadAsset(KoreaMapScreen.asset);
  String? _lastTapped;

  void _onTap(RegionMap map, Offset local, Size size) {
    final region = map.hitTest(KoreaMapPainter.toMap(local, size, map));
    if (region == null) return;
    final key = KoreaMapScreen.storeKey(region.code);
    widget.store.toggle(key);
    setState(() => _lastTapped = region.code);
    final visited = widget.store.isVisited(key);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(visited ? '${region.name} 방문으로 칠했어요' : '${region.name} 색을 지웠어요'),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(label: '되돌리기', onPressed: () => widget.store.toggle(key)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('국내 색칠지도')),
      body: FutureBuilder<RegionMap>(
        future: _map,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('지도를 불러오지 못했어요\n${snap.error}'));
          final map = snap.data;
          if (map == null) return const Center(child: CircularProgressIndicator());
          return ListenableBuilder(
            listenable: widget.store,
            builder: (context, _) {
              final visited = map.regions
                  .map((r) => r.code)
                  .where((c) => widget.store.isVisited(KoreaMapScreen.storeKey(c)))
                  .toSet();
              return Column(
                children: [
                  _ProgressHeader(visited: visited.length, total: map.regions.length),
                  Expanded(
                    child: InteractiveViewer(
                      maxScale: 8,
                      child: LayoutBuilder(builder: (context, c) {
                        final size = c.biggest;
                        return GestureDetector(
                          key: const Key('korea-map'),
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (d) => _onTap(map, d.localPosition, size),
                          child: CustomPaint(
                            size: size,
                            painter: KoreaMapPainter(
                              map: map,
                              visited: visited,
                              visitedColor: scheme.primary,
                              emptyColor: scheme.surfaceContainerHighest,
                              borderColor: scheme.outline,
                              selected: _lastTapped,
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Text('행정구역 경계: ${map.source}',
                        style: Theme.of(context).textTheme.labelSmall, textAlign: TextAlign.center),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.visited, required this.total});

  final int visited;
  final int total;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          Text('$visited / $total', style: t.headlineSmall),
          const SizedBox(width: 8),
          Text('시·도 방문', style: t.bodyMedium),
          const SizedBox(width: 12),
          Expanded(child: LinearProgressIndicator(value: total == 0 ? 0 : visited / total)),
        ],
      ),
    );
  }
}
