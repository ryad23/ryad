import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/visit_store.dart';
import '../map/coloring_map_page.dart';

/// 해외 색칠지도: 나라 안의 주나 도 단위로 칠하고, 확대하면 그 안의 현이나 카운티까지 칠한다.
class WorldMapScreen extends StatelessWidget {
  const WorldMapScreen({super.key, required this.store});

  final VisitStore store;

  static const asset = 'assets/maps/world.json';
  static const regionsAsset = 'assets/maps/world_regions.json';
  static const detailDir = 'assets/maps/adm1';

  static const layers = [
    // 처음부터 나라 안 지역(주, 도, 지방)으로 나눠 보이고, 크게 확대하면 그 안(현, 카운티)까지 보인다.
    MapLayer(
      label: '나라',
      asset: regionsAsset,
      groupAsset: asset,
      unit: '나라',
      detailAssetDir: detailDir,
      detailUnit: '지역',
      autoDetail: true,
      countGroups: true,
      maxZoom: 160,
      groupLabelZoom: 4,
      adaptiveGroupLabels: true,
    ),
  ];

  @override
  Widget build(BuildContext context) =>
      ColoringMapPage(title: '해외 여행', scope: RegionScope.world, layers: layers, store: store);
}
