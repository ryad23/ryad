import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/region.dart';
import '../../core/storage/photo_store.dart';
import '../../core/storage/visit_store.dart';
import 'map_painter.dart';
import 'region_shape.dart';

/// 지도 한 단계(시·도, 시·군·구, 나라).
class MapLayer {
  const MapLayer({
    required this.label,
    required this.asset,
    required this.unit,
    this.groupAsset,
  });

  /// 전환 버튼에 쓰는 이름.
  final String label;
  final String asset;

  /// 진행률 옆에 쓰는 단위(예: "시·군·구").
  final String unit;

  /// 굵은 선으로 덧그릴 상위 경계 자산.
  final String? groupAsset;
}

/// 색칠지도 화면: 지역을 탭하면 칠하고, 사진을 넣으면 그 지역 모양대로 사진이 채워진다.
class ColoringMapPage extends StatefulWidget {
  const ColoringMapPage({
    super.key,
    required this.title,
    required this.scope,
    required this.layers,
    required this.store,
    this.photos,
    this.pickImage,
  });

  final String title;
  final RegionScope scope;
  final List<MapLayer> layers;
  final VisitStore store;

  /// 테스트용. 비우면 앱 전체의 PhotoStore를 쓴다.
  final PhotoStore? photos;

  /// 테스트용 사진 고르기. 비우면 기기 사진 선택 화면을 연다.
  final Future<File?> Function()? pickImage;

  @override
  State<ColoringMapPage> createState() => _ColoringMapPageState();
}

class _ColoringMapPageState extends State<ColoringMapPage> {
  final _transform = TransformationController();
  final _zoom = ValueNotifier<double>(1);
  int _layer = 0;
  String? _selected;
  PhotoStore? _photos;
  final _loaded = <String, RegionMap>{};

  @override
  void initState() {
    super.initState();
    _transform.addListener(() => _zoom.value = _transform.value.getMaxScaleOnAxis());
    _photos = widget.photos;
    if (_photos == null) {
      PhotoStore.instance().then((p) {
        if (mounted) setState(() => _photos = p);
      }).catchError((Object _) {}); // 사진 저장소를 못 열면 색칠만 쓴다
    }
    _loadLayer(0);
  }

  @override
  void dispose() {
    _transform.dispose();
    _zoom.dispose();
    super.dispose();
  }

  Future<void> _loadLayer(int i) async {
    final l = widget.layers[i];
    for (final a in [l.asset, ?l.groupAsset]) {
      if (_loaded.containsKey(a)) continue;
      final m = await RegionMap.loadAsset(a);
      if (!mounted) return;
      setState(() => _loaded[a] = m);
    }
  }

  String _key(String code) => Region(scope: widget.scope, code: code, name: '').key;

  MapLayer get _l => widget.layers[_layer];
  RegionMap? get _map => _loaded[_l.asset];
  RegionMap? get _groups => _l.groupAsset == null ? null : _loaded[_l.groupAsset!];

