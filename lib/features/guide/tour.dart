import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/map_prefs.dart';
import '../../core/theme/app_theme.dart';

/// 지도 화면이 사용 안내에 내주는 손잡이. 안내가 지역을 골라 보여 주고, 끝나면 되돌린다.
abstract class TourPage {
  /// 지금 탭 번호(안내가 끝나면 되돌린다).
  int get tourLayer;

  /// [layer] 탭으로 바꾸고 [code]를 골라 화면에 보여 준다.
  Future<void> tourShow({int? layer, String? code});

  /// 고른 곳을 풀고 [layer] 탭으로 되돌린다.
  void tourReset(int layer);
}

/// 안내 한 장: 무엇을 가리키고 무슨 말을 할지, 보여 주기 전에 화면을 어떻게 옮길지.
class TourStep {
  const TourStep({required this.home, required this.target, required this.title, required this.body, this.before});

  /// 하단 탭(0 국내, 1 해외, 2 설정).
  final int home;

  /// 가리킬 위젯의 Key.
  final Key target;
  final String title;
  final String body;
  final Future<void> Function(Tour t)? before;
}

/// 실제 앱 화면 위에서 한 단계씩 넘기는 사용 안내.
/// 안내 중에 보이는 선택과 색은 임시라 저장되지 않는다.
class Tour extends ChangeNotifier {
  Tour._();

  static final instance = Tour._();

  final pages = <RegionScope, TourPage>{};

  /// 안내용으로 잠깐 칠해 보이는 곳(저장 키)과 빗금으로 보이는 곳.
  final fill = <String>{};
  final partial = <String>{};

  bool active = false;
  int step = 0;

  /// 화면을 옮기는 중(말풍선을 잠깐 숨긴다).
  bool moving = false;
  int homeTab = 0;
  final _saved = <RegionScope, int>{};

  static final steps = <TourStep>[
    // 국내
    TourStep(
      home: 0,
      target: const Key('layer-tabs'),
      title: '탭으로 칠할 단위를 골라요',
      body: '시군구와 읍면동 중에서 골라요.\n탭을 바꿔도 보던 곳은 그대로예요.',
      before: (t) async => t.pages[RegionScope.korea]?.tourShow(layer: 0),
    ),
    TourStep(
      home: 0,
      target: const Key('selection-panel'),
      title: '지도를 누르면 고르기만 해요',
      body: '고른 곳의 이름이 아래에 나와요.\n같은 곳을 다시 누르면 선택이 풀려요.',
      before: (t) async => t.pages[RegionScope.korea]?.tourShow(code: '11110'),
    ),
    TourStep(
      home: 0,
      target: const Key('paint-button'),
      title: '종로구 칠하기를 눌러야 저장돼요',
      body: '버튼에 저장할 곳의 이름이 적혀 있어요.\n색 점으로 이곳만 다른 색을 고를 수 있어요.',
      before: (t) async => t._demo(fill: {'korea:11110'}),
    ),
    const TourStep(
      home: 0,
      target: Key('photo-button'),
      title: '사진으로도 남길 수 있어요',
      body: '사진이 지역 모양에 맞춰 지도에 들어가요.\n판의 작은 사진을 누르면 크게 보여요.',
    ),
    TourStep(
      home: 0,
      target: const Key('zoom-controls'),
      title: '확대하면 읍면동이 보여요',
      body: '읍이나 면을 고른 뒤\n다녀온 리를 목록에서 한 번에 저장해요.',
      before: (t) async {
        t._demo();
        await t.pages[RegionScope.korea]?.tourShow(code: 'H1111053000');
      },
    ),
    const TourStep(home: 0, target: Key('region-find'), title: '지역 찾기', body: '사직동, 해운대처럼 이름 일부만 써도 돼요.'),
    const TourStep(home: 0, target: Key('visit-list'), title: '다녀온 곳', body: '시군구, 읍면동별로 모아 보고\n시도를 골라 몇 곳 다녀왔는지 봐요.'),
    const TourStep(
      home: 0,
      target: Key('share-map'),
      title: '지도 공유',
      body: '공유할 범위를 지도에서 맞춘 뒤 누르세요.\n보내기 전에 사진과 방문 수를 고를 수 있어요.',
    ),
    // 해외
    TourStep(
      home: 1,
      target: const Key('layer-tabs'),
      title: '해외는 나라, 지역, 세부',
      body: '세부 지역은 지도를 확대하면 나와요.',
      before: (t) async => t.pages[RegionScope.world]?.tourShow(layer: 2),
    ),
    TourStep(
      home: 1,
      target: const Key('selection-panel'),
      title: '옅은 색은 일부만 다녀온 곳',
      body: '오사카시처럼 안쪽 일부만 칠하면 오사카부는 옅은 색이에요.\n다녀온 곳 이름은 아래에 나와요.',
      before: (t) async {
        t._demo(fill: {'world:JPN-1-5-28'}, partial: {'world:JPN-1-5'});
        await t.pages[RegionScope.world]?.tourShow(code: 'JPN-1-5');
      },
    ),
    TourStep(
      home: 1,
      target: const Key('region-find'),
      title: '다른 이름으로 찾기',
      body: '북경, 사이공, Tokyo로도 검색할 수 있어요.',
      before: (t) async => t._demo(),
    ),
    // 설정
    const TourStep(home: 2, target: Key('accent-row'), title: '기본 방문 색', body: '새로 칠할 때 쓸 색이에요.\n바꾸면 기존 기록도 바꿀지 물어봐요.'),
    const TourStep(home: 2, target: Key('theme-0'), title: '화면 모드', body: '휴대폰 설정을 따르거나\n밝게, 어둡게로 정해 둘 수 있어요.'),
    const TourStep(home: 2, target: Key('guide-again'), title: '사용 안내', body: '이 안내는 여기서 다시 볼 수 있어요.'),
  ];

