import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'region_shape.dart';

/// 지도 색.
class MapColors {
  const MapColors({required this.accent});

  final Color accent;

  Color get land => AppColors.land;
  Color get edge => AppColors.landEdge;
  Color get groupEdge => AppColors.groupEdge;
  Color get selected => AppColors.highlight;
  Color get text => AppColors.ink;
  Color get halo => AppColors.land;

  /// [amount] 0(안 감)~1(다 감) 사이 색. 일부만 간 곳은 옅게 칠한다.
  Color fill(double amount) {
    if (amount <= 0) return land;
    if (amount >= 1) return accent;
    return Color.lerp(land, accent, 0.28 + 0.5 * amount)!;
  }
}

/// 한 지역을 어떻게 칠할지.
class RegionFill {
  const RegionFill({this.amount = 0, this.photo, this.color});

  static const empty = RegionFill();

  /// 0 = 안 감, 0~1 = 일부(아래 지역 일부, 리 일부), 1 = 감.
  final double amount;
  final ui.Image? photo;

  /// 이 지역만 다른 색으로 칠했으면 그 색.
  final Color? color;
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

  Offset get offset => Offset((_size.width - _mapSize.width * scale) / 2, (_size.height - _mapSize.height * scale) / 2);

  Offset toMap(Offset local) => (local - offset) / scale;
  Offset toLocal(Offset map) => map * scale + offset;
}

/// 색칠지도를 그린다. 선 두께와 글자 크기는 확대해도 화면에서 같은 크기로 보인다.
class MapPainter extends CustomPainter {
  MapPainter({
    required this.map,
    required this.colors,
    required this.fillOf,
    required this.zoom,
    this.groups,
    this.detailOf,
    this.selected,
    this.textScale = 1,
    this.fontFamily,
    this.groupLabelZoom = 2.2,
  }) : super(repaint: zoom);

  /// 이 배율보다 작게 보면 위 단계(시도, 나라) 이름을 쓴다.
  final double groupLabelZoom;

  final RegionMap map;

  /// 굵은 선으로 덧그릴 상위 경계(시군구 지도 위의 시도 경계).
  final RegionMap? groups;
  final MapColors colors;
  final RegionFill Function(String code) fillOf;

  /// 읍면동으로 나눠 칠하는 지역이면 그 아래 지도.
  final RegionMap? Function(String code)? detailOf;
  final ValueListenable<double> zoom;
  final RegionShape? selected;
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
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    for (final r in map.regions) {
      _fillRegion(canvas, r, fillOf(r.code), fill);
      _paintDetail(canvas, r, k, fill, edge, 0);
    }

    // 땅 사이 경계는 흰 선으로(종이 지도처럼), 상위 경계는 진하게
    edge
      ..color = colors.edge
      ..strokeWidth = (groups == null ? 1.4 : 0.9) / k;
    for (final r in map.regions) {
      canvas.drawPath(r.path, edge);
    }
    edge
      ..color = colors.groupEdge.withValues(alpha: groups == null ? 0.5 : 0.9)
      ..strokeWidth = 1.1 / k;
    for (final g in (groups ?? map).regions) {
      canvas.drawPath(g.path, edge);
    }

    // 화면에서 몇 픽셀도 안 되는 섬나라, 작은 나라(바티칸, 투발루 등)는 점으로 보여 준다.
    for (final r in (groups ?? map).regions) {
      if (_isTiny(r, k)) {
        final f = fillOf(r.code);
        fill.color = f.photo != null ? colors.accent : (f.color != null && f.amount >= 1 ? f.color! : colors.fill(f.amount));
        canvas.drawCircle(r.bounds.center, 4 / k, fill);
        edge
          ..color = colors.groupEdge
          ..strokeWidth = 1 / k;
        canvas.drawCircle(r.bounds.center, 4 / k, edge);
      }
    }

    final sel = selected;
    if (sel != null) {
      edge
        ..color = colors.edge
        ..strokeWidth = 5 / k;
      canvas.drawPath(sel.path, edge);
      edge
        ..color = colors.selected
        ..strokeWidth = 2.6 / k;
      canvas.drawPath(sel.path, edge);
      if (_isTiny(sel, k)) canvas.drawCircle(sel.bounds.center, 7 / k, edge);
    }

