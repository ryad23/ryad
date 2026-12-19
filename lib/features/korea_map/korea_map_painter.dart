import 'package:material_ui/material_ui.dart';

import 'region_shape.dart';

class KoreaMapPainter extends CustomPainter {
  KoreaMapPainter({
    required this.map,
    required this.visited,
    required this.visitedColor,
    required this.emptyColor,
    required this.borderColor,
    this.selected,
  });

  final RegionMap map;
  final Set<String> visited;
  final Color visitedColor;
  final Color emptyColor;
  final Color borderColor;
  final String? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final s = (size.width / map.size.width).clamp(0.0, size.height / map.size.height);
    canvas.save();
    canvas.translate((size.width - map.size.width * s) / 2, (size.height - map.size.height * s) / 2);
    canvas.scale(s);
    final fill = Paint()..style = PaintingStyle.fill;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeJoin = StrokeJoin.round
      ..color = borderColor;
    for (final r in map.regions) {
      fill.color = visited.contains(r.code) ? visitedColor : emptyColor;
      canvas.drawPath(r.path, fill);
      canvas.drawPath(r.path, stroke);
    }
    if (selected != null) {
      final sel = map.regions.where((r) => r.code == selected);
      final hl = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = borderColor;
      for (final r in sel) {
        canvas.drawPath(r.path, hl);
      }
    }
    canvas.restore();
  }

  /// 위젯 좌표 → 지도 좌표 (paint와 같은 변환의 역).
  static Offset toMap(Offset local, Size size, RegionMap map) {
    final s = (size.width / map.size.width).clamp(0.0, size.height / map.size.height);
    final dx = (size.width - map.size.width * s) / 2;
    final dy = (size.height - map.size.height * s) / 2;
    return Offset((local.dx - dx) / s, (local.dy - dy) / s);
  }

  @override
  bool shouldRepaint(KoreaMapPainter old) =>
      old.map != map ||
      old.selected != selected ||
      old.visitedColor != visitedColor ||
      !_sameSet(old.visited, visited);

  static bool _sameSet(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);
}
