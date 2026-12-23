import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/location/my_location.dart';
import '../../core/nav/back_guard.dart';
import '../../core/storage/map_prefs.dart';
import '../../core/storage/photo_store.dart';
import '../../core/storage/visit_note.dart';
import '../../core/storage/visit_store.dart';
import '../../core/text/exif_date.dart';
import '../../core/text/korean.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/square_switch.dart';
import '../guide/tour.dart';
import 'color_sheet.dart';
import 'country_sheet.dart';
import 'map_painter.dart';
import 'mini_map.dart';
import 'note_sheet.dart';
import 'photo_gallery.dart';
import 'region_shape.dart';
import 'ri_index.dart';
import 'share_image.dart';

/// 지도 한 단계(시도, 시군구, 나라).
class MapLayer {
  const MapLayer({
    required this.label,
    required this.asset,
    required this.unit,
    this.groupAsset,
    this.detailAssetDir,
    this.detailUnit = '읍면동',
    this.detailHint = '',
    this.autoDetail = false,
    this.autoDetailPx = 120,
    this.countGroups = false,
    this.maxZoom = 24,
    this.groupLabelZoom = 2.2,
    this.adaptiveGroupLabels = false,
    this.wrapX = false,
    this.level = 0,
    this.detailAlways = false,
    this.detailCodesAsset,
    this.countPrefix,
    this.showBack = true,
  });

  /// 이 탭이 칠하는 단계(0부터). 찾기에서 고른 곳에 맞는 탭을 고를 때 쓴다.
  final int level;

  /// 확대하지 않아도 처음부터 안쪽 지역을 보인다(국내 읍면동 탭, 해외 지역 탭).
  final bool detailAlways;

  /// 안쪽으로 나눌 지역 코드 목록 자산(JSON 배열). 없으면 목록(index.json)에 있는 모든 지역.
  final String? detailCodesAsset;

  /// 진행률을 이 글자로 시작하는 코드(국내 'H' 읍면동, 'L' 리)로 센다.
  final String? countPrefix;

  /// 아래 판에 '<위 지역> 전체 보기' 버튼을 둔다.
  final bool showBack;

  /// 전환 버튼에 쓰는 이름.
  final String label;
  final String asset;

  /// 진행률 옆에 쓰는 단위(예: "시군구").
  final String unit;

  /// 굵은 선으로 덧그릴 상위 경계 자산.
  final String? groupAsset;

  /// 지역마다 읍면동으로 나눠 칠할 수 있으면, 그 자산 폴더(파일 이름은 지역 코드).
  final String? detailAssetDir;

  /// 나눈 지역을 부르는 이름(예: "읍면동", "지역").
  final String detailUnit;

  /// "나눠 칠하기" 스위치 아래 설명.
  final String detailHint;

  /// 스위치 없이, 확대해서 지역이 화면에 크게 보이면 저절로 안쪽 지역까지 보여 준다(해외).
  /// 이때 진행률은 위 단계(나라) 수로 센다.
  final bool autoDetail;

  /// 지역이 화면에서 이만큼(px) 커지면 안쪽 지역을 보여 준다.
  final double autoDetailPx;

  /// 위 단계(나라)를 한 곳으로 센다. 진행률은 나라 수로, 지역에서 나라 전체 보기로 갈 수 있다(해외).
  final bool countGroups;

  /// 가장 크게 확대할 수 있는 배율.
  final double maxZoom;

  /// 이 배율보다 작게 보면 위 단계(시도, 나라) 이름을 쓴다.
  final double groupLabelZoom;

  /// 나라마다 화면 크기에 따라 나라 이름 또는 그 안 지역 이름을 쓴다(해외).
  final bool adaptiveGroupLabels;

  /// 좌우로 끝없이 이어지는 지도(세계지도)
  final bool wrapX;
}

/// 색칠지도 화면.
///
/// 지역을 누르면 고르고, 아래 판에서 칠하거나 사진을 넣는다. 사진은 그 지역 모양대로 채워진다.
/// 시군구는 "읍면동으로 나눠 칠하기"를 켜면 그 안을 따로 칠할 수 있고,
/// 읍면은 리 목록에서 다녀온 리를 고르면 고른 만큼 옅게 칠해진다.
class ColoringMapPage extends StatefulWidget {
  const ColoringMapPage({
    super.key,
    required this.title,
    required this.scope,
    required this.layers,
    required this.store,
    this.initialLayer = 0,
    this.photos,
    this.prefs,
    this.pickImage,
  });

  final String title;
  final RegionScope scope;
  final List<MapLayer> layers;
  final int initialLayer;
  final VisitStore store;

  /// 테스트용. 비우면 앱 전체의 것을 쓴다.
  final PhotoStore? photos;
  final MapPrefs? prefs;

  /// 테스트용 사진 고르기. 비우면 기기 사진 선택 화면을 연다.
  final Future<File?> Function()? pickImage;

  @override
  State<ColoringMapPage> createState() => _ColoringMapPageState();
}

typedef _Touched = ({Set<String> sido, Set<String> sgg, Map<String, int> riPerEmd, Set<String> complete});