  void _onTap(RegionMap map, Offset local, Size size) {
    final fit = MapFit(size, map.size);
    // 화면에서 손가락 크기(약 14px) 안이면 작은 지역도 잡히게 한다.
    final region = map.hitTest(fit.toMap(local), tolerance: 14 / (fit.scale * _zoom.value));
    if (region == null) {
      setState(() => _selected = null);
      return;
    }
    final key = _key(region.code);
    // 사진이 있는 곳은 실수로 지워지지 않게 선택만 한다.
    if (!(_photos?.hasPhoto(key) ?? false)) widget.store.toggle(key);
    setState(() => _selected = region.code);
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
          title: Text('${r.name} 지우기'),
          content: const Text('넣어 둔 사진도 함께 지워져요.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('지우기')),
          ],
        ),
      );
      if (ok != true) return;
      await _photos!.removePhoto(key);
    }
    if (widget.store.isVisited(key)) await widget.store.toggle(key);
  }

  void _zoomBy(double f) {
    final size = context.size;
    if (size == null) return;
    final cur = _zoom.value;
    final next = (cur * f).clamp(1.0, 16.0);
    final c = Offset(size.width / 2, size.height / 2);
    final m = _transform.value.clone();
    final focal = _transform.toScene(c);
    m
      ..translateByDouble(focal.dx, focal.dy, 0, 1)
      ..scaleByDouble(next / cur, next / cur, 1, 1)
      ..translateByDouble(-focal.dx, -focal.dy, 0, 1);
    _transform.value = m;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final map = _map;
    final photos = _photos;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        bottom: widget.layers.length < 2
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(52),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: SegmentedButton<int>(
                    segments: [
                      for (var i = 0; i < widget.layers.length; i++)
                        ButtonSegment(value: i, label: Text(widget.layers[i].label)),
                    ],
                    selected: {_layer},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) {
                      setState(() {
                        _layer = s.first;
                        _selected = null;
                      });
                      _transform.value = Matrix4.identity();
                      _loadLayer(_layer);
                    },
                  ),
                ),
              ),
      ),
      body: map == null || (_l.groupAsset != null && _groups == null)
          ? const Center(child: CircularProgressIndicator())
          : ListenableBuilder(
              listenable: Listenable.merge([widget.store, ?photos]),
              builder: (context, _) {
                bool visited(String c) => widget.store.isVisited(_key(c));
                final count = map.regions.where((r) => visited(r.code)).length;
                final sel = _selected == null ? null : map[_selected!];
                return Column(
                  children: [
                    _ProgressHeader(visited: count, total: map.regions.length, unit: _l.unit),
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ClipRect(
                              child: InteractiveViewer(
                                transformationController: _transform,
                                minScale: 1,
                                maxScale: 16,
                                child: LayoutBuilder(builder: (context, c) {
                                  final size = c.biggest;
                                  return GestureDetector(
                                    key: const Key('coloring-map'),
                                    behavior: HitTestBehavior.opaque,
                                    onTapUp: (d) => _onTap(map, d.localPosition, size),
                                    child: CustomPaint(
                                      size: size,
                                      painter: MapPainter(
                                        map: map,
                                        groups: _groups,
                                        colors: MapColors.of(scheme),
                                        isVisited: visited,
                                        photoFor: (c) => photos?.imageFor(_key(c)),
                                        zoom: _zoom,
                                        selected: _selected,
                                        textScale: MediaQuery.textScalerOf(context).scale(1),
                                        fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 12,
                            bottom: 12,
                            child: _ZoomButtons(
                              onIn: () => _zoomBy(1.8),
                              onOut: () => _zoomBy(1 / 1.8),
                              onReset: () => _transform.value = Matrix4.identity(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (sel != null)
                      _SelectionPanel(
                        title: _titleFor(sel),
                        visited: visited(sel.code),
                        hasPhoto: photos?.hasPhoto(_key(sel.code)) ?? false,
                        canPhoto: photos != null,
                        onColor: () => widget.store.toggle(_key(sel.code)),
                        onClear: () => _clear(sel),
                        onPhoto: () => _pickPhoto(sel),
                        onRemovePhoto: () => photos?.removePhoto(_key(sel.code)),
                        onClose: () => setState(() => _selected = null),
                      ),
                  ],
                );
              },
            ),
    );
  }

  String _titleFor(RegionShape r) {
    final g = r.group == null ? null : _groups?[r.group!];
    return g == null ? r.name : '${g.name} ${r.name}';
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.visited, required this.total, required this.unit});

  final int visited;
  final int total;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final pct = total == 0 ? 0 : (visited * 100 / total).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          Text('$visited / $total', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          Text('$unit · $pct%', style: t.bodyMedium),
          const SizedBox(width: 12),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(minHeight: 8, value: total == 0 ? 0 : visited / total),
            ),
          ),
        ],
      ),
    );
  }
}

class _ZoomButtons extends StatelessWidget {
  const _ZoomButtons({required this.onIn, required this.onOut, required this.onReset});

  final VoidCallback onIn;
  final VoidCallback onOut;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 2,
      borderRadius: BorderRadius.circular(12),
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(tooltip: '확대', icon: const Icon(Icons.add), onPressed: onIn),
          IconButton(tooltip: '축소', icon: const Icon(Icons.remove), onPressed: onOut),
          IconButton(tooltip: '전체 보기', icon: const Icon(Icons.fit_screen_outlined), onPressed: onReset),
        ],
      ),
    );
  }
}

class _SelectionPanel extends StatelessWidget {
  const _SelectionPanel({
    required this.title,
    required this.visited,
    required this.hasPhoto,
    required this.canPhoto,
    required this.onColor,
    required this.onClear,
    required this.onPhoto,
    required this.onRemovePhoto,
    required this.onClose,
  });

  final String title;
  final bool visited;
  final bool hasPhoto;
  final bool canPhoto;
  final VoidCallback onColor;
  final VoidCallback onClear;
  final VoidCallback onPhoto;
  final VoidCallback onRemovePhoto;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Material(
      key: const Key('selection-panel'),
      elevation: 3,
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(title,
                        style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis),
                  ),
                  IconButton(tooltip: '닫기', icon: const Icon(Icons.close), onPressed: onClose),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (visited)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.format_color_reset_outlined),
                      label: const Text('지우기'),
                      onPressed: onClear,
                    )
                  else
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.format_color_fill),
                      label: const Text('색칠하기'),
                      onPressed: onColor,
                    ),
                  if (canPhoto)
                    FilledButton.icon(
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(hasPhoto ? '사진 바꾸기' : '사진 넣기'),
                      onPressed: onPhoto,
                    ),
                  if (hasPhoto)
                    TextButton.icon(
                      icon: const Icon(Icons.hide_image_outlined),
                      label: const Text('사진 빼기'),
                      onPressed: onRemovePhoto,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
