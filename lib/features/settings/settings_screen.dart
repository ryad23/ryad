import 'package:material_ui/material_ui.dart';

import '../../core/storage/map_prefs.dart';
import '../../core/storage/photo_store.dart';
import '../../core/storage/visit_store.dart';
import '../../core/theme/app_theme.dart';
import '../korea_map/korea_map_screen.dart';
import '../map/region_shape.dart';
import '../world_map/world_map_screen.dart';

/// 설정. 같은 종류의 항목은 카드 없이 줄을 맞춰 나열한다.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});

  final VisitStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  PhotoStore? _photos;
  RegionMap? _sgg;
  RegionMap? _sido;
  RegionMap? _world;

  @override
  void initState() {
    super.initState();
    PhotoStore.instance()
        .then((p) {
          if (mounted) setState(() => _photos = p);
        })
        .catchError((Object _) {});
    RegionMap.loadAsset(KoreaMapScreen.sggAsset).then((m) {
      if (mounted) setState(() => _sgg = m);
    });
    RegionMap.loadAsset(KoreaMapScreen.sidoAsset).then((m) {
      if (mounted) setState(() => _sido = m);
    });
    RegionMap.loadAsset(WorldMapScreen.asset).then((m) {
      if (mounted) setState(() => _world = m);
    });
  }

  Future<void> _confirmClear(int korea, int world, int photos) async {
    final total = korea + world;
    final parts = [if (korea > 0) '국내 $korea곳', if (world > 0) '해외 $world곳'].join(', ');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(photos > 0 ? '기록 $total곳과 사진 $photos장을 지울까요?' : '기록 $total곳을 지울까요?'),
        content: Text('$parts의 색칠이 모두 사라져요. 지운 기록은 되돌릴 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('모두 지우기')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.store.clear();
    await _photos?.clear();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = MapPrefs.current;
    final store = widget.store;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([store, prefs, ?_photos]),
          builder: (context, _) {
            final korea = store.countWithPrefix('korea:');
            final world = store.countWithPrefix('world:');
            final photos = _photos?.keys.length ?? 0;
            final detailed = prefs.detailed.toList()..sort();
            return ListView(
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 32),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: Text('설정', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.6)),
                ),
                const _Section('색칠 색'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                  child: Row(
                    children: [
                      for (var i = 0; i < AppColors.accents.length; i++)
                        Expanded(
                          child: _Swatch(
                            option: AppColors.accents[i],
                            selected: prefs.accentIndex == i,
                            onTap: () => prefs.setAccent(i),
                          ),
                        ),
                    ],
                  ),
                ),
                const _Section('나눠 칠하는 곳'),
                if (detailed.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
                    child: Text(
                      '아직 없어요. 지도에서 시군구나 나라를 고르고 '
                      '"나눠 칠하기"를 켜면 여기에 보여요.',
                      style: TextStyle(fontSize: 14, color: AppColors.muted, height: 1.5),
                    ),
                  )
                else
                  for (final code in detailed)
                    _Row(
                      title: (int.tryParse(code) == null ? _world : _sgg)?.byCode(code)?.name ?? code,
                      subtitle: int.tryParse(code) == null
                          ? '해외, 지역 단위'
                          : '${_sido?.byCode(_sgg?.byCode(code)?.group ?? '')?.name ?? '국내'}, 읍면동 단위',
                      trailing: TextButton(onPressed: () => prefs.setDetailed(code, false), child: const Text('끄기')),
                    ),
                const _Section('기록'),
                _Row(
                  title: '기록 지우기',
                  subtitle: korea + world == 0
                      ? '지울 기록이 없어요'
                      : [
                          if (korea > 0) '국내 $korea곳',
                          if (world > 0) '해외 $world곳',
                          if (photos > 0) '사진 $photos장',
                        ].join(', '),
                  danger: true,
                  onTap: korea + world + photos == 0 ? null : () => _confirmClear(korea, world, photos),
                ),
                const _Section('지도와 글꼴 출처'),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Text(
                    '행정구역 경계: 통계청 SGIS 행정동 경계(공공누리 제1유형)를 vuski/admdongkor가 가공(CC BY 4.0), '
                    '2026년 10월 1일 기준\n'
                    '리 목록: 행정안전부 법정동코드\n'
                    '나라와 나라 안 지역 경계: Natural Earth(퍼블릭 도메인)\n'
                    '글꼴: Pretendard(SIL OFL 1.1)',
                    style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.6),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted),
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.title, this.subtitle, this.trailing, this.onTap, this.danger = false});

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null || trailing != null;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: !enabled
                          ? AppColors.muted
                          : danger
                          ? AppColors.danger
                          : AppColors.ink,
                    ),
                  ),
                  if (subtitle != null) Text(subtitle!, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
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
    return Semantics(
      button: true,
      selected: selected,
      label: '색칠 색 ${option.name}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: option.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? AppColors.ink : Colors.transparent, width: 2),
                ),
                child: selected ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
              ),
              const SizedBox(height: 6),
              Text(
                option.name,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppColors.ink : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
