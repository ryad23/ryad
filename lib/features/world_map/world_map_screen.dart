import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/visit_store.dart';
import '../map/coloring_map_page.dart';

/// 해외 색칠지도: 나라 단위로 칠하고, 원하는 나라는 주나 도처럼 큰 지역으로 나눠 칠한다.
class WorldMapScreen extends StatelessWidget {
  const WorldMapScreen({super.key, required this.store});

  final VisitStore store;

  static const asset = 'assets/maps/world.json';
  static const detailDir = 'assets/maps/adm1';

  static const layers = [
    MapLayer(
      label: '나라',
      asset: asset,
      unit: '나라와 지역',
      detailAssetDir: detailDir,
      detailUnit: '지역',
      detailHint: '{name} {n}개 지역으로 나눠 칠해요.',
    ),
  ];

  @override
  Widget build(BuildContext context) =>
      ColoringMapPage(title: '해외 여행', scope: RegionScope.world, layers: layers, store: store);
}
