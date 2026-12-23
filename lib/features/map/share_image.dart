import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/square_switch.dart';

/// 지금 보이는 지도로 공유할 그림을 만든다.
/// 위에 제목과 방문 수 한 줄, 아래에 지도, 맨 아래 오른쪽에 앱 이름과 날짜를 작게 둔다.
abstract final class ShareImage {
  /// 시험에서 실제 공유 창 대신 만든 그림을 받는다.
  static Future<void> Function(File file)? debugOnShare;

  static Future<ui.Image> compose(ui.Image map, {required String title, String? line, required double ratio}) {
    final w = map.width.toDouble();
    final pad = 22 * ratio;
    final titleP = _text(title, 24 * ratio, FontWeight.w700, AppColors.ink, w - pad * 2, -0.6 * ratio);
    final lineP = line == null ? null : _text(line, 15 * ratio, FontWeight.w500, AppColors.muted, w - pad * 2, 0);
    final now = DateTime.now();
    final footP = _text(
      '사진 색칠지도  ${now.year}.${now.month}.${now.day}',
      12 * ratio,
      FontWeight.w500,
      AppColors.muted,
      w - pad * 2,
      0,
    );
    final headH = pad + titleP.height + (lineP == null ? 0 : 4 * ratio + lineP.height) + 18 * ratio;
    final footH = footP.height + 24 * ratio;
    final h = headH + map.height + footH;

    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = AppColors.card);
    c.drawParagraph(titleP, Offset(pad, pad));
    if (lineP != null) c.drawParagraph(lineP, Offset(pad, pad + titleP.height + 4 * ratio));
    c.drawImage(map, Offset(0, headH), Paint()..filterQuality = FilterQuality.high);
    final edge = Paint()
      ..color = AppColors.line
      ..strokeWidth = ratio;
    c.drawLine(Offset(0, headH), Offset(w, headH), edge);
    c.drawLine(Offset(0, headH + map.height), Offset(w, headH + map.height), edge);
    c.drawParagraph(footP, Offset(w - pad - footP.maxIntrinsicWidth, headH + map.height + 12 * ratio));
    return rec.endRecording().toImage(w.round(), h.round());
  }

  static ui.Paragraph _text(String s, double size, FontWeight weight, Color color, double width, double spacing) {
    final b = ui.ParagraphBuilder(ui.ParagraphStyle(fontFamily: 'Pretendard', maxLines: 2, ellipsis: '…'))
      ..pushStyle(ui.TextStyle(color: color, fontSize: size, fontWeight: weight, letterSpacing: spacing, height: 1.3))
      ..addText(s);
    return b.build()..layout(ui.ParagraphConstraints(width: width));
  }

  /// 만든 그림을 파일로 저장해 공유 창을 띄운다.
  static Future<void> send(ui.Image img, {required String title}) async {
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('png');
    final hook = debugOnShare;
    final dir = hook != null ? Directory.systemTemp : await getTemporaryDirectory();
    final file = File('${dir.path}/travel-color-map-${DateTime.now().millisecondsSinceEpoch}.png');
    await file.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    if (hook != null) {
      await hook(file);
      return;
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        title: title,
      ),
    );
  }
}

/// 보내기 전에 보는 공유 그림. 사진을 넣을지, 방문 수를 적을지 여기서만 고른다(앱 설정은 그대로).
class SharePreviewSheet extends StatefulWidget {
  const SharePreviewSheet({super.key, required this.title, required this.make, required this.hasPhotos});

  final String title;

  /// 고른 값으로 그림을 만든다.
  final Future<ui.Image> Function({required bool photos, required bool counts}) make;

  /// 지금 보이는 지도에 사진이 있는지(없으면 사진 항목을 감춘다).
  final bool hasPhotos;

  @override
  State<SharePreviewSheet> createState() => _SharePreviewSheetState();
}

class _SharePreviewSheetState extends State<SharePreviewSheet> {
  bool _photos = false;
  bool _counts = true;
  ui.Image? _img;
  bool _busy = true;
  bool _failed = false;
  bool _sending = false;
  int _req = 0;

  @override
  void initState() {
    super.initState();
    // 첫 그림은 창이 뜬 다음 프레임에 만든다(지도 쪽 화면을 다시 그려야 해서).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _build();
    });
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  Future<void> _build() async {
    final req = ++_req;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final img = await widget.make(photos: _photos, counts: _counts);
      if (!mounted || req != _req) {
        img.dispose();
        return;
      }
      setState(() {
        _img?.dispose();
        _img = img;
        _busy = false;
      });
    } catch (_) {
      if (mounted && req == _req) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _send() async {
    final img = _img;
    if (img == null || _sending) return;
    setState(() => _sending = true);
    try {
      await ShareImage.send(img, title: widget.title);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('공유할 이미지를 보내지 못했어요.')));
      }
    }
  }

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged, Key key) => InkWell(
    key: key,
    onTap: () => onChanged(!value),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
          ),
          SquareSwitch(value: value, onChanged: onChanged),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final img = _img;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text('공유할 지도', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              key: const Key('share-preview'),
              height: size.height * 0.42,
              decoration: BoxDecoration(
                color: AppColors.paper,
                border: Border.all(color: AppColors.line),
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: _failed
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('지도를 이미지로 만들지 못했어요.', style: TextStyle(color: AppColors.muted)),
                        TextButton(onPressed: _build, child: const Text('다시 만들기')),
                      ],
                    )
                  : img == null
                  ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Padding(
                      padding: const EdgeInsets.all(8),
                      child: Opacity(
                        opacity: _busy ? 0.5 : 1,
                        child: RawImage(image: img, fit: BoxFit.contain),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          if (widget.hasPhotos)
            _toggle('사진 포함', _photos, (v) {
              _photos = v;
              _build();
            }, const Key('share-photos')),
          _toggle('방문 수 표시', _counts, (v) {
            _counts = v;
            _build();
          }, const Key('share-counts')),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const Key('share-send'),
                    onPressed: img == null || _busy || _sending ? null : _send,
                    child: const Text('이미지 공유'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
