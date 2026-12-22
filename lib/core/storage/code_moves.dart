import 'dart:convert';

import 'package:flutter/services.dart';

/// 지도 자료를 바로잡으며 코드가 바뀐 해외 지역(옛 코드 → 새 코드, 예: 교토부 안의 히라카타시 → 오사카부 안).
/// 저장된 기록, 색, 사진을 새 코드로 옮길 때 쓴다. 옛 번호는 다른 곳에 다시 쓰지 않는다.
class CodeMoves {
  static Map<String, String>? _cache;

  static Future<Map<String, String>> load() async {
    final c = _cache;
    if (c != null) return c;
    try {
      final raw = await rootBundle.loadString('assets/maps/code_moves.json', cache: false);
      return _cache = (jsonDecode(raw) as Map<String, dynamic>).cast<String, String>();
    } catch (_) {
      return _cache = const {};
    }
  }

  /// 옮길 키면 새 키, 아니면 null.
  static String? moved(Map<String, String> moves, String key) {
    if (!key.startsWith('world:')) return null;
    final n = moves[key.substring(6)];
    return n == null ? null : 'world:$n';
  }
}
