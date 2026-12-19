import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/visit_store.dart';
import '../map/coloring_map_page.dart';

/// 해외 색칠지도: 나라를 탭해 칠하고 사진을 넣는다.
class WorldMapScreen extends StatelessWidget {
  const WorldMapScreen({super.key, required this.store});

  final VisitStore store;

  static const asset = 'assets/maps/world.json';

  @override
  Widget build(BuildContext context) => ColoringMapPage(
        title: '해외 색칠지도',
        scope: RegionScope.world,
        layers: const [MapLayer(label: '나라', asset: asset, unit: '나라·지역')],
        store: store,
      );
}
