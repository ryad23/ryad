import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/map_prefs.dart';
import '../../core/storage/photo_store.dart';
import '../../core/storage/visit_store.dart';
import '../../core/text/korean.dart';
import '../../core/theme/app_theme.dart';
import 'map_painter.dart';
import 'region_shape.dart';
import 'ri_index.dart';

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
  });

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

typedef _Touched = ({Set<String> sido, Set<String> sgg, Map<String, int> riPerEmd});

class _ColoringMapPageState extends State<ColoringMapPage> {
  final _transform = TransformationController();
  final _viewerKey = GlobalKey();
  final _zoom = ValueNotifier<double>(1);
  late int _layer = widget.initialLayer;
  RegionShape? _selected;
  PhotoStore? _photos;
  RiIndex? _ri;
  final _maps = <String, RegionMap>{};

  /// 나눠 칠할 수 있는 지역 코드 목록(자산 폴더의 index.json). 없으면 모든 지역.
  Set<String>? _detailIndex;
  final _indexTried = <String>{};

  MapPrefs get _prefs => widget.prefs ?? MapPrefs.current;

  @override
  void initState() {
    super.initState();
    _transform.addListener(() => _zoom.value = _transform.value.getMaxScaleOnAxis());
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
    _loadLayer();
  }

  @override
  void dispose() {
    _prefs.removeListener(_onPrefs);
    _transform.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _onPrefs() {
    _loadLayer();
    setState(() {});
  }

  MapLayer get _l => widget.layers[_layer];
  RegionMap? get _map => _maps[_l.asset];
  RegionMap? get _groups => _l.groupAsset == null ? null : _maps[_l.groupAsset!];

  String _detailAsset(String code) => '${_l.detailAssetDir}/$code.json';

  RegionMap? _detailOf(String code) =>
      _l.detailAssetDir != null && _prefs.isDetailed(code) ? _maps[_detailAsset(code)] : null;

  Future<void> _loadLayer() async {
    final l = _l;
    if (l.detailAssetDir != null && !_indexTried.contains(l.detailAssetDir)) {
      _indexTried.add(l.detailAssetDir!);
      // 지도 읽기를 막지 않도록 따로 읽는다.
      rootBundle
          .loadString('${l.detailAssetDir}/index.json')
          .then((raw) {
            if (mounted) setState(() => _detailIndex = (jsonDecode(raw) as List).cast<String>().toSet());
          })
          .catchError((Object _) {}); // 목록이 없으면 모든 지역을 나눌 수 있다고 본다
    }
    final assets = [
      l.asset,
      ?l.groupAsset,
      if (l.detailAssetDir != null)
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
      if (c.startsWith('H') || c.startsWith('L')) {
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
        sgg.add(c.substring(0, c.indexOf('-'))); // 나라 안 지역 → 나라
      }
    }
    return (sido: sido, sgg: sgg, riPerEmd: riPerEmd);
  }

  RegionFill _fill(String code, _Touched t) {
    final key = _key(code);
    final ui.Image? photo = _photos?.imageFor(key);
    double amount = 0;
    if (_detailOf(code) != null) {
      // 나눠 칠하는 시군구는 바탕을 비워 두고 읍면동만 칠한다
      amount = 0;
    } else if (widget.store.isVisited(key)) {
      amount = 1;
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
    return RegionFill(amount: amount, photo: photo);
  }

  /// 이 시도 안에서 다녀온 시군구 수, 이 시군구 안에서 다녀온 읍면동 수.
  int _insideCount(String code) {
    final prefix = '${widget.scope.name}:';
    final inside = <String>{};
    for (final k in {...widget.store.visitedKeys, ...?_photos?.keys}) {
      if (!k.startsWith(prefix)) continue;
      final c = k.substring(prefix.length);
      if (widget.scope == RegionScope.world) {
        if (c.startsWith('$code-')) inside.add(c);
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
    return inside.length;
  }

  // ---------- 동작 ----------

  void _onTap(RegionMap map, Offset local, Size size) {
    final fit = MapFit(size, map.size);
    final p = fit.toMap(local);
    // 화면에서 손가락 크기(약 14px) 안이면 작은 지역도 잡히게 한다.
    final tol = 14 / (fit.scale * _zoom.value);
    var region = map.hitTest(p, tolerance: tol);
    if (region == null) {
      setState(() => _selected = null);
      return;
    }
    final detail = _detailOf(region.code);
    if (detail != null) region = detail.hitTest(p, tolerance: tol / 2) ?? region;
    // 누르면 고르기만 한다. 칠하기와 사진 넣기는 아래 판의 버튼으로 한다.
    setState(() => _selected = region);
  }

  Future<void> _pickPhoto(RegionShape r) async {
    final file = widget.pickImage != null
        ? await widget.pickImage!()
        : await ImagePicker()
              .pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 90)
              .then((x) => x == null ? null : File(x.path));
    if (file == null || _photos == null) return;
    final key = _key(r.code);
    await _photos!.setPhoto(key, file);
    if (!widget.store.isVisited(key)) await widget.store.toggle(key);
  }

  Future<void> _clear(RegionShape r) async {
    final key = _key(r.code);
    if (_photos?.hasPhoto(key) ?? false) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('${r.name} 기록을 지울까요?'),
          content: const Text('칠한 색과 넣어 둔 사진 1장을 지워요. 지운 사진은 되돌릴 수 없어요.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('사진까지 지우기')),
          ],
        ),
      );
      if (ok != true) return;
      await _photos!.removePhoto(key);
    }
    if (widget.store.isVisited(key)) await widget.store.toggle(key);
  }

