import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/storage/photo_store.dart';

/// 한 곳에 넣은 사진을 화면 가득 넘겨 본다. 지도에 채울 사진을 고르고, 한 장씩 지운다.
class PhotoGallery extends StatefulWidget {
  const PhotoGallery({
    super.key,
    required this.title,
    required this.regionKey,
    required this.photos,
    required this.onAdd,
    required this.confirmDelete,
    this.initial = 0,
  });

  /// 처음 보일 사진
  final int initial;

  final String title;
  final String regionKey;
  final PhotoStore photos;
  final Future<void> Function() onAdd;

  /// 지우기 전에 묻는다.
  final Future<bool> Function(BuildContext context) confirmDelete;

  @override
  State<PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<PhotoGallery> {
  late final _pages = PageController(initialPage: widget.initial);
  late int _i = widget.initial;

  /// 확대한 동안에는 옆으로 넘기지 않고 사진 안에서 움직인다.
  bool _zoomed = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _show(int i) {
    setState(() {
      _i = i;
      _zoomed = false;
    });
    if (_pages.hasClients) _pages.jumpToPage(i);
  }

  Future<void> _delete() async {
    if (!await widget.confirmDelete(context) || !mounted) return;
    await widget.photos.removeAt(widget.regionKey, _i);
    if (!mounted) return;
    final n = widget.photos.count(widget.regionKey);
    if (n == 0) return Navigator.pop(context);
    _show(_i.clamp(0, n - 1));
  }

  Future<void> _first() async {
    await widget.photos.makeFirst(widget.regionKey, _i);
    if (mounted) _show(0);
  }

  Future<void> _add() async {
    final before = widget.photos.count(widget.regionKey);
    await widget.onAdd();
    if (mounted && widget.photos.count(widget.regionKey) > before) _show(before);
  }

  @override
  Widget build(BuildContext context) {
    Widget action(String key, IconData icon, String text, VoidCallback? f) => Expanded(
      child: TextButton(
        key: Key(key),
        onPressed: f,
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          minimumSize: const Size.fromHeight(60),
          shape: const RoundedRectangleBorder(),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(text, maxLines: 1, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
    return ListenableBuilder(
      listenable: widget.photos,
      builder: (context, _) {
        final files = widget.photos.filesOf(widget.regionKey);
        final n = files.length;
        return Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            // 검은 바탕에서 읽히도록 제목과 아이콘을 모두 흰색으로 둔다.
            systemOverlayStyle: SystemUiOverlayStyle.light,
            iconTheme: const IconThemeData(color: Colors.white),
            title: Text(
              n > 1 ? '${widget.title}  ${_i + 1} / $n' : widget.title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white),
            ),
            leading: IconButton(icon: const Icon(Icons.close), tooltip: '닫기', onPressed: () => Navigator.pop(context)),
          ),
          body: PageView.builder(
            key: const Key('photo-view'),
            controller: _pages,
            physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
            itemCount: n,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (context, i) => _Zoomable(
              key: ValueKey(files[i].path),
              file: files[i],
              onZoom: (z) {
                if (z != _zoomed) setState(() => _zoomed = z);
              },
            ),
          ),
          bottomNavigationBar: ColoredBox(
            color: Colors.black,
            child: SafeArea(
              top: false,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: Row(
                  children: [
                    action('photo-add', Icons.add_photo_alternate_outlined, '추가', _add),
                    action(
                      'photo-first',
                      _i == 0 ? Icons.check : Icons.map_outlined,
                      _i == 0 ? '지도에 표시 중' : '지도에 표시',
                      _i == 0 ? null : _first,
                    ),
                    action('photo-delete', Icons.delete_outline, '삭제', _delete),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Zoomable extends StatefulWidget {
  const _Zoomable({super.key, required this.file, required this.onZoom});

  final File file;
  final ValueChanged<bool> onZoom;

  @override
  State<_Zoomable> createState() => _ZoomableState();
}

class _ZoomableState extends State<_Zoomable> {
  final _t = TransformationController();

  /// 큰 사진은 긴 변 2048px까지만 풀고, 안 보이면 바로 내려놓아 메모리를 아낀다.
  late final _image = ResizeImage(FileImage(widget.file), width: 2048, height: 2048, policy: ResizeImagePolicy.fit);

  @override
  void dispose() {
    _t.dispose();
    _image.evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InteractiveViewer(
    transformationController: _t,
    maxScale: 8,
    onInteractionEnd: (_) => widget.onZoom(_t.value.getMaxScaleOnAxis() > 1.02),
    child: Center(
      child: Image(
        image: _image,
        fit: BoxFit.contain,
        // 지우는 사이에 읽던 사진은 조용히 넘어간다
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    ),
  );
}
