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

  static const layers = [
    MapLayer(label: '시도', asset: sidoAsset, unit: '시도'),
    MapLayer(
      label: '시군구',
      asset: sggAsset,
      unit: '시군구',
      groupAsset: sidoAsset,
      detailAssetDir: 'assets/maps/emd',
      // 확대해서 시군구가 화면에 크게 보이면 읍면동이 저절로 보인다.
      autoDetail: true,
      autoDetailPx: 90,
      maxZoom: 40,
    ),
  ];

  @override
  Widget build(BuildContext context) =>
      ColoringMapPage(title: '국내 여행', scope: RegionScope.korea, layers: layers, initialLayer: 1, store: store);
}