  Future<void> _openRiSheet(RegionShape emd) async {
    final ris = _ri?.risOf(emd.code) ?? const <Ri>[];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => _RiSheet(title: emd.name, ris: ris, store: widget.store, keyOf: _key),
    );
  }

  void _zoomBy(double f) {
    final size = _viewerKey.currentContext?.size;
    if (size == null) return;
    final cur = _zoom.value;
    final next = (cur * f).clamp(1.0, 24.0);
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
    final accent = Theme.of(context).colorScheme.primary;
    final ready = map != null && (_l.groupAsset == null || _groups != null);
    return Scaffold(
      body: !ready
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : ListenableBuilder(
              listenable: Listenable.merge([widget.store, ?photos]),
              builder: (context, _) {
                final t = _touched();
                RegionFill fill(String c) => _fill(c, t);
                final count = map.regions.where((r) {
                  final f = fill(r.code);
                  return f.amount > 0 ||
                      f.photo != null ||
                      widget.store.isVisited(_key(r.code)) ||
                      t.sgg.contains(r.code) ||
                      t.sido.contains(r.code);
                }).length;
                final sel = _selected;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(
                      title: widget.title,
                      visited: count,
                      total: map.regions.length,
                      unit: _l.unit,
                      layers: widget.layers.map((l) => l.label).toList(),
                      layer: _layer,
                      onLayer: (i) {
                        setState(() {
                          _layer = i;
                          _selected = null;
                        });
                        _transform.value = Matrix4.identity();
                        _loadLayer();
                      },
                    ),
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: InteractiveViewer(
                              key: _viewerKey,
                              transformationController: _transform,
                              minScale: 1,
                              maxScale: 24,
                              child: LayoutBuilder(
                                builder: (context, c) {
                                  final size = c.biggest;
                                  return Semantics(
                                    label: '${widget.title} 지도',
                                    hint: '지역을 누르면 골라져요. 칠하기는 아래 버튼으로 해요',
                                    child: GestureDetector(
                                      key: const Key('coloring-map'),
                                      behavior: HitTestBehavior.opaque,
                                      onTapUp: (d) => _onTap(map, d.localPosition, size),
                                      child: CustomPaint(
                                        size: size,
                                        painter: MapPainter(
                                          map: map,
                                          groups: _groups,
                                          detailOf: _detailOf,
                                          colors: MapColors(accent: accent),
                                          fillOf: fill,
                                          zoom: _zoom,
                                          selected: sel,
                                          textScale: MediaQuery.textScalerOf(context).scale(1),
                                          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          Positioned(
                            right: 12,
                            top: 12,
                            child: _ZoomButtons(
                              onIn: () => _zoomBy(1.8),
                              onOut: () => _zoomBy(1 / 1.8),
                              onReset: () => _transform.value = Matrix4.identity(),
                            ),
                          ),
                          if (sel != null)
                            Positioned(left: 0, right: 0, bottom: 0, child: _regionCard(sel, fill(sel.code), photos)),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _regionCard(RegionShape sel, RegionFill f, PhotoStore? photos) {
    final key = _key(sel.code);
    // 나눠 칠하는 안쪽 지역(읍면동, 나라 안 지역)인지: 바탕 지도에 없는 코드다.
    final isEmd = _map?.byCode(sel.code) == null;
    final parent = isEmd && sel.group != null ? _map?.byCode(sel.group!) : null;
    final groupCode = isEmd ? parent?.group : sel.group;
    final groupName = groupCode == null ? null : _groups?.byCode(groupCode)?.name;
    final path = [?groupName, ?parent?.name].join(' ');
    final ris = isEmd ? (_ri?.risOf(sel.code) ?? const <Ri>[]) : const <Ri>[];
    final riDone = ris.where((r) => widget.store.isVisited(_key(r.code))).length;
    final visited = widget.store.isVisited(key);
    final canDetail = _l.detailAssetDir != null && !isEmd && (_detailIndex?.contains(sel.code) ?? true);
    final inside = visited || isEmd ? 0 : _insideCount(sel.code);
    final status = visited
        ? '다녀왔어요'
        : riDone > 0
        ? '리 ${ris.length}곳 중 $riDone곳 다녀왔어요'
        : inside > 0
        ? '안쪽 ${widget.scope == RegionScope.korea && sel.code.length == 2 ? '시군구' : _l.detailUnit} $inside곳을 다녀왔어요'
        : '아직 안 가 봤어요';
    return _RegionCard(
      title: sel.name,
      path: path,
      status: status,
      photo: photos?.imageFor(key),
      swatch: Theme.of(context).colorScheme.primary,
      amount: f.amount,
      visited: visited,
      hasPhoto: photos?.hasPhoto(key) ?? false,
      canPhoto: photos != null,
      detailed: canDetail ? _prefs.isDetailed(sel.code) : null,
      detailTitle: '${withRo(_l.detailUnit)} 나눠 칠하기',
      detailHint: _l.detailHint,
      riLabel: ris.isEmpty ? null : '리 고르기',
      backLabel: parent == null ? null : '${withRo(parent.name)} 돌아가기',
      onColor: () => widget.store.toggle(key),
      onClear: () => _clear(sel),
      onPhoto: () => _pickPhoto(sel),
      onRemovePhoto: () => photos?.removePhoto(key),
      onDetail: (v) => _prefs.setDetailed(sel.code, v),
      onRi: () => _openRiSheet(sel),
      onBack: () => setState(() => _selected = parent),
      onClose: () => setState(() => _selected = null),
    );
  }
}

// ======================================================================
// 위젯 조각
// ======================================================================

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.visited,
    required this.total,
    required this.unit,
    required this.layers,
    required this.layer,
    required this.onLayer,
  });

  final String title;
  final int visited;
  final int total;
  final String unit;
  final List<String> layers;
  final int layer;
  final ValueChanged<int> onLayer;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    const base = TextStyle(fontSize: 14.5, color: AppColors.muted, height: 1.4);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.paper,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.6)),
              const SizedBox(height: 2),
              // 숫자는 실제 기록에서만 나온다. 기록이 없으면 처음 할 일을 알려 준다.
              Text.rich(
                key: const Key('map-summary'),
                visited == 0
                    ? TextSpan(text: '다녀온 ${withObj(unit)} 골라 칠해 보세요', style: base)
                    : TextSpan(
                        style: base,
                        children: [
                          TextSpan(text: '$unit $total곳 중 '),
                          TextSpan(
                            text: '$visited곳',
                            style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                          ),
                          const TextSpan(text: ' 다녀왔어요'),
                        ],
                      ),
              ),
              if (layers.length > 1) ...[
                const SizedBox(height: 4),
                _Tabs(labels: layers, selected: layer, onSelect: onLayer),
              ] else
                const SizedBox(height: 12),
            ],
          ),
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
    final accent = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Semantics(
            selected: i == selected,
            button: true,
            child: InkWell(
              onTap: () => onSelect(i),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                margin: const EdgeInsets.only(right: 18),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: i == selected ? accent : Colors.transparent, width: 2.5)),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500,
                    color: i == selected ? AppColors.ink : AppColors.muted,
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
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    Widget b(IconData icon, String tip, VoidCallback f) => Tooltip(
      message: tip,
      child: InkWell(
        onTap: f,
        child: SizedBox(width: 48, height: 48, child: Icon(icon, size: 22, color: AppColors.ink)),
      ),
    );
    const div = SizedBox(width: 48, child: Divider(height: 1, thickness: 1, color: AppColors.line));
    return Material(
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: AppColors.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          b(Icons.add, '확대', onIn),
          div,
          b(Icons.remove, '축소', onOut),
          div,
          b(Icons.fit_screen_outlined, '전체 보기', onReset),
        ],
      ),
    );
  }
}

