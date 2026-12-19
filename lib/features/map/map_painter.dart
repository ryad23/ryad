import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'package:material_ui/material_ui.dart';

import 'region_shape.dart';

/// 지도 색.
class MapColors {
  const MapColors({
    required this.land,
    required this.visited,
    required this.border,
    required this.groupBorder,
    required this.selected,
    required this.text,
    required this.textHalo,
    required this.visitedText,
    required this.visitedHalo,
  });

  factory MapColors.of(ColorScheme s) => MapColors(
        land: Color.alphaBlend(s.onSurface.withValues(alpha: 0.07), s.surface),
        visited: s.primary,
        border: s.onSurface.withValues(alpha: 0.28),
        groupBorder: s.onSurface.withValues(alpha: 0.62),
        selected: s.tertiary,
        text: s.onSurface,
        textHalo: s.surface,
        visitedText: s.onPrimary,
        visitedHalo: Color.alphaBlend(Colors.black.withValues(alpha: 0.35), s.primary),
      );

  final Color land;
  final Color visited;
  final Color border;
  final Color groupBorder;
  final Color selected;
  final Color text;
  final Color textHalo;
  final Color visitedText;
  final Color visitedHalo;
}

/// 지도 한 장을 [size] 안에 맞춰 놓는 변환 (지도 좌표 ↔ 위젯 좌표).
class MapFit {
  MapFit(Size size, Size mapSize)
      : scale = (size.width / mapSize.width) < (size.height / mapSize.height)
            ? size.width / mapSize.width
            : size.height / mapSize.height,
        _size = size,
        _mapSize = mapSize;

  final double scale;
  final Size _size;
  final Size _mapSize;

  Offset get offset => Offset(
      (_size.width - _mapSize.width * scale) / 2, (_size.height - _mapSize.height * scale) / 2);

  Offset toMap(Offset local) => (local - offset) / scale;
  Offset toLocal(Offset map) => map * scale + offset;
}

/// 색칠지도를 그린다. 선 두께와 글자 크기는 확대해도 화면에서 같은 크기로 보인다.
class MapPainter extends CustomPainter {
  MapPainter({
    required this.map,
    required this.colors,
    required this.isVisited,
    required this.photoFor,
    required this.zoom,
    this.groups,
    this.selected,
    this.textScale = 1,
    this.fontFamily,
  }) : super(repaint: zoom);

  final RegionMap map;

  /// 굵은 선으로 덧그릴 상위 경계(시군구 지도 위의 시도 경계).
  final RegionMap? groups;
  final MapColors colors;
  final bool Function(String code) isVisited;
  final ui.Image? Function(String code) photoFor;
  final ValueListenable<double> zoom;
  final String? selected;
  final double textScale;
  final String? fontFamily;

  static final _textCache = <String, (TextPainter, TextPainter)>{};

  @override
  void paint(Canvas canvas, Size size) {
    final fit = MapFit(size, map.size);
    final k = fit.scale * zoom.value; // 지도 1단위가 화면에서 몇 px인지
    canvas.save();
    canvas.translate(fit.offset.dx, fit.offset.dy);
    canvas.scale(fit.scale);

    final fill = Paint()..isAntiAlias = true;
    for (final r in map.regions) {
      final photo = photoFor(r.code);
      if (photo != null) {
        _drawPhoto(canvas, r, photo);
        continue;
      }
      fill.color = isVisited(r.code) ? colors.visited : colors.land;
      canvas.drawPath(r.path, fill);
    }

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    line
      ..color = colors.border
      ..strokeWidth = 0.8 / k;
    for (final r in map.regions) {
      canvas.drawPath(r.path, line);
    }
    if (groups != null) {
      line
        ..color = colors.groupBorder
        ..strokeWidth = 1.3 / k;
      for (final g in groups!.regions) {
        canvas.drawPath(g.path, line);
      }
    } else {
      // 시도·나라 지도: 바깥 테두리를 조금 더 진하게
      line
        ..color = colors.groupBorder.withValues(alpha: 0.45)
        ..strokeWidth = 1.0 / k;
      for (final r in map.regions) {
        canvas.drawPath(r.path, line);
      }
    }

    final sel = selected == null ? null : map[selected!];
    if (sel != null) {
      line
        ..color = colors.selected
        ..strokeWidth = 3 / k;
      canvas.drawPath(sel.path, line);
    }

    _drawLabels(canvas, k);
    canvas.restore();
  }

