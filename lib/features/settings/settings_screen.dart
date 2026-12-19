import 'package:material_ui/material_ui.dart';

import '../../core/storage/map_prefs.dart';
import '../../core/storage/photo_store.dart';
import '../../core/storage/visit_store.dart';
import '../../core/theme/app_theme.dart';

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
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('지우기')),
        ],
      ),
    );
    if (ok == true) {
      await store.clear();
      try {
        await (await PhotoStore.instance()).clear();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = MapPrefs.current;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([store, prefs]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              const Text('설정', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.8)),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _Stat(label: '국내 기록', value: '${store.countWithPrefix('korea:')}'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Stat(label: '해외 기록', value: '${store.countWithPrefix('world:')}'),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              const _SectionTitle('색칠 색'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (var i = 0; i < AppColors.accents.length; i++)
                    _Swatch(
                      option: AppColors.accents[i],
                      selected: prefs.accentIndex == i,
                      onTap: () => prefs.setAccent(i),
                    ),
                ],
              ),
              const SizedBox(height: 26),
              const _SectionTitle('세부 지역'),
              const SizedBox(height: 6),
              Text(
                prefs.detailed.isEmpty
                    ? '지도에서 시·군·구를 누르고 "읍·면·동으로 나눠 칠하기"를 켜면 그 지역만 더 자세히 칠할 수 있어요.'
                    : '${prefs.detailed.length}개 시·군·구를 읍·면·동까지 나눠 칠하고 있어요.',
                style: const TextStyle(fontSize: 14, color: AppColors.muted, height: 1.45),
              ),
              const SizedBox(height: 26),
              _Card(
                children: [
                  ListTile(
                    leading: const Icon(Icons.delete_outline),
                    title: const Text('기록 초기화', style: TextStyle(fontWeight: FontWeight.w600)),
                    onTap: () => _confirmClear(context),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  const ListTile(
                    leading: Icon(Icons.info_outline),
                    title: Text('지도 데이터 출처', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        '행정구역 경계: 통계청 SGIS(공공누리 제1유형)의 행정동 경계를 '
                        'vuski/admdongkor가 가공(CC BY 4.0), 2026-10-01 기준\n'
                        '리 목록: 행정안전부 법정동코드\n'
                        '세계 국가 경계: Natural Earth (퍼블릭 도메인), 한국 시점\n'
                        '글꼴: Pretendard (SIL OFL 1.1)',
                        style: TextStyle(height: 1.5),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.ink),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.option, required this.selected, required this.onTap});
  final AccentOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: option.color,
              shape: BoxShape.circle,
              border: Border.all(color: selected ? AppColors.ink : Colors.transparent, width: 2.5),
            ),
            child: selected ? const Icon(Icons.check, color: Colors.white, size: 20) : null,
          ),
          const SizedBox(height: 6),
          Text(
            option.name,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? AppColors.ink : AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.line),
      ),
      child: Column(children: children),
    );
  }
}