class _RegionCard extends StatelessWidget {
  const _RegionCard({
    required this.title,
    required this.path,
    required this.status,
    required this.photo,
    required this.swatch,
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
    required this.onRemovePhoto,
    required this.onDetail,
    required this.onRi,
    required this.onBack,
    required this.onClose,
  });

  final String title;
  final String path;
  final String status;
  final ui.Image? photo;
  final Color swatch;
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
  final VoidCallback onRemovePhoto;
  final ValueChanged<bool> onDetail;
  final VoidCallback onRi;
  final VoidCallback onBack;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    // 지도 아래에 붙는 판. 떠 있는 카드 대신 위쪽 선 하나로 지도와 나눈다.
    return Container(
      key: const Key('selection-panel'),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 8, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (photo != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: SizedBox(
                      width: 52,
                      height: 52,
                      child: RawImage(image: photo, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: title,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.4),
                            ),
                            if (path.isNotEmpty)
                              TextSpan(
                                text: '  $path',
                                style: const TextStyle(fontSize: 13, color: AppColors.muted),
                              ),
                          ],
                        ),
                        maxLines: 1,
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
                              style: const TextStyle(fontSize: 13.5, color: AppColors.ink),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '닫기',
                  icon: const Icon(Icons.close, size: 22, color: AppColors.muted),
                  onPressed: onClose,
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (visited)
                    _Chip(label: '지우기', onTap: onClear)
                  else
                    _Chip(label: '칠하기', onTap: onColor, filled: true),
                  if (canPhoto) _Chip(label: hasPhoto ? '사진 바꾸기' : '사진 넣기', onTap: onPhoto),
                  if (hasPhoto) _Chip(label: '사진 빼기', onTap: onRemovePhoto),
                  if (riLabel != null) _Chip(label: riLabel!, onTap: onRi),
                  if (backLabel != null) _Chip(label: backLabel!, onTap: onBack),
                ],
              ),
            ),
            if (detailed != null) ...[
              const SizedBox(height: 6),
              MergeSemantics(
                child: InkWell(
                  onTap: () => onDetail(!detailed!),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 6, 4, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(detailTitle, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                              if (detailHint.isNotEmpty)
                                Text(
                                  detailHint,
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.35),
                                ),
                            ],
                          ),
                        ),
                        Switch(key: const Key('detail-switch'), value: detailed!, onChanged: onDetail),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 선택한 지역에 할 일. 높이 44, 모서리는 덜 둥글게.
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap, this.filled = false});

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
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: filled ? accent : AppColors.card,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: filled ? Colors.white : AppColors.ink),
            ),
          ),
        ),
      ),
    );
  }
}

