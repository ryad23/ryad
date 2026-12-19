import 'package:material_ui/material_ui.dart';

import '../../core/storage/visit_store.dart';
import '../shared/region_grid.dart';
import 'world_regions.dart';

/// 해외 색칠지도 화면 (플레이스홀더).
class WorldMapScreen extends StatelessWidget {
  const WorldMapScreen({super.key, required this.store});

  final VisitStore store;

  @override
  Widget build(BuildContext context) {
    return RegionGridPage(
      title: '해외 여행지도',
      regions: worldCountries,
      store: store,
    );
  }
}