  TourStep get current => steps[step];

  void _demo({Set<String> fill = const {}, Set<String> partial = const {}}) {
    this.fill
      ..clear()
      ..addAll(fill);
    this.partial
      ..clear()
      ..addAll(partial);
    notifyListeners();
  }

  Future<void> start() async {
    if (active) return;
    _saved
      ..clear()
      ..addAll(pages.map((s, p) => MapEntry(s, p.tourLayer)));
    active = true;
    step = -1;
    await next();
  }

  Future<void> next() async {
    if (!active || moving) return;
    if (step + 1 >= steps.length) {
      end();
      return;
    }
    final tabChanged = step < 0 || steps[step].home != steps[step + 1].home;
    step++;
    moving = true;
    homeTab = current.home;
    notifyListeners();
    final before = current.before;
    try {
      // 화면 옮기기가 늦거나 실패해도 안내는 계속한다.
      await before?.call(this).timeout(const Duration(seconds: 3));
    } catch (_) {}
    // 지도가 날아가거나 탭이 바뀌면 끝날 때까지만 기다린다(지도 이동 0.45초). 아니면 바로 넘긴다.
    if (before != null || tabChanged) await Future<void>.delayed(const Duration(milliseconds: 480));
    if (!active) return;
    moving = false;
    notifyListeners();
  }

  void end() {
    if (!active) return;
    active = false;
    moving = false;
    _demo();
    for (final e in pages.entries) {
      e.value.tourReset(_saved[e.key] ?? e.value.tourLayer);
    }
    homeTab = 0;
    notifyListeners();
    MapPrefs.current.setGuideSeen(true);
  }
}

/// 앱 화면 위에 덮는 안내: 가리키는 곳만 밝게 두고 화살표와 설명, 확인 버튼을 띄운다.
class TourOverlay extends StatefulWidget {
  const TourOverlay({super.key, required this.root});

  /// 가리킬 위젯을 찾을 화면(하단 탭 세 쪽을 품은 곳).
  final GlobalKey root;

