import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// 처음 켤 때 보는 사용 안내. 옆으로 넘기거나 다음을 눌러 한 장씩 본다.
/// 그림은 실제 화면 조각을 작게 그려 보여 준다(아이콘을 크게 띄우지 않는다).
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _Page {
  const _Page(this.title, this.body, this.art);
  final String title;
  final String body;
  final Widget art;
}

class _GuideScreenState extends State<GuideScreen> {
  final _pages = const [
    _Page('지역을 누르면 골라져요', '누르기만 해서는 칠해지지 않아요. 아래 창에서 칠하기를 눌러야 색이 들어가요. 같은 곳을 한 번 더 누르면 선택이 풀려요.', _ArtSelect()),
    _Page('탭으로 지도 단위를 바꿔요', '국내는 시군구, 읍면동, 리. 세계 지도는 나라, 지역, 세부로 나뉘어요. 탭을 바꿔도 보던 곳은 그대로예요.', _ArtTabs()),
    _Page('확대하면 안쪽이 보여요', '두 손가락으로 벌리면 안쪽 지역이 나타나요. 세계 지도는 옆으로 끝없이 넘어가요. 하위 지역 보기를 누르면 바로 들어가요.', _ArtZoom()),
    _Page('색과 사진으로 남겨요', '색 점을 누르면 그 지역만 다른 색이 돼요. 사진을 추가하면 지도에 사진이 들어가고, 작은 사진을 누르면 크게 볼 수 있어요.', _ArtColors()),
    _Page('다녀온 곳을 모아 봐요', '위쪽 다녀온 곳을 누르면 단위별, 시도나 나라별로 기록을 볼 수 있어요. 이름을 누르면 지도가 그곳으로 옮겨 가요.', _ArtList()),
    _Page('설정에서 바꿀 수 있어요', '기록 색상, 뒤로 가기 방식, 기록 삭제가 설정에 있어요. 이 안내도 설정에서 다시 볼 수 있어요.', _ArtSettings()),
  ];

  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == _pages.length - 1) {
      widget.onDone();
      return;
    }
    _controller.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    return Scaffold(
      key: const Key('guide'),
      backgroundColor: AppColors.card,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 8, 0),
              child: Row(
                children: [
                  Text(
                    '${_page + 1} / ${_pages.length}',
                    style: const TextStyle(fontSize: 14, color: AppColors.muted, fontWeight: FontWeight.w500),
                  ),
                  const Spacer(),
                  TextButton(
                    key: const Key('guide-skip'),
                    onPressed: widget.onDone,
                    style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
                    child: Text(last ? '닫기' : '건너뛰기'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) {
                  final p = _pages[i];
                  return LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight - 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              height: 260,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: AppColors.paper,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.line),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: p.art,
                            ),
                            const SizedBox(height: 28),
                            Text(
                              p.title,
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6),
                            ),
                            const SizedBox(height: 10),
                            Text(p.body, style: const TextStyle(fontSize: 16, color: AppColors.muted, height: 1.55)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: SizedBox(
                height: 52,
                child: FilledButton(
                  key: const Key('guide-next'),
                  onPressed: _next,
                  style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: Text(last ? '시작하기' : '다음', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- 그림: 실제 화면 조각을 작게 ----------

const _orange = Color(0xFFFF9500);

/// 작은 지도 조각: 땅 몇 개와 칠한 곳.
class _MiniMap extends StatelessWidget {
  const _MiniMap({this.selected = 1, this.painted = const {}, this.split = false});

  final int selected;
  final Set<int> painted;
  final bool split;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _MiniMapPainter(selected, painted, split), child: const SizedBox.expand());
}

class _MiniMapPainter extends CustomPainter {
  _MiniMapPainter(this.selected, this.painted, this.split);

  final int selected;
  final Set<int> painted;
  final bool split;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.sea);
    final w = size.width, h = size.height;
    Path poly(List<double> xy) {
      final p = Path()..moveTo(xy[0] * w, xy[1] * h);
      for (var i = 2; i < xy.length; i += 2) {
        p.lineTo(xy[i] * w, xy[i + 1] * h);
      }
      return p..close();
    }

    final shapes = [
      poly([.10, .14, .38, .08, .46, .34, .30, .50, .12, .42]),
      poly([.38, .08, .70, .12, .74, .40, .52, .52, .46, .34]),
      poly([.70, .12, .92, .20, .90, .56, .74, .40]),
      poly([.12, .42, .30, .50, .34, .86, .14, .80]),
      poly([.30, .50, .46, .34, .52, .52, .58, .88, .34, .86]),
      poly([.52, .52, .74, .40, .90, .56, .86, .84, .58, .88]),
    ];
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..color = AppColors.landEdge
      ..strokeWidth = 1.2;
    for (var i = 0; i < shapes.length; i++) {
      canvas.drawPath(shapes[i], Paint()..color = painted.contains(i) ? _orange : AppColors.land);
      canvas.drawPath(shapes[i], edge);
    }
    if (split) {
      // 확대하면 보이는 안쪽 경계
      final b = shapes[1].getBounds();
      final inner = Paint()
        ..style = PaintingStyle.stroke
        ..color = AppColors.landEdge
        ..strokeWidth = 0.8;
      canvas.save();
      canvas.clipPath(shapes[1]);
      for (var i = 1; i < 4; i++) {
        canvas.drawLine(
          Offset(b.left + b.width * i / 4, b.top),
          Offset(b.left + b.width * (i - .3) / 4, b.bottom),
          inner,
        );
      }
      canvas.drawLine(Offset(b.left, b.center.dy), Offset(b.right, b.center.dy - 8), inner);
      canvas.restore();
    }
    if (selected >= 0) {
      canvas.drawPath(
        shapes[selected],
        Paint()
          ..style = PaintingStyle.stroke
          ..color = AppColors.highlight
          ..strokeWidth = 2.6,
      );
    }
  }

  @override
  bool shouldRepaint(_MiniMapPainter old) => false;
}

/// 아래 창 조각.
class _MiniPanel extends StatelessWidget {
  const _MiniPanel({required this.title, required this.status, required this.buttons, this.dots = false});

  final String title;
  final String status;
  final List<(String, bool)> buttons;
  final bool dots;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
    decoration: const BoxDecoration(
      color: AppColors.card,
      border: Border(top: BorderSide(color: AppColors.line)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        Text(status, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        if (dots) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              for (final a in AppColors.accents)
                Container(
                  margin: const EdgeInsets.only(right: 10),
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(color: a.color, shape: BoxShape.circle),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (label, filled) in buttons)
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: filled ? AppColors.tint : AppColors.card,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: filled ? AppColors.tint : AppColors.groupEdge.withValues(alpha: 0.6)),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: filled ? Colors.white : AppColors.ink,
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _ArtSelect extends StatelessWidget {
  const _ArtSelect();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Expanded(child: _MiniMap(selected: 1)),
      _MiniPanel(title: '성주군', status: '방문 기록 없음', buttons: [('칠하기', true), ('사진 추가', false)]),
    ],
  );
}

class _ArtTabs extends StatelessWidget {
  const _ArtTabs();

  Widget _tabs(List<String> labels, int on) => Container(
    color: AppColors.card,
    child: Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: i == on ? AppColors.ink : AppColors.line, width: i == on ? 2 : 1),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                labels[i],
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: i == on ? FontWeight.w700 : FontWeight.w500,
                  color: i == on ? AppColors.ink : AppColors.muted,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _tabs(['시군구', '읍면동', '리'], 1),
      const Expanded(child: _MiniMap(selected: -1, painted: {1}, split: true)),
      _tabs(['나라', '지역', '세부'], 2),
    ],
  );
}

class _ArtZoom extends StatelessWidget {
  const _ArtZoom();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Expanded(child: _MiniMap(selected: 1, split: true)),
      _MiniPanel(title: '웨스턴오스트레일리아', status: '방문 기록 없음', buttons: [('칠하기', true), ('하위 지역 137곳 보기', false)]),
    ],
  );
}

