import '../../core/models/region.dart';

/// 해외 국가 (임시 샘플). 경계 데이터가 붙으면 전체 국가로 바꾼다.
const worldCountries = <Region>[
  Region(scope: RegionScope.world, code: 'JPN', name: '일본'),
  Region(scope: RegionScope.world, code: 'CHN', name: '중국'),
  Region(scope: RegionScope.world, code: 'TWN', name: '대만'),
  Region(scope: RegionScope.world, code: 'VNM', name: '베트남'),
  Region(scope: RegionScope.world, code: 'THA', name: '태국'),
  Region(scope: RegionScope.world, code: 'PHL', name: '필리핀'),
  Region(scope: RegionScope.world, code: 'SGP', name: '싱가포르'),
  Region(scope: RegionScope.world, code: 'USA', name: '미국'),
  Region(scope: RegionScope.world, code: 'FRA', name: '프랑스'),
  Region(scope: RegionScope.world, code: 'ITA', name: '이탈리아'),
  Region(scope: RegionScope.world, code: 'ESP', name: '스페인'),
  Region(scope: RegionScope.world, code: 'GBR', name: '영국'),
  Region(scope: RegionScope.world, code: 'AUS', name: '호주'),
];