  @override
  State<TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<TourOverlay> with WidgetsBindingObserver {
  final _tour = Tour.instance;
  Rect? _target;
  int _measured = -1;

  /// 위치를 다 잰 단계(재기 전에는 말풍선을 띄우지 않는다).
  int _shown = -1;

  /// 가리키는 위젯. 화면 크기가 바뀌거나(폴드) 화면이 움직이면 위치를 다시 잰다.
  Element? _el;
  Timer? _follow;

  @override
  void initState() {
    super.initState();
    _tour.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _tour.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    _follow?.cancel();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    // 폴드를 펴거나 접으면 화면이 다시 놓인 뒤 가리킬 곳을 다시 찾는다.
    if (!_tour.active || _tour.moving) return;
    Future<void>.delayed(const Duration(milliseconds: 450), () {
      if (!mounted || !_tour.active || _tour.moving) return;
      final step = _tour.step;
      _el = null;
      _measured = -1;
      if (_shown == step) _measure();
    });
  }

  Rect? _rectOf(Element? el) {
    final box = el != null && el.mounted ? el.findRenderObject() : null;
    final me = mounted ? context.findRenderObject() as RenderBox? : null;
    if (box is RenderBox && box.attached && box.hasSize && me != null && me.attached) {
      return me.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
    }
    return null;
  }

  void _track() {
    if (!mounted || !_tour.active || _tour.moving || _shown != _tour.step || _el == null) return;
    final r = _rectOf(_el);
    final old = _target;
    if (r == null ||
        old == null ||
        (r.left - old.left).abs() +
                (r.top - old.top).abs() +
                (r.width - old.width).abs() +
                (r.height - old.height).abs() >
            1) {
      setState(() => _target = r);
    }
  }

  void _changed() {
    if (!mounted) return;
    if (_tour.active) {
      _follow ??= Timer.periodic(const Duration(milliseconds: 200), (_) => _track());
    } else {
      _follow?.cancel();
      _follow = null;
      _el = null;
    }
    setState(() {
      if (_tour.moving || !_tour.active) {
        _target = null;
        _measured = -1;
        _shown = -1;
      }
    });
    if (_tour.active && !_tour.moving && _measured != _tour.step) _measure();
  }

  Element? _find(Element from, bool Function(Element) test) {
    Element? hit;
    void visit(Element e) {
      if (hit != null) return;
      if (test(e)) {
        hit = e;
        return;
      }
      e.visitChildElements(visit);
    }

    from.visitChildElements(visit);
    return hit;
  }

  Future<void> _measure() async {
    final step = _tour.step;
    _measured = step;
    final root = widget.root.currentContext as Element?;
    if (root == null) {
      setState(() => _shown = step);
      return;
    }
    Element? el;
    // 지도를 읽는 중이면 가리킬 것이 아직 없다. 잠깐씩 기다리며 다시 찾는다.
    for (var i = 0; i < 8 && el == null; i++) {
      if (i > 0) await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted || _tour.step != step || _tour.moving) return;
      final page = _find(root, (e) => e.widget.key == ValueKey('home-${_tour.current.home}'));
      el = page == null ? null : _find(page, (e) => e.widget.key == _tour.current.target);
    }
    // 화면 밖에 있을 때만 목록을 굴려 보이게 한다(이미 보이면 기다리지 않는다).
    final first = _rectOf(el);
    final view = Offset.zero & MediaQuery.sizeOf(context);
    if (el != null && el.mounted && (first == null || !view.deflate(40).contains(first.center))) {
      await Scrollable.ensureVisible(el, duration: const Duration(milliseconds: 200), alignment: 0.4);
      await Future<void>.delayed(const Duration(milliseconds: 220));
    }
    if (!mounted || _tour.step != step || _tour.moving) return;
    _el = el;
    final r = _rectOf(el);
    setState(() {
      _target = r;
      _shown = step;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_tour.active) return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    final ready = !_tour.moving && _shown == _tour.step;
    final t = _target?.inflate(6);
    final above = t != null && t.center.dy > size.height * 0.5;
    const gap = 30.0;
    return Positioned.fill(
      key: const Key('tour'),
      child: Stack(
        children: [
          // 화면을 덮어 안내 중에는 지도가 눌리지 않게 한다.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: CustomPaint(
                painter: _ScrimPainter(hole: ready ? t : null, above: above, gap: gap),
              ),
            ),
          ),
          if (ready)
            Positioned(
              left: 16,
              right: 16,
              top: t == null ? size.height * 0.32 : (above ? null : t.bottom + gap),
              bottom: t != null && above ? size.height - t.top + gap : null,
              child: _Bubble(
                index: _tour.step,
                total: Tour.steps.length,
                title: _tour.current.title,
                body: _tour.current.body,
                onNext: _tour.next,
                onSkip: _tour.end,
              ),
            ),
        ],
      ),
    );
  }
}