class _ColoringMapPageState extends State<ColoringMapPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver
    implements TourPage {
  final _transform = TransformationController();
  final _viewerKey = GlobalKey();
  final _shotKey = GlobalKey();
  final _zoom = ValueNotifier<double>(1);

  /// 화면에 보이는 지도 범위. 그리기는 이 범위 안만 한다.
  final _view = MapView();
  late int _layer = widget.initialLayer;
  RegionShape? _selected;

  /// 안 칠한 곳에서 고른 색(칠하기를 눌러야 저장된다): (지역 코드, 색 번호).
  (String, int)? _pending;

  /// 지역 창에 펼쳐 둔 색 조합(지역 코드, 조합 번호). 색은 점을 눌러야 바뀐다.
  (String, int)? _openSet;
  PhotoStore? _photos;
  RiIndex? _ri;
  final _maps = <String, RegionMap>{};

  /// 나눠 칠할 수 있는 지역 코드 목록(자산 폴더의 index.json). 없으면 모든 지역.
  Map<String, int>? _detailIndex;
  final _indexTried = <String>{};
  final _detailCodes = <String, Set<String>>{};

  /// 탭과 상관없이 안쪽 지도가 있는 곳과 그 수(하위 지역 보기 버튼에 쓴다).
  Map<String, int>? _subIndex;

  /// 해외: 나라 안 지역 지도(나라 탭에서 지역 수를 셀 때).
  RegionMap? _subMaps;

  /// 지도 칸 크기(그리는 중에 알게 된다).
  Size? _viewSize;
  bool _clamping = false;
  bool _placed = false;
  late final _fly = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  Matrix4Tween? _flyTween;
  bool _byFly = false;
  final _panelKey = GlobalKey();

  /// 지도 위에 떠 있는 찾기 칸과 단계 탭이 차지하는 높이(넉넉히).
  static const _headerRoom = 180.0;

  MapPrefs get _prefs => widget.prefs ?? MapPrefs.current;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _transform.addListener(_onTransform);
    _loadNames();
    _fly.addListener(() {
      final t = _flyTween;
      if (t == null) return;
      _byFly = true;
      _transform.value = t.transform(Curves.easeInOutCubic.transform(_fly.value));
      _byFly = false;
    });
    _photos = widget.photos;
    if (_photos == null) {
      PhotoStore.instance()
          .then((p) {
            if (mounted) setState(() => _photos = p);
          })
          .catchError((Object _) {}); // 사진 저장소를 못 열면 색칠만 쓴다
    }
    if (widget.scope == RegionScope.korea) {
      RiIndex.load().then((r) {
        if (mounted) setState(() => _ri = r);
      });
    }
    _prefs.addListener(_onPrefs);
    Tour.instance.pages[widget.scope] = this;
    Tour.instance.addListener(_onTour);
    _me.addListener(_onMe);
    BackGuard.register(widget.scope.index, _onBack);
    _loadLayer();
    _loadSubIndex();
  }

  Future<void> _loadSubIndex() async {
    final dir = widget.layers.map((l) => l.detailAssetDir).whereType<String>().firstOrNull;
    try {
      if (dir != null) {
        final raw = await rootBundle.loadString('$dir/index.json');
        final m = (jsonDecode(raw) as Map<String, dynamic>).cast<String, int>();
        if (mounted) setState(() => _subIndex = m);
      }
      if (widget.scope == RegionScope.world && widget.layers.length > 1) {
        final m = await RegionMap.loadAsset(widget.layers[1].asset);
        if (mounted) setState(() => _subMaps = m);
      }
    } catch (_) {}
  }

  /// 뒤로가기: 아래 창이 열려 있으면 닫는다.
  bool _onBack() {
    if (_selected == null || !mounted) return false;
    setState(() => _selected = null);
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    BackGuard.unregister(widget.scope.index, _onBack);
    _prefs.removeListener(_onPrefs);
    Tour.instance.removeListener(_onTour);
    _me.removeListener(_onMe);
    _me.setViewer(this, false);
    if (Tour.instance.pages[widget.scope] == this) Tour.instance.pages.remove(widget.scope);
    _fly.dispose();
    _transform.dispose();
    _zoom.dispose();
    _view.dispose();
    super.dispose();
  }

  /// 휴대폰 메모리가 모자라면 화면 밖 안쪽 지도와 큰 사진을 내려놓는다. 다시 보면 자산에서 읽는다.
  @override
  void didHaveMemoryPressure() {
    final sel = _selected?.code;
    final dirs = widget.layers.map((l) => l.detailAssetDir).whereType<String>().toSet();
    bool drop(String asset) {
      final dir = dirs.where((d) => asset.startsWith('$d/')).firstOrNull;
      if (dir == null) return false;
      final code = asset.substring(dir.length + 1, asset.length - '.json'.length);
      if (sel != null && (_maps[asset]?.byCode(sel) != null || sel == code)) return false;
      final r = _shapeOf(code);
      return r == null || !_shown(r.bounds);
    }

    final gone = _maps.keys.where(drop).toSet();
    _maps.removeWhere((a, _) => gone.contains(a));
    for (final a in gone) {
      _detailPending.remove(a.split('/').last.replaceAll('.json', ''));
    }
    RegionMap.evict((a) => dirs.any((d) => a.startsWith('$d/')) && !_maps.containsKey(a));
    _photos?.trimMemory();
    MapPainter.trimMemory();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 앱을 안 보는 동안에는 위치를 받지 않는다.
    if (state == AppLifecycleState.resumed) _me.setFront(true);
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) _me.setFront(false);
  }

  final _me = MyLocation.instance;

  /// 이 지도가 지금 화면에 보이는지(다른 하단 탭을 보면 false).
  bool _visible = false;

  /// 움직이는 대로 지도를 옮기는 중. 손으로 지도를 밀면 멈추고, GPS 버튼을 다시 누르면 이어진다.
  bool _follow = false;

  /// GPS가 고른 지역. 그대로 골라져 있으면 다른 지역으로 넘어갈 때 함께 바뀐다.
  String? _meCode;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = Visibility.of(context);
    _me.setViewer(this, _visible);
  }

  void _onMe() {
    if (!mounted) return;
    if (!_me.tracking) {
      _follow = false;
      _meCode = null;
    }
    if (!_visible) return;
    setState(() {});
    if (_follow && !_me.busy) _followMe();
  }

  Offset? _meAt() {
    final fix = _me.fix, size = _viewSize, map = _map;
    if (fix == null || size == null || map == null) return null;
    return MapFit(size, map.size).toLocal(GeoProjection.toMap(widget.scope, fix.lat, fix.lon));
  }

  void _centerMe(double zoom) {
    final p = _meAt();
    if (p != null) _flyTo(_viewAt(p, zoom, anchorY: _selected == null ? 0.5 : 0.38));
  }

  /// 움직인 만큼 지도를 옮기고, 다른 지역으로 넘어갔으면 고른 곳도 바꾼다.
  Future<void> _followMe() async {
    final fix = _me.fix;
    if (fix == null) return;
    final code = await _codeAt(fix);
    if (!mounted || !_follow || _me.fix != fix) return;
    if (code != null && code != _meCode) {
      _enter(code);
      if (_selected != null && _selected!.code == _meCode) {
        final shape = _shapeOf(code);
        if (shape != null) setState(() => _selected = shape);
      }
      _meCode = code;
    }
    _centerMe(_zoom.value);
  }

  /// GPS 켜기와 조준 버튼: 현재 위치로 가서 그곳을 고르고(칠하지는 않는다), 그때부터 움직이는 대로 따라간다.
  Future<void> _locate() async {
    _follow = false;
    final r = await _me.start();
    if (r == null || !mounted) return;
    void say(String text, [String? action, Future<void> Function()? run]) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(text),
            behavior: SnackBarBehavior.floating,
            persist: false,
            action: action == null ? null : SnackBarAction(label: action, onPressed: () => run!()),
          ),
        );
    }

    switch (r) {
      case LocateResult.serviceOff:
        return say('휴대폰의 위치가 꺼져 있어요.', '켜기', _me.source.openLocationSettings);
      case LocateResult.denied:
        return say('위치 권한이 필요해요.');
      case LocateResult.deniedForever:
        return say('위치 권한이 필요해요.', '설정 열기', _me.source.openAppSettings);
      case LocateResult.failed:
        return say('현재 위치를 찾지 못했어요.');
      case LocateResult.ok:
    }
    final fix = _me.fix;
    if (fix == null) return;
    final code = await _codeAt(fix);
    if (!mounted) return;
    if (code == null && widget.scope == RegionScope.korea) return say('지금은 국내 지도 밖에 있어요.');
    var zoom = math.max(_zoom.value, 4.0);
    if (code != null) {
      await _goTo(code);
      if (!mounted || !_me.tracking) return;
      if (_selected != null) zoom = _zoomFor(_selected!.bounds) ?? zoom;
    }
    setState(() {
      _meCode = code;
      _follow = true;
    });
    _centerMe(zoom);
  }

  /// 그 위치가 든 지역(지금 탭의 단위). 바닷가나 거친 경계 때문에 살짝 벗어났으면 몇 km 안의 가까운 곳.
  Future<String?> _codeAt(GeoFix fix) async {
    final p = GeoProjection.toMap(widget.scope, fix.lat, fix.lon);
    final km = GeoProjection.perKm(widget.scope, fix.lat);
    final reach = widget.scope == RegionScope.korea ? const [0.5, 1.0, 2.0, 4.0] : const [1.0, 3.0, 6.0, 12.0];
    RegionShape? near(RegionMap m) {
      final hit = m.hitTest(p);
      if (hit != null) return hit;
      for (final d in reach) {
        for (var i = 0; i < 16; i++) {
          final r = m.hitTest(p + Offset.fromDirection(i * math.pi / 8, d * km));
          if (r != null) return r;
        }
      }
      return null;
    }

    final map = _map, l = _l;
    if (map == null) return null;
    var region = near(map);
    if (region == null) return null;
    if (l.detailAssetDir != null && l.autoDetail) {
      if (_detailIndex == null) await _loadLayer(); // 켜자마자 누르면 아직 목록을 읽는 중이다
      if (!mounted) return null;
      final only = l.detailCodesAsset == null ? null : _detailCodes[l.detailCodesAsset];
      for (var i = 0; i < 3; i++) {
        final c = region!.code;
        if (!(_detailIndex?.containsKey(c) ?? false) || (l.detailCodesAsset != null && !(only?.contains(c) ?? false))) {
          break;
        }
        final inner = await _ensureDetail(c);
        if (!mounted) return null;
        final r = inner == null ? null : near(inner);
        if (r == null) break;
        region = r;
      }
    }
    return region!.code;
  }

  void _onTour() {
    if (!mounted) return;
    setState(() {}); // 안내용 임시 색을 다시 그린다
    _fixLayer();
  }

  @override
  void openList() {
    _openVisits();
  }

  @override
  int get tourLayer => _layer;

  @override
  Future<void> tourShow({int? layer, String? code}) async {
    if (layer != null && layer != _layer) {
      setState(() {
        _layer = layer;
        _selected = null;
      });
      await _loadLayer();
    }
    if (code != null && mounted) await _goTo(code);
  }

  @override
  void tourReset(int layer) {
    if (!mounted) return;
    final change = layer != _layer;
    setState(() {
      _selected = null;
      _layer = layer.clamp(0, widget.layers.length - 1);
    });
    if (change) _loadLayer();
  }

  void _onPrefs() {
    _loadLayer();
    setState(() {});
  }

  MapLayer get _l => widget.layers[_layer];

  /// 세계 지도에서 골라 둔 나라들. 비면 모든 나라. 사용 안내 중에는 모든 나라로 본다.
  Set<String> get _countries =>
      widget.scope == RegionScope.world && !Tour.instance.active ? _prefs.countrySet : const {};

  /// 고른 나라 이름. 여럿이면 '일본 외 1곳', 없으면 null.
  String? get _countryName {
    final c = _countries;
    if (c.isEmpty) return null;
    return c.length == 1 ? _anyName(c.first) : '${_anyName(c.first)} 외 ${c.length - 1}곳';
  }

  /// 나라마다 단계별 전체 수(읽기 전이면 null).
  Map<String, List<int>>? _totals;

  /// 머리글에 보일 단계(_levels의 자리). 나라를 골랐으면 그 나라에 있는 단계만.
  List<int> get _shownLevels {
    final all = [for (var i = 0; i < _levels.length; i++) i];
    final c = _countries, t = _totals;
    if (c.isEmpty) return all;
    // 한 나라만 보면 '나라 1 / 1'은 뜻이 없어 뺀다.
    return [
      for (final i in all)
        if (i == 0 ? c.length > 1 : t == null || c.any((c) => (t[c]?.length ?? 0) > i && t[c]![i] > 0)) i,
    ].ifEmpty(const [0]);
  }

  /// 고른 나라에 없는 단계를 보고 있으면 있는 단계로 옮긴다.
  void _fixLayer() {
    final shown = _shownLevels;
    if (_countries.isEmpty || shown.contains(_layer)) return;
    _layer = shown.last;
    _keepView();
    _loadLayer();
  }

  /// 나라 고르기: 고르면 머리글의 수, 지도, 목록이 모두 그 나라들 것으로 바뀌고 앱을 다시 켜도 남는다.
  Future<void> _pickCountry() async {
    final visits = await _visits();
    final totals = await (_totalsCache ??= _tops());
    final index = await _loadIndex('assets/maps/search_world.json');
    if (!mounted) return;
    final seen = <String>{};
    final inside = <String, int>{};
    for (final v in visits) {
      seen.add(v.top);
      if (v.level == 1) inside[v.top] = (inside[v.top] ?? 0) + 1;
    }
    final before = _countries;
    final codes = await showCountrySheet(
      context,
      selected: before,
      rows: [
        for (final r in index)
          // 대한민국은 국내 지도에서 본다
          if (!(r[0] as String).contains('-') && r[0] != 'KOR' && totals.containsKey(r[0]))
            (
              code: r[0] as String,
              name: r[1] as String,
              alias: r.length > 3 ? r[3] as String : '',
              visited: seen.contains(r[0]),
              seen: inside[r[0]] ?? 0,
              total: totals[r[0]]![1],
            ),
      ],
    );
    if (!mounted || setEquals(codes, before)) return;
    _setCountries(codes);
    if (codes.isEmpty) {
      _flyTo(Matrix4.identity());
    } else {
      _fitCountries();
    }
  }

  void _setCountries(Iterable<String> codes) {
    if (_follow) _follow = false;
    setState(() => _selected = null);
    _prefs.setCountries(codes);
    _fixLayer();
  }

  /// 고른 나라들이 화면에 알맞게 차도록 옮긴다.
  Future<void> _fitCountries({bool fly = true}) async {
    final c = _countries;
    if (c.isEmpty) return;
    final RegionMap regions;
    try {
      regions = await RegionMap.loadAsset(widget.layers.last.asset);
    } catch (_) {
      return;
    }
    final size = _viewSize, map = _map;
    if (!mounted || size == null || map == null || !setEquals(_countries, c)) return;
    final frames = <Rect>[];
    for (final code in c) {
      final own = [
        for (final r in regions.regions)
          if (MapPainter.inCountry({code}, r.code)) r,
      ];
      if (own.isNotEmpty) frames.add(MiniMap.frame(own));
    }
    if (frames.isEmpty) return;
    final b = _around(frames, map.size.width);
    if (b.longestSide <= 0) return;
    final fit = MapFit(size, map.size);
    final z = math
        .min(size.width * 0.9 / (b.width * fit.scale), size.height * 0.84 / (b.height * fit.scale))
        .clamp(1.0, _l.maxZoom);
    final to = _viewAt(fit.toLocal(b.center), z);
    fly ? _flyTo(to) : _transform.value = to;
  }

  /// 여러 나라를 모두 담는 가장 좁은 범위. 지도가 좌우로 이어지므로 일본과 미국은 태평양 쪽으로 묶는다.
  static Rect _around(List<Rect> frames, double world) {
    Rect union(List<Rect> l) => l.reduce((a, b) => a.expandToInclude(b));
    final sorted = [...frames]..sort((a, b) => a.left.compareTo(b.left));
    var best = union(sorted);
    for (var i = 1; i < sorted.length; i++) {
      final u = union([...sorted.skip(i), for (final r in sorted.take(i)) r.shift(Offset(world, 0))]);
      if (u.width < best.width) best = u;
    }
    return best;
  }

  RegionMap? get _map => _maps[_l.asset];
  RegionMap? get _groups => _l.groupAsset == null ? null : _maps[_l.groupAsset!];

  String _detailAsset(String code) => '${_l.detailAssetDir}/$code.json';

  RegionMap? _detailOf(String code) {
    final l = _l;
    if (l.detailAssetDir == null || !MapPainter.inCountry(_countries, code)) return null;
    if (!l.autoDetail) return _prefs.isDetailed(code) ? _maps[_detailAsset(code)] : null;
    if (!(_detailIndex?.containsKey(code) ?? false)) return null;
    final only = l.detailCodesAsset;
    if (only != null && !(_detailCodes[only]?.contains(code) ?? false)) return null;
    final r = _shapeOf(code), size = _viewSize, map = _map;
    if (r == null || size == null || map == null) return null;
    if (!_shown(r.bounds)) return null; // 화면 밖은 읽지 않는다
    final k = MapFit(size, map.size).scale * _zoom.value;
    if (!l.detailAlways && r.bounds.longestSide * k < l.autoDetailPx) return null; // 화면에서 충분히 클 때만
    final m = _maps[_detailAsset(code)];
    if (m == null) _requestDetail(code);
    return m;
  }

  /// 지금 화면(여유 포함)에 보이는 지도 범위와 겹치는지.
  bool _shown(Rect b) {
    final v = _view.rect;
    if (v == null) return true;
    final w = _map?.size.width;
    if (!_l.wrapX || w == null) return v.overlaps(b);
    // 좌우로 이어 그린 지도: 옆 장으로 넘어가 있어도 같은 곳으로 본다.
    if (v.width >= w) return true;
    final n = (v.left / w).floor();
    return v.overlaps(b.shift(Offset(n * w, 0))) || v.overlaps(b.shift(Offset((n + 1) * w, 0)));
  }

  final _detailPending = <String, DateTime>{};
  int _reading = 0;
  int _unpainted = 0;

  /// 그릴 때 필요해진 안쪽 지도를 따로 읽는다(그리는 중에 화면을 바꾸지 않게).
  /// 읽기가 끝나지 않으면 잠시 뒤 다시 요청할 수 있다.
  void _requestDetail(String code) {
    final now = DateTime.now();
    final last = _detailPending[code];
    if (last != null && now.difference(last) < const Duration(seconds: 2)) return;
    _detailPending[code] = now;
    final asset = _detailAsset(code);
    _reading++;
    RegionMap.loadAsset(asset)
        .then((m) => _maps[asset] = m)
        .then<void>((_) {}, onError: (Object _) {})
        .whenComplete(() {
          _reading--;
          // 수백 곳을 한꺼번에 읽을 때 하나마다 지도를 다시 그리지 않고 묶어서 그린다.
          if (mounted && (_reading == 0 || ++_unpainted >= 24)) setState(() => _unpainted = 0);
        });
  }

  Future<RegionMap?> _ensureDetail(String code) async {
    final a = _detailAsset(code);
    if (_maps[a] == null) {
      try {
        final m = await RegionMap.loadAsset(a);
        if (mounted) setState(() => _maps[a] = m);
      } catch (_) {}
    }
    return _maps[a];
  }

  /// 바탕 지도나 읽어 둔 세부 지도에서 코드로 지역을 찾는다.
  RegionShape? _shapeOf(String? code) {
    if (code == null) return null;
    final base = _map?.byCode(code);
    if (base != null) return base;
    final dir = _l.detailAssetDir;
    if (dir == null) return null;
    for (final e in _maps.entries) {
      if (!e.key.startsWith('$dir/')) continue;
      final r = e.value.byCode(code);
      if (r != null) return r;
    }
    return _groups?.byCode(code);
  }

  Future<void> _loadLayer() async {
    final l = _l;
    if (l.detailAssetDir != null && !_indexTried.contains(l.detailAssetDir)) {
      _indexTried.add(l.detailAssetDir!);
      // 지도 읽기를 막지 않도록 따로 읽는다.
      rootBundle
          .loadString('${l.detailAssetDir}/index.json')
          .then((raw) {
            if (mounted) setState(() => _detailIndex = (jsonDecode(raw) as Map<String, dynamic>).cast<String, int>());
          })
          .catchError((Object _) {}); // 목록이 없으면 모든 지역을 나눌 수 있다고 본다
    }
    final only = l.detailCodesAsset;
    if (only != null && !_detailCodes.containsKey(only)) {
      try {
        final raw = await rootBundle.loadString(only);
        if (!mounted) return;
        setState(() => _detailCodes[only] = (jsonDecode(raw) as List).cast<String>().toSet());
      } catch (_) {
        _detailCodes[only] = {};
      }
    }
    final assets = [
      l.asset,
      ?l.groupAsset,
      if (l.detailAssetDir != null && !l.autoDetail)
        for (final c in _prefs.detailed) _detailAsset(c),
    ];
    for (final a in assets) {
      if (_maps.containsKey(a)) continue;
      try {
        final m = await RegionMap.loadAsset(a);
        if (!mounted) return;
        setState(() => _maps[a] = m);
      } catch (_) {
        // 읍면동 자산이 없는 지역은 건너뛴다
      }
    }
    // 저절로 나눠 보이는 지도(해외)는 나눌 수 있는 지역 목록이 있어야 한다. 바탕 지도를 읽은 뒤 기다려 읽는다.
    if (l.autoDetail && l.detailAssetDir != null && _detailIndex == null) {
      try {
        final raw = await rootBundle.loadString('${l.detailAssetDir}/index.json');
        if (mounted) setState(() => _detailIndex = (jsonDecode(raw) as Map<String, dynamic>).cast<String, int>());
      } catch (_) {}
    }
  }

  String _key(String code) => Region(scope: widget.scope, code: code, name: '').key;

  // ---------- 칠하기 상태 ----------

  /// 다녀온 표시가 있는 코드들에서 위 단계(시도·시군구·읍면) 표시를 모은다.
  _Touched _touched() {
    final sido = <String>{}, sgg = <String>{};
    final riPerEmd = <String, int>{};
    final prefix = '${widget.scope.name}:';
    final codes = {
      ...widget.store.visitedKeys,
      ...?_photos?.keys,
    }.where((k) => k.startsWith(prefix)).map((k) => k.substring(prefix.length));
    for (final c in codes) {
      if (widget.scope == RegionScope.korea && (c.startsWith('H') || c.startsWith('L'))) {
        if (c.length < 6) continue;
        sgg.add(c.substring(1, 6));
        sido.add(c.substring(1, 3));
        if (c.startsWith('L') && widget.store.isVisited(_key(c))) {
          final emd = _ri?.emdOf(c);
          if (emd != null) riPerEmd[emd] = (riPerEmd[emd] ?? 0) + 1;
        }
      } else if (c.length == 5 && int.tryParse(c) != null) {
        sido.add(c.substring(0, 2));
      } else if (widget.scope == RegionScope.world && c.contains('-')) {
        // 나라 안 지역 → 나라, 그 안의 지역 → 나라와 위 지역
        for (var i = c.indexOf('-'); i > 0; i = c.indexOf('-', i + 1)) {
          sgg.add(c.substring(0, i));
        }
      }
    }
    return (sido: sido, sgg: sgg, riPerEmd: riPerEmd, complete: _complete(riPerEmd));
  }

  /// 안쪽 지역을 모두 다녀온 곳(리를 다 고른 읍면, 읍면동을 다 칠한 시군구, 시정촌을 다 칠한 현).
  /// 이런 곳은 빗금 대신 꽉 찬 색으로 보인다. 직접 칠한 기록으로 치지는 않는다.
  Set<String> _complete(Map<String, int> riPerEmd) {
    final complete = <String>{};
    final korea = widget.scope == RegionScope.korea;
    if (korea) {
      riPerEmd.forEach((emd, n) {
        final total = _ri?.risOf(emd).length ?? 0;
        if (total > 0 && n >= total) complete.add(emd);
      });
    }
    final index = _detailIndex;
    if (index == null) return complete;
    final prefix = '${widget.scope.name}:';
    final done = <String>{
      for (final k in widget.store.visitedKeys)
        if (k.startsWith(prefix)) k.substring(prefix.length),
      ...complete,
    };
    String? parentOf(String c) {
      if (korea) return c.startsWith('H') && c.length >= 6 ? c.substring(1, 6) : null;
      final i = c.lastIndexOf('-');
      return i > 0 ? c.substring(0, i) : null;
    }

    // 안쪽부터 차례로 올라간다(시정촌 → 현 → 지방). 바뀐 게 없을 때까지.
    for (var round = 0; round < 4; round++) {
      final per = <String, int>{};
      for (final c in done) {
        final p = parentOf(c);
        if (p != null) per[p] = (per[p] ?? 0) + 1;
      }
      var grew = false;
      per.forEach((p, n) {
        final total = index[p];
        if (total != null && total > 0 && n >= total && !done.contains(p) && complete.add(p)) grew = true;
      });
      if (!grew) break;
      done.addAll(complete);
    }
    return complete;
  }

  /// 화면에서 크게 보이는 곳인지(사진을 큰 것으로 쓸지). 작게 보이는 곳은 작은 사진이면 충분하다.
  bool _looksLarge(String code) {
    final size = _viewSize, map = _map;
    if (size == null || map == null || !(_photos?.hasPhoto(_key(code)) ?? false)) return false;
    final r = _shapeOf(code);
    if (r == null || !_shown(r.bounds)) return false;
    return r.bounds.longestSide * MapFit(size, map.size).scale * _zoom.value > 110;
  }

  RegionFill _fill(String code, _Touched t) {
    final key = _key(code);
    final ui.Image? photo = _prefs.showPhotos && !_shareNoPhotos
        ? _photos?.imageFor(key, large: _looksLarge(code))
        : null;
    if (photo == null && Tour.instance.photoOf(key) != null) {
      return RegionFill(amount: 1, photo: Tour.instance.photoOf(key));
    }
    double amount = 0;
    var colorKey = key;
    // 위 단계(나라, 오사카부, 시군구)를 칠했으면 안쪽은 그 색으로 보인다. 방문 수에는 넣지 않는다.
    final visited = widget.store.isVisited(key);
    final anc = visited ? null : _paintedAncestor(code);
    final tour = Tour.instance;
    if (visited) {
      amount = 1;
    } else if (tour.fill.contains(key)) {
      amount = 1; // 사용 안내가 잠깐 보여 주는 색(저장 안 됨)
    } else if (tour.partial.contains(key)) {
      amount = 0.4;
    } else if (anc != null) {
      amount = 1;
      colorKey = _key(anc);
    } else if (t.complete.contains(code)) {
      amount = 1; // 안쪽을 모두 다녀왔으면 꽉 찬 색
    } else if (_detailOf(code) != null) {
      // 나눠 칠하는 곳은 바탕을 비워 두고 안쪽 지역만 칠한다
      amount = 0;
    } else if (widget.scope == RegionScope.world) {
      if (t.sgg.contains(code)) amount = 0.4;
    } else if (widget.scope == RegionScope.korea) {
      if (code.length == 2 && t.sido.contains(code)) amount = 0.4;
      if (code.length == 5 && t.sgg.contains(code)) amount = 0.4;
      if (code.startsWith('H')) {
        final n = t.riPerEmd[code] ?? 0;
        final total = _ri?.risOf(code).length ?? 0;
        if (n > 0 && total > 0) amount = (n / total).clamp(0.05, 0.99);
      }
    }
    final ci = widget.store.colorOf(colorKey);
    return RegionFill(amount: amount, photo: photo, color: ci == null ? null : AppColors.accents[ci].color);
  }

  /// 바로 위부터 차례로 올라가는 상위 코드(리 → 읍면동 → 시군구 → 시도, JPN-1-5-3 → JPN-1-5 → JPN-1 → JPN).
  List<String> _ancestors(String code) {
    if (widget.scope == RegionScope.world) {
      final out = <String>[];
      for (var i = code.lastIndexOf('-'); i > 0; i = code.lastIndexOf('-', i - 1)) {
        out.add(code.substring(0, i));
      }
      return out;
    }
    if (code.startsWith('L') && code.length >= 6) {
      final emd = _ri?.emdOf(code);
      return [?emd, code.substring(1, 6), code.substring(1, 3)];
    }
    if (code.startsWith('H') && code.length >= 6) return [code.substring(1, 6), code.substring(1, 3)];
    if (code.length == 5) return [code.substring(0, 2)];
    return const [];
  }

  /// 이 지역 대신 색이 보이는 위 단계 기록(직접 칠한 곳이 아닐 때).
  String? _paintedAncestor(String code) {
    for (final a in _ancestors(code)) {
      if (widget.store.isVisited(_key(a))) return a;
    }
    return null;
  }

  /// 이 지역 안에 따로 남긴 기록의 이름(삭제 확인에 보여 준다).
  List<String> _keptInside(String code) {
    final prefix = '${widget.scope.name}:';
    final out = <String>[];
    for (final k in {...widget.store.visitedKeys, ...?_photos?.keys}) {
      if (!k.startsWith(prefix)) continue;
      final c = k.substring(prefix.length);
      if (c != code && _ancestors(c).contains(code)) {
        out.add(widget.scope == RegionScope.korea && c.startsWith('L') ? (_ri?.nameOf(c) ?? c) : _nameOf(c));
      }
    }
    out.sort();
    return out;
  }

  String _nameOf(String code) =>
      _shapeOf(code)?.name ?? _groups?.byCode(code)?.name ?? _map?.byCode(code)?.name ?? code;

  /// 이 시도 안에서 다녀온 시군구 수, 이 시군구 안에서 다녀온 읍면동 수.
  int _insideCount(String code) => _insideCodes(code).length;

  /// 안쪽 바로 아래 단계에서 기록이 있는 곳의 코드(안내 중에는 안내용 색도 넣는다).
  Set<String> _insideCodes(String code) {
    final prefix = '${widget.scope.name}:';
    final inside = <String>{};
    final tour = Tour.instance;
    for (final k in {...widget.store.visitedKeys, ...?_photos?.keys, if (tour.active) ...tour.fill}) {
      if (!k.startsWith(prefix)) continue;
      final c = k.substring(prefix.length);
      if (widget.scope == RegionScope.world) {
        if (c.startsWith('$code-')) {
          // 바로 아래 단계로 센다(간사이 안의 오사카부 기록은 간사이 한 곳).
          final rest = c.substring(code.length + 1);
          final j = rest.indexOf('-');
          inside.add(j < 0 ? c : '$code-${rest.substring(0, j)}');
        }
        continue;
      }
      final detail = c.startsWith('H') || c.startsWith('L');
      if (code.length == 2) {
        final sgg = detail ? (c.length >= 6 ? c.substring(1, 6) : null) : (c.length == 5 ? c : null);
        if (sgg != null && sgg.startsWith(code)) inside.add(sgg);
      } else if (code.length == 5 && detail) {
        final emd = c.startsWith('H') ? c : _ri?.emdOf(c);
        if (emd != null && emd.length >= 6 && emd.substring(1, 6) == code) inside.add(emd);
      }
    }
    return inside;
  }

  /// 판에 보여 줄 다녀온 곳 이름 한 줄(오사카시, 네야가와시 외 3곳).
  String? _namesLine(Iterable<String> names) {
    final list = names.toList()..sort();
    if (list.isEmpty) return null;
    if (list.length <= 3) return list.join(', ');
    return '${list.take(2).join(', ')} 외 ${commas(list.length - 2)}곳';
  }

  /// 코드의 이름. 아직 안 읽은 지도에 있는 곳은 찾기 색인에서 찾는다.
  String _anyName(String code) {
    if (widget.scope == RegionScope.korea && code.startsWith('L')) return _ri?.nameOf(code) ?? code;
    final n = _nameOf(code);
    return n != code ? n : (_names[code] ?? code);
  }

  final _names = <String, String>{};

  Future<void> _loadNames() async {
    final asset = 'assets/maps/search_${widget.scope.name}.json';
    try {
      final rows = await _loadIndex(asset);
      for (final r in rows) {
        _names[r[0] as String] = r[1] as String;
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  // ---------- 동작 ----------

  void _onTap(RegionMap map, Offset local, Size size) {
    final fit = MapFit(size, map.size);
    var p = fit.toMap(local);
    if (_l.wrapX) {
      final w = map.size.width;
      p = Offset(p.dx - (p.dx / w).floor() * w, p.dy);
    }
    // 화면에서 손가락 크기(약 14px) 안이면 작은 지역도 잡히게 한다.
    // 이미 고른 곳이 있으면 빈 곳(바다)을 눌렀을 때 바로 풀리도록 정확히 누른 곳만 본다.
    final tol = _selected == null ? 14 / (fit.scale * _zoom.value) : 0.0;
    final hit = map.hitTest(p, tolerance: tol);
    if (hit == null || !MapPainter.inCountry(_countries, hit.code)) {
      setState(() => _selected = null);
      return;
    }
    var region = hit;
    // 나눠 칠하는 곳이면 안쪽 지역으로, 그 안도 나눴으면 한 번 더 들어간다.
    var detail = _detailOf(region.code);
    var t = tol / 2;
    while (detail != null) {
      final inner = detail.hitTest(p, tolerance: t);
      if (inner == null) break;
      region = inner;
      detail = _detailOf(inner.code);
      t /= 2;
    }
    // 누르면 고르기만 하고, 고른 곳을 다시 누르면 풀린다. 칠하기와 사진 넣기는 아래 판의 버튼으로 한다.
    final again = _selected?.code == region.code;
    setState(() => _selected = again ? null : region);
    if (!again) _uncover(region.code);
  }

  Future<void> _pickPhoto(RegionShape r) async {
    final pick = widget.pickImage;
    final files = pick != null
        ? [?await pick()]
        : [
            for (final x in await ImagePicker().pickMultiImage(maxWidth: 2400, maxHeight: 2400, imageQuality: 90))
              File(x.path),
          ];
    if (files.isEmpty || _photos == null) return;
    final key = _key(r.code), store = widget.store;
    // 날짜를 아직 안 적었으면 사진을 찍은 날로 채운다(가장 이른 날). 날짜와 메모에서 고칠 수 있다.
    String? taken;
    if (store.noteOf(key).date.isEmpty) {
      for (final f in files) {
        final d = await photoTakenOn(f);
        if (d != null && (taken == null || d.compareTo(taken) < 0)) taken = d;
      }
    }
    await _photos!.addPhotos(key, files);
    if (!store.isVisited(key)) await store.toggle(key);
    if (taken != null) await store.setNote(key, VisitNote(date: taken, memo: store.noteOf(key).memo));
    if (mounted) _uncover(r.code); // 사진 줄만큼 창이 높아져도 고른 곳이 가리지 않게
  }

  Future<void> _openNote(RegionShape r) async {
    final key = _key(r.code);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.card,
      builder: (_) =>
          NoteSheet(title: r.name, note: widget.store.noteOf(key), onSave: (n) => widget.store.setNote(key, n)),
    );
  }

  /// 삭제 전에 무엇이 지워지고 무엇이 남는지 보여 준다. 기본 선택은 취소.
  Future<bool> _confirm({
    BuildContext? context,
    required String title,
    required List<String> lines,
    required String action,
  }) async {
    final ok = await showDialog<bool>(
      context: context ?? this.context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(lines.join('\n'), style: const TextStyle(height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
          TextButton(
            key: const Key('confirm-action'),
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  /// 이 지역의 직접 기록(색과 사진)만 지운다. 안쪽에 따로 남긴 기록은 그대로 둔다.
  Future<void> _clear(RegionShape r) async {
    final key = _key(r.code);
    final photo = _photos?.count(key) ?? 0;
    final note = !widget.store.noteOf(key).isEmpty;
    var kept = _keptInside(r.code);
    // 지금 안 그린 단계(읍면동 등)는 이름 대신 코드가 나오므로 찾기 색인에서 이름을 찾아 쓴다.
    if (kept.any((n) => RegExp(r'^[HL]?[0-9]').hasMatch(n) || n.contains('-'))) {
      final asset = 'assets/maps/search_${widget.scope.name}.json';
      final rows = await _loadIndex(asset);
      final names = {for (final row in rows) row[0] as String: row[1] as String};
      kept = [for (final n in kept) names[n] ?? n]..sort();
    }
    if (!mounted) return;
    final anc = _paintedAncestor(r.code);
    final keptDesc = kept.isEmpty
        ? ''
        : kept.length <= 2
        ? kept.join(', ')
        : '${kept.first} 외 ${commas(kept.length - 1)}곳';
    // 안쪽 기록이 모두 있으면(리 7곳 모두 등) 지워도 계속 색칠돼 보인다. 그 결과를 미리 알린다.
    final stillFull = kept.isNotEmpty && _touched().complete.contains(r.code);
    final ok = await _confirm(
      title: kept.isNotEmpty ? '${r.name}에 직접 남긴 기록만 지울까요?' : '${withObj('${r.name} 기록')} 삭제할까요?',
      lines: [
        if (anc != null)
          '삭제한 뒤에는 ${_nameOf(anc)} 색으로 보여요.'
        else if (stillFull)
          '$keptDesc 기록은 남아요. 안쪽을 모두 다녀와서 ${withTopic(r.name)} 계속 색칠돼요.'
        else if (kept.isNotEmpty)
          '$keptDesc 기록이 남아 ${withTopic(r.name)} 옅은 색으로 보여요.'
        else
          '${r.name}의 방문 색이 사라져요.',
        if (note) '날짜와 메모도 삭제돼요.',
        if (photo > 0) '앱에 저장한 ${photoCount(photo)}도 삭제돼요. 휴대전화 원본은 남아요.',
      ],
      action: '${r.name.length <= 8 ? '${r.name} ' : ''}기록 ${photo > 0 ? '1건과 ${photoCount(photo)}' : '1건'} 삭제',
    );
    if (!ok || !mounted) return;
    if (photo > 0) await _photos!.removePhotos(key);
    if (widget.store.isVisited(key)) await widget.store.toggle(key);
  }

  /// 안쪽 지도가 있는데 지금 탭에서 안 보이는 곳: (단위, 수).
  (String, int)? _subRegions(RegionShape sel) {
    final code = sel.code;
    final world = widget.scope == RegionScope.world;
    int? n;
    if (world && !code.contains('-')) {
      if (_l.countGroups) return null; // 지역 탭과 세부 탭은 나라 안이 이미 보인다
      n = _subMaps?.regions.where((r) => r.group == code).length;
    } else {
      n = _subIndex?[code];
    }
    if (n == null || n < 2) return null;
    if (_l.detailAssetDir != null && _l.autoDetail && _detailOf(code) != null) return null;
    if (_l.detailAssetDir != null && !_l.autoDetail && _prefs.isDetailed(code)) return null;
    return (world ? (!code.contains('-') ? '하위 지역' : (_levelOf('$code-1') == 1 ? '지역' : '세부 지역')) : '읍면동', n);
  }

  /// 하위 지역 보기: 안쪽이 보이는 탭으로 바꾸고 그 지역을 화면 가득 보여 준다.
  Future<void> _openSub(RegionShape sel) async {
    final code = sel.code;
    final bounds = sel.bounds;
    var target = _layer;
    if (widget.scope == RegionScope.world && !code.contains('-')) {
      target = 1;
    } else if (!_l.autoDetail || _l.detailAssetDir == null || !(_detailIndex?.containsKey(code) ?? true)) {
      for (var i = widget.layers.length - 1; i >= 0; i--) {
        final l = widget.layers[i];
        if (l.detailAssetDir != null && l.autoDetail) {
          target = i;
          break;
        }
      }
    }
    if (widget.scope == RegionScope.world && code.contains('-')) target = widget.layers.length - 1;
    setState(() {
      _layer = target;
      _selected = null;
    });
    await _loadLayer();
    if (!mounted) return;
    if (_l.detailAssetDir != null) await _ensureDetail(code);
    if (!mounted) return;
    _zoomToBounds(bounds);
  }

  Future<void> _openRiSheet(RegionShape emd, {String? focus}) async {
    final ris = _ri?.risOf(emd.code) ?? const <Ri>[];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false, // 저장하지 않은 선택이 끌어내리기로 사라지지 않게
      builder: (c) => _RiSheet(title: '${emd.name}의 리', ris: ris, store: widget.store, keyOf: _key, focus: focus),
    );
  }

  // ---------- 화면 이동 ----------

  /// 지도 밖 빈 곳이 화면을 차지하지 않게 이동 범위를 지도 테두리에 맞춘다.
  /// 보이는 범위를 지도 좌표로 구해 [_view]에 알린다.
  void _updateView() {
    final size = _viewSize, map = _map;
    if (size == null || map == null) return;
    final fit = MapFit(size, map.size);
    final inv = Matrix4.tryInvert(_transform.value);
    if (inv == null) return;
    // 지도는 떠 있는 찾기 칸 뒤와 상태 줄까지 이어 그린다.
    final bleed = MediaQuery.paddingOf(context).top + _headerRoom;
    final local = MatrixUtils.transformRect(inv, Rect.fromLTRB(0, -bleed, size.width, size.height));
    final m = Rect.fromLTRB(
      (local.left - fit.offset.dx) / fit.scale,
      (local.top - fit.offset.dy) / fit.scale,
      (local.right - fit.offset.dx) / fit.scale,
      (local.bottom - fit.offset.dy) / fit.scale,
    );
    _view.update(m, _transform.value.getMaxScaleOnAxis());
  }

  void _onTransform() {
    // 옮겨 가는 중에 손으로 움직이거나 확대하면 손을 따른다(움직임이 손과 다투지 않게).
    if (!_byFly && !_clamping && _fly.isAnimating) _fly.stop();
    _zoom.value = _transform.value.getMaxScaleOnAxis();
    _updateView();
    final size = _viewSize, map = _map;
    if (_clamping || size == null || map == null) return;
    final m = _transform.value;
    final z = m.getMaxScaleOnAxis();
    final fit = MapFit(size, map.size);
    final c = _contentOf(map);
    final r = Rect.fromLTRB(
      fit.offset.dx + c.left * fit.scale,
      fit.offset.dy + c.top * fit.scale,
      fit.offset.dx + c.right * fit.scale,
      fit.offset.dy + c.bottom * fit.scale,
    );
    // 지도 끝이 화면 가운데까지 오도록 밀 수 있다(가장자리 섬도 화면 가운데에 놓고 볼 수 있게).
    double clampAxis(double t, double lo, double hi, double view) {
      final a = lo * z, b = hi * z;
      return t.clamp(view / 2 - b, view / 2 - a);
    }

    final tx = _l.wrapX ? m.storage[12] : clampAxis(m.storage[12], r.left, r.right, size.width);
    final ty = clampAxis(m.storage[13], r.top, r.bottom, size.height);
    if ((tx - m.storage[12]).abs() > 0.01 || (ty - m.storage[13]).abs() > 0.01) {
      _clamping = true;
      final n = m.clone();
      n.storage[12] = tx;
      n.storage[13] = ty;
      _transform.value = n;
      _clamping = false;
    }
  }

  /// 지도 틀과 모든 지역을 합친 범위(독도처럼 틀 밖에 그린 섬까지).
  Rect _contentOf(RegionMap map) =>
      _contents[map] ??= map.regions.fold<Rect>(Offset.zero & map.size, (a, r) => a.expandToInclude(r.bounds));
  final _contents = Expando<Rect>();

  /// 탭을 바꿔도 보던 곳을 그대로 둔다. 새 탭이 그만큼 확대되지 않으면 화면 가운데를 기준으로 줄인다.
  void _keepView() {
    final size = _viewSize;
    final m = _transform.value;
    final z = m.getMaxScaleOnAxis();
    if (size == null || z <= _l.maxZoom) return;
    final center = Offset(size.width / 2, size.height / 2);
    final local = (center - Offset(m.storage[12], m.storage[13])) / z;
    _transform.value = _viewAt(local, _l.maxZoom);
  }

  Matrix4 _viewAt(Offset local, double z, {double anchorY = 0.5}) {
    final size = _viewSize!;
    final t = Offset(size.width / 2, size.height * anchorY) - local * z;
    return Matrix4.identity()
      ..translateByDouble(t.dx, t.dy, 0, 1)
      ..scaleByDouble(z, z, 1, 1);
  }

  /// 고른 곳이 아래 판에 가리면 가린 만큼만 지도를 위로 민다(배율은 그대로).
  void _uncover(String code) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final size = _viewSize, map = _map, sel = _selected;
      final panel = _panelKey.currentContext?.size?.height;
      if (!mounted || size == null || map == null || panel == null || sel == null || sel.code != code) return;
      final m = _transform.value;
      final at = MapFit(size, map.size).toLocal(sel.label) * m.getMaxScaleOnAxis();
      final x = at.dx + m.storage[12], y = at.dy + m.storage[13];
      // 왼쪽 끝이면 이름표가 GPS 단추에도 가리지 않게 그 위까지 올린다.
      final over = y - (size.height - panel - (x < 190 ? 88 : 36));
      if (over > 0) _flyTo(m.clone()..storage[13] -= over);
    });
  }

  void _flyTo(Matrix4 target) {
    final size = _viewSize, map = _map;
    if (_l.wrapX && size != null && map != null) {
      // 좌우로 이어진 지도에서는 지금 보는 쪽에 가장 가까운 같은 곳으로 간다
      final fit = MapFit(size, map.size);
      double centerX(Matrix4 m) =>
          ((size.width / 2 - m.storage[12]) / m.getMaxScaleOnAxis() - fit.offset.dx) / fit.scale;
      final n = ((centerX(_transform.value) - centerX(target)) / map.size.width).round();
      target = target.clone()..storage[12] -= n * map.size.width * fit.scale * target.getMaxScaleOnAxis();
    }
    _flyTween = Matrix4Tween(begin: _transform.value.clone(), end: target);
    _fly.forward(from: 0);
  }

  /// 처음 열 때: 가로로 긴 지도(세계)는 세로 칸을 채우도록 확대하고, 다녀온 곳 쪽을 가운데에 둔다.
  void _placeInitial() {
    final size = _viewSize, map = _map;
    if (_placed || size == null || map == null) return;
    _placed = true;
    if (_countries.isNotEmpty) {
      _fitCountries(fly: false);
      return;
    }
    final fit = MapFit(size, map.size);
    final z = (size.height * 0.62 / (map.size.height * fit.scale)).clamp(1.0, 3.0);
    if (z <= 1.01) return;
    final t = _touched();
    final on = map.regions.where((r) => widget.store.isVisited(_key(r.code)) || t.sgg.contains(r.code)).toList();
    final c = on.isEmpty
        ? Offset(map.size.width / 2, map.size.height * 0.42)
        : on.map((r) => r.label).reduce((a, b) => a + b) / on.length.toDouble();
    _transform.value = _viewAt(fit.toLocal(c), z);
  }

  void _onResize(Size old) {
    if (!mounted || _viewSize == null || _map == null) return;
    final sel = _selected;
    if (_follow) {
      _centerMe(_zoom.value);
      return;
    }
    if (sel != null) {
      _zoomToBounds(sel.bounds);
      return;
    }
    // 고른 나라로 가는 중에 머리글 높이가 바뀌면 이동이 끊긴다. 새 크기에 맞춰 다시 간다.
    if (_countries.isNotEmpty && _fly.isAnimating) {
      _fitCountries();
      return;
    }
    final m = _transform.value;
    final z = m.getMaxScaleOnAxis();
    final oldFit = MapFit(old, _map!.size), fit = MapFit(_viewSize!, _map!.size);
    // 옛 화면 가운데가 가리키던 지도 위치를 새 화면 가운데에 둔다(배율은 화면 폭 비율만큼).
    final local = (Offset(old.width / 2, old.height / 2) - Offset(m.storage[12], m.storage[13])) / z;
    final mapPt = oldFit.toMap(local);
    final nz = (z * oldFit.scale / fit.scale).clamp(1.0, _l.maxZoom);
    _transform.value = _viewAt(fit.toLocal(mapPt), nz);
  }

  /// 한 지역이 화면 위쪽에 크게 보이도록 이동한다(아래 판에 가리지 않게).
  /// 그 범위가 화면에 알맞게 차는 배율.
  double? _zoomFor(Rect b) {
    final size = _viewSize, map = _map;
    if (size == null || map == null) return null;
    final fit = MapFit(size, map.size);
    final w = math.max(b.width * fit.scale, 1.0), h = math.max(b.height * fit.scale, 1.0);
    return math.min(size.width * 0.7 / w, size.height * 0.45 / h).clamp(1.0, _l.maxZoom);
  }

  void _zoomToBounds(Rect b) {
    final size = _viewSize, map = _map, z = _zoomFor(b);
    if (size == null || map == null || z == null) return;
    final fit = MapFit(size, map.size);
    _flyTo(_viewAt(fit.toLocal(b.center), z, anchorY: 0.38));
  }

  /// 코드가 어느 탭 단계의 지역인지. 국내: 시도와 시군구 0, 읍면동 1, 리 2. 해외: 나라 0, 지역 1, 그 아래 2.
  int _levelOf(String code) {
    if (widget.scope == RegionScope.korea) {
      return code.startsWith('L') ? 2 : (code.startsWith('H') ? 1 : 0);
    }
    final parts = code.split('-');
    if (parts.length == 1) return 0;
    if (parts.length == 2) return 1;
    // 묶음(간사이 등) 안의 도도부현은 지역 탭에 있다
    final grouped = widget.layers.map((l) => l.detailCodesAsset).whereType<String>().map((a) => _detailCodes[a]);
    final parent = parts.take(parts.length - 1).join('-');
    return parts.length == 3 && grouped.any((g) => g?.contains(parent) ?? false) ? 1 : 2;
  }

  /// 목록에서 고른 곳으로 지도를 옮기고 그곳을 고른다.
  static const _dokdoRi = 'L4794025027';

  /// 골라 둔 나라 밖으로 가면(GPS) 그 나라로 바꾼다. 그러지 않으면 고른 곳이 지도에 안 보인다.
  void _enter(String code) {
    if (MapPainter.inCountry(_countries, code)) return;
    final to = code.split('-').first;
    // 여러 나라를 골라 두었으면 그 나라를 더한다. 대한민국은 고르는 나라가 아니라 모든 나라로 돌아간다.
    _prefs.setCountries(to == 'KOR' ? const [] : [if (_countries.length > 1) ..._countries, to]);
    _fixLayer();
  }

  Future<void> _goTo(String code) async {
    _follow = false; // 다른 곳을 찾아가면 따라가기를 멈춘다
    _enter(code);
    {
      final lv = _levelOf(code);
      var want = widget.layers.indexWhere((l) => l.level == lv);
      if (want < 0) want = widget.layers.indexWhere((l) => l.detailAssetDir != null);
      if (want >= 0 && want != _layer) {
        setState(() {
          _layer = want;
          _selected = null;
        });
        _transform.value = Matrix4.identity();
      }
    }
    await _loadLayer();
    final map = _map;
    if (map == null || !mounted) return;
    RegionShape? target = map.byCode(code);
    Rect? bounds = target?.bounds;
    if (target == null) {
      String? parent;
      String? inner = code;
      if (widget.scope == RegionScope.korea && (code.startsWith('H') || code.startsWith('L'))) {
        inner = code.startsWith('H') ? code : _ri?.emdOf(code);
        parent = (inner ?? code).substring(1, 6);
      } else if (widget.scope == RegionScope.world && code.contains('-')) {
        // 나라 → 지역 → 그 안 지역 순서로 나눠 칠하기를 켜며 내려간다.
        final parts = code.split('-');
        if (_l.autoDetail) {
          for (var i = 2; i < parts.length; i++) {
            final anc = parts.take(i).join('-');
            if (_detailIndex?.containsKey(anc) ?? false) await _ensureDetail(anc);
          }
          if (!mounted) return;
        }
        for (var i = 1; i < parts.length && !_l.autoDetail; i++) {
          final anc = parts.take(i).join('-');
          if (_detailOf(anc) == null && (_detailIndex?.containsKey(anc) ?? i == 1) && _l.detailAssetDir != null) {
            await _prefs.setDetailed(anc, true);
            await _loadLayer();
            if (!mounted) return;
          }
        }
        target = _shapeOf(code) ?? _shapeOf(parts.take(parts.length - 1).join('-')) ?? map.byCode(parts.first);
        bounds = target?.bounds;
      } else {
        final g = _groups?.byCode(code); // 시군구 지도에서 시도를, 해외 지도에서 나라를 고른 경우
        bounds = g?.bounds;
        if (_l.countGroups) target = g;
      }
      if (parent != null) {
        // 찾은 곳이 나눠 칠하기를 켜지 않은 곳 안에 있으면 켜서 바로 고를 수 있게 한다.
        if (_l.autoDetail) {
          await _ensureDetail(parent);
          if (!mounted) return;
        } else if (_detailOf(parent) == null &&
            (_detailIndex?.containsKey(parent) ?? true) &&
            _l.detailAssetDir != null) {
          await _prefs.setDetailed(parent, true);
          await _loadLayer();
          if (!mounted) return;
        }
        final d = _l.autoDetail ? _maps[_detailAsset(parent)] : _detailOf(parent);
        target = (inner == null ? null : d?.byCode(inner)) ?? map.byCode(parent);
        bounds = target?.bounds;
      }
    }
    if (bounds == null) return;
    if (widget.scope == RegionScope.korea) {
      if (code == _dokdoRi) {
        // 독도리를 찾았으면 섬부터 보여 준다.
        bounds = Rect.fromCenter(center: const Offset(1066.6, 249.85), width: 8, height: 5);
      } else if (bounds.left < 1000 && bounds.right > 1000) {
        // 울릉군, 울릉읍, 경북은 독도까지 맞추면 본섬이 너무 작아진다: 본섬 쪽으로 맞춘다.
        bounds = Rect.fromLTRB(bounds.left, bounds.top, math.min(bounds.right, 930), bounds.bottom);
      }
    }
    setState(() => _selected = target);
    _zoomToBounds(bounds);
    // 리를 찾았으면 그 읍면의 리 목록을 열어 그 줄을 보여 준다(체크는 하지 않는다).
    final emd = target;
    if (widget.scope == RegionScope.korea && code.startsWith('L') && emd != null && emd.code.startsWith('H')) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (mounted) await _openRiSheet(emd, focus: code);
    }
  }

  /// 사진을 화면 가득 넘겨 본다. 지도에 채울 사진 고르기와 삭제도 거기서 한다.
  void _viewPhotos(RegionShape r, int index) {
    final key = _key(r.code), photos = _photos;
    if (photos == null || !photos.hasPhoto(key)) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PhotoGallery(
          title: r.name,
          regionKey: key,
          photos: photos,
          initial: index,
          onAdd: () => _pickPhoto(r),
          confirmDelete: (c) => _confirm(
            context: c,
            title: '이 사진을 삭제할까요?',
            lines: ['앱에서만 삭제돼요. 휴대전화 원본은 남아요.', if (photos.count(key) == 1) '${r.name} 방문 기록은 남아요.'],
            action: '사진 삭제',
          ),
        ),
      ),
    );
  }

  bool _sharing = false;

  /// 공유 그림의 제목: 나라를 골랐으면 '일본 지도'.
  String get _title => _countries.isEmpty ? widget.title : '${_countries.map(_anyName).join(', ')} 지도';
  String _summaryLine = '';

  /// 공유 그림에서 사진을 빼고 찍을 때 잠깐 켠다.
  bool _shareNoPhotos = false;

  /// 지금 보이는 지도를 미리 보고 사진, 방문 수를 골라 공유한다. 고른 곳 테두리는 빼고 찍는다.
  Future<void> _share() async {
    if (_sharing) return;
    _sharing = true;
    try {
      // 공유 그림에는 고른 곳 테두리와 현재 위치를 넣지 않는다.
      setState(() => _selected = null);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final ratio = MediaQuery.devicePixelRatioOf(context).clamp(2.0, 3.0);
      final pre = '${widget.scope.name}:';
      final hasPhotos = _prefs.showPhotos && (_photos?.keys.any((k) => k.startsWith(pre)) ?? false);
      Future<ui.Image> make({required bool photos, required bool counts}) async {
        final line = counts ? _summaryLine : null;
        if (mounted && _shareNoPhotos == photos) {
          setState(() => _shareNoPhotos = !photos);
          await WidgetsBinding.instance.endOfFrame;
        }
        try {
          final boundary = _shotKey.currentContext?.findRenderObject();
          if (boundary is! RenderRepaintBoundary) throw StateError('no map');
          final map = await boundary.toImage(pixelRatio: ratio);
          return await ShareImage.compose(map, title: _title, line: line, ratio: ratio);
        } finally {
          if (mounted && _shareNoPhotos) setState(() => _shareNoPhotos = false);
        }
      }

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.card,
        builder: (_) => SharePreviewSheet(title: _title, hasPhotos: hasPhotos, make: make),
      );
    } finally {
      _sharing = false;
      if (mounted) setState(() {});
    }
  }

  /// 모든 지역(안 가 본 곳 목록용): 찾기 색인에서 이름과 상위 주소를 얻고 단계와 묶음을 붙인다.
  Future<List<_Visit>>? _allCache;
  Future<List<_Visit>> _allRegions() => _allCache ??= () async {
    await _visits(); // 단계 구분에 쓰는 묶음 목록을 읽어 둔다
    final asset = 'assets/maps/search_${widget.scope.name}.json';
    final rows = await _loadIndex(asset);
    final korea = widget.scope == RegionScope.korea;
    if (!korea && _worldCodes == null) await (_totalsCache ??= _tops());
    final valid = korea ? null : _worldCodes;
    final names = {for (final r in rows) r[0] as String: r[1] as String};
    final out = <_Visit>[];
    for (final r in rows) {
      final code = r[0] as String;
      if (korea && code.length == 2) continue; // 시도는 탭이 없다
      // 묶음(간사이 등)과 탭에 없는 더 깊은 단계는 뺀다. 세부는 상위 지역이 지역 탭에 있는 곳만.
      if (valid != null && !valid.contains(code)) {
        final cut = code.lastIndexOf('-');
        if (code.split('-').length < 3 || !valid.contains(code.substring(0, cut))) continue;
      }
      final top = korea ? code.replaceFirst(RegExp('^[HL]'), '').substring(0, 2) : code.split('-').first;
      out.add(
        _Visit(code, r[1] as String, r[2] as String)
          ..level = _levelOf(code)
          ..top = top
          ..topName = names[top] ?? top,
      );
    }
    return out;
  }();

  /// 방문 수를 세는 단계(국내는 지도 탭에 없는 리까지).
  List<(String, int)> get _levels => [
    for (final l in widget.layers) (l.label, l.level),
    if (widget.scope == RegionScope.korea && !widget.layers.any((l) => l.level == 2)) ('리', 2),
  ];

  /// 머리글에 쓰는 단계별 (단위, 다녀온 수, 전체 수). 목록과 같은 기준으로 센다.
  /// 처음부터 단계 수만큼 줄을 두어(숫자는 나중에 채움) 머리글 높이가 바뀌어 지도가 움찔하지 않게 한다.
  late List<(String, int, int)> _levelSummary = [for (final (l, _) in _levels) (l, 0, 0)];
  String _summarySig = '';
  Future<Map<String, List<int>>>? _totalsCache;

  Future<void> _refreshSummary() async {
    final sig = _summarySig;
    try {
      final visits = await _visits();
      final totals = await (_totalsCache ??= _tops());
      if (!mounted || sig != _summarySig) return;
      final only = _countries;
      setState(() {
        _totals = totals;
        _levelSummary = [
          for (final (label, lv) in _levels)
            (
              label,
              visits.where((v) => v.level == lv && (only.isEmpty || only.contains(v.top))).length,
              (only.isEmpty ? totals.values : [for (final c in only) ?totals[c]]).fold<int>(
                0,
                (a, t) => a + (lv < t.length ? t[lv] : 0),
              ),
            ),
        ];
      });
      _fixLayer();
    } catch (_) {
      _totalsCache = null;
    }
  }

  /// 목록의 작은 지도에 쓸 모양: 시도나 나라 [top]의 바탕과, [rows]마다 칠할 모양.
  Future<(List<RegionShape>, Map<String, RegionShape>)> _miniShapes(String top, List<_Visit> rows) async {
    final korea = widget.scope == RegionScope.korea;
    final asset = korea ? widget.layers.first.asset : widget.layers.last.asset;
    final base = [
      for (final r in (await RegionMap.loadAsset(asset)).regions)
        if (korea ? r.code.startsWith(top) : r.code == top || r.code.startsWith('$top-')) r,
    ];
    final dir = widget.layers.map((l) => l.detailAssetDir).whereType<String>().firstOrNull;
    final out = <String, RegionShape>{};
    for (final v in rows) {
      final code = v.code.startsWith('L') ? _ri?.emdOf(v.code) : v.code; // 리는 경계가 없어 읍면으로 보인다
      if (code == null) continue;
      var shape = base.where((r) => r.code == code).firstOrNull;
      if (shape == null && dir != null) {
        final parent = korea ? code.substring(1, 6) : code.substring(0, math.max(0, code.lastIndexOf('-')));
        try {
          shape = (await RegionMap.loadAsset('$dir/$parent.json')).byCode(code);
        } catch (_) {}
      }
      if (shape != null) out[v.code] = shape;
    }
    return (base, out);
  }

  Future<void> _openVisits({bool search = false, int? tab}) async {
    final picked = await showModalBottomSheet<(RegionScope, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ScopeSheet(initial: widget.scope, search: search, tab: tab),
    );
    if (picked != null) await Tour.instance.pages[picked.$1]?.goTo(picked.$2);
  }

  @override
  Future<void> goTo(String code) => _goTo(code);

  @override
  Widget? visitList({bool search = false, int? tab, double headRoom = 0, VoidCallback? searchOther}) {
    if (!mounted || _map == null || (widget.scope == RegionScope.korea && _ri == null)) return null;
    final only = _countries, shown = _shownLevels, levels = _levels;
    Future<List<_Visit>> cut(Future<List<_Visit>> all) async =>
        only.isEmpty ? await all : (await all).where((v) => only.contains(v.top)).toList();
    return _VisitSheet(
      only: only.length == 1 ? (only.first, _anyName(only.first)) : null,
      some: only.length > 1,
      load: () => cut(_visits()),
      loadAll: () => cut(_allRegions()),
      tops: () async => {
        for (final e in (await _tops()).entries)
          if (only.isEmpty || only.contains(e.key)) e.key: e.value,
      },
      search: _search,
      shapes: _miniShapes,
      photos: _photos,
      scope: widget.scope,
      topUnit: widget.scope == RegionScope.korea ? '시도' : '나라',
      levels: [for (final i in shown) levels[i]],
      initialTab: math.max(0, shown.indexOf(tab ?? _layer)),
      autofocus: search,
      headRoom: headRoom,
      searchOther: searchOther,
    );
  }

  static final _index = <String, List<List<dynamic>>>{};

  /// 찾기 색인. 한 번만 읽고 원문 글자는 남기지 않는다.
  static Future<List<List<dynamic>>> _loadIndex(String asset) async =>
      _index[asset] ??= (jsonDecode(await rootBundle.loadString(asset, cache: false)) as List).cast<List<dynamic>>();

  /// 이름으로 지역 찾기. 안 간 곳도 모두 나온다.
  Future<List<_Visit>> _search(String q) async {
    q = q.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (q.isEmpty) return const [];
    final ql = q.toLowerCase();
    final asset = 'assets/maps/search_${widget.scope.name}.json';
    final rows = await _loadIndex(asset);
    final hits = <(int, _Visit)>[];
    final only = _countries;
    for (final r in rows) {
      if (!MapPainter.inCountry(only, r[0] as String)) continue; // 나라를 골랐으면 그 안에서만 찾는다
      final name = r[1] as String, parent = r[2] as String;
      final alias = r.length > 3 ? r[3] as String : '';
      final full = '$parent $name';
      int? rank;
      if (name == q || _core(name) == q) {
        rank = 0;
      } else if (alias.isNotEmpty && alias.toLowerCase().split(' ').contains(ql)) {
        rank = 1; // 예전 이름이나 다른 표기와 같다(오스트레일리아 → 호주)
      } else if (name.startsWith(q)) {
        rank = 1;
      } else if (name.contains(q) || alias.toLowerCase().contains(ql)) {
        rank = 2;
      } else if (full.contains(q)) {
        rank = 3;
      }
      // 같은 순위면 위 단계(시도, 나라)가 먼저, 그다음 이름이 짧은 것.
      final depth = parent.isEmpty ? 0 : ' '.allMatches(parent).length + 1;
      if (rank != null) hits.add((rank * 1000 + depth * 100 + name.length, _Visit(r[0] as String, name, parent)));
    }
    hits.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final h in hits.take(_searchCap)) h.$2];
  }

  static const _searchCap = 80;

  /// 행정 단위를 뗀 이름(부산광역시 → 부산, 강남구 → 강남). '부산'만 쳐도 광역시가 먼저 나오게.
  static String _core(String name) {
    final m = RegExp(r'^(.{2,}?)(특별자치시|특별자치도|특별시|광역시|자치구|자치주|도|시|군|구|읍|면|동|현|부|주)$').firstMatch(name);
    return m?.group(1) ?? name;
  }

  /// 시도나 나라마다 단계별 전체 수(방문 기록 창에서 "몇 곳 중 몇 곳"을 보여 줄 때 쓴다).
  /// 해외 머리글 수에 들어가는 나라, 지역, 세부 코드(안 가 본 곳 목록을 같은 기준으로 거른다).
  Set<String>? _worldCodes;

  Future<Map<String, List<int>>> _tops() async {
    final out = <String, List<int>>{};
    List<int> of(String t) => out[t] ??= [0, 0, 0];
    Future<Map<String, dynamic>> json(String a) async =>
        jsonDecode(await rootBundle.loadString(a)) as Map<String, dynamic>;
    if (widget.scope == RegionScope.korea) {
      final sgg = await RegionMap.loadAsset(widget.layers.first.asset);
      for (final r in sgg.regions) {
        of(r.code.substring(0, 2))[0]++;
      }
      final dir = widget.layers.map((l) => l.detailAssetDir).whereType<String>().firstOrNull;
      if (dir != null) {
        (await json('$dir/index.json')).forEach((c, n) => of(c.substring(0, 2))[1] += n as int);
      }
      final ri = _ri ?? await RiIndex.load();
      ri.countBySido().forEach((sido, n) => of(sido)[2] += n);
      return out;
    }
    final index = (await json('assets/maps/adm1/index.json')).cast<String, int>();
    final grouped = <String>{};
    for (final a in widget.layers.map((l) => l.detailCodesAsset).whereType<String>()) {
      grouped.addAll((jsonDecode(await rootBundle.loadString(a)) as List).cast<String>());
    }
    final countries = await RegionMap.loadAsset(widget.layers.first.asset);
    for (final r in countries.regions) {
      of(r.code)[0] = 1;
    }
    final regionsAsset = widget.layers
        .map((l) => l.asset)
        .firstWhere((a) => a != widget.layers.first.asset, orElse: () => widget.layers.first.asset);
    final regions = await RegionMap.loadAsset(regionsAsset);
    final codes = <String>{for (final r in countries.regions) r.code};
    final dir = widget.layers.map((l) => l.detailAssetDir).whereType<String>().firstOrNull;
    for (final r in regions.regions) {
      final t = of(r.code.split('-').first);
      if (!r.code.contains('-')) continue;
      final level1 = <String>[];
      if (grouped.contains(r.code) && dir != null) {
        // 묶음(간사이 등)은 안쪽 도도부현이 지역, 그 안이 세부
        final inner = await RegionMap.loadAsset('$dir/${r.code}.json');
        level1.addAll(inner.regions.map((c) => c.code));
      } else {
        level1.add(r.code);
      }
      for (final c in level1) {
        t[1]++;
        codes.add(c);
        final n = index[c] ?? 0; // 세부가 없는 곳은 세부 수에 넣지 않는다(목록과 같은 기준)
        t[2] += n;
      }
    }
    _worldCodes = codes;
    return out;
  }

  /// 다녀온 곳 목록(이름과 상위 지역).
  Future<List<_Visit>> _visits() async {
    // 단계 구분(_levelOf)에 묶음 목록이 필요하다. 지금 탭이 그 목록을 안 읽었으면 여기서 읽는다.
    for (final a in widget.layers.map((l) => l.detailCodesAsset).whereType<String>()) {
      if (!_detailCodes.containsKey(a)) {
        _detailCodes[a] = (jsonDecode(await rootBundle.loadString(a)) as List).cast<String>().toSet();
      }
    }
    final prefix = '${widget.scope.name}:';
    final codes = {
      ...widget.store.visitedKeys,
      ...?_photos?.keys,
    }.where((k) => k.startsWith(prefix)).map((k) => k.substring(prefix.length)).toList();
    Future<RegionMap?> load(String a) async {
      try {
        return await RegionMap.loadAsset(a);
      } catch (_) {
        return null;
      }
    }

    final bases = <RegionMap>[];
    for (final a in {
      for (final l in widget.layers) ...[l.asset, ?l.groupAsset],
    }) {
      final m = await load(a);
      if (m != null) bases.add(m);
    }
    String nameOf(String c) {
      for (final m in bases) {
        final r = m.byCode(c);
        if (r != null) return r.name;
      }
      return c;
    }

    final dir = widget.layers.map((l) => l.detailAssetDir).whereType<String>().firstOrNull;
    final out = <_Visit>[];
    for (final c in codes) {
      if (widget.scope == RegionScope.korea && (c.startsWith('H') || c.startsWith('L'))) {
        final emd = c.startsWith('H') ? c : _ri?.emdOf(c);
        final sgg = (emd ?? c).substring(1, 6);
        final d = dir == null ? null : await load('$dir/$sgg.json');
        final emdName = emd == null ? null : d?.byCode(emd)?.name;
        if (c.startsWith('H')) {
          out.add(_Visit(c, emdName ?? c, '${nameOf(sgg.substring(0, 2))} ${nameOf(sgg)}'));
        } else {
          out.add(
            _Visit(c, _ri?.nameOf(c) ?? c, '${nameOf(sgg.substring(0, 2))} ${nameOf(sgg)} ${emdName ?? ''}'.trim()),
          );
        }
        out.last
          ..chain = [
            (sgg.substring(0, 2), nameOf(sgg.substring(0, 2))),
            (sgg, nameOf(sgg)),
            if (c.startsWith('L') && emd != null && emdName != null) (emd, emdName),
          ]
          ..level = _levelOf(c)
          ..top = sgg.substring(0, 2)
          ..topName = nameOf(sgg.substring(0, 2));
      } else if (widget.scope == RegionScope.korea && c.length == 5) {
        out.add(
          _Visit(c, nameOf(c), nameOf(c.substring(0, 2)))
            ..top = c.substring(0, 2)
            ..topName = nameOf(c.substring(0, 2)),
        );
      } else if (widget.scope == RegionScope.world && c.contains('-')) {
        final parts = c.split('-');
        final names = [nameOf(parts.first)];
        final chain = [(parts.first, names.first)];
        var leaf = c;
        for (var i = 2; i <= parts.length; i++) {
          final code = parts.take(i).join('-');
          final d = i == 2 ? null : (dir == null ? null : await load('$dir/${parts.take(i - 1).join('-')}.json'));
          final n = i == 2 ? nameOf(code) : (d?.byCode(code)?.name ?? code);
          if (i == parts.length) {
            leaf = n;
          } else {
            names.add(n);
            chain.add((code, n));
          }
        }
        out.add(
          _Visit(c, leaf, names.join(' '))
            ..chain = chain
            ..level = _levelOf(c)
            ..top = parts.first
            ..topName = names.first,
        );
      } else {
        out.add(
          _Visit(c, nameOf(c), '')
            ..top = widget.scope == RegionScope.korea ? c.substring(0, 2) : c
            ..topName = nameOf(c),
        );
      }
    }
    out.removeWhere((v) => v.name == v.code); // 지도에 없는 옛 코드
    // 지도와 같은 기준: 그 단계에서 직접 칠했거나, 그 안에 기록이 있으면 다녀온 곳으로 센다.
    final direct = {for (final v in out) v.code};
    final derived = <String, _Visit>{};
    for (final v in out.toList()) {
      final levels = <int>{};
      for (var i = v.chain.length - 1; i >= 0; i--) {
        final (code, name) = v.chain[i];
        if (widget.scope == RegionScope.korea && code.length == 2) continue; // 시도는 시군구 탭에서 세지 않는다
        final lv = _levelOf(code);
        if (lv >= v.level || !levels.add(lv)) continue;
        if (direct.contains(code)) continue;
        final d = derived[code] ??= (_Visit(code, name, [for (final p in v.chain.take(i)) p.$2].join(' '))
          ..level = lv
          ..top = v.top
          ..topName = v.topName
          ..chain = v.chain.take(i).toList());
        d.via.add(v.name);
        d.viaCodes.add(v.code);
      }
    }
    out.addAll(derived.values);
    final touched = _touched();
    for (final v in out) {
      final key = _key(v.code);
      v
        ..color = AppColors.accents[widget.store.colorOf(key) ?? _prefs.accentIndex].color
        ..full = v.via.isEmpty || touched.complete.contains(v.code)
        ..hasPhoto = _photos?.hasPhoto(key) ?? false
        ..inside = [
          for (final o in out)
            if (o.level == v.level + 1 && o.chain.any((p) => p.$1 == v.code)) o.name,
        ];
    }
    // 줄 오른쪽에 한 가지만: 안쪽 기록 수(리 1/12, 읍면동 2곳, 세부 지역 3곳) 또는 사진 수.
    for (final v in out) {
      if (v.via.isNotEmpty) {
        final k = v.via.length;
        if (widget.scope == RegionScope.korea && v.code.startsWith('H')) {
          final n = _ri?.risOf(v.code).length ?? 0;
          v.status = n > 0 && k >= n ? '리 ${commas(n)}곳 모두' : (n > 0 ? '리 $k/$n' : '리 $k곳');
        } else if (widget.scope == RegionScope.korea) {
          // 읍면동 수는 안쪽 기록 수가 아니라 서로 다른 읍면동 수(한 읍면의 리 두 곳은 1곳).
          final emds = {for (final c in v.viaCodes) c.startsWith('L') ? (_ri?.emdOf(c) ?? c) : c};
          v.status = '읍면동 ${commas(emds.length)}곳';
        } else {
          // 세부 기록이 있으면 세부 지역 수만, 없으면 지역 수(같은 현의 현 기록과 시 기록을 둘로 세지 않는다).
          final deep = v.viaCodes.where((c) => _levelOf(c) >= 2).toSet();
          v.status = deep.isNotEmpty ? '세부 지역 ${commas(deep.length)}곳' : '지역 ${commas(k)}곳';
        }
      } else if (_photos?.hasPhoto(_key(v.code)) ?? false) {
        v.status = photoCount(_photos!.count(_key(v.code)));
      }
      v.note = widget.store.noteOf(_key(v.code));
    }
    out.sort((a, b) {
      final g = (a.parent.isEmpty ? a.name : a.parent).compareTo(b.parent.isEmpty ? b.name : b.parent);
      return g != 0 ? g : a.name.compareTo(b.name);
    });
    return out;
  }

  void _zoomBy(double f) {
    final size = _viewerKey.currentContext?.size;
    if (size == null) return;
    final cur = _zoom.value;
    final next = (cur * f).clamp(1.0, _l.maxZoom);
    final focal = _transform.toScene(Offset(size.width / 2, size.height / 2));
    _transform.value = _transform.value.clone()
      ..translateByDouble(focal.dx, focal.dy, 0, 1)
      ..scaleByDouble(next / cur, next / cur, 1, 1)
      ..translateByDouble(-focal.dx, -focal.dy, 0, 1);
  }

  // ---------- 화면 ----------

  @override
  Widget build(BuildContext context) {
    final map = _map;
    final photos = _photos;
    final accent = _prefs.accent.color;
    final ready = map != null && (_l.groupAsset == null || _groups != null);
    return Scaffold(
      // 검색 창의 자판이 지도 크기를 줄이면 찾은 곳으로 옮길 때 화면 계산이 어긋난다(빈 지도).
      resizeToAvoidBottomInset: false,
      backgroundColor: ready ? AppColors.sea : null,
      body: !ready
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : ListenableBuilder(
              listenable: Listenable.merge([widget.store, ?photos]),
              builder: (context, _) {
                final t = _touched();
                RegionFill fill(String c) => _fill(c, t);
                final groups = _groups;
                final prefix = _l.countPrefix;
                final scopePrefix = '${widget.scope.name}:$prefix';
                final count = prefix != null
                    ? {
                        ...widget.store.visitedKeys.where((k) => k.startsWith(scopePrefix)),
                        ...?_photos?.keys.where((k) => k.startsWith(scopePrefix)),
                        // 리를 다녀온 읍면동도 다녀온 읍면동으로 센다(목록과 같은 기준).
                        if (prefix == 'H') ...t.riPerEmd.keys.map(_key),
                      }.length
                    : _l.countGroups && groups != null
                    ? groups.regions
                          .where(
                            (g) =>
                                widget.store.isVisited(_key(g.code)) ||
                                t.sgg.contains(g.code) ||
                                _photos?.hasPhoto(_key(g.code)) == true,
                          )
                          .length
                    : map.regions.where((r) {
                        // 위 단계 색이 보이는 곳은 세지 않는다.
                        return _photos?.hasPhoto(_key(r.code)) == true ||
                            widget.store.isVisited(_key(r.code)) ||
                            t.sgg.contains(r.code) ||
                            t.sido.contains(r.code);
                      }).length;
                final sel = _selected;
                final total = prefix == 'H'
                    ? (_detailIndex?.values.fold<int>(0, (a, b) => a + b) ?? 0)
                    : prefix == 'L'
                    ? (_ri?.total ?? 0)
                    : _l.countGroups && groups != null
                    ? groups.regions.length
                    : map.regions.length;
                const area = '';
                _summaryLine = total > 0
                    ? '$area${_l.unit} ${commas(total)}곳 중 ${commas(count)}곳 방문 ${percent(count, total)}'.trimRight()
                    : '$area방문 ${_l.unit} ${commas(count)}곳';
                // 기록이 바뀌면 단계별 방문 수(머리글 세 줄)를 다시 센다.
                // 개수가 같아도 곳이 바뀌면(리 하나를 빼고 다른 리를 넣기) 다시 센다.
                final sig =
                    '${Object.hashAllUnordered(widget.store.visitedKeys)}|'
                    '${Object.hashAllUnordered(_photos?.keys ?? const <String>{})}|${_ri != null}|${_countries.join(',')}';
                if (sig != _summarySig) {
                  _summarySig = sig;
                  scheduleMicrotask(_refreshSummary);
                }
                final only = _countries, shown = _shownLevels;
                if (only.isNotEmpty) {
                  final (unit, n, all) = _levelSummary[_layer];
                  _summaryLine = '$unit ${commas(all)}곳 중 ${commas(n)}곳 방문 ${percent(n, all)}'.trimRight();
                }
                // 아래에서 위로 쌓아 찾기 칸이 지도 위에 그려지게 한다(지도는 칸 뒤까지 이어진다).
                return Column(
                  verticalDirection: VerticalDirection.up,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: RepaintBoundary(
                              key: _shotKey,
                              child: ColoredBox(
                                color: AppColors.sea,
                                // 좌우로 이어 그린 지도는 가운데 한 장 밖도 누를 수 있게 지도 바깥에서 누른 곳을 받는다.
                                child: GestureDetector(
                                  // 지도 틀 밖(독도처럼 오른쪽 바깥에 그린 섬)을 눌러도 받도록 늘 바깥에서 받는다.
                                  onTapUp: (d) {
                                    final size = _viewSize;
                                    if (size != null) _onTap(map, _transform.toScene(d.localPosition), size);
                                  },
                                  child: InteractiveViewer(
                                    key: _viewerKey,
                                    clipBehavior: Clip.none,
                                    transformationController: _transform,
                                    minScale: 1,
                                    maxScale: _l.maxZoom,
                                    boundaryMargin: const EdgeInsets.all(double.infinity),
                                    onInteractionUpdate: (d) {
                                      // 한 손가락으로 밀면 따라가기를 멈춘다(두 손가락 확대는 그대로 따라간다).
                                      if (_follow && d.pointerCount == 1 && d.focalPointDelta != Offset.zero) {
                                        setState(() => _follow = false);
                                      }
                                    },
                                    child: LayoutBuilder(
                                      builder: (context, c) {
                                        final size = c.biggest;
                                        if (_viewSize != size) {
                                          final old = _viewSize;
                                          _viewSize = size;
                                          _view.rect = null; // 크기가 바뀌면 처음부터 다시 잰다
                                          if (old != null && _placed) {
                                            // 폴드를 펴거나 접어 화면 크기가 바뀌면 보던 곳(고른 곳)을 가운데에 다시 둔다.
                                            WidgetsBinding.instance.addPostFrameCallback((_) => _onResize(old));
                                          }
                                        }
                                        if (_view.rect == null) {
                                          WidgetsBinding.instance.addPostFrameCallback((_) => _updateView());
                                        }
                                        if (!_placed) {
                                          WidgetsBinding.instance.addPostFrameCallback((_) => _placeInitial());
                                        }
                                        return Semantics(
                                          label: '${widget.title} 지도',
                                          hint: '지도에서 지역을 고른 뒤 칠하기를 누르세요.',
                                          child: GestureDetector(
                                            key: const Key('coloring-map'),
                                            behavior: HitTestBehavior.opaque,
                                            child: RepaintBoundary(
                                              child: CustomPaint(
                                                size: size,
                                                painter: MapPainter(
                                                  map: map,
                                                  groups: _groups,
                                                  detailOf: _detailOf,
                                                  groupLabelZoom: _l.groupLabelZoom,
                                                  adaptiveGroupLabels: _l.adaptiveGroupLabels,
                                                  wrapX: _l.wrapX,
                                                  only: only,
                                                  view: _view,
                                                  // 독도는 아주 작아 칠한 색이 안 보일 때가 많으므로 이름을 늘 적는다.
                                                  landmarks: widget.scope == RegionScope.korea
                                                      ? const [(Offset(1067.1, 249.9), '독도')]
                                                      : const [],
                                                  colors: MapColors(accent: accent),
                                                  fillOf: fill,
                                                  zoom: _zoom,
                                                  selected: sel,
                                                  me: _sharing || _me.fix == null
                                                      ? null
                                                      : (
                                                          GeoProjection.toMap(widget.scope, _me.fix!.lat, _me.fix!.lon),
                                                          _me.fix!.accuracy /
                                                              1000 *
                                                              GeoProjection.perKm(widget.scope, _me.fix!.lat),
                                                        ),
                                                  selectedNote: sel == null ? null : _partialNote(sel),
                                                  textScale: MediaQuery.textScalerOf(context).scale(1),
                                                  fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: CustomMultiChildLayout(
                              delegate: _BottomLayout(),
                              children: [
                                LayoutId(
                                  id: 'gps',
                                  child: _GpsButtons(
                                    onLocate: _locate,
                                    onOff: _me.stop,
                                    locating: _me.busy,
                                    tracking: _me.tracking,
                                    following: _follow,
                                  ),
                                ),
                                LayoutId(
                                  id: 'zoom',
                                  child: _ZoomButtons(
                                    onIn: () => _zoomBy(1.8),
                                    onOut: () => _zoomBy(1 / 1.8),
                                    // 지역 창이 열리면 지도를 덜 가리게 두 개만 둔다.
                                    onReset: sel != null
                                        ? null
                                        : () {
                                            if (_follow) setState(() => _follow = false);
                                            if (_countries.isNotEmpty) {
                                              _fitCountries();
                                            } else {
                                              _transform.value = Matrix4.identity();
                                            }
                                          },
                                  ),
                                ),
                                if (sel != null)
                                  LayoutId(
                                    id: 'panel',
                                    child: KeyedSubtree(
                                      key: _panelKey,
                                      child: _DragToClose(
                                        key: ValueKey('drag-${sel.code}'),
                                        onClose: () => setState(() => _selected = null),
                                        child: _regionCard(sel, fill(sel.code), photos),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    _Header(
                      hint: widget.scope == RegionScope.korea ? '국내 지역 찾기' : '지역 찾기',
                      country: _countryName,
                      onCountry: widget.scope == RegionScope.world ? _pickCountry : null,
                      lines: [for (final i in shown) _levelSummary[i]],
                      layers: math.min(widget.layers.length, shown.length),
                      layer: shown.indexOf(_layer),
                      onLevelList: (i) => _openVisits(tab: shown[i]),
                      onSearch: () => _openVisits(search: true),
                      onShare: _share,
                      onLayer: (i) {
                        setState(() {
                          _layer = shown[i];
                          _selected = null;
                        });
                        _keepView();
                        _loadLayer();
                      },
                    ),
                  ],
                );
              },
            ),
    );
  }

  /// 일부만 다녀온 곳이면 고른 이름표에 붙일 '2/17'(안쪽 몇 곳 중 몇 곳). 아니면 null.
  String? _partialNote(RegionShape sel) {
    if (widget.store.isVisited(_key(sel.code))) return null;
    final isEmd = _map?.byCode(sel.code) == null;
    final ris = isEmd ? (_ri?.risOf(sel.code) ?? const <Ri>[]) : const <Ri>[];
    if (ris.isNotEmpty) {
      final done = ris.where((r) => widget.store.isVisited(_key(r.code))).length;
      return done > 0 && done < ris.length ? '$done/${ris.length}' : null;
    }
    if (isEmd && widget.scope == RegionScope.korea) return null;
    if (widget.scope == RegionScope.korea && sel.code.length == 2) return null;
    final inside = _insideCount(sel.code);
    final total =
        _detailOf(sel.code)?.regions.length ??
        _detailIndex?[sel.code] ??
        (_l.countGroups && isEmd && _groups?.byCode(sel.code) != null
            ? _map?.regions.where((r) => r.group == sel.code).length
            : null);
    return inside > 0 && total != null && inside < total ? '$inside/$total' : null;
  }

  Widget _regionCard(RegionShape sel, RegionFill f, PhotoStore? photos) {
    final key = _key(sel.code);
    // 나눠 칠하는 안쪽 지역(읍면동, 나라 안 지역)인지: 바탕 지도에 없는 코드다.
    final isEmd = _map?.byCode(sel.code) == null;
    final parent = isEmd
        ? _shapeOf(sel.group)
        : (_l.countGroups && sel.group != null && sel.group != sel.code ? _groups?.byCode(sel.group!) : null);
    // 위 단계 이름을 모두 잇는다(경기도 가평군, 일본 간사이).
    final names = <String>[];
    var up = sel.group;
    final seen = {sel.code};
    while (up != null && seen.add(up)) {
      final s = _shapeOf(up) ?? _groups?.byCode(up);
      if (s == null) break;
      names.insert(0, s.name);
      up = s.group;
    }
    final path = names.join(' ');
    final ris = isEmd ? (_ri?.risOf(sel.code) ?? const <Ri>[]) : const <Ri>[];
    final riDone = ris.where((r) => widget.store.isVisited(_key(r.code))).length;
    final visited = widget.store.isVisited(key);
    final canDetail = _l.detailAssetDir != null && !_l.autoDetail && (_detailIndex?.containsKey(sel.code) ?? !isEmd);
    final inside = visited || (isEmd && widget.scope == RegionScope.korea) ? 0 : _insideCount(sel.code);
    // 나눌 수 있는 곳의 안쪽 지역 수(일본 9곳 등). 시도는 세지 않는다.
    final detailTotal = widget.scope == RegionScope.korea && sel.code.length == 2
        ? null
        : (_detailOf(sel.code)?.regions.length ??
              _detailIndex?[sel.code] ??
              (_l.countGroups && isEmd && _groups?.byCode(sel.code) != null
                  ? _map?.regions.where((r) => r.group == sel.code).length
                  : null));
    final anc = visited ? null : _paintedAncestor(sel.code);
    final colorIndex = widget.store.colorOf(anc == null ? key : _key(anc));
    final hasPhoto = photos?.hasPhoto(key) ?? false;
    final innerUnit = widget.scope == RegionScope.korea && sel.code.length == 2 ? '시군구' : _l.detailUnit;
    final tour = Tour.instance;
    final status = (visited || tour.active && tour.fill.contains(key))
        ? (hasPhoto
              ? '다녀왔어요, ${photoCount(photos!.count(key))}'
              : tour.photoOf(key) != null
              ? '다녀왔어요, ${photoCount(1)}'
              : '다녀왔어요')
        : riDone > 0 && riDone >= ris.length
        ? '리 ${commas(ris.length)}곳 모두 방문'
        : riDone > 0
        ? '리 ${commas(ris.length)}곳 중 ${commas(riDone)}곳 방문'
        : inside > 0 && detailTotal != null && inside >= detailTotal
        ? '$innerUnit ${commas(detailTotal)}곳 모두 방문'
        : inside > 0
        ? (detailTotal != null
              ? '$innerUnit ${commas(detailTotal)}곳 중 ${commas(inside)}곳 방문'
              : '$innerUnit ${commas(inside)}곳 방문')
        : anc != null
        ? '${_nameOf(anc)} 색으로 표시 중'
        : '방문 기록 없음';
    // 칠하기 버튼은 누른 뒤 생길 일을 말한다.
    // 안 칠한 곳에서 점을 고르면 그 색은 칠하기를 눌러야 저장된다.
    final pending = !visited && _pending?.$1 == sel.code ? _pending!.$2 : null;
    // 버튼에는 늘 지명을 넣어 무엇이 저장되는지 바로 보이게 한다(군위군 칠하기).
    final paintLabel = anc != null ? '${sel.name} 따로 칠하기' : '${sel.name} 칠하기';
    // 빗금(안쪽만 다녀온 곳)에는 실제로 다녀온 곳 이름을 붙인다.
    final visitedNames = visited
        ? null
        : riDone > 0
        ? _namesLine(ris.where((r) => widget.store.isVisited(_key(r.code))).map((r) => r.name))
        : inside > 0
        ? _namesLine(_insideCodes(sel.code).map(_anyName))
        : null;
    // 안쪽 지도가 있는데 지금 탭에서 안 보이면, 바로 들어가는 길을 둔다.
    final sub = _subRegions(sel);
    final set = _openSet?.$1 == sel.code
        ? _openSet!.$2
        : (pending ?? colorIndex ?? _prefs.accentIndex) ~/ AppColors.setSize;
    void pick(int i, bool again) => visited
        ? widget.store.setColor(key, i == _prefs.accentIndex ? null : i)
        : setState(() => _pending = again ? null : (sel.code, i));
    return _RegionCard(
      title: sel.name,
      path: path,
      status: status,
      names: visitedNames,
      photo: photos?.imageFor(key) ?? tour.photoOf(key),
      onViewPhoto: (i) => _viewPhotos(sel, i),
      photoFiles: photos?.filesOf(key) ?? const [],
      note: visited || tour.active && tour.fill.contains(key) ? widget.store.noteOf(key) : null,
      onNote: () => _openNote(sel),
      paintLabel: paintLabel,
      subLabel: sub == null ? null : '${sub.$1} ${commas(sub.$2)}곳 보기',
      onSub: () => _openSub(sel),
      swatch: colorIndex == null ? _prefs.accent.color : AppColors.accents[colorIndex].color,
      colorIndex: visited ? (colorIndex ?? _prefs.accentIndex) : pending,
      colorSet: set * AppColors.setSize,
      onPickColor: (i) => pick(i, pending == i),
      onMoreColors: () async {
        final s = await showColorSheet(context, selected: set);
        if (s != null && mounted) setState(() => _openSet = (sel.code, s));
      },
      // 버튼에 칠해질 색을 늘 보여 준다(색을 안 골랐으면 기본 방문 색).
      paintColor: AppColors.accents[pending ?? _prefs.accentIndex].color,
      amount: f.amount,
      visited: visited,
      hasPhoto: hasPhoto,
      canPhoto: photos != null,
      detailed: canDetail ? _prefs.isDetailed(sel.code) : null,
      detailTitle: '${_l.detailUnit}별로 칠하기',
      detailHint: _l.detailHint
          .replaceAll('{name}', withObj(sel.name))
          .replaceAll('{n}개', detailTotal == null ? '큰' : '$detailTotal개'),
      riLabel: ris.isNotEmpty && isEmd ? (riDone > 0 ? '다녀온 리 수정' : '리 ${commas(ris.length)}곳 보기') : null,
      backLabel: parent == null || !_l.showBack ? null : '${parent.name} 전체 보기',
      onColor: () async {
        final c = pending;
        setState(() => _pending = null);
        if (c != null && c != _prefs.accentIndex) {
          await widget.store.setColor(key, c);
        } else {
          await widget.store.toggle(key);
        }
      },
      onClear: () => _clear(sel),
      onPhoto: () => _pickPhoto(sel),
      onDetail: (v) => _prefs.setDetailed(sel.code, v),
      onRi: () => _openRiSheet(sel),
      onBack: () => setState(() => _selected = parent),
      onClose: () => setState(() => _selected = null),
    );
  }
}

extension on List<int> {
  List<int> ifEmpty(List<int> other) => isEmpty ? other : this;
}

// ======================================================================
// 위젯 조각
// ======================================================================

/// 지도 아래쪽에 뜨는 것들: 지역 창은 바닥에 붙고, GPS와 확대 버튼은 늘 그 위 양쪽 끝에 놓인다.
/// 자리가 모자라면 확대 버튼부터 숨긴다(두 손가락 확대는 그대로 된다).
class _BottomLayout extends MultiChildLayoutDelegate {
  static const _gap = 12.0;

  @override
  void performLayout(Size size) {
    var bottom = size.height;
    if (hasChild('panel')) {
      final p = layoutChild('panel', BoxConstraints.tightFor(width: size.width));
      bottom -= p.height;
      positionChild('panel', Offset(0, bottom));
    }
    for (final id in ['gps', 'zoom']) {
      final s = layoutChild(id, BoxConstraints.loose(Size(size.width, double.infinity)));
      final y = bottom - _gap - s.height;
      positionChild(id, Offset(y < _gap ? -9999 : (id == 'gps' ? _gap : size.width - _gap - s.width), y));
    }
  }

  @override
  bool shouldRelayout(_BottomLayout old) => false;
}

/// 지도 위에 떠 있는 찾기 칸. 왼쪽에 나라 고르기(해외), 오른쪽에 공유, 아래에 단계 탭이 한 덩어리로 붙는다.
class _Header extends StatelessWidget {
  const _Header({
    required this.hint,
    required this.layers,
    required this.layer,
    required this.onLayer,
    required this.onSearch,
    required this.onShare,
    required this.onLevelList,
    required this.lines,
    this.country,
    this.onCountry,
  });

  /// 골라 둔 나라 이름(없으면 모든 나라)과 나라 고르기. 국내 지도에는 없다.
  final String? country;
  final VoidCallback? onCountry;

  /// 단계별 (단위, 다녀온 수, 전체 수).
  final List<(String, int, int)> lines;

  /// 찾기 칸에 적힌 말
  final String hint;

  /// 지도 탭 수(앞에서부터 이만큼의 단계가 탭).
  final int layers;
  final ValueChanged<int> onLevelList;
  final int layer;
  final ValueChanged<int> onLayer;
  final VoidCallback onSearch;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final div = SizedBox(height: 24, child: VerticalDivider(width: 1, thickness: 1, color: AppColors.landEdge));
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
        child: Material(
          color: AppColors.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: AppColors.floatEdge),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 50,
                child: LayoutBuilder(
                  builder: (context, c) => Row(
                    children: [
                      if (onCountry != null) ...[
                        Semantics(
                          button: true,
                          label: '나라 고르기, ${country ?? '모든 나라'}',
                          excludeSemantics: true,
                          child: InkWell(
                            key: const Key('country-pick'),
                            onTap: onCountry,
                            child: Container(
                              height: 50,
                              constraints: BoxConstraints(maxWidth: c.maxWidth * 0.46),
                              padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      country ?? '모든 나라',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  Icon(Icons.expand_more, size: 22, color: AppColors.ink),
                                ],
                              ),
                            ),
                          ),
                        ),
                        div,
                      ],
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: '지역 검색',
                          excludeSemantics: true,
                          child: InkWell(
                            key: const Key('region-find'),
                            onTap: onSearch,
                            child: Container(
                              height: 50,
                              padding: EdgeInsets.only(left: onCountry == null ? 16 : 12, right: 4),
                              child: Row(
                                children: [
                                  Icon(Icons.search, size: 24, color: AppColors.ink),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        hint,
                                        maxLines: 1,
                                        style: TextStyle(fontSize: 16.5, color: AppColors.muted),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('share-map'),
                        tooltip: '지도 공유',
                        onPressed: onShare,
                        icon: Icon(Icons.ios_share, color: AppColors.ink, size: 22),
                      ),
                      const SizedBox(width: 2),
                    ],
                  ),
                ),
              ),
              Container(height: 1, color: AppColors.line),
              _LevelBar(
                key: const Key('map-summary'),
                lines: lines,
                tabs: layers,
                selected: layer,
                onSelect: onLayer,
                onList: onLevelList,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 지도 단계 탭이면서 단계별 방문 수. 칸마다 위에 단위와 비율, 아래에 '15 / 256'.
/// 탭과 방문 수가 같은 말(시군구, 읍면동)을 두 줄로 되풀이하지 않게 하나로 합쳐, 그 자리만큼 글자를 키웠다.
/// 지도 탭이 없는 단계(리)는 누르면 그 단계의 목록을 연다.
class _LevelBar extends StatelessWidget {
  const _LevelBar({
    super.key,
    required this.lines,
    required this.tabs,
    required this.selected,
    required this.onSelect,
    required this.onList,
  });

  final List<(String, int, int)> lines;

  /// 앞에서부터 지도 탭인 칸 수.
  final int tabs;
  final int selected;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onList;

  Widget _cell(int i, TextScaler top, TextScaler count) {
    const tab = [FontFeature.tabularFigures()];
    final (unit, n, total) = lines[i];
    final isTab = i < tabs, on = isTab && i == selected;
    final rate = total > 0 ? percent(n, total) : '';
    Widget fit(Widget child) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: child);
    return Expanded(
      child: Semantics(
        selected: on,
        button: true,
        child: InkWell(
          onTap: () => isTab ? onSelect(i) : onList(i),
          child: Container(
            padding: EdgeInsets.fromLTRB(i == 0 ? 16 : 12, 7, 8, 0),
            decoration: BoxDecoration(
              color: on ? AppColors.tint.withValues(alpha: 0.10) : null,
              border: i == 0 ? null : Border(left: BorderSide(color: AppColors.line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                fit(
                  Row(
                    children: [
                      Text(
                        unit,
                        maxLines: 1,
                        textScaler: top,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.3,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          color: AppColors.ink,
                        ),
                      ),
                      if (rate.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(
                            rate,
                            maxLines: 1,
                            textScaler: top,
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: AppColors.tint,
                              fontFeatures: tab,
                            ),
                          ),
                        ),
                      if (!isTab) Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                fit(
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: commas(n),
                          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
                        ),
                        if (total > 0) TextSpan(text: ' / ${commas(total)}'),
                      ],
                    ),
                    maxLines: 1,
                    textScaler: count,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                      color: AppColors.ink,
                      fontFeatures: tab,
                    ),
                  ),
                ),
                // 고른 칸 밑줄. 둥근 모서리에 잘리지 않게 글자 폭 안쪽에 둔다.
                Container(height: 3, margin: const EdgeInsets.only(top: 5, right: 6), color: on ? AppColors.ink : null),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const tab = [FontFeature.tabularFigures()];
      final room = box.maxWidth / lines.length - 26;
      final top = _evenScale(context, [
        for (final (i, (unit, n, total)) in lines.indexed)
          TextSpan(
            children: [
              TextSpan(
                text: unit,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              TextSpan(
                text: total > 0 ? percent(n, total) : '',
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, fontFeatures: tab),
              ),
              // 이름과 비율 사이, 목록 칸은 화살표 자리까지
              TextSpan(text: i < tabs ? '  ' : '      ', style: const TextStyle(fontSize: 14.5)),
            ],
          ),
      ], room);
      final count = _evenScale(context, [
        for (final (_, n, total) in lines)
          TextSpan(
            children: [
              TextSpan(
                text: commas(n),
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, fontFeatures: tab),
              ),
              TextSpan(
                text: ' / ${commas(total)}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, fontFeatures: tab),
              ),
            ],
          ),
      ], room);
      return _row(top, count);
    },
  );

  Widget _row(TextScaler top, TextScaler count) => Row(
    children: [
      Expanded(
        flex: tabs,
        child: Row(key: const Key('layer-tabs'), children: [for (var i = 0; i < tabs; i++) _cell(i, top, count)]),
      ),
      for (var i = tabs; i < lines.length; i++) _cell(i, top, count),
    ],
  );
}

/// 나란한 칸의 글자가 칸마다 다르게 줄지 않도록, 가장 긴 것이 들어가는 배율 하나를 함께 쓴다.
TextScaler _evenScale(BuildContext context, List<InlineSpan> texts, double room) {
  final base = MediaQuery.textScalerOf(context);
  final style = DefaultTextStyle.of(context).style;
  var widest = 0.0;
  for (final t in texts) {
    final p = TextPainter(
      text: TextSpan(style: style, children: [t]),
      textDirection: TextDirection.ltr,
      textScaler: base,
      maxLines: 1,
    )..layout();
    widest = math.max(widest, p.width);
    p.dispose();
  }
  return widest <= room ? base : TextScaler.linear(base.scale(100) / 100 * room / widest);
}

/// 여러 칸 중 하나를 고르는 전환 버튼. 한 테두리를 선으로 나누고, 고른 칸은 끝까지 청록으로 채운다.
/// 고르지 않은 칸도 진한 글자로 눌러 바꿀 수 있는 버튼임이 보이게 한다.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({
    required this.labels,
    required this.keys,
    required this.selected,
    required this.onSelect,
    this.expand = false,
  });

  final List<String> labels;
  final List<Key> keys;
  final int selected;
  final ValueChanged<int> onSelect;

  /// true면 칸을 같은 너비로 늘려 줄을 채운다.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final edge = BorderSide(color: AppColors.tint);
    Widget cell(int i) => Semantics(
      selected: i == selected,
      button: true,
      child: Material(
        color: i == selected ? AppColors.tint : AppColors.card,
        shape: i == 0 ? null : Border(left: edge),
        child: InkWell(
          key: keys[i],
          onTap: () => onSelect(i),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                labels[i],
                maxLines: 1,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: i == selected ? FontWeight.w700 : FontWeight.w600,
                  color: i == selected ? AppColors.onTint : AppColors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Material(
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(side: edge, borderRadius: BorderRadius.circular(6)),
      child: SizedBox(
        height: 44,
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [for (var i = 0; i < labels.length; i++) expand ? Expanded(child: cell(i)) : cell(i)],
        ),
      ),
    );
  }
}

/// 지도 단계 고르기. 실행 버튼과 헷갈리지 않게 밑줄 탭으로 둔다.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.labels, required this.selected, required this.onSelect});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    // 화면 너비를 나눠 쓰는 큰 탭(누르기 쉽게 높이 52).
    return LayoutBuilder(
      builder: (context, box) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: _evenScale(context, [
            for (final l in labels)
              TextSpan(
                text: l,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
          ], box.maxWidth / labels.length - 14),
        ),
        child: _row(),
      ),
    );
  }

  Widget _row() {
    final accent = AppColors.ink;
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Semantics(
              selected: i == selected,
              button: true,
              child: InkWell(
                onTap: () => onSelect(i),
                child: Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: i == selected ? accent : Colors.transparent, width: 3)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  // 글자를 크게 해도 '읍면동 3,557'이 두 줄로 꺾여 잘리지 않게 한 줄에 맞춘다.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 확대·축소·전체 보기. 지도 앱처럼 한 묶음으로 붙여 둔다.
class _ZoomButtons extends StatelessWidget {
  const _ZoomButtons({required this.onIn, required this.onOut, required this.onReset});

  final VoidCallback onIn;
  final VoidCallback onOut;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    Widget b(IconData icon, String tip, VoidCallback f) => Tooltip(
      message: tip,
      child: InkWell(
        onTap: f,
        child: SizedBox(width: 48, height: 48, child: Icon(icon, size: 22, color: AppColors.ink)),
      ),
    );
    final div = SizedBox(width: 48, child: Divider(height: 1, thickness: 1, color: AppColors.line));
    return Material(
      key: const Key('zoom-controls'),
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: AppColors.floatEdge),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          b(Icons.add, '확대', onIn),
          div,
          b(Icons.remove, '축소', onOut),
          if (onReset case final f?) ...[div, b(Icons.fit_screen_outlined, '전체 보기', f)],
        ],
      ),
    );
  }
}

/// GPS 버튼과 끄기 버튼. 한 손으로 쥐고 엄지가 닿는 지도 왼쪽 아래에 두고, 지역 창이 열리면 그 위로 올라간다.
class _GpsButtons extends StatelessWidget {
  const _GpsButtons({
    required this.onLocate,
    required this.onOff,
    required this.locating,
    required this.tracking,
    required this.following,
  });

  final VoidCallback onLocate;
  final VoidCallback onOff;
  final bool locating;

  /// 위치를 받는 중인지, 그리고 지도가 따라 움직이는 중인지.
  final bool tracking;
  final bool following;

  @override
  Widget build(BuildContext context) {
    final blue = AppColors.dark ? const Color(0xFF6FAEFF) : MapPainter.meColor;
    final on = tracking || locating;
    return Material(
      key: const Key('gps-controls'),
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: AppColors.floatEdge),
      ),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.1,
        child: SizedBox(
          height: 48,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                toggled: on,
                label: 'GPS',
                excludeSemantics: true,
                child: InkWell(
                  key: const Key('gps-switch'),
                  onTap: on ? onOff : onLocate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      children: [
                        Text(
                          'GPS',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink),
                        ),
                        const SizedBox(width: 8),
                        SquareSwitch(value: on, color: blue),
                      ],
                    ),
                  ),
                ),
              ),
              // 켜 두면 옆에 조준 버튼: 지도를 밀어 벗어났을 때 내 위치로 돌아온다.
              if (on) ...[
                Container(width: 1, color: AppColors.line),
                Tooltip(
                  message: '현재 위치',
                  child: InkWell(
                    key: const Key('my-location'),
                    onTap: locating ? null : onLocate,
                    child: SizedBox(
                      width: 48,
                      child: Center(
                        child: locating
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : Icon(
                                following ? Icons.my_location : Icons.location_searching,
                                size: 22,
                                color: following ? blue : AppColors.ink,
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RegionCard extends StatelessWidget {
  const _RegionCard({
    required this.title,
    required this.path,
    required this.status,
    this.names,
    required this.photo,
    required this.onViewPhoto,
    required this.photoFiles,
    required this.note,
    required this.onNote,
    required this.paintLabel,
    required this.subLabel,
    required this.onSub,
    required this.swatch,
    required this.colorIndex,
    required this.colorSet,
    required this.onPickColor,
    required this.onMoreColors,
    this.paintColor,
    required this.amount,
    required this.visited,
    required this.hasPhoto,
    required this.canPhoto,
    required this.detailed,
    required this.detailTitle,
    required this.detailHint,
    required this.riLabel,
    required this.backLabel,
    required this.onColor,
    required this.onClear,
    required this.onPhoto,
    required this.onDetail,
    required this.onRi,
    required this.onBack,
    required this.onClose,
  });

  /// 작은 사진을 누르면 크게 본다
  final ValueChanged<int> onViewPhoto;

  /// 넣은 사진 파일(첫 장이 지도에 보이는 사진).
  final List<File> photoFiles;

  /// 방문 날짜와 메모. 다녀온 곳이 아니면 null(줄을 두지 않는다).
  final VisitNote? note;
  final VoidCallback onNote;

  /// 칠하기 버튼 글자(칠하기, 네야가와시 따로 칠하기, 성주군 전체 칠하기)
  final String paintLabel;

  /// 안쪽 지역으로 들어가는 버튼(하위 지역 137곳 보기). 없으면 null.
  final String? subLabel;
  final VoidCallback onSub;
  final String title;
  final String path;
  final String status;

  /// 안쪽에서 다녀온 곳 이름(빗금의 까닭).
  final String? names;
  final ui.Image? photo;
  final Color swatch;

  /// 칠한 곳이면 지금 색 번호. 안 칠했으면 null.
  final int? colorIndex;

  /// 점으로 늘어놓을 여섯 색의 첫 번호
  final int colorSet;
  final ValueChanged<int> onPickColor;
  final VoidCallback onMoreColors;

  /// 칠하기 버튼에 붙일 색(기본과 다른 색을 골랐을 때)
  final Color? paintColor;
  final double amount;
  final bool visited;
  final bool hasPhoto;
  final bool canPhoto;

  /// null이면 나누기 설정을 보이지 않는다.
  final bool? detailed;
  final String detailTitle;
  final String detailHint;
  final String? riLabel;
  final String? backLabel;
  final VoidCallback onColor;
  final VoidCallback onClear;
  final VoidCallback onPhoto;
  final ValueChanged<bool> onDetail;
  final VoidCallback onRi;
  final VoidCallback onBack;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    // 지도 아래에 붙는 판. 위 모서리만 둥글려 지도 위로 올라온 것임을 보인다.
    return Container(
      key: const Key('selection-panel'),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        border: Border.all(color: AppColors.floatEdge, strokeAlign: BorderSide.strokeAlignOutside),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 끌어내려 닫는 손잡이.
          Center(
            child: Container(
              key: const Key('panel-handle'),
              margin: const EdgeInsets.only(top: 6),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.muted.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 8, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: title,
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                if (path.isNotEmpty)
                                  TextSpan(
                                    text: '  ${keepWords(path)}',
                                    style: TextStyle(fontSize: 14, color: AppColors.muted),
                                  ),
                              ],
                            ),
                            // 긴 주소(전남광주통합특별시 순천시)도 잘리지 않게.
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              // 상태 표시: 버튼과 다르게 작은 점과 글자만 쓴다.
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: amount > 0 || visited ? swatch : null,
                                  border: Border.all(color: amount > 0 || visited ? swatch : AppColors.muted),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  status,
                                  style: TextStyle(fontSize: 14.5, color: AppColors.ink),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          if (names != null)
                            Padding(
                              padding: const EdgeInsets.only(left: 14, top: 1),
                              child: Text(
                                names!,
                                key: const Key('visited-names'),
                                style: TextStyle(fontSize: 14, color: AppColors.muted),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '닫기',
                      icon: Icon(Icons.close, size: 22, color: AppColors.muted),
                      onPressed: onClose,
                    ),
                  ],
                ),
                if (photo != null || hasPhoto) _PhotoStrip(first: photo, files: photoFiles, onView: onViewPhoto),
                const SizedBox(height: 10),
                // 이 지역만 다른 색으로: 누르면 그 색으로 칠한다. 첫 점이 제목, 버튼과 왼쪽 줄이 맞는다.
                Row(
                  key: const Key('region-colors'),
                  children: [
                    for (var i = colorSet; i < colorSet + AppColors.setSize; i++)
                      Expanded(
                        child: ColorDot(
                          color: AppColors.accents[i].color,
                          label: '${AppColors.accents[i].name} 색',
                          selected: colorIndex == i,
                          onTap: () => onPickColor(i),
                        ),
                      ),
                    // 여섯 색 말고 다른 조합에서 고르기
                    IconButton(
                      key: const Key('more-colors'),
                      tooltip: '다른 색',
                      icon: Icon(Icons.palette_outlined, size: 24, color: AppColors.ink),
                      onPressed: onMoreColors,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // 이 지역에 할 일은 버튼으로 한 줄에. 삭제는 테두리 없는 붉은 글자로 오른쪽 끝에 떼어 둔다(누르면 확인창).
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.only(right: 4),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    runSpacing: 8,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (!visited)
                            _Chip(
                              key: const Key('paint-button'),
                              label: paintLabel,
                              onTap: onColor,
                              filled: true,
                              icon: Icons.brush_outlined,
                              mark: paintColor,
                            ),
                          if (canPhoto)
                            _Chip(
                              key: const Key('photo-button'),
                              label: '사진 추가',
                              icon: Icons.add_photo_alternate_outlined,
                              onTap: onPhoto,
                            ),
                        ],
                      ),
                      if (visited)
                        TextButton(
                          onPressed: onClear,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            textStyle: const TextStyle(
                              fontFamily: 'Pretendard',
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: const Text('기록 삭제'),
                        ),
                    ],
                  ),
                ),
                // 다른 단계로 옮겨 가는 길은 버튼이 아니라 목록 줄로 나눈다.
                if (note != null || subLabel != null || riLabel != null || backLabel != null)
                  const SizedBox(height: 12),
                if (note case final n?)
                  _LinkRow(
                    key: const Key('visit-note'),
                    label: n.isEmpty ? '날짜와 메모 추가' : (n.date.isEmpty ? n.memo : n.dateLabel),
                    detail: n.date.isEmpty ? null : n.memo,
                    onTap: onNote,
                  ),
                if (subLabel != null) _LinkRow(key: const Key('sub-regions'), label: subLabel!, onTap: onSub),
                if (riLabel != null) _LinkRow(label: riLabel!, onTap: onRi),
                if (backLabel != null) _LinkRow(label: backLabel!, onTap: onBack),
                if (detailed != null) ...[
                  const SizedBox(height: 6),
                  MergeSemantics(
                    child: InkWell(
                      onTap: () => onDetail(!detailed!),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 6, 4, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    detailTitle,
                                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                                  ),
                                ),
                                SquareSwitch(key: const Key('detail-switch'), value: detailed!, onChanged: onDetail),
                              ],
                            ),
                            if (detailHint.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: Text(
                                  detailHint,
                                  style: TextStyle(fontSize: 14, color: AppColors.muted, height: 1.4),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 지역 창의 사진 줄. 여러 장이면 옆으로 밀어 보고, 누르면 그 사진부터 크게 본다.
class _PhotoStrip extends StatelessWidget {
  const _PhotoStrip({required this.first, required this.files, required this.onView});

  /// 지도에 보이는 첫 사진(이미 풀어 둔 것). 푸는 중이면 자리만 잡아 둔다.
  final ui.Image? first;
  final List<File> files;
  final ValueChanged<int> onView;

  static const _side = 84.0;

  @override
  Widget build(BuildContext context) {
    final px = (_side * MediaQuery.devicePixelRatioOf(context)).round();
    return Container(
      height: _side,
      margin: const EdgeInsets.only(top: 10, right: 0),
      child: ListView.separated(
        key: const Key('photo-strip'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(right: 12),
        itemCount: math.max(1, files.length),
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) => Semantics(
          button: true,
          label: files.length > 1 ? '사진 ${i + 1} 크게 보기' : '사진 크게 보기',
          child: GestureDetector(
            key: Key(i == 0 ? 'photo-thumb' : 'photo-thumb-$i'),
            onTap: () => onView(i),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox.square(
                dimension: _side,
                child: i == 0
                    ? ColoredBox(
                        color: AppColors.raised,
                        child: RawImage(image: first, fit: BoxFit.cover),
                      )
                    : Image(
                        image: ResizeImage(FileImage(files[i]), width: px, height: px, policy: ResizeImagePolicy.fit),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => ColoredBox(color: AppColors.raised),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 선택한 지역에 할 일. 높이 44, 모서리는 덜 둥글게.
class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.onTap, this.filled = false, this.mark, this.icon});

  /// 글자 앞 그림. 색 네모가 있으면 그것이 대신한다.
  final IconData? icon;

  /// 글자 앞에 붙는 색 네모
  final Color? mark;

  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
      side: BorderSide(color: filled ? accent : AppColors.groupEdge.withValues(alpha: 0.6)),
    );
    // 긴 지명이 들어가도 화면 밖으로 나가지 않게 한 줄 폭까지만.
    final maxW = MediaQuery.sizeOf(context).width - 40;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxW),
      child: Material(
        color: filled ? accent : AppColors.card,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Container(
            height: 44,
            padding: EdgeInsets.fromLTRB(icon == null ? 16 : 12, 0, 16, 0),
            child: Center(
              widthFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (mark != null) ...[
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: mark,
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(color: AppColors.onTint, width: 1.5),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ] else if (icon != null) ...[
                    Icon(icon, size: 20, color: filled ? AppColors.onTint : AppColors.ink),
                    const SizedBox(width: 7),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: filled ? AppColors.onTint : AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 판 아래쪽, 다른 단계로 옮겨 가는 줄.
class _LinkRow extends StatelessWidget {
  const _LinkRow({super.key, required this.label, required this.onTap, this.detail});

  final String label;

  /// 아래 줄에 붙는 메모.
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(0, 8, 10, 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                if (detail?.isNotEmpty ?? false)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      detail!.replaceAll('\n', ' '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, height: 1.4, color: AppColors.ink),
                    ),
                  ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, size: 22, color: AppColors.muted),
        ],
      ),
    ),
  );
}

/// 읍면 안의 리 고르기. 고른 것은 저장을 눌러야 한꺼번에 남는다.
class _RiSheet extends StatefulWidget {
  const _RiSheet({required this.title, required this.ris, required this.store, required this.keyOf, this.focus});

  /// 찾기에서 고른 리: 그 줄까지 내려 옅게 표시한다(체크는 사용자가 한다).
  final String? focus;

  final String title;
  final List<Ri> ris;
  final VisitStore store;
  final String Function(String code) keyOf;

  @override
  State<_RiSheet> createState() => _RiSheetState();
}

class _RiSheetState extends State<_RiSheet> {
  late final Set<String> _saved = {
    for (final r in widget.ris)
      if (widget.store.isVisited(widget.keyOf(r.code))) r.code,
  };
  late final Set<String> _on = {..._saved};

  // 개수가 같아도 고른 리가 다르면 바뀐 것이다(동부리 대신 금구리).
  bool get _dirty => _on.length != _saved.length || !_on.containsAll(_saved);

  static const _rowHeight = 56.0;
  late final _scroll = ScrollController(
    initialScrollOffset: () {
      final i = widget.ris.indexWhere((r) => r.code == widget.focus);
      return i <= 1 ? 0.0 : (i - 1) * _rowHeight;
    }(),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    for (final r in widget.ris) {
      final k = widget.keyOf(r.code);
      if (widget.store.isVisited(k) != _on.contains(r.code)) await widget.store.toggle(k);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _leave() async {
    if (!_dirty) {
      Navigator.pop(context);
      return;
    }
    // 바뀐 게 있을 때만 묻는다: 저장, 저장 안 함, 계속 고르기.
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('변경 내용을 저장할까요?'),
        content: const Text('저장하지 않아도 이전 기록은 남아요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, 'keep'), child: const Text('계속 고르기')),
          TextButton(
            key: const Key('ri-discard'),
            onPressed: () => Navigator.pop(c, 'drop'),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('저장 안 함'),
          ),
          TextButton(key: const Key('ri-save-ask'), onPressed: () => Navigator.pop(c, 'save'), child: const Text('저장')),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'drop') Navigator.pop(context);
    if (choice == 'save') await _save();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final ris = widget.ris;
    final done = _on.length;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.5),
                        ),
                        Text(
                          done == 0 ? '다녀온 리 선택' : '${commas(ris.length)}곳 중 ${commas(done)}곳 선택',
                          style: TextStyle(
                            fontSize: 14.5,
                            color: done > 0 ? accent : AppColors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      if (done < ris.length) {
                        _on.addAll(ris.map((r) => r.code));
                      } else {
                        _on.clear();
                      }
                    }),
                    child: Text(done < ris.length ? '전체 선택' : '선택 해제'),
                  ),
                ],
              ),
            ),
            const Divider(),
            Flexible(
              child: ListView.builder(
                controller: _scroll,
                shrinkWrap: true,
                itemCount: ris.length,
                itemExtent: MediaQuery.textScalerOf(context).scale(1) > 1.2 ? null : _rowHeight,
                itemBuilder: (context, i) {
                  final r = ris[i];
                  final found = r.code == widget.focus;
                  return CheckboxListTile(
                    key: found ? const Key('ri-found') : null,
                    value: _on.contains(r.code),
                    tileColor: found ? AppColors.tint.withValues(alpha: 0.10) : null,
                    onChanged: (v) => setState(() => v == true ? _on.add(r.code) : _on.remove(r.code)),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(r.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                        ),
                        if (found)
                          Padding(
                            padding: const EdgeInsets.only(left: 10),
                            child: Text('검색 결과', style: TextStyle(fontSize: 14, color: AppColors.tint)),
                          ),
                      ],
                    ),
                    controlAffinity: ListTileControlAffinity.trailing,
                    activeColor: accent,
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, MediaQuery.paddingOf(context).bottom + 10),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(onPressed: _leave, child: const Text('취소')),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const Key('ri-save'),
                      onPressed: _dirty ? _save : null,
                      style: done == 0 && _saved.isNotEmpty
                          ? FilledButton.styleFrom(backgroundColor: AppColors.danger)
                          : null,
                      // 모두 해제하면 저장이 곧 삭제다: 결과를 버튼에 밝힌다.
                      child: Text(
                        done == 0 && _saved.isNotEmpty
                            ? '리 기록 ${commas(_saved.length)}건 삭제'
                            : done == 0
                            ? '저장'
                            : '${commas(done)}곳 저장',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Visit {
  _Visit(this.code, this.name, this.parent);
  final String code;
  final String name;
  final String parent;

  /// 몇째 탭에 드는지(국내 시군구 0, 읍면동 1, 리 2 / 해외 나라 0, 지역 1, 세부 2)
  int level = 0;

  /// 묶는 단위(국내 시도, 해외 나라) 코드와 이름
  String top = '';
  String topName = '';

  /// 위 단계 (코드, 이름). 위에서부터.
  List<(String, String)> chain = const [];

  /// 직접 칠하지 않았지만 안쪽에 기록이 있어 다녀온 곳으로 센 경우, 그 안쪽 기록 이름들.
  final via = <String>[];
  final viaCodes = <String>[];

  /// 줄 오른쪽에 붙일 한 가지 정보(리 1/12, 세부 지역 3곳, 사진 1장)
  String status = '';

  /// 방문 날짜와 메모.
  VisitNote note = const VisitNote();

  /// 지도에 칠한 색. 다녀온 곳이 아니면 null.
  Color? color;

  /// 꽉 찬 색인지(안쪽 일부만 다녀왔으면 false).
  bool full = true;
  bool hasPhoto = false;

  /// 바로 안쪽에서 다녀온 곳 이름(칠곡군이면 왜관읍, 석적읍).
  List<String> inside = const [];

  /// 묶음 이름을 뺀 상위 지역(같은 줄에 옅게)
  String get rest => parent.startsWith(topName) ? parent.substring(topName.length).trim() : parent;
}

/// 다녀온 곳 목록과 지역 찾기. 줄을 누르면 그 코드를 돌려주고 닫힌다.
/// 지도와 같은 단계 탭으로 나눠 보고, 시도(국내)나 나라(해외)로 묶는다. 하나만 골라 몇 곳 중 몇 곳인지도 본다.
/// 다녀온 곳 창. 맨 위에서 국내와 해외를 바꾸면 목록과 함께 뒤의 지도, 하단 메뉴도 바뀐다.
class _ScopeSheet extends StatefulWidget {
  const _ScopeSheet({required this.initial, required this.search, required this.tab});

  final RegionScope initial;
  final bool search;
  final int? tab;

  @override
  State<_ScopeSheet> createState() => _ScopeSheetState();
}

class _ScopeSheetState extends State<_ScopeSheet> {
  static const _head = 52.0;
  late RegionScope _scope = widget.initial;
  late bool _searching = widget.search;

  /// 한 번 연 목록은 다시 만들지 않는다.
  final _lists = <RegionScope, Widget>{};
  Timer? _wait;

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  /// 찾던 이름 그대로 다른 쪽 지도에서 찾는다(찾던 말은 찾기 창이 기억한다).
  void _searchOther() {
    _searching = true;
    _show(_scope == RegionScope.korea ? RegionScope.world : RegionScope.korea);
  }

  void _show(RegionScope scope) {
    if (scope == _scope) return;
    Tour.instance.showScope?.call(scope);
    setState(() {
      _scope = scope;
      _lists.clear(); // 지도가 바뀌면 단계와 고른 나라도 다시 읽는다
    });
  }

  Widget? _list(double head) {
    final hit = _lists[_scope];
    if (hit != null) return hit;
    final first = _scope == widget.initial;
    final list = Tour.instance.pages[_scope]?.visitList(
      search: _searching,
      searchOther: Tour.instance.showScope == null ? null : _searchOther,
      tab: first ? widget.tab : null,
      headRoom: head,
    );
    if (list != null) return _lists[_scope] = list;
    // 처음 여는 지도는 읽을 때까지 잠깐 기다린다.
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 80), () {
      if (mounted) setState(() {});
    });
    return null;
  }

  Widget _tab(RegionScope scope, String label, IconData icon, IconData filled) {
    final on = scope == _scope;
    final color = on ? AppColors.ink : AppColors.muted;
    return Semantics(
      selected: on,
      button: true,
      child: InkWell(
        key: Key('list-${scope.name}'),
        onTap: () {
          _searching = false;
          _show(scope);
        },
        child: Container(
          height: _head,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(on ? filled : icon, size: 24, color: color),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 20,
                  letterSpacing: -0.4,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final head = Tour.instance.showScope == null ? 0.0 : _head; // 지도 한 장만 띄운 때는 바꿀 곳이 없다
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (head > 0)
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Row(
              children: [
                _tab(RegionScope.korea, '국내', Icons.map_outlined, Icons.map),
                const SizedBox(width: 8),
                _tab(RegionScope.world, '해외', Icons.public_outlined, Icons.public),
              ],
            ),
          ),
        Flexible(
          child: KeyedSubtree(
            key: ValueKey(_scope),
            child:
                _list(head) ??
                SizedBox(
                  height: MediaQuery.sizeOf(context).height * 0.88 - head,
                  child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                ),
          ),
        ),
      ],
    );
  }
}

class _VisitSheet extends StatefulWidget {
  const _VisitSheet({
    required this.load,
    required this.loadAll,
    required this.tops,
    required this.search,
    required this.shapes,
    required this.photos,
    required this.scope,
    required this.topUnit,
    required this.levels,
    required this.initialTab,
    this.only,
    this.some = false,
    this.autofocus = false,
    this.headRoom = 0,
    this.searchOther,
  });

  /// 못 찾았을 때 국내는 해외에서, 해외는 국내에서 이어 찾기.
  final VoidCallback? searchOther;

  final bool autofocus;
  final double headRoom;

  /// 지도에서 골라 둔 나라(코드, 이름). 있으면 그 나라 것만 보인다.
  final (String, String)? only;

  /// 여러 나라만 골라 보는 중인지. 자료는 이미 그 나라들만 담겨 온다.
  final bool some;
  String get allTops => some ? '고른 나라 전체' : '모든 $topUnit';

  final Future<List<_Visit>> Function() load;

  /// 모든 지역(안 가 본 곳 목록).
  final Future<List<_Visit>> Function() loadAll;
  final Future<Map<String, List<int>>> Function() tops;
  final Future<List<_Visit>> Function(String q) search;

  /// 작은 지도에 쓸 모양(바탕, 다녀온 곳마다).
  final Future<(List<RegionShape>, Map<String, RegionShape>)> Function(String top, List<_Visit> rows) shapes;
  final PhotoStore? photos;
  final RegionScope scope;
  final String topUnit;

  /// (탭 이름, 단계)
  final List<(String, int)> levels;
  final int initialTab;

  @override
  State<_VisitSheet> createState() => _VisitSheetState();
}

class _VisitSheetState extends State<_VisitSheet> {
  late final Future<List<_Visit>> _visits = widget.load();
  late final Future<Map<String, List<int>>> _totals = widget.tops().catchError((_) => <String, List<int>>{});
  late int _tab = widget.initialTab.clamp(0, widget.levels.length - 1);
  late String? _top = widget.only?.$1;

  /// 0 전체, 1 다녀온 곳, 2 안 가 본 곳. 지도에서 '다녀온 곳'을 눌러 열었으므로 다녀온 곳부터.
  int _mode = 1;
  bool get _unv => _mode == 2;
  bool get _every => _mode == 0;

  /// 전체와 안 가 본 곳은 길어서 묶음이 처음에 접혀 있다([_open]에 든 것만 펼침).
  bool get _closedByDefault => _mode != 1;

  /// 즐겨찾기만: 세 목록 어디에서나 쓰는 거르기. 방문 수는 바꾸지 않는다.
  bool _favOnly = false;

  /// 즐겨찾기만 보는 중에 별을 끈 곳. 줄이 갑자기 사라지지 않게 거르기를 바꿀 때까지 남겨 둔다.
  final _unstarred = <String>{};
  final _open = <String>{};

  /// 다녀온 곳을 날짜순으로 볼지(최근부터, 해마다 묶음). 앱을 켜 둔 동안 기억한다.
  static bool _byDate = false;

  static int _byPlace(_Visit a, _Visit b) {
    final t = a.topName.compareTo(b.topName);
    if (t != 0) return t;
    final p = a.parent.compareTo(b.parent);
    return p != 0 ? p : a.name.compareTo(b.name);
  }

  late final Future<List<_Visit>> _unvisited = () async {
    final seen = {for (final v in await _visits) v.code};
    final out = [
      for (final v in await widget.loadAll())
        if (!seen.contains(v.code)) v,
    ];
    // 다녀온 곳 목록처럼 시도(나라) 이름 순, 그 안은 상위 주소와 이름 순.
    return out..sort(_byPlace);
  }();

  /// 전체: 모든 곳. 다녀온 곳은 다녀온 곳 목록의 줄(오른쪽 상태가 있는)로 바꿔 넣는다.
  final _seen = <String>{};
  late final Future<List<_Visit>> _everything = () async {
    final visits = await _visits;
    final byCode = {for (final v in visits) v.code: v};
    _seen.addAll(byCode.keys);
    final out = [for (final v in await widget.loadAll()) byCode.remove(v.code) ?? v, ...byCode.values];
    return out..sort(_byPlace);
  }();
  MapPrefs get _prefs => MapPrefs.current;
  String _favKey(_Visit v) => '${widget.scope.name}:${v.code}';
  bool _isFav(_Visit v) => _prefs.isFavorite(_favKey(v));

  static String _norm(String s) => s.replaceAll(' ', '').toLowerCase();
  String _q = '';
  Future<List<_Visit>>? _found;

  /// 돋보기로 연 찾기 창: 다녀온 곳 목록 없이 찾기만 하고, 지난번 검색어를 되살린다.
  static String _lastQuery = '';
  late final _ctl = TextEditingController(text: widget.autofocus ? _lastQuery : '');

  @override
  void initState() {
    super.initState();
    if (_ctl.text.isNotEmpty) {
      _q = _ctl.text;
      _found = widget.search(_q);
    }
    // 한글 조합 중(받침을 치는 중)에는 '없어요' 안내를 미뤘다가, 조합이 끝나면 다시 그린다.
    _ctl.addListener(() {
      final c = _ctl.value.composing.isValid && !_ctl.value.composing.isCollapsed;
      if (c != _composing && mounted) setState(() => _composing = c);
    });
  }

  bool _composing = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _setQuery(String v) => setState(() {
    _q = v;
    if (widget.autofocus) _found = widget.search(v);
    if (widget.autofocus) _lastQuery = v;
  });

  int get _level => widget.levels[_tab].$2;

  Future<void> _pickTop(List<_Visit> all) async {
    final byTop = <String, (String, int)>{};
    for (final v in all.where((v) => v.level == _level)) {
      final cur = byTop[v.top];
      byTop[v.top] = (v.topName, (cur?.$2 ?? 0) + 1);
    }
    final tops = byTop.entries.toList()..sort((a, b) => a.value.$1.compareTo(b.value.$1));
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (c) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
        child: ListView(
          shrinkWrap: true,
          children: [
            _TopRow(
              label: widget.allTops,
              count: all.where((v) => v.level == _level).length,
              selected: _top == null,
              onTap: () => Navigator.pop(c, ''),
            ),
            for (final e in tops)
              _TopRow(
                label: e.value.$1,
                count: e.value.$2,
                selected: _top == e.key,
                onTap: () => Navigator.pop(c, e.key),
              ),
            SizedBox(height: MediaQuery.paddingOf(c).bottom + 8),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _top = picked.isEmpty ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    // 돋보기로 연 창만 전체 지역 찾기. 목록에서는 검색칸이 지금 목록을 이름으로 거른다.
    final searching = widget.autofocus;
    final filter = searching ? '' : _norm(_q.trim());
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      // 목록이 짧아도 화면 대부분을 차지하게 연다(작게 열리면 보기 힘들다).
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.88 - widget.headRoom - MediaQuery.viewInsetsOf(context).bottom,
        child: FutureBuilder<List<_Visit>>(
          future: searching
              ? (_found ?? Future.value(const <_Visit>[]))
              : (_unv ? _unvisited : (_every ? _everything : _visits)),
          builder: (context, snap) {
            final data = snap.data;
            if (_mode == 1 && !searching && data != null) _seenRows = data;
            final all = searching ? data : data?.where((v) => _top == null || v.top == _top).toList();
            final list = searching
                ? data
                : all
                      ?.where(
                        (v) =>
                            v.level == _level &&
                            (!_favOnly || _isFav(v) || _unstarred.contains(v.code)) &&
                            (filter.isEmpty || _norm(v.name).contains(filter) || _norm(v.parent).contains(filter)),
                      )
                      .toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: TextField(
                    key: const Key('region-search'),
                    controller: _ctl,
                    autofocus: widget.autofocus,
                    decoration: InputDecoration(
                      hintText: !searching
                          ? '이름으로 찾기'
                          : widget.only == null
                          ? '지역 검색'
                          : '${widget.only!.$2} 안에서 검색',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _q.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '검색어 지우기',
                              icon: Icon(Icons.cancel, size: 20, color: AppColors.muted),
                              onPressed: () {
                                _ctl.clear();
                                _setQuery('');
                              },
                            ),
                      filled: true,
                      fillColor: AppColors.paper,
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    ),
                    textInputAction: TextInputAction.search,
                    onChanged: _setQuery,
                  ),
                ),
                if (searching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                    child: Text(
                      _q.trim().isEmpty || list == null || (list.isEmpty && _composing)
                          ? '지역 검색'
                          : list.isEmpty
                          ? '검색 결과 없음'
                          : list.length >= _ColoringMapPageState._searchCap
                          ? '검색 결과 상위 ${commas(list.length)}곳'
                          : '검색 결과 ${commas(list.length)}곳',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.5),
                    ),
                  )
                else ...[
                  // 전체, 다녀온 곳, 안 가 본 곳: 셋으로 나뉜 전환 버튼(고른 칸이 채워진다).
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: _ModeSwitch(
                      labels: const ['전체', '다녀온 곳', '안 가 본 곳'],
                      keys: const [Key('mode-all'), Key('mode-visited'), Key('mode-unvisited')],
                      selected: _mode,
                      expand: true,
                      onSelect: (i) => setState(() => _mode = i),
                    ),
                  ),
                  _Tabs(
                    labels: [
                      for (final (label, lv) in widget.levels)
                        all == null ? label : '$label ${commas(all.where((v) => v.level == lv).length)}',
                    ],
                    selected: _tab,
                    onSelect: (i) => setState(() => _tab = i),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                if (data != null && data.isNotEmpty && widget.only == null)
                                  TextButton.icon(
                                    key: const Key('visit-top'),
                                    onPressed: () => _pickTop(data),
                                    iconAlignment: IconAlignment.end,
                                    icon: const Icon(Icons.expand_more, size: 20),
                                    label: Text(
                                      _top == null ? widget.allTops : data.firstWhere((v) => v.top == _top).topName,
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                if (_mode == 1 && (data?.any((v) => v.note.date.isNotEmpty) ?? false))
                                  TextButton.icon(
                                    key: const Key('visit-sort'),
                                    onPressed: () => setState(() => _byDate = !_byDate),
                                    icon: const Icon(Icons.swap_vert, size: 20),
                                    label: Text(
                                      _byDate ? '날짜순' : '지역순',
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        // 즐겨찾기만: 체크 상자로 켜고 끈다(어느 목록에서나).
                        InkWell(
                          key: const Key('fav-only'),
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => setState(() {
                            _favOnly = !_favOnly;
                            _unstarred.clear();
                          }),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(4, 2, 10, 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IgnorePointer(
                                  child: Checkbox(value: _favOnly, onChanged: (_) {}, activeColor: AppColors.tint),
                                ),
                                Text(
                                  '즐겨찾기만',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.ink),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (data != null && (data.isNotEmpty || _unv))
                    FutureBuilder<Map<String, List<int>>>(
                      future: _totals,
                      builder: (context, t) {
                        final total = _top != null
                            ? (t.data?[_top]?[_level] ?? 0)
                            : (t.data?.values.fold<int>(0, (a, x) => a + (_level < x.length ? x[_level] : 0)) ?? 0);
                        final n = list?.length ?? 0;
                        final name =
                            widget.only?.$2 ?? (_top != null ? data.firstWhere((v) => v.top == _top).topName : '전체');
                        final label = widget.levels[_tab].$1;
                        final groups = {...?list?.map((v) => v.top)};
                        bool shut(String g) => _closedByDefault ? !_open.contains(g) : _folded.contains(g);
                        final scope = _top == null ? '$label ' : '$name $label ';
                        final bold = TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink);
                        final seenHere = _every ? (list?.where((v) => _seen.contains(v.code)).length ?? 0) : 0;
                        final allFolded = groups.isNotEmpty && groups.every(shut);
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text.rich(
                                  key: const Key('visit-summary'),
                                  filter.isNotEmpty
                                      ? TextSpan(
                                          children: [
                                            TextSpan(text: '${commas(n)}곳', style: bold),
                                            const TextSpan(text: ' 찾음'),
                                          ],
                                        )
                                      : _favOnly
                                      ? TextSpan(
                                          text: '즐겨찾기 ',
                                          children: [TextSpan(text: '${commas(n)}곳', style: bold)],
                                        )
                                      : _every
                                      ? _countSpan(seenHere, total)
                                      : _unv
                                      ? TextSpan(
                                          text: scope,
                                          children: [
                                            TextSpan(
                                              text: '${commas(n)}곳',
                                              style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
                                            ),
                                            const TextSpan(text: ' 남음'),
                                          ],
                                        )
                                      // 단위는 바로 위 탭에 있으므로 되풀이하지 않는다. 하나만 골랐으면 묶음 줄에 수가 있다.
                                      : _top != null && !_dated
                                      ? const TextSpan()
                                      : _countSpan(n, total),
                                  style: TextStyle(fontSize: 15.5, color: AppColors.ink),
                                ),
                              ),
                              // 기록이 많아 목록이 길면 시도나 나라 묶음을 한꺼번에 접는다.
                              if (_top == null && groups.length > 1 && filter.isEmpty && !_dated)
                                TextButton(
                                  key: const Key('fold-all'),
                                  onPressed: () => setState(() {
                                    final open = allFolded;
                                    for (final g in groups) {
                                      if (_closedByDefault) {
                                        open ? _open.add(g) : _open.remove(g);
                                      } else {
                                        open ? _folded.remove(g) : _folded.add(g);
                                      }
                                    }
                                  }),
                                  child: Text(allFolded ? '모두 펼치기' : '${widget.topUnit}별로 접기'),
                                )
                              else
                                const SizedBox(height: 44),
                            ],
                          ),
                        );
                      },
                    ),
                ],
                const Divider(),
                if (list == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (list.isEmpty && searching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_q.trim().isNotEmpty && !_composing) ...[
                          Text(
                            "${widget.only?.$2 ?? (widget.scope == RegionScope.korea ? '국내' : '해외')}에 '${_q.trim()}' 이름이 없어요.",
                            style: TextStyle(fontSize: 15, color: AppColors.ink, height: 1.5),
                          ),
                          if (widget.searchOther != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: _outlined(
                                const Key('search-other'),
                                widget.scope == RegionScope.korea ? '해외에서 찾기' : '국내에서 찾기',
                                () {
                                  _lastQuery = _q;
                                  widget.searchOther!();
                                },
                              ),
                            ),
                        ],
                      ],
                    ),
                  )
                else if (list.isEmpty)
                  _empty(data ?? const [], all ?? const [])
                else
                  Expanded(
                    child: searching
                        ? _flat(list)
                        : _dated
                        ? _years(list)
                        : FutureBuilder<Map<String, List<int>>>(
                            future: _totals,
                            builder: (context, t) => _grouped(list, t.data ?? const {}),
                          ),
                  ),
                SizedBox(height: MediaQuery.paddingOf(context).bottom + 8),
              ],
            );
          },
        ),
      ),
    );
  }

  bool get _dated => _mode == 1 && _byDate;

  /// 날짜순: 최근 날짜부터, 해마다 줄 하나로 나눈다. 날짜를 안 적은 곳은 맨 아래.
  Widget _years(List<_Visit> list) {
    final rows = [...list]
      ..sort((a, b) {
        final d = b.note.date.compareTo(a.note.date);
        return d != 0 ? d : _byPlace(a, b);
      });
    final counts = <int?, int>{};
    for (final v in rows) {
      counts[v.note.year] = (counts[v.note.year] ?? 0) + 1;
    }
    final entries = <Object?>[];
    int? year = -1;
    for (final v in rows) {
      if (v.note.year != year) entries.add((year = v.note.year,));
      entries.add(v);
    }
    final head = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink);
    return ListView.builder(
      key: const Key('visit-rows'),
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final e = entries[i];
        if (e is _Visit) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (entries[i - 1] is _Visit) const Divider(indent: 64),
              _row(e, e.parent, status: _statusOf(e)),
            ],
          );
        }
        final y = (e as (int?,)).$1;
        return Container(
          color: AppColors.paper,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: Row(
            children: [
              Expanded(child: Text(y == null ? '날짜 없음' : '$y년', style: head)),
              Text('${commas(counts[y]!)}곳', style: TextStyle(fontSize: 15, color: AppColors.ink)),
            ],
          ),
        );
      },
    );
  }

  Widget _outlined(Key key, String label, VoidCallback? onTap) => OutlinedButton(
    key: key,
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.tint,
      side: BorderSide(color: AppColors.tint),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    child: Text(label),
  );

  /// 목록이 비었을 때: 까닭마다 다른 한 줄과, 거르기를 바로 푸는 버튼.
  Widget _empty(List<_Visit> data, List<_Visit> inScope) {
    final label = widget.levels[_tab].$1;
    final topName = _top == null ? null : widget.only?.$2 ?? data.where((v) => v.top == _top).firstOrNull?.topName;
    String text;
    String? action;
    VoidCallback? onAction;
    if (_norm(_q.trim()).isNotEmpty) {
      text = _unv
          ? '안 가 본 곳에서 찾지 못했어요.'
          : _every
          ? '찾지 못했어요.'
          : '다녀온 곳에서 찾지 못했어요.';
      if (!_every) {
        action = '전체에서 찾기';
        onAction = () => setState(() => _mode = 0);
      }
    } else if (_favOnly) {
      final anyFav = _prefs.favorites.any((k) => k.startsWith('${widget.scope.name}:'));
      text = !anyFav ? '즐겨찾기가 비어 있어요.' : '${topName ?? label} 즐겨찾기가 없어요.';
      if (!anyFav) {
        action = '전체에서 고르기';
        onAction = () => setState(() {
          _favOnly = false;
          _mode = 0;
        });
      } else if (_top != null && widget.only == null) {
        action = '${widget.allTops} 보기';
        onAction = () => setState(() => _top = null);
      } else if (anyFav) {
        action = '즐겨찾기 끄기';
        onAction = () => setState(() => _favOnly = false);
      }
    } else if (_unv) {
      text = '${topName == null ? '' : '$topName '}$label 모두 다녀왔어요.';
    } else if (data.isEmpty) {
      text = '다녀온 곳이 아직 없어요.';
      action = '지도에서 고르기';
      onAction = () => Navigator.pop(context);
    } else {
      text = '기록한 ${withSubj(label)} 없어요.';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: TextStyle(fontSize: 15, color: AppColors.muted, height: 1.5)),
          if (action != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _outlined(const Key('empty-action'), action, onAction),
            ),
        ],
      ),
    );
  }

  /// 다녀온 곳 목록의 자료(작은 지도와 묶음 수는 거르기와 상관없이 이것으로 센다).
  List<_Visit> _seenRows = const [];
  final _shapes = <String, Future<(List<RegionShape>, Map<String, RegionShape>)>>{};

  /// 머리글과 같은 모양의 수: 굵은 다녀온 수, 전체 수, 비율.
  TextSpan _countSpan(int n, int total) {
    final pct = total > 0 ? percent(n, total) : '';
    return TextSpan(
      style: TextStyle(fontSize: 16, color: AppColors.ink, fontFeatures: const [FontFeature.tabularFigures()]),
      children: [
        TextSpan(
          text: commas(n),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        TextSpan(text: total > 0 ? ' / ${commas(total)}' : '곳'),
        if (pct.isNotEmpty)
          TextSpan(
            text: '   $pct',
            style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.tint),
          ),
      ],
    );
  }

  String _names(List<String> names) =>
      names.length <= 3 ? names.join(', ') : '${names.take(2).join(', ')} 외 ${commas(names.length - 2)}곳';

  /// 줄 앞의 네모: 넣은 사진, 없으면 지도에 칠한 색. 안쪽 일부만 다녀온 곳은 지도처럼 옅은 색에 테두리.
  Widget _mark(_Visit v) {
    const side = 32.0;
    final photos = widget.photos, c = v.color;
    Widget box(Color? fill, Color edge) => Container(
      width: side,
      height: side,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: edge, width: 1.5),
      ),
    );
    if (c == null) return box(null, AppColors.landEdge);
    final plain = v.full ? box(c, c) : box(Color.lerp(AppColors.card, c, 0.35), c);
    if (!v.hasPhoto || photos == null) return plain;
    return ListenableBuilder(
      listenable: photos,
      builder: (_, _) {
        final image = photos.imageFor(_favKey(v));
        return image == null
            ? plain
            : ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox.square(
                  dimension: side,
                  child: RawImage(image: image, fit: BoxFit.cover),
                ),
              );
      },
    );
  }

  /// 앞에 색(사진), 지명 바로 옆에 상위 주소나 안쪽에서 다녀온 곳 이름, 그 아래 날짜와 메모. 별은 오른쪽 끝.
  Widget _row(_Visit v, String sub, {String status = ''}) {
    // 안쪽 이름이 보이면 '읍면동 2곳' 같은 수는 되풀이하지 않는다.
    final named = v.inside.isNotEmpty && !status.startsWith('리 ');
    final right = named ? '' : status;
    final below = [
      if (v.inside.isNotEmpty) _names(v.inside),
      if (!v.note.isEmpty) [v.note.shortDate, v.note.memo.replaceAll('\n', ' ')].where((t) => t.isNotEmpty).join('  '),
      if (_long(right)) right,
    ];
    return InkWell(
      onTap: () => Navigator.pop(context, (widget.scope, v.code)),
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.fromLTRB(20, 6, 4, 6),
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            if (v.color != null || _every && !widget.autofocus) ...[_mark(v), const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        v.name,
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1.3),
                      ),
                      if (sub.isNotEmpty)
                        Text(sub, style: TextStyle(fontSize: 14, color: AppColors.muted, height: 1.35)),
                    ],
                  ),
                  for (final t in below)
                    Text(
                      t,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, color: AppColors.ink, height: 1.4),
                    ),
                ],
              ),
            ),
            if (right.isNotEmpty && !_long(right))
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(right, style: TextStyle(fontSize: 14.5, color: AppColors.ink)),
              ),
            // 별을 누르면 즐겨찾기만 바뀐다(방문 기록은 그대로). 전체와 안 가 본 곳에서는 맨 위로 모인다.
            IconButton(
              tooltip: _isFav(v) ? '즐겨찾기 해제' : '즐겨찾기 추가',
              visualDensity: VisualDensity.compact,
              onPressed: () async {
                final was = _isFav(v);
                await _prefs.toggleFavorite(_favKey(v));
                if (!mounted) return;
                setState(() => was && _favOnly ? _unstarred.add(v.code) : _unstarred.remove(v.code));
              },
              icon: Icon(
                _isFav(v) ? Icons.star : Icons.star_border,
                color: _isFav(v) ? AppColors.tint : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 시도나 나라 하나의 작은 지도. 다녀온 곳만 지도와 같은 색(사진)으로 채운다.
  Widget _mini(String top, List<_Visit> rows) {
    const side = 84.0;
    final shapes = _shapes['$top/$_level'] ??= widget.shapes(top, rows);
    return SizedBox.square(
      dimension: side,
      child: FutureBuilder(
        future: shapes,
        builder: (context, snap) {
          final d = snap.data;
          if (d == null || d.$1.isEmpty) return const SizedBox.shrink();
          final photos = widget.photos;
          Widget map() => MiniMap(
            size: side,
            base: d.$1,
            fills: [
              for (final v in rows)
                if (d.$2[v.code] case final shape?)
                  MiniFill(
                    shape,
                    v.color ?? _prefs.accent.color,
                    full: v.full,
                    photo: v.hasPhoto ? photos?.imageFor(_favKey(v)) : null,
                  ),
            ],
          );
          return photos == null ? map() : ListenableBuilder(listenable: photos, builder: (_, _) => map());
        },
      ),
    );
  }

  /// 다녀온 곳의 묶음 머리: 작은 지도, 이름, 몇 곳 중 몇 곳. 접으면 다녀온 곳 이름이 모두 나온다.
  Widget _seenHeader(String top, String name, int total, bool shut) {
    final rows = _seenRows.where((v) => v.top == top && v.level == _level).toList();
    return Material(
      color: AppColors.paper,
      child: InkWell(
        key: Key('group-$top'),
        onTap: _top != null
            ? null
            : () => setState(() => _folded.contains(top) ? _folded.remove(top) : _folded.add(top)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
          child: Row(
            children: [
              _mini(top, rows),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: AppColors.ink),
                    ),
                    Text.rich(_countSpan(rows.length, total)),
                    if (shut)
                      Text(
                        keepWords(rows.map((v) => v.name).join(', ')),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.5, height: 1.4, color: AppColors.ink),
                      ),
                  ],
                ),
              ),
              if (_top == null) Icon(shut ? Icons.expand_more : Icons.expand_less, size: 22, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }

  /// 전체 목록에서는 다녀온 곳에 '방문'(또는 리 1/12 같은 상태)을 붙여 안 가 본 곳과 구별한다.
  String _statusOf(_Visit v) => _every && _seen.contains(v.code) && v.status.isEmpty ? '방문' : v.status;

  /// 오른쪽에 두기엔 긴 상태(글자가 크면 더 짧아도)는 셋째 줄로 내린다.
  bool _long(String status) => status.isNotEmpty && status.length * MediaQuery.textScalerOf(context).scale(1) > 10;

  Widget _flat(List<_Visit> list) => ListView.separated(
    shrinkWrap: true,
    itemCount: list.length,
    separatorBuilder: (_, _) => const Divider(indent: 20),
    itemBuilder: (context, i) => _row(list[i], list[i].parent),
  );

  /// 다녀온 곳에서 접어 둔 묶음(처음엔 모두 펼침). 안 가 본 곳은 [_open]에 든 것만 펼친다(처음엔 모두 접힘).
  final _folded = <String>{};

  /// 묶음 줄: 이름, 오른쪽에 'N곳 중 k곳 x%'(안 가 본 곳은 'm곳 남음'). 누르면 접고 편다.
  /// 다녀온 곳 목록은 [_seenHeader]를 쓴다.
  Widget _groupHeader(String top, String name, List<_Visit> rows, int total, bool shut) {
    final n = _every ? rows.where((v) => _seen.contains(v.code)).length : rows.length;
    final right = _favOnly || (_every && n == 0)
        ? '${commas(_favOnly ? rows.length : total)}곳'
        : _unv
        ? (total > n ? '${commas(n)}곳 남음  방문 ${percent(total - n, total)}'.trimRight() : '${commas(n)}곳 남음')
        : (total > 0 ? '${commas(total)}곳 중 ${commas(n)}곳  ${percent(n, total)}'.trimRight() : '${commas(n)}곳');
    final muted = TextStyle(fontSize: 14, color: AppColors.muted);
    return Material(
      color: AppColors.paper,
      shape: Border(bottom: BorderSide(color: AppColors.line)),
      child: InkWell(
        key: Key('group-$top'),
        onTap: () => setState(() {
          if (_closedByDefault) {
            _open.contains(top) ? _open.remove(top) : _open.add(top);
          } else {
            _folded.contains(top) ? _folded.remove(top) : _folded.add(top);
          }
        }),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: muted.copyWith(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.ink),
                    ),
                  ),
                  Text(
                    right,
                    style: muted.copyWith(
                      fontSize: 15,
                      color: AppColors.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(shut ? Icons.expand_more : Icons.expand_less, size: 20, color: AppColors.muted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 시도나 나라 이름 아래로 묶는다(한 곳만 골랐으면 묶음 줄은 없다). 줄이 많아도 보이는 만큼만 그린다.
  Widget _grouped(List<_Visit> list, Map<String, List<int>> totals) {
    final entries = <Widget Function()>[];
    final filtering = _norm(_q.trim()).isNotEmpty;
    // 전체와 안 가 본 곳에서 즐겨찾기는 묶음과 상관없이 맨 위에 펼쳐 둔다.
    final favs = _closedByDefault ? list.where(_isFav).toList() : const <_Visit>[];
    if (favs.isNotEmpty && !_favOnly) {
      entries.add(
        () => Container(
          color: AppColors.paper,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: Text(
            '즐겨찾기 ${commas(favs.length)}곳',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppColors.muted),
          ),
        ),
      );
      for (final v in favs) {
        entries.add(() => _row(v, v.parent, status: _statusOf(v)));
      }
    }
    final rest = favs.isEmpty || _favOnly ? list : list.where((v) => !_isFav(v)).toList();
    final byTop = <String, List<_Visit>>{};
    for (final v in rest) {
      byTop.putIfAbsent(v.top, () => []).add(v);
    }
    for (final MapEntry(key: top, value: rows) in byTop.entries) {
      final first = rows.first;
      // 나라 탭처럼 묶음과 줄이 같은 곳이면 묶음 줄을 따로 두지 않는다(일본 아래 다시 일본).
      final header = (_top == null || _mode == 1) && !(rows.length == 1 && first.code == top);
      final total = (totals[top]?.length ?? 0) > _level ? totals[top]![_level] : 0;
      // 이름으로 거르는 중에는 접힌 묶음도 잠시 펼쳐 보인다(거르기를 지우면 원래대로).
      final shut =
          header && _top == null && !filtering && (_closedByDefault ? !_open.contains(top) : _folded.contains(top));
      if (header) {
        entries.add(
          () => _mode == 1
              ? _seenHeader(top, first.topName, total, shut)
              : _groupHeader(top, first.topName, rows, total, shut),
        );
      }
      if (shut) continue;
      for (var i = 0; i < rows.length; i++) {
        final v = rows[i];
        final divider = i > 0 || (!header && entries.isNotEmpty);
        // 상위 주소는 묶음 이름을 뺀 나머지(성주군). 묶음이 없거나 하나만 골랐으면 전체 경로.
        final sub = v.code == v.top ? '' : (header ? v.rest : v.parent);
        entries.add(
          () => divider
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Divider(indent: v.color == null && !_every ? 20 : 64),
                    _row(v, sub, status: _statusOf(v)),
                  ],
                )
              : _row(v, sub, status: _statusOf(v)),
        );
      }
    }
    return ListView.builder(
      key: const Key('visit-rows'),
      itemCount: entries.length,
      itemBuilder: (context, i) => entries[i](),
    );
  }
}

class _TopRow extends StatelessWidget {
  const _TopRow({required this.label, required this.count, required this.selected, required this.onTap});

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 16, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
            ),
          ),
          Text('$count건', style: TextStyle(fontSize: 14, color: AppColors.muted)),
          SizedBox(width: 32, child: selected ? Icon(Icons.check, size: 20, color: AppColors.tint) : null),
        ],
      ),
    ),
  );
}

