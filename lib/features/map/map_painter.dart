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
  Color get selectedHalo => AppColors.card; // 고른 테두리 바깥 밝은 선, 이름표 글자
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

/// 지금 화면에 보이는 지도 범위. 범위를 벗어나거나 배율이 바뀔 때만 알려서 다시 그리게 한다.
class MapView extends ChangeNotifier {
  Rect? rect;
  double zoom = 0;

  /// [visible]: 화면에 보이는 범위(지도 좌표). 둘레에 여유를 두어 조금 움직일 때는 다시 그리지 않는다.
  void update(Rect visible, double z) {
    final r = rect;
    if (z == zoom && r != null && r.contains(visible.topLeft) && r.contains(visible.bottomRight)) return;
    zoom = z;
    rect = visible.inflate((visible.width > visible.height ? visible.width : visible.height) * 0.35);
    notifyListeners();
  }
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
    this.me,
    this.selectedNote,
    this.textScale = 1,
    this.fontFamily,
    this.groupLabelZoom = 2.2,
    this.adaptiveGroupLabels = false,
    this.wrapX = false,
    this.view,
    this.landmarks = const [],
    this.only = const {},
  }) : super(repaint: view ?? zoom);

  /// 이 나라만 그린다(코드). 다른 땅은 바다에 가까운 옅은 색으로만 깐다. null이면 모두 그린다.
  final Set<String> only;

  /// 너무 작아 이름이 안 나오는 섬에 늘 적을 이름(지도 좌표, 이름).
  final List<(Offset, String)> landmarks;

  /// true면 좌우로 끝없이 이어 그린다(세계지도). 보이는 범위에 걸치는 만큼 지도를 옆으로 되풀이한다.
  final bool wrapX;

  /// true면 위 단계(나라)마다 따로 정한다: 화면에서 작게 보이는 나라는 나라 이름을, 크게 확대한 나라는 그 안 지역 이름을 쓴다.
  final bool adaptiveGroupLabels;

  /// 지금 그려야 하는 지도 범위(지도 좌표). 이 밖의 지역은 그리지 않는다. null이면 모두 그린다.
  final MapView? view;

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

  /// 현재 위치(지도 좌표)와 오차 반지름(지도 좌표). 모르거나 꺼 두었으면 null.
  final (Offset, double)? me;
  static const meColor = Color(0xFF1A6FE0);

  /// 고른 곳 이름표 뒤에 붙일 짧은 수(일부만 다녀온 곳의 '2/17').
  final String? selectedNote;
  final double textScale;
  final String? fontFamily;

  static final _textCache = <String, (TextPainter, TextPainter)>{};

  // 한 번 그리는 동안 같은 지역의 칠하기 정보와 안쪽 지도를 다시 묻지 않게 담아 둔다.
  final _fills = <String, RegionFill>{};
  final _details = <String, RegionMap?>{};
  Rect? _visible;
  Size _screen = Size.zero;

  RegionFill _f(String code) => _fills.putIfAbsent(code, () => fillOf(code));
  RegionMap? _d(String code) => detailOf == null ? null : _details.putIfAbsent(code, () => detailOf!(code));
  bool _inView(RegionShape r) => _visible == null || _visible!.overlaps(r.bounds);
  bool _shown(RegionShape r) => _inView(r) && inCountry(only, r.code);

  /// [code]가 고른 나라들 [countries] 가운데 하나이거나 그 안의 지역인지. 비어 있으면 늘 참.
  static bool inCountry(Set<String> countries, String code) {
    if (countries.isEmpty) return true;
    final i = code.indexOf('-');
    return countries.contains(i < 0 ? code : code.substring(0, i));
  }

  static double _side(Rect b) => b.width > b.height ? b.width : b.height;

  @override
  void paint(Canvas canvas, Size size) {
    final fit = MapFit(size, map.size);
    final k = fit.scale * zoom.value; // 지도 1단위가 화면에서 몇 px인지
    _fills.clear();
    _details.clear();
    _visible = view?.rect;
    _screen = size;
    canvas.save();
    canvas.translate(fit.offset.dx, fit.offset.dy);
    canvas.scale(fit.scale);
    final vis = _visible;
    if (!wrapX || vis == null) {
      _paintOnce(canvas, k);
      _paintLandmarks(canvas, k);
    } else {
      final w = map.size.width;
      for (var n = (vis.left / w).floor(); n * w < vis.right; n++) {
        canvas.save();
        canvas.translate(n * w, 0);
        _visible = vis.shift(Offset(-n * w, 0));
        _paintOnce(canvas, k);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  double _k = 1;

  void _paintLandmarks(Canvas canvas, double k) {
    for (final (p, name) in landmarks) {
      if (_visible != null && !_visible!.inflate(40 / k).contains(p)) continue;
      final (fg, halo) = _text(name, 11.5 * textScale, FontWeight.w600, 0);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.scale(1 / k);
      // 섬 바로 위에 쓴다(확대하면 섬이 커지므로 섬 크기만큼 더 띄운다).
      final o = Offset(-fg.width / 2, -fg.height - 4 - 0.5 * k);
      halo.paint(canvas, o);
      fg.paint(canvas, o);
      canvas.restore();
    }
  }

  void _paintOnce(Canvas canvas, double k) {
    _k = k;
    final fill = Paint()..isAntiAlias = true;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // 바탕 땅은 위 단계(시도, 나라) 모양으로 한 번에 칠하고, 칠한 지역만 따로 칠한다.
    final g = groups;
    if (only.isNotEmpty) {
      fill.color = Color.lerp(AppColors.sea, colors.land, 0.4)!;
      for (final r in (g ?? map).regions) {
        if (_inView(r) && !_shown(r)) canvas.drawPath(r.path, fill);
      }
    }
    if (g != null) {
      fill.color = colors.land;
      for (final r in g.regions) {
        if (_shown(r)) canvas.drawPath(r.path, fill);
      }
    }
    for (final r in map.regions) {
      if (!_shown(r)) continue;
      final f = _f(r.code);
      if (g == null || f.photo != null || f.amount > 0) _fillRegion(canvas, r, f, fill);
      _paintDetail(canvas, r, k, fill, edge, 0);
    }

    // 땅 사이 경계는 흰 선으로(종이 지도처럼), 상위 경계는 진하게.
    // 화면에서 아주 작은 지역의 안쪽 선은 생략한다(멀리서 보면 선만 빽빽해진다).
    edge
      ..color = colors.edge
      ..strokeWidth = (g == null ? 1.4 : 0.9) / k;
    for (final r in map.regions) {
      if (!_shown(r) || (g != null && _side(r.bounds) * k < 14)) continue;
      canvas.drawPath(r.path, edge);
    }
    edge
      ..color = colors.groupEdge.withValues(alpha: g == null ? 0.5 : 0.9)
      ..strokeWidth = 1.1 / k;
    for (final r in (g ?? map).regions) {
      if (_shown(r)) canvas.drawPath(r.path, edge);
    }

    // 화면에서 몇 픽셀도 안 되는 섬나라, 작은 나라(바티칸, 투발루 등)는 칠했을 때만 점으로 보여 준다.
    // (안 칠한 곳까지 동그라미를 그리면 바다가 점투성이가 된다. 확대하거나 찾기로 고를 수 있다.)
    for (final r in (g ?? map).regions) {
      if (_shown(r) && _isTiny(r, k)) {
        final f = _f(r.code);
        if (f.photo == null && f.amount <= 0) continue;
        fill.color = f.photo != null
            ? colors.accent
            : (f.color != null && f.amount >= 1 ? f.color! : colors.fill(f.amount));
        canvas.drawCircle(r.bounds.center, 4 / k, fill);
        edge
          ..color = colors.groupEdge
          ..strokeWidth = 1 / k;
        canvas.drawCircle(r.bounds.center, 4 / k, edge);
      }
    }

    final sel = selected;
    if (sel != null) {
      // 밝은 선 위에 짙은 선을 겹쳐, 어떤 색 위에서도 고른 곳 테두리가 또렷하다.
      edge
        ..color = colors.selectedHalo
        ..strokeWidth = 6 / k;
      canvas.drawPath(sel.path, edge);
      edge
        ..color = colors.selected
        ..strokeWidth = 2.6 / k;
      canvas.drawPath(sel.path, edge);
      if (_isTiny(sel, k)) canvas.drawCircle(sel.bounds.center, 7 / k, edge);
    }

    _drawLabels(canvas, k);
    _drawMe(canvas, k);
  }

  /// 현재 위치: 흰 테두리를 두른 파란 점과 옅은 오차 원.
  void _drawMe(Canvas canvas, double k) {
    final m = me;
    if (m == null) return;
    final (p, r) = m;
    if (_visible != null && !_visible!.inflate(r + 12 / k).contains(p)) return;
    final paint = Paint()..isAntiAlias = true;
    if (r * k > 12) canvas.drawCircle(p, r, paint..color = meColor.withValues(alpha: 0.16));
    canvas.drawCircle(p, 10 / k, paint..color = const Color(0x40000000));
    canvas.drawCircle(p, 9 / k, paint..color = Colors.white);
    canvas.drawCircle(p, 6.5 / k, paint..color = meColor);
  }

  bool _isTiny(RegionShape r, double k) =>
      (r.bounds.width > r.bounds.height ? r.bounds.width : r.bounds.height) * k < 6;

  void _fillRegion(Canvas canvas, RegionShape r, RegionFill f, Paint fill) {
    if (f.photo != null) {
      _drawPhoto(canvas, r, f.photo!);
      return;
    }
    if (f.amount >= 1) {
      fill.color = f.color ?? colors.accent;
      canvas.drawPath(r.path, fill);
      return;
    }
    if (f.amount <= 0) {
      // 안 간 곳(바탕 땅을 따로 깔지 않는 나라 탭): 빈 땅 색만
      fill.color = colors.land;
      canvas.drawPath(r.path, fill);
      return;
    }
    // 안쪽만 다녀온 곳: 옅은 색에 안쪽 테두리. 무늬가 없어 확대, 축소할 때 흔들리지 않고,
    // 직접 칠한 곳(꽉 찬 색)과도 한눈에 구별된다.
    final c = f.color ?? colors.accent;
    fill.color = Color.lerp(colors.land, c, 0.3)!;
    canvas.drawPath(r.path, fill);
    if (_isTiny(r, _k)) return;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..color = c
      ..strokeWidth =
          4 /
          _k // 경계 밖 절반은 잘려 화면에서 2픽셀 안쪽 테두리
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.save();
    canvas.clipPath(r.path);
    canvas.drawPath(r.path, edge);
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
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, iw, ih), dst, Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  // 이름을 붙일 순서(둘레 여유가 큰 곳 먼저). 지도마다 한 번만 정렬한다.
  static final _order = Expando<List<RegionShape>>();
  static List<RegionShape> _byRoom(RegionMap m) =>
      _order[m] ??= ([...m.regions]..sort((a, b) => b.room.compareTo(a.room)));

  void _drawLabels(Canvas canvas, double k) {
    final placed = <Rect>[];
    final gs = groups;
    if (gs != null && adaptiveGroupLabels) {
      _drawAdaptiveLabels(canvas, k, gs, placed);
      return;
    }
    // 많이 축소했을 때(시군구 지도) 시도 이름만 크게 쓴다.
    if (groups != null && zoom.value < groupLabelZoom) {
      // 고른 곳과 다녀온 시군구 이름을 먼저, 남는 자리에 시도 이름.
      final sel = selected;
      if (sel != null && map.byCode(sel.code) != null) {
        _label(canvas, k, sel, placed, size: 12, weight: FontWeight.w700, kind: _kind(sel.code), force: true);
      }
      for (final r in _byRoom(map)) {
        if (r.code == sel?.code || !_shown(r) || _kind(r.code) == 0) continue;
        _label(canvas, k, r, placed, size: 11.5, weight: FontWeight.w600, kind: _kind(r.code));
      }
      for (final g in _byRoom(groups!)) {
        if (_shown(g)) _label(canvas, k, g, placed, size: 13, weight: FontWeight.w700, kind: 0);
      }
      return;
    }
    // 고른 곳 이름표를 먼저 둔다.
    final picked = selected;
    if (picked != null) {
      _label(canvas, k, picked, placed, size: 12.5, weight: FontWeight.w700, kind: _kind(picked.code), force: true);
    }
    // 나눠 칠하는 곳은 읍면동 이름을 먼저(자리가 날 때만)
    for (final r in map.regions) {
      if (!_shown(r) || _d(r.code) == null) continue;
      for (final e in _leaves(r).toList()..sort((a, b) => b.room.compareTo(a.room))) {
        if (_shown(e) && e.code != picked?.code) {
          _label(canvas, k, e, placed, size: 11.5, weight: FontWeight.w500, kind: _kind(e.code));
        }
      }
    }
    for (final r in _byRoom(map)) {
      if (!_shown(r) || _d(r.code) != null || r.code == picked?.code) continue; // 읍면동 이름을 대신 쓴다
      _label(canvas, k, r, placed, size: 12.5, weight: FontWeight.w600, kind: _kind(r.code));
    }
  }

  /// 나라가 화면 짧은 변의 [_bigFactor]배보다 작게 보이면 나라 이름을, 그보다 크면 그 안의 지역 이름을 쓴다.
  static const _bigFactor = 0.9;

  void _drawAdaptiveLabels(Canvas canvas, double k, RegionMap gs, List<Rect> placed) {
    final limit = _screen.shortestSide * _bigFactor;
    bool big(String group) {
      if (only.length == 1) return true; // 한 나라만 볼 때는 늘 그 안 지역 이름
      final g = gs.byCode(group);
      return g != null && _side(g.bounds) * k > limit;
    }

    final sel = selected;
    if (sel != null) {
      _label(canvas, k, sel, placed, size: 12.5, weight: FontWeight.w700, kind: _kind(sel.code), force: true);
    }
    // 작게 보이는 나라: 나라 이름(넓은 나라 먼저). 자리가 모자라면 조금 작은 글자로 한 번 더.
    for (final g in _byRoom(gs)) {
      if (!_shown(g) || big(g.code) || g.code == sel?.code || (sel != null && sel.group == g.code)) continue;
      final kind = _kind(g.code);
      if (!_label(canvas, k, g, placed, size: 12.5, weight: FontWeight.w700, kind: kind, loose: true)) {
        _label(canvas, k, g, placed, size: 11, weight: FontWeight.w600, kind: kind, loose: true);
      }
    }
    // 크게 확대한 나라: 그 안 지역 이름(더 나눠 보이는 곳은 안쪽 이름)
    for (final r in map.regions) {
      if (!_shown(r) || r.code == sel?.code || !big(r.group ?? r.code) || _d(r.code) == null) continue;
      for (final e in _leaves(r).toList()..sort((a, b) => b.room.compareTo(a.room))) {
        if (_shown(e) && e.code != sel?.code) {
          _label(canvas, k, e, placed, size: 11.5, weight: FontWeight.w500, kind: _kind(e.code));
        }
      }
    }
    for (final r in _byRoom(map)) {
      if (!_shown(r) || r.code == sel?.code || !big(r.group ?? r.code) || _d(r.code) != null) continue;
      _label(canvas, k, r, placed, size: 12, weight: FontWeight.w600, kind: _kind(r.code));
    }
  }

  /// 나눠 칠하는 지역 안쪽을 그린다. 안쪽 지역도 나눴으면 한 단계 더 들어간다.
  void _paintDetail(Canvas canvas, RegionShape r, double k, Paint fill, Paint edge, int depth) {
    final detail = depth < 3 ? _d(r.code) : null;
    if (detail == null) return;
    // 안쪽 경계는 바깥 경계와 같은 자료에서 만들어 딱 맞으므로 잘라 내기(clip) 없이 그린다.
    for (final e in detail.regions) {
      if (!_shown(e)) continue;
      final f = _f(e.code);
      if (f.photo != null || f.amount > 0) _fillRegion(canvas, e, f, fill);
      _paintDetail(canvas, e, k, fill, edge, depth + 1);
    }
    edge
      ..strokeWidth = (depth == 0 ? 0.6 : 0.45) / k
      ..color = colors.edge.withValues(alpha: 0.9);
    for (final e in detail.regions) {
      if (_shown(e) && _side(e.bounds) * k >= 4) canvas.drawPath(e.path, edge);
    }
  }

  /// 이름을 붙일 가장 안쪽 지역들.
  Iterable<RegionShape> _leaves(RegionShape r, [int depth = 0]) sync* {
    final d = depth < 3 ? _d(r.code) : null;
    if (d == null) {
      yield r;
      return;
    }
    for (final e in d.regions) {
      yield* _leaves(e, depth + 1);
    }
  }

  int _kind(String code) {
    final f = _f(code);
    return f.photo != null ? 2 : (f.amount >= 1 ? 1 : 0);
  }

  /// 이름을 썼으면 true. [loose]면 둘레 여유 대신 지역 전체 크기로 판단한다(가늘고 긴 나라 이름도 쓰도록).
  bool _label(
    Canvas canvas,
    double k,
    RegionShape r,
    List<Rect> placed, {
    required double size,
    required FontWeight weight,
    required int kind,
    bool force = false,
    bool loose = false,
  }) {
    final room = r.room * k;
    final side = _side(r.bounds) * k;
    // 넓은 바다에 점점이 흩어진 섬(세인트헬레나)은 이름이 앉을 땅이 없으므로 확대했을 때만 쓴다.
    if (loose && room < 1.2) return false;
    // 글자 두 자도 못 들어갈 만큼 좁으면 글자 크기를 재지 않고 넘어간다.
    if (!force && (loose ? side < size * textScale * 2 : room * 4.2 < size * textScale * 2)) return false;
    // 고른 곳 이름은 짙은 이름표에 밝은 글자로 써서 어떤 색 위에서도 바로 보이게 한다.
    final boxed = force;
    final note = boxed && selectedNote != null && r.code == selected?.code ? '  $selectedNote' : '';
    final (fg, halo) = _text('${r.name}$note', size * textScale, weight, boxed ? 3 : kind);
    final w = fg.width, h = fg.height;
    // 이름 위치 둘레 여유(room)가 글자보다 충분히 커야 이름을 쓴다.
    if (!force && !loose && (room * 4.2 < w || room * 2 < h)) return false;
    if (!force && loose && side < w * 0.9 && room * 4.2 < w) return false;
    final c = r.label * k; // 화면 단위 좌표(겹침 검사용)
    final rect = Rect.fromCenter(center: c, width: w + (boxed ? 18 : 6), height: h + (boxed ? 10 : 2));
    if (placed.any((p) => p.overlaps(rect))) return false;
    placed.add(rect);
    canvas.save();
    canvas.translate(r.label.dx, r.label.dy);
    canvas.scale(1 / k);
    final o = Offset(-w / 2, -h / 2);
    if (boxed) {
      final box = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w + 14, height: h + 8),
        const Radius.circular(4),
      );
      canvas.drawRRect(box.inflate(1.5), Paint()..color = colors.selectedHalo);
      canvas.drawRRect(box, Paint()..color = colors.selected);
    } else {
      halo.paint(canvas, o);
    }
    fg.paint(canvas, o);
    canvas.restore();
    return true;
  }

  (TextPainter, TextPainter) _text(String s, double size, FontWeight weight, int kind) {
    // 색칠한 곳은 밝은 색이 많아 흰 글자가 묻힌다. 짙은 글자에 흰 테두리를 쓴다(사진 위만 흰 글자).
    final fgColor = kind == 3
        ? colors.selectedHalo
        : kind == 2
        ? Colors.white
        : (kind == 1 ? const Color(0xFF121212) : colors.text);
    final haloColor = switch (kind) {
      0 => colors.halo,
      3 => Colors.transparent,
      1 => Colors.white.withValues(alpha: 0.9),
      _ => Colors.black.withValues(alpha: 0.75),
    };
    final key = '$s|$size|${weight.value}|$fontFamily|${fgColor.toARGB32()}|${haloColor.toARGB32()}';
    if (_textCache.length > 1500) _textCache.clear(); // 글자 배율이 바뀌어도 끝없이 늘지 않게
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

  /// 메모리가 모자랄 때 그려 둔 글자를 내려놓는다.
  static void trimMemory() => _textCache.clear();

  @override
  bool shouldRepaint(MapPainter old) => true;
}