class _ScrimPainter extends CustomPainter {
  _ScrimPainter({required this.hole, required this.above, required this.gap});

  final Rect? hole;
  final bool above;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final h = hole;
    final scrim = Paint()..color = const Color(0xA6000000);
    if (h == null) {
      canvas.drawPath(all, scrim);
      return;
    }
    final r = RRect.fromRectAndRadius(h, const Radius.circular(8));
    canvas.drawPath(Path.combine(PathOperation.difference, all, Path()..addRRect(r)), scrim);
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFF4DA3FF),
    );
    // 말풍선에서 가리키는 곳으로 화살표
    final x = h.center.dx.clamp(32.0, size.width - 32.0);
    final from = Offset(x, above ? h.top - gap + 2 : h.bottom + gap - 2);
    final to = Offset(x, above ? h.top - 5 : h.bottom + 5);
    final line = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(from, to, line);
    final d = above ? -1.0 : 1.0;
    final head = Path()
      ..moveTo(to.dx, to.dy)
      ..lineTo(to.dx - 7, to.dy + 9 * d)
      ..lineTo(to.dx + 7, to.dy + 9 * d)
      ..close();
    canvas.drawPath(head, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.hole != hole || old.above != above;
}

/// 한국어 낱말 중간에서 줄이 바뀌지 않게 글자 사이를 붙여 둔다(띄어쓰기에서만 줄바꿈).
String _keepWords(String text) =>
    text.split('\n').map((line) => line.split(' ').map((w) => w.split('').join('\u2060')).join(' ')).join('\n');

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.index,
    required this.total,
    required this.title,
    required this.body,
    required this.onNext,
    required this.onSkip,
  });

  final int index;
  final int total;
  final String title;
  final String body;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final last = index == total - 1;
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 왼쪽 파란 띠로 설명 상자가 어두운 화면 위에서 눈에 먼저 들어오게 한다.
            Container(width: 5, color: AppColors.tint),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${index + 1}',
                                style: TextStyle(color: AppColors.tint, fontWeight: FontWeight.w800),
                              ),
                              TextSpan(text: ' / $total'),
                            ],
                          ),
                          style: TextStyle(fontSize: 13.5, color: AppColors.muted, fontWeight: FontWeight.w600),
                        ),
                        // 안내가 잠깐 칠해 보이는 동안에는 연습 화면임을 밝힌다.
                        if (Tour.instance.fill.isNotEmpty || Tour.instance.partial.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              '연습용 지도, 저장되지 않아요',
                              key: const Key('tour-practice'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _keepWords(title),
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        height: 1.3,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _keepWords(body),
                      style: TextStyle(
                        fontSize: 15.5,
                        height: 1.6,
                        color: AppColors.dark ? const Color(0xFFD5DEE4) : const Color(0xFF3B4B57),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (!last)
                          TextButton(
                            key: const Key('tour-skip'),
                            onPressed: onSkip,
                            style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                            child: const Text('건너뛰기'),
                          ),
                        const Spacer(),
                        FilledButton(
                          key: const Key('tour-next'),
                          onPressed: onNext,
                          child: Text(last ? '마치기' : '다음', style: const TextStyle(fontFamily: 'Pretendard')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