/// 아래 창을 손가락으로 끌어내려 닫는다. 조금만 끌면 제자리로 돌아온다.
class _DragToClose extends StatefulWidget {
  const _DragToClose({super.key, required this.child, required this.onClose});

  final Widget child;
  final VoidCallback onClose;

  @override
  State<_DragToClose> createState() => _DragToCloseState();
}

class _DragToCloseState extends State<_DragToClose> with SingleTickerProviderStateMixin {
  double _dy = 0;
  double _height = 1;
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
  Animation<double>? _tween;
  final _childKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final t = _tween;
      if (t != null) setState(() => _dy = t.value);
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _animateTo(double target, {VoidCallback? then}) {
    _tween = Tween(begin: _dy, end: target).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0).whenComplete(() {
      if (mounted) then?.call();
    });
  }

  void _onStart(DragStartDetails _) {
    _anim.stop();
    _height = (_childKey.currentContext?.size?.height ?? 200).clamp(1, double.infinity);
  }

  void _onUpdate(DragUpdateDetails d) {
    setState(() => _dy = (_dy + d.delta.dy).clamp(0, _height));
  }

  void _onEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (_dy > math.min(80, _height * 0.35) || v > 600) {
      _animateTo(_height, then: widget.onClose);
    } else {
      _animateTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: _onStart,
      onVerticalDragUpdate: _onUpdate,
      onVerticalDragEnd: _onEnd,
      child: Transform.translate(
        offset: Offset(0, _dy),
        child: KeyedSubtree(key: _childKey, child: widget.child),
      ),
    );
  }
}
