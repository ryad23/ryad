/// 지역 이름처럼 바뀌는 낱말 뒤에 붙일 조사를 받침에 맞춰 고른다.
bool _hasFinal(String word, {bool ignoreRieul = false}) {
  if (word.isEmpty) return false;
  final c = word.codeUnitAt(word.length - 1);
  if (c < 0xAC00 || c > 0xD7A3) return false;
  final jong = (c - 0xAC00) % 28;
  if (jong == 0) return false;
  return !(ignoreRieul && jong == 8); // ㄹ 받침은 '로'
}

/// 종로구로, 서울특별시로, 경상북도로 / 광주광역시로, 상면으로.
String withRo(String word) => '$word${_hasFinal(word, ignoreRieul: true) ? '으로' : '로'}';

/// 종로구를, 상면을.
String withObj(String word) => '$word${_hasFinal(word) ? '을' : '를'}';

/// 월항면은, 오사카부는.
String withTopic(String word) => '$word${_hasFinal(word) ? '은' : '는'}';

/// 3559 → 3,559
String commas(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// 읍면동이, 리가.
String withSubj(String word) => '$word${_hasFinal(word) ? '이' : '가'}';

/// 방문 비율(2.3%, 0.04%, 0.01% 미만). 아주 작은 비율도 0%로 보이지 않게 자릿수를 늘린다.
String percent(int n, int total) {
  if (total <= 0 || n <= 0) return '0%';
  final v = n * 100 / total;
  if (v >= 100) return '100%';
  if (v < 0.01) return '0.01% 미만';
  final s = v < 1 ? v.toStringAsFixed(2) : v.toStringAsFixed(1);
  return '${s.replaceFirst(RegExp(r'\.?0+$'), '')}%';
}