class _ArtColors extends StatelessWidget {
  const _ArtColors();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Expanded(child: _MiniMap(selected: 4, painted: {1, 4})),
      _MiniPanel(title: '월항면', status: '다녀왔어요', dots: true, buttons: [('사진 추가', false), ('기록 삭제', false)]),
    ],
  );
}

class _ArtList extends StatelessWidget {
  const _ArtList();

  @override
  Widget build(BuildContext context) {
    Widget row(String name, String sub) => Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Text.rich(
        TextSpan(
          text: name,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink),
          children: [
            TextSpan(
              text: '  $sub',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
    Widget head(String t, String n) => Container(
      padding: const EdgeInsets.fromLTRB(16, 7, 16, 7),
      color: AppColors.paper,
      child: Row(
        children: [
          Expanded(
            child: Text(
              t,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted),
            ),
          ),
          Text(n, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ),
    );
    return ColoredBox(
      color: AppColors.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text('국내에서 다녀온 곳', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          head('경상북도', '2곳'),
          row('성주군', '월항면 기록'),
          row('칠곡군', ''),
          head('충청북도', '1곳'),
          row('옥천군', ''),
        ],
      ),
    );
  }
}

class _ArtSettings extends StatelessWidget {
  const _ArtSettings();

  @override
  Widget build(BuildContext context) {
    Widget row(String t, String s, {Widget? trailing}) => Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                Text(s, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
    return ColoredBox(
      color: AppColors.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                for (var i = 0; i < AppColors.accents.length; i++)
                  Container(
                    margin: const EdgeInsets.only(right: 10),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: AppColors.accents[i].color,
                      shape: BoxShape.circle,
                      border: Border.all(color: i == 0 ? AppColors.ink : Colors.transparent, width: 2),
                    ),
                  ),
              ],
            ),
          ),
          row(
            '뒤로 가기 한 번으로 앱 닫기',
            '뒤로 가기를 두 번 눌러야 앱이 닫혀요.',
            trailing: IgnorePointer(child: Switch(value: false, onChanged: (_) {})),
          ),
          row('국내 기록 삭제', '기록 3건'),
          row('사용 안내 다시 보기', '처음 켰을 때 본 안내를 한 장씩 넘겨 봐요.'),
        ],
      ),
    );
  }
}
