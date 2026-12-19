import 'package:material_ui/material_ui.dart';

import '../../core/storage/visit_store.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});

  final VisitStore store;

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('기록 초기화'),
        content: const Text('색칠한 기록을 모두 지울까요?'),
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
    if (ok == true) await store.clear();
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
          ],
        ),
      ),
    );
  }
}
