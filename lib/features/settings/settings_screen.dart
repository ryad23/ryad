import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/storage/backup.dart';
import '../../core/storage/map_prefs.dart';
import '../../core/storage/photo_store.dart';
import '../../core/storage/visit_store.dart';
import '../../core/text/korean.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/square_switch.dart';
import '../guide/tour.dart';

/// 설정. 같은 종류의 항목은 카드 없이 줄을 맞춰 나열한다.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});

  final VisitStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  PhotoStore? _photos;

  @override
  void initState() {
    super.initState();
    PhotoStore.instance()
        .then((p) {
          if (mounted) setState(() => _photos = p);
        })
        .catchError((Object _) {});
  }

  Future<void> _confirmClear(String prefix, String label, String other, int records, int photos) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          photos > 0
              ? '$label 기록 ${commas(records)}건과 사진 ${commas(photos)}장을 삭제할까요?'
              : '$label 기록 ${commas(records)}건을 삭제할까요?',
        ),
        content: Text('$other 기록은 그대로 남아요. 휴대전화 원본 사진은 지워지지 않아요. 삭제한 기록은 되돌릴 수 없어요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              photos > 0
                  ? '$label 기록 ${commas(records)}건과 사진 ${commas(photos)}장 삭제'
                  : '$label 기록 ${commas(records)}건 삭제',
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.store.clearPrefix(prefix);
    await _photos?.clearPrefix(prefix);
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  /// 오래 걸릴 수 있는 일을 하는 동안 다른 곳을 못 누르게 하고 무엇을 하는지 보여 준다.
  Future<T> _wait<T>(String text, Future<T> Function() work) async {
    final nav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
              const SizedBox(width: 20),
              Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
            ],
          ),
        ),
      ),
    );
    try {
      return await work();
    } finally {
      nav.pop();
    }
  }

  Future<void> _backup() async {
    if (widget.store.visitedKeys.isEmpty && (_photos?.keys.isEmpty ?? true)) return _say('백업할 기록이 없어요.');
    File? file;
    try {
      final made = await _wait('백업 파일을 만들고 있어요.', () => Backup.write(widget.store, _photos, MapPrefs.current));
      file = made;
      final ok = await Backup.files.save(made.path, made.uri.pathSegments.last);
      if (!ok) return;
      final t = DateTime.now();
      await MapPrefs.current.setLastBackup('${t.year}.${t.month}.${t.day}');
      if (mounted) _say('백업 파일을 저장했어요.');
    } catch (_) {
      if (mounted) _say('저장하지 못했어요. 남은 저장 공간을 확인해 주세요.');
    } finally {
      try {
        if (file != null && file.existsSync()) await file.delete();
      } catch (_) {}
    }
  }

  Future<void> _restore() async {
    String? path;
    try {
      path = await Backup.files.open();
      if (path == null || !mounted) return;
      final from = path;
      final r = await _wait('기록을 불러오고 있어요.', () => Backup.read(from, widget.store, _photos, MapPrefs.current));
      if (!mounted) return;
      _say(
        r.records + r.photos == 0
            ? '백업 파일의 기록이 이미 모두 있어요.'
            : '기록 ${commas(r.records)}건${r.photos > 0 ? '과 사진 ${commas(r.photos)}장' : ''}을 더했어요.',
      );
    } on BadBackup {
      if (mounted) _say('이 앱의 백업 파일이 아니에요.');
    } catch (_) {
      if (mounted) _say('파일을 열지 못했어요.');
    } finally {
      try {
        if (path != null && File(path).existsSync()) await File(path).delete();
      } catch (_) {}
    }
  }

  /// 기본 색을 바꿀 때: 색을 따로 고르지 않은 기록이 있으면 함께 바꿀지 묻는다.
  Future<void> _pickAccent(int i) async {
    final prefs = MapPrefs.current;
    if (i == prefs.accentIndex) return;
    final store = widget.store;
    final keys = store.visitedKeys.where((k) => store.colorOf(k) == null).toList();
    if (keys.isEmpty) {
      await prefs.setAccent(i);
      return;
    }
    final old = AppColors.accents[prefs.accentIndex].name;
    final next = AppColors.accents[i].name;
    final n = commas(keys.length);
    final all = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Row(
          children: [
            _Dot(AppColors.accents[prefs.accentIndex].color),
            const SizedBox(width: 6),
            Text('$old에서 '),
            _Dot(AppColors.accents[i].color),
            const SizedBox(width: 6),
            Flexible(child: Text(withRo(next))),
          ],
        ),
        content: const Text('어디에 적용할까요? 다른 색으로 칠한 곳은 바뀌지 않아요.', style: TextStyle(height: 1.5)),
        actionsOverflowDirection: VerticalDirection.down,
        actionsOverflowButtonSpacing: 4,
        actions: [
          TextButton(
            key: const Key('accent-new-only'),
            onPressed: () => Navigator.pop(c, false),
            child: const Text('새 기록에만 적용'),
          ),
          TextButton(
            key: const Key('accent-all'),
            onPressed: () => Navigator.pop(c, true),
            child: Text('기존 $old색 기록 $n건도 변경'),
          ),
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('취소')),
        ],
      ),
    );
    if (all == null) return;
    if (!all) await store.setColors(keys, prefs.accentIndex); // 지금 색으로 굳혀 둔다
    await prefs.setAccent(i);
  }

  Widget _clearRow(String prefix, String label, String other) {
    final records = widget.store.countWithPrefix(prefix);
    final photos = _photos?.countWithPrefix(prefix) ?? 0;
    final empty = records + photos == 0;
    return _Row(
      title: '$label 기록 삭제',
      subtitle: empty
          ? '삭제할 기록이 없어요'
          : (photos > 0 ? '기록 ${commas(records)}건, 사진 ${commas(photos)}장' : '기록 ${commas(records)}건'),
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
            return ListView(
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 32),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: Text('설정', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.6)),
                ),
                const _Section('기본 방문 색'),
                Padding(
                  key: const Key('accent-row'),
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                  child: Row(
                    children: [
                      for (var i = 0; i < AppColors.accents.length; i++)
                        Expanded(
                          child: _Swatch(
                            option: AppColors.accents[i],
                            selected: prefs.accentIndex == i,
                            onTap: () => _pickAccent(i),
                          ),
                        ),
                    ],
                  ),
                ),
                const _Section('화면'),
                for (final (i, label) in const [(0, '휴대폰 설정 따르기'), (1, '밝게'), (2, '어둡게')])
                  _Row(
                    key: Key('theme-$i'),
                    title: label,
                    onTap: () => prefs.setThemeMode(i),
                    trailing: prefs.themeMode == i
                        ? Icon(Icons.check, color: AppColors.tint, size: 22)
                        : const SizedBox(width: 22),
                  ),
                const _Section('지도'),
                _Row(
                  key: const Key('show-photos'),
                  title: '지도에 사진 표시',
                  subtitle: prefs.showPhotos ? null : '사진은 기록에 남아요.',
                  onTap: () => prefs.setShowPhotos(!prefs.showPhotos),
                  trailing: SquareSwitch(value: prefs.showPhotos, onChanged: prefs.setShowPhotos),
                ),
                const _Section('기록'),
                _Row(
                  key: const Key('backup-save'),
                  title: '백업 파일 저장',
                  subtitle: prefs.lastBackup.isEmpty ? null : '마지막 저장 ${prefs.lastBackup}',
                  onTap: _backup,
                  trailing: Icon(Icons.chevron_right, color: AppColors.muted),
                ),
                _Row(
                  key: const Key('backup-open'),
                  title: '백업 파일 불러오기',
                  onTap: _restore,
                  trailing: Icon(Icons.chevron_right, color: AppColors.muted),
                ),
                _Row(
                  key: const Key('records'),
                  title: '기록 삭제',
                  subtitle:
                      '국내 ${commas(store.countWithPrefix('korea:'))}건, 해외 ${commas(store.countWithPrefix('world:'))}건',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (c) => Scaffold(
                        appBar: AppBar(title: const Text('기록 삭제')),
                        body: ListenableBuilder(
                          listenable: Listenable.merge([store, ?_photos]),
                          builder: (context, _) => ListView(
                            children: [
                              const _Section('삭제할 기록'),
                              _clearRow('korea:', '국내', '해외'),
                              _clearRow('world:', '해외', '국내'),
                              Padding(
                                padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
                                child: Text(
                                  '한 곳만 지우려면 지도에서 그곳을 고른 뒤 기록 삭제를 누르세요.',
                                  style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  trailing: Icon(Icons.chevron_right, color: AppColors.muted),
                ),
                const _Section('앱'),
                _Row(
                  key: const Key('exit-once'),
                  title: '뒤로 가기',
                  subtitle: prefs.exitOnce ? '한 번 눌러 닫기' : '두 번 눌러 닫기',
                  onTap: () => prefs.setExitOnce(!prefs.exitOnce),
                  trailing: SquareSwitch(value: prefs.exitOnce, onChanged: prefs.setExitOnce),
                ),
                _Row(
                  key: const Key('guide-again'),
                  title: '사용 안내',
                  onTap: Tour.instance.start,
                  trailing: Icon(Icons.chevron_right, color: AppColors.muted),
                ),
                const _Section('지도와 글꼴 출처'),
                Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Text(
                    '국내 경계\n통계청 SGIS 행정동 경계(공공누리 제1유형), vuski/admdongkor 가공(CC BY 4.0), 2026년 10월 1일 기준\n\n'
                    '리 목록\n행정안전부 법정동코드\n\n'
                    '세계 경계\nNatural Earth(퍼블릭 도메인)\n\n'
                    '미국, 캐나다, 호주, 뉴질랜드, 인도네시아, 말레이시아, 독일의 세부 지역\n'
                    'geoBoundaries(CC BY 4.0)와 각 나라 통계청 자료(각 나라 공개 라이선스)\n\n'
                    '중국, 베트남, 태국, 필리핀, 캄보디아, 라오스, 몽골의 시군, 독일의 군\n'
                    'geoBoundaries를 거쳐 중국 국가측량지리정보국(PDDL), OCHA ROAP와 각 나라 정부(CC BY 3.0 IGO), '
                    'Open Development Cambodia(CC BY 4.0), 독일 연방지도측지청 BKG(Datenlizenz Deutschland 2.0)\n\n'
                    '바뀐 행정구역\n베트남 2025년 34개 성급 단위(옛 현은 세부로 남김), 인도네시아 파푸아 분할(2022), '
                    '노르웨이 주(2024), 필리핀 마긴다나오 분할(2022)을 반영\n\n'
                    '일본 시정촌\n「国土数値情報（行政区域データ）」（国土交通省）를 가공해 만듦(smartnews-smri/japan-topography 간소화본), 읽기는 code4fukui/localgovjp\n\n'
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
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.muted),
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.title, this.subtitle, this.onTap, this.trailing, this.danger = false});

  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        decoration: BoxDecoration(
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
                  if (subtitle != null) Text(subtitle!, style: TextStyle(fontSize: 14, color: AppColors.muted)),
                ],
              ),
            ),
            if (trailing != null) Padding(padding: const EdgeInsets.only(right: 8), child: trailing),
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
                  fontSize: 13.5,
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

/// 색 견본 동그라미(색 이름 옆에).
class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.ink.withValues(alpha: 0.25)),
    ),
  );
}
