import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/visit_store.dart';
import '../map/coloring_map_page.dart';

/// 국내 색칠지도: 기본은 시군구 단위. 지역마다 읍면동(리)까지 나눠 칠할 수 있다.
class KoreaMapScreen extends StatelessWidget {
  const KoreaMapScreen({super.key, required this.store});

  final VisitStore store;

  static const sidoAsset = 'assets/maps/korea_sido.json';
  static const sggAsset = 'assets/maps/korea_sgg.json';

  static const emdDir = 'assets/maps/emd';

  /// 단계별 탭: 시군구(시도와 시군구), 읍면동, 리.
  static const layers = [
    MapLayer(label: '시군구', asset: sggAsset, unit: '시군구', groupAsset: sidoAsset, maxZoom: 300, showBack: false),
    MapLayer(
      label: '읍면동',
      asset: sggAsset,
      unit: '읍면동',
      groupAsset: sidoAsset,
      detailAssetDir: emdDir,
      autoDetail: true,
      detailAlways: true,
      level: 1,
      countPrefix: 'H',
      maxZoom: 300,
      showBack: false,
    ),
    MapLayer(
      label: '리',
      asset: sggAsset,
      unit: '리',
      groupAsset: sidoAsset,
      detailAssetDir: emdDir,
      autoDetail: true,
      detailAlways: true,
      level: 2,
      riOnly: true,
      countPrefix: 'L',
      maxZoom: 300,
      showBack: false,
    ),
  ];

  @override
  Widget build(BuildContext context) =>
      ColoringMapPage(title: '국내 여행', scope: RegionScope.korea, layers: layers, store: store);
}
