import 'package:material_ui/material_ui.dart';

import '../../core/storage/photo_store.dart';
import '../../core/storage/visit_store.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});

  final VisitStore store;

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('기록 초기화'),
        content: const Text('색칠한 기록과 넣은 사진을 모두 지울까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('지우기'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await store.clear();
      await (await PhotoStore.instance()).clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(
          children: [
            ListTile(
              leading: const Icon(Icons.map_outlined),
              title: const Text('국내 색칠'),
              trailing: Text('${store.countWithPrefix('korea:')} 곳'),
            ),
            ListTile(
              leading: const Icon(Icons.public),
              title: const Text('해외 색칠'),
              trailing: Text('${store.countWithPrefix('world:')} 곳'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('기록 초기화'),
              onTap: () => _confirmClear(context),
            ),
            const Divider(),
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('지도 데이터 출처'),
              subtitle: Text(
                '행정구역 경계: 통계청 SGIS(공공누리 제1유형)의 행정동 경계를 '
                'vuski/admdongkor가 가공(CC BY 4.0), 2026-10-01 기준\n'
                '세계 국가 경계: Natural Earth (퍼블릭 도메인), 한국 시점',
              ),
              isThreeLine: true,
            ),
          ],
        ),
      ),
    );
  }
}
