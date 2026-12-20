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

  /// 묶어 둔 지역(일본 간사이 등) 목록: 지역 탭에서는 그 안의 도도부현, 주를 칠한다.
  static const groupedAsset = 'assets/maps/adm1/grouped.json';

  /// 단계별 탭: 나라, 지역(주, 도, 도도부현), 세부 지역(시정촌, 카운티. 확대하면 보인다).
  static const layers = [
    MapLayer(
      label: '나라',
      asset: asset,
      unit: '나라',
      detailUnit: '지역',
      maxZoom: 5000,
      groupLabelZoom: 99,
      showBack: false,
      wrapX: true,
    ),
    MapLayer(
      label: '지역',
      asset: regionsAsset,
      groupAsset: asset,
      unit: '나라',
      detailAssetDir: detailDir,
      detailUnit: '지역',
      autoDetail: true,
      detailAlways: true,
      detailCodesAsset: groupedAsset,
      countGroups: true,
      level: 1,
      maxZoom: 5000,
      groupLabelZoom: 4,
      adaptiveGroupLabels: true,
      showBack: false,
      wrapX: true,
    ),
    MapLayer(
      label: '세부',
      asset: regionsAsset,
      groupAsset: asset,
      unit: '나라',
      detailAssetDir: detailDir,
      detailUnit: '세부 지역',
      autoDetail: true,
      countGroups: true,
      level: 2,
      maxZoom: 5000,
      groupLabelZoom: 4,
      adaptiveGroupLabels: true,
      showBack: false,
      wrapX: true,
    ),
  ];

  @override
  Widget build(BuildContext context) =>
      ColoringMapPage(title: '세계 지도', scope: RegionScope.world, layers: layers, initialLayer: 2, store: store);
}
