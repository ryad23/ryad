import '../text/korean.dart';

/// 한 곳에 적어 둔 방문 날짜와 메모.
///
/// 날짜는 아는 만큼만 적는다: `2026`, `2026-05`, `2026-05-03`. 모르면 빈 글자.
class VisitNote {
  const VisitNote({this.date = '', this.memo = ''});

  final String date;
  final String memo;

  bool get isEmpty => date.isEmpty && memo.isEmpty;

  int? get year => date.isEmpty ? null : int.tryParse(date.substring(0, 4));

  /// 2026년 5월 3일
  String get dateLabel => _parts().join(' ');

  /// 목록 줄에 쓰는 짧은 날짜(2026.5.3).
  String get shortDate => [for (final p in date.split('-')) '${int.tryParse(p) ?? p}'].join('.');

  List<String> _parts() {
    final p = date.split('-');
    return [
      for (final (i, unit) in const ['년', '월', '일'].indexed)
        if (i < p.length && p[i].isNotEmpty) '${int.tryParse(p[i]) ?? p[i]}$unit',
    ];
  }

  Map<String, String> toJson() => {if (date.isNotEmpty) 'd': date, if (memo.isNotEmpty) 'm': memo};

  static final _date = RegExp(r'^\d{4}(-(0[1-9]|1[0-2])(-(0[1-9]|[12]\d|3[01]))?)?$');

  /// 저장된 값에서 읽는다. 날짜 꼴이 아니면 날짜는 버린다.
  static VisitNote fromJson(Object? v) {
    if (v is! Map) return const VisitNote();
    final d = v['d'], m = v['m'];
    return VisitNote(date: d is String && _date.hasMatch(d) ? d : '', memo: m is String ? m : '');
  }

  static String format(int year, [int? month, int? day]) => [
    '$year'.padLeft(4, '0'),
    if (month != null) '$month'.padLeft(2, '0'),
    if (month != null && day != null) '$day'.padLeft(2, '0'),
  ].join('-');
}

/// 사진 N장
String photoCount(int n) => '사진 ${commas(n)}장';