class _RiSheet extends StatelessWidget {
  const _RiSheet({required this.title, required this.ris, required this.store, required this.keyOf});

  final String title;
  final List<Ri> ris;
  final VisitStore store;
  final String Function(String code) keyOf;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final done = ris.where((r) => store.isVisited(keyOf(r.code))).length;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 14, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$title 리 목록',
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.5),
                          ),
                          Text(
                            done == 0 ? '다녀온 리를 골라 주세요' : '${ris.length}곳 중 $done곳 다녀왔어요',
                            style: TextStyle(
                              fontSize: 13,
                              color: done > 0 ? accent : AppColors.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final all = done < ris.length;
                        for (final r in ris) {
                          if (store.isVisited(keyOf(r.code)) != all) await store.toggle(keyOf(r.code));
                        }
                      },
                      child: Text(done < ris.length ? '모두 고르기' : '모두 풀기'),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: ris.length,
                  itemBuilder: (context, i) {
                    final r = ris[i];
                    final on = store.isVisited(keyOf(r.code));
                    return CheckboxListTile(
                      value: on,
                      onChanged: (_) => store.toggle(keyOf(r.code)),
                      title: Text(r.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                      controlAffinity: ListTileControlAffinity.trailing,
                      activeColor: accent,
                    );
                  },
                ),
              ),
              SizedBox(height: MediaQuery.paddingOf(context).bottom + 8),
            ],
          ),
        );
      },
    );
  }
}
