import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';

/// 지금 보이는 지도로 공유할 그림을 만든다.
/// 위에 제목과 방문 수 한 줄, 아래에 지도, 맨 아래 오른쪽에 앱 이름과 날짜를 작게 둔다.
abstract final class ShareImage {
  /// 시험에서 실제 공유 창 대신 만든 그림을 받는다.
  static Future<void> Function(File file)? debugOnShare;

  static Future<ui.Image> compose(ui.Image map, {required String title, required String line, required double ratio}) {
    final w = map.width.toDouble();
    final pad = 22 * ratio;
    final titleP = _text(title, 24 * ratio, FontWeight.w700, AppColors.ink, w - pad * 2, -0.6 * ratio);
    final lineP = _text(line, 15 * ratio, FontWeight.w500, AppColors.muted, w - pad * 2, 0);
    final now = DateTime.now();
    final footP = _text(
      '여행 색칠지도  ${now.year}.${now.month}.${now.day}',
      12 * ratio,
      FontWeight.w500,
      AppColors.muted,
      w - pad * 2,
      0,
    );
    final headH = pad + titleP.height + 4 * ratio + lineP.height + 18 * ratio;
    final footH = footP.height + 24 * ratio;
    final h = headH + map.height + footH;

    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = AppColors.card);
    c.drawParagraph(titleP, Offset(pad, pad));
    c.drawParagraph(lineP, Offset(pad, pad + titleP.height + 4 * ratio));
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

  /// [boundary]를 찍어 그림을 만들고 공유 창을 띄운다.
  static Future<void> share(
    RenderRepaintBoundary boundary, {
    required String title,
    required String line,
    required double ratio,
  }) async {
    final map = await boundary.toImage(pixelRatio: ratio);
    final img = await compose(map, title: title, line: line, ratio: ratio);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    map.dispose();
    img.dispose();
    if (data == null) return;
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
