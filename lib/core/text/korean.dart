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
