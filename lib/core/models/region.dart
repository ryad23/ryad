/// 색칠할 수 있는 지역 하나.
///
/// 국내는 법정동코드(시도 2자리, 시군구 5자리), 해외는 ISO 3166-1 alpha-3
/// 국가 코드를 [code]로 쓴다. 국내·해외 코드가 겹치지 않도록 [scope]를
/// 앞에 붙인 [key]로 저장한다. (가정: 경계 데이터가 정해지면 바뀔 수 있음)
enum RegionScope { korea, world }

class Region {
  const Region({required this.scope, required this.code, required this.name});

  final RegionScope scope;
  final String code;
  final String name;

  String get key => '${scope.name}:$code';
}
