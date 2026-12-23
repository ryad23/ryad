import 'dart:io';
import 'dart:typed_data';

import '../storage/visit_note.dart';

/// JPEG 사진에 적힌 찍은 날(`2026-05-03`). 없거나 못 읽으면 null. 위치 정보는 읽지 않는다.
Future<String?> photoTakenOn(File file) async {
  RandomAccessFile? f;
  try {
    f = await file.open();
    final head = await f.read(256 * 1024); // 촬영 정보는 파일 맨 앞에 있다
    return _find(ByteData.sublistView(head));
  } catch (_) {
    return null;
  } finally {
    await f?.close();
  }
}

String? _find(ByteData b) {
  if (b.lengthInBytes < 4 || b.getUint16(0) != 0xFFD8) return null;
  var p = 2;
  while (p + 4 <= b.lengthInBytes && b.getUint8(p) == 0xFF) {
    final marker = b.getUint8(p + 1), size = b.getUint16(p + 2);
    // Exif\0\0
    if (marker == 0xE1 && p + 18 <= b.lengthInBytes && b.getUint32(p + 4) == 0x45786966) return _tiff(b, p + 10);
    if (marker == 0xDA) return null; // 그림 자료가 시작되면 더 볼 것이 없다
    p += 2 + size;
  }
  return null;
}

String? _tiff(ByteData b, int base) {
  final e = b.getUint16(base) == 0x4949 ? Endian.little : Endian.big;
  int? entry(int dir, int tag) {
    final n = b.getUint16(dir, e);
    for (var i = 0; i < n; i++) {
      if (b.getUint16(dir + 2 + i * 12, e) == tag) return b.getUint32(dir + 2 + i * 12 + 8, e);
    }
    return null;
  }

  final sub = entry(base + b.getUint32(base + 4, e), 0x8769);
  final at = sub == null ? null : entry(base + sub, 0x9003); // 찍은 때 '2026:05:03 12:34:56'
  if (at == null) return null;
  final text = String.fromCharCodes([for (var i = 0; i < 10; i++) b.getUint8(base + at + i)]);
  final m = RegExp(r'^(\d{4}):(\d{2}):(\d{2})$').firstMatch(text);
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  final day = DateTime(y, mo, d);
  // 시계를 안 맞춘 사진기의 1970년이나 앞날은 믿지 않는다.
  if (y < 1990 || day.month != mo || day.isAfter(DateTime.now().add(const Duration(days: 1)))) return null;
  return VisitNote.format(y, mo, d);
}
