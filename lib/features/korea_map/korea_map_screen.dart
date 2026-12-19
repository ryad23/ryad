import 'package:material_ui/material_ui.dart';

import '../../core/storage/visit_store.dart';
import '../shared/region_grid.dart';
import 'korea_regions.dart';

/// 국내 색칠지도 화면 (플레이스홀더).
///
/// 지금은 시도 목록을 타일로 보여 주고 탭하면 색칠(방문 표시)한다.
/// 경계 데이터(GeoJSON)가 준비되면 실제 지도로 바꾼다.
class KoreaMapScreen extends StatelessWidget {
  const KoreaMapScreen({super.key, required this.store});

  final VisitStore store;

  @override
  Widget build(BuildContext context) {
    return RegionGridPage(
      title: '국내 여행지도',
      regions: koreaProvinces,
      store: store,
    );
  }
}