    _drawLabels(canvas, k);
    canvas.restore();
  }

  bool _isTiny(RegionShape r, double k) =>
      (r.bounds.width > r.bounds.height ? r.bounds.width : r.bounds.height) * k < 6;

  void _fillRegion(Canvas canvas, RegionShape r, RegionFill f, Paint fill) {
    if (f.photo != null) {
      _drawPhoto(canvas, r, f.photo!);
      return;
    }
    fill.color = f.color != null && f.amount >= 1 ? f.color! : colors.fill(f.amount);
    canvas.drawPath(r.path, fill);
  }

  void _drawPhoto(Canvas canvas, RegionShape r, ui.Image img) {
    // 지역 경계 상자를 덮도록(cover) 맞추고, 지역 모양으로 잘라 낸다.
    final b = r.bounds;
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final s = (b.width / iw) > (b.height / ih) ? b.width / iw : b.height / ih;
    final dst = Rect.fromCenter(center: b.center, width: iw * s, height: ih * s);
    canvas.save();
    canvas.clipPath(r.path);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, iw, ih), dst, Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  void _drawLabels(Canvas canvas, double k) {
    final placed = <Rect>[];
    // 많이 축소했을 때(시군구 지도) 시도 이름만 크게 쓴다.
    if (groups != null && zoom.value < groupLabelZoom) {
      // 고른 곳과 다녀온 시군구 이름을 먼저, 남는 자리에 시도 이름.
      final sel = selected;
      if (sel != null && map.byCode(sel.code) != null) {
        _label(canvas, k, sel, placed, size: 12, weight: FontWeight.w700, kind: _kind(sel.code), force: true);
      }
      for (final r in [...map.regions]..sort((a, b) => b.room.compareTo(a.room))) {
        if (r.code == sel?.code || _kind(r.code) == 0) continue;
        _label(canvas, k, r, placed, size: 11.5, weight: FontWeight.w600, kind: _kind(r.code));
      }
      for (final g in groups!.regions) {
        _label(canvas, k, g, placed, size: 13, weight: FontWeight.w700, kind: 0);
      }
      return;
    }
    // 나눠 칠하는 곳은 읍면동 이름을 먼저(자리가 날 때만)
    for (final r in map.regions) {
      if (detailOf?.call(r.code) == null) continue;
      for (final e in _leaves(r).toList()..sort((a, b) => b.room.compareTo(a.room))) {
        _label(canvas, k, e, placed, size: 11, weight: FontWeight.w500, kind: _kind(e.code));
      }
    }
    for (final r in [...map.regions]..sort((a, b) => b.room.compareTo(a.room))) {
      if (detailOf?.call(r.code) != null) continue; // 읍면동 이름을 대신 쓴다
      _label(canvas, k, r, placed, size: 12.5, weight: FontWeight.w600, kind: _kind(r.code));
    }
  }

  /// 나눠 칠하는 지역 안쪽을 그린다. 안쪽 지역도 나눴으면 한 단계 더 들어간다.
  void _paintDetail(Canvas canvas, RegionShape r, double k, Paint fill, Paint edge, int depth) {
    final detail = depth < 3 ? detailOf?.call(r.code) : null;
    if (detail == null) return;
    canvas.save();
    canvas.clipPath(r.path);
    for (final e in detail.regions) {
      final f = fillOf(e.code);
      if (f.photo != null || f.amount > 0) _fillRegion(canvas, e, f, fill);
      _paintDetail(canvas, e, k, fill, edge, depth + 1);
    }
    edge
      ..strokeWidth = (depth == 0 ? 0.6 : 0.45) / k
      ..color = colors.edge.withValues(alpha: 0.9);
    for (final e in detail.regions) {
      canvas.drawPath(e.path, edge);
    }
    canvas.restore();
  }

  /// 이름을 붙일 가장 안쪽 지역들.
  Iterable<RegionShape> _leaves(RegionShape r, [int depth = 0]) sync* {
    final d = depth < 3 ? detailOf?.call(r.code) : null;
    if (d == null) {
      yield r;
      return;
    }
    for (final e in d.regions) {
      yield* _leaves(e, depth + 1);
    }
  }

  int _kind(String code) {
    final f = fillOf(code);
    return f.photo != null ? 2 : (f.amount >= 1 ? 1 : 0);
  }

  void _label(
    Canvas canvas,
    double k,
    RegionShape r,
    List<Rect> placed, {
    required double size,
    required FontWeight weight,
    required int kind,
    bool force = false,
  }) {
    final (fg, halo) = _text(r.name, size * textScale, weight, kind);
    final w = fg.width, h = fg.height;
    // 이름 위치 둘레 여유(room)가 글자보다 충분히 커야 이름을 쓴다.
    final room = r.room * k;
    if (!force && (room * 4.2 < w || room * 2 < h)) return;
    final c = r.label * k; // 화면 단위 좌표(겹침 검사용)
    final rect = Rect.fromCenter(center: c, width: w + 6, height: h + 2);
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

  (TextPainter, TextPainter) _text(String s, double size, FontWeight weight, int kind) {
    // 색칠한 곳은 밝은 색이 많아 흰 글자가 묻힌다. 짙은 글자에 흰 테두리를 쓴다(사진 위만 흰 글자).
    final fgColor = kind == 2 ? Colors.white : (kind == 1 ? const Color(0xFF121212) : colors.text);
    final haloColor = switch (kind) {
      0 => colors.halo,
      1 => Colors.white.withValues(alpha: 0.9),
      _ => Colors.black.withValues(alpha: 0.75),
    };
    final key = '$s|$size|${weight.value}|$fontFamily|${fgColor.toARGB32()}|${haloColor.toARGB32()}';
    if (_textCache.length > 3000) _textCache.clear(); // 글자 배율이 바뀌어도 끝없이 늘지 않게
    return _textCache.putIfAbsent(key, () {
      TextPainter make(TextStyle st) => TextPainter(
        text: TextSpan(text: s, style: st),
        textDirection: TextDirection.ltr,
      )..layout();
      final base = TextStyle(
        fontFamily: fontFamily,
        fontSize: size,
        fontWeight: weight,
        height: 1.1,
        letterSpacing: -0.2,
      );
      return (
        make(base.copyWith(color: fgColor)),
        make(
          base.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3.2
              ..strokeJoin = StrokeJoin.round
              ..color = haloColor,
          ),
        ),
      );
    });
  }

  @override
  bool shouldRepaint(MapPainter old) => true;
}
