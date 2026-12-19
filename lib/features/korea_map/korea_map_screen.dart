import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/visit_store.dart';
import '../map/coloring_map_page.dart';

/// 국내 색칠지도: 기본은 시·군·구 단위. 지역마다 읍·면·동(리)까지 나눠 칠할 수 있다.
class KoreaMapScreen extends StatelessWidget {
  const KoreaMapScreen({super.key, required this.store});

  final VisitStore store;

  static const sidoAsset = 'assets/maps/korea_sido.json';
  static const sggAsset = 'assets/maps/korea_sgg.json';

  static const layers = [
    MapLayer(label: '시·도', asset: sidoAsset, unit: '시·도'),
    MapLayer(label: '시·군·구', asset: sggAsset, unit: '시·군·구', groupAsset: sidoAsset, detailAssetDir: 'assets/maps/emd'),
  ];

  @override
  Widget build(BuildContext context) =>
      ColoringMapPage(title: '국내 여행', scope: RegionScope.korea, layers: layers, initialLayer: 1, store: store);
}
