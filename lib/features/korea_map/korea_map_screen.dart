import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/visit_store.dart';
import '../map/coloring_map_page.dart';

/// 국내 색칠지도: 시·도 / 시·군·구를 바꿔 가며 칠하고 사진을 넣는다.
class KoreaMapScreen extends StatelessWidget {
  const KoreaMapScreen({super.key, required this.store});

  final VisitStore store;

  static const sidoAsset = 'assets/maps/korea_sido.json';
  static const sggAsset = 'assets/maps/korea_sgg.json';

  static const layers = [
    MapLayer(label: '시·도', asset: sidoAsset, unit: '시·도'),
    MapLayer(label: '시·군·구', asset: sggAsset, unit: '시·군·구', groupAsset: sidoAsset),
  ];

  @override
  Widget build(BuildContext context) => ColoringMapPage(
        title: '국내 색칠지도',
        scope: RegionScope.korea,
        layers: layers,
        store: store,
      );
}
