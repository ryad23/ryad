import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'region_shape.dart';

/// 다녀온 곳 하나의 칠: 색, 안쪽 일부만 다녀왔는지, 사진.
class MiniFill {
  const MiniFill(this.shape, this.color, {this.full = true, this.photo});

  final RegionShape shape;
  final Color color;
  final bool full;
  final ui.Image? photo;
}

/// 목록에 두는 작은 지도: 시도나 나라 하나의 모양에 다녀온 곳만 칠한다.
class MiniMap extends StatelessWidget {
  const MiniMap({super.key, required this.base, required this.fills, this.size = 84});

  final List<RegionShape> base;
  final List<MiniFill> fills;
  final double size;

  /// 본토가 알맞게 차는 범위(다녀오지 않은 외딴 섬은 뺀다).
  static Rect frame(List<RegionShape> base, [List<MiniFill> fills = const []]) => _MiniPainter.frame(base, fills);

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: Size.square(size), painter: _MiniPainter(base, fills, AppColors.dark)),
  );
}

class _MiniPainter extends CustomPainter {
  _MiniPainter(this.base, this.fills, this.dark);

  final List<RegionShape> base;
  final List<MiniFill> fills;
  final bool dark;

  /// 보일 범위: 먼 섬과 외딴 지역 때문에 본토가 콩알만 해지지 않게, 다녀오지 않은 외딴 곳은 뺀다.
  static Rect frame(List<RegionShape> base, List<MiniFill> fills) {
    double mid(Iterable<double> v) => (v.toList()..sort())[v.length ~/ 2];
    final c = Offset(mid(base.map((r) => r.label.dx)), mid(base.map((r) => r.label.dy)));
    final reach = mid(base.map((r) => (r.label - c).distance)) * 3.2;
    final seen = {for (final f in fills) f.shape.code};
    Rect? out;
    void add(RegionShape r) {
      // 이름 자리(가장 큰 조각) 둘레만 본다. 한 지역에 딸린 먼 섬은 틀 밖으로 나간다.
      final b = r.room > 0 ? r.bounds.intersect(Rect.fromCircle(center: r.label, radius: r.room * 4)) : r.bounds;
      out = out?.expandToInclude(b) ?? b;
    }

    for (final r in base) {
      if (base.length < 4 || (r.label - c).distance <= reach || seen.contains(r.code)) add(r);
    }
    for (final f in fills) {
      add(f.shape);
    }
    return out ?? Rect.zero;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (base.isEmpty) return;
    final f = frame(base, fills);
    if (f.longestSide <= 0) return;
    final k = (size.shortestSide - 4) / f.longestSide;
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(k);
    canvas.translate(-f.center.dx, -f.center.dy);
    final land = Paint()..color = AppColors.dark ? AppColors.land : Colors.white;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8 / k
      ..strokeJoin = StrokeJoin.round
      ..color = AppColors.groupEdge.withValues(alpha: 0.75);
    for (final r in base) {
      canvas.drawPath(r.path, land);
    }
    for (final v in fills) {
      final p = v.shape.path;
      final photo = v.photo;
      if (photo != null) {
        canvas
          ..save()
          ..clipPath(p);
        final b = v.shape.bounds;
        final s = math.min(photo.width / b.width, photo.height / b.height);
        canvas.drawImageRect(
          photo,
          Rect.fromCenter(center: Offset(photo.width / 2, photo.height / 2), width: b.width * s, height: b.height * s),
          b,
          Paint()..filterQuality = FilterQuality.medium,
        );
        canvas.restore();
        continue;
      }
      canvas.drawPath(p, Paint()..color = v.full ? v.color : Color.lerp(land.color, v.color, 0.45)!);
      // 넓은 도 안의 작은 읍면동도 점처럼은 보이게 테두리를 같은 색으로 두른다.
      if (v.shape.bounds.longestSide * k < 9) {
        canvas.drawPath(
          p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4 / k
            ..color = v.color,
        );
      }
    }
    for (final r in base) {
      canvas.drawPath(r.path, edge);
    }
  }

  @override
  bool shouldRepaint(_MiniPainter old) => old.fills != fills || old.base != base || old.dark != dark;
}
