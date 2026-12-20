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
  final _adm = <String, RegionMap>{};
  final _admTried = <String>{};

  /// 나라 안 지역(JPN-1 등)의 이름. 그 나라 파일을 한 번만 읽는다.
  String? _admName(String code) {
    final parent = code.substring(0, code.lastIndexOf('-'));
    final m = _adm[parent];
    if (m != null) return m.byCode(code)?.name;
    if (_admTried.add(parent)) {
      RegionMap.loadAsset('${WorldMapScreen.detailDir}/$parent.json')
          .then((m) {
            if (mounted) setState(() => _adm[parent] = m);
          })
          .catchError((Object _) {});
    }
    return null;
  }

  String _detailTitle(String code) {
    if (code.contains('-')) return _admName(code) ?? code;
    return (int.tryParse(code) == null ? _world : _sgg)?.byCode(code)?.name ?? code;
  }

  String _detailSubtitle(String code) {
    if (code.contains('-')) {
      final parts = code.split('-');
      final up = [
        _world?.byCode(parts.first)?.name ?? '해외',
        for (var i = 2; i < parts.length; i++) ?_admName(parts.take(i).join('-')),
      ];
      return '${up.join(' ')}, 지역별로 표시';
    }
    if (int.tryParse(code) == null) return '해외, 지역별로 표시';
    return '${_sido?.byCode(_sgg?.byCode(code)?.group ?? '')?.name ?? '국내'}, 읍면동별로 표시';
  }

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

  Future<void> _confirmClear(String prefix, String label, String other, int records, int photos) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(photos > 0 ? '$label 기록 $records건과 사진 $photos장을 삭제할까요?' : '$label 기록 $records건을 삭제할까요?'),
        content: Text('$other 기록은 그대로 남아요. 기기에 있는 원본 사진은 지워지지 않아요. 삭제한 기록은 되돌릴 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: Text(photos > 0 ? '기록과 사진 삭제' : '기록 삭제'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.store.clearPrefix(prefix);
    await _photos?.clearPrefix(prefix);
  }

  Widget _clearRow(String prefix, String label, String other) {
    final records = widget.store.countWithPrefix(prefix);
    final photos = _photos?.countWithPrefix(prefix) ?? 0;
    final empty = records + photos == 0;
    return _Row(
      title: '$label 기록 삭제',
      subtitle: empty ? '삭제할 기록이 없어요' : (photos > 0 ? '기록 $records건, 사진 $photos장' : '기록 $records건'),
      danger: true,
      onTap: empty ? null : () => _confirmClear(prefix, label, other, records, photos),
    );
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
            final detailed = prefs.detailed.toList()..sort();
            return ListView(
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 32),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: Text('설정', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.6)),
                ),
                const _Section('지도 색상'),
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
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: Text('사진 없는 지역의 색이 함께 바뀌어요.', style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ),
                const _Section('세부 지역별로 칠하는 곳'),
                if (detailed.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
                    child: Text(
                      '아직 없어요. 지도에서 시군구나 나라를 고른 뒤 '
                      '세부 지역별로 칠하기를 켜면 여기에 보여요.',
                      style: TextStyle(fontSize: 14, color: AppColors.muted, height: 1.5),
                    ),
                  )
                else
                  for (final code in detailed)
                    _Row(
                      title: _detailTitle(code),
                      subtitle: _detailSubtitle(code),
                      trailing: TextButton(onPressed: () => prefs.setDetailed(code, false), child: const Text('합쳐 보기')),
                    ),
                const _Section('기록'),
                _clearRow('korea:', '국내', '해외'),
                _clearRow('world:', '해외', '국내'),
                const _Section('지도와 글꼴 출처'),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Text(
                    '국내 경계\n통계청 SGIS 행정동 경계(공공누리 제1유형), vuski/admdongkor 가공(CC BY 4.0), 2026년 10월 1일 기준\n\n'
                    '리 목록\n행정안전부 법정동코드\n\n'
                    '세계 경계\nNatural Earth(퍼블릭 도메인)\n\n'
                    '미국, 캐나다, 호주, 뉴질랜드, 인도네시아, 말레이시아, 독일의 세부 지역\n'
                    'geoBoundaries(CC BY 4.0)와 각 나라 통계청 자료(각 나라 공개 라이선스)\n\n'
                    '글꼴\nPretendard(SIL OFL 1.1)',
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
      label: '지도 색상 ${option.name}',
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