  void _drawPhoto(Canvas canvas, RegionShape r, ui.Image img) {
    // 지역 경계 상자를 덮도록(cover) 맞추고, 지역 모양으로 잘라 낸다.
    final b = r.bounds;
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final s = (b.width / iw) > (b.height / ih) ? b.width / iw : b.height / ih;
    final dst = Rect.fromCenter(center: b.center, width: iw * s, height: ih * s);
    canvas.save();
    canvas.clipPath(r.path);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, iw, ih), dst,
        Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  void _drawLabels(Canvas canvas, double k) {
    final placed = <Rect>[];
    // 많이 축소했을 때(시군구 지도) 시도 이름을 크게 먼저 놓는다.
    final showGroups = groups != null && zoom.value < 2.2;
    if (showGroups) {
      for (final g in groups!.regions) {
        _label(canvas, k, g, placed, size: 13, bold: true, kind: 0, force: true);
      }
      return; // 이때는 시군구 이름을 쓰지 않아 복잡하지 않게 한다
    }
    final ordered = [...map.regions]
      ..sort((a, b) => b.room.compareTo(a.room));
    for (final r in ordered) {
      final kind = photoFor(r.code) != null ? 2 : (isVisited(r.code) ? 1 : 0);
      _label(canvas, k, r, placed, size: 12, bold: kind != 0, kind: kind);
    }
  }

  void _label(Canvas canvas, double k, RegionShape r, List<Rect> placed,
      {required double size, required bool bold, required int kind, bool force = false}) {
    final (fg, halo) = _text(r.name, size * textScale, bold, kind);
    final w = fg.width, h = fg.height;
    // 지역이 화면에서 글자보다 충분히 커야 이름을 쓴다.
    // 이름 위치 둘레 여유(room)가 글자보다 충분히 커야 이름을 쓴다.
    final room = r.room * k;
    if (!force && (room * 4.2 < w || room * 2 < h)) return;
    final c = r.label * k; // 화면 단위 좌표(겹침 검사용)
    final rect = Rect.fromCenter(center: c, width: w + 4, height: h);
    if (placed.any((p) => p.overlaps(rect))) return;
    placed.add(rect);
    canvas.save();
    canvas.translate(r.label.dx, r.label.dy);
    canvas.scale(1 / k);
    final o = Offset(-w / 2, -h / 2);
    halo.paint(canvas, o);
    fg.paint(canvas, o);
    canvas.restore();
  }

  (TextPainter, TextPainter) _text(String s, double size, bool bold, int kind) {
    final fgColor = switch (kind) { 1 => colors.visitedText, 2 => Colors.white, _ => colors.text };
    final haloColor = switch (kind) { 1 => colors.visitedHalo, 2 => Colors.black87, _ => colors.textHalo };
    final key = '$s|$size|$bold|$fontFamily|${fgColor.toARGB32()}|${haloColor.toARGB32()}';
    return _textCache.putIfAbsent(key, () {
      TextPainter make(TextStyle st) =>
          TextPainter(text: TextSpan(text: s, style: st), textDirection: TextDirection.ltr)..layout();
      final base = TextStyle(
          fontFamily: fontFamily,
          fontSize: size, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, height: 1.1);
      return (
        make(base.copyWith(color: fgColor)),
        make(base.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..strokeJoin = StrokeJoin.round
              ..color = haloColor)),
      );
    });
  }

  @override
  bool shouldRepaint(MapPainter old) => true;
}
