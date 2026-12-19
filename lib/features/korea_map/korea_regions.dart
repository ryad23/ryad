import '../../core/models/region.dart';

/// 시도 16개 (임시 목록).
///
/// 업로드된 행정구역 목록의 새 코드 체계(전남광주통합특별시 12,
/// 강원 51, 전북 52)를 따랐다. 실제 지도 경계 데이터가 붙으면
/// 그 데이터의 코드와 맞춰야 한다.
const koreaProvinces = <Region>[
  Region(scope: RegionScope.korea, code: '11', name: '서울특별시'),
  Region(scope: RegionScope.korea, code: '26', name: '부산광역시'),
  Region(scope: RegionScope.korea, code: '27', name: '대구광역시'),
  Region(scope: RegionScope.korea, code: '28', name: '인천광역시'),
  Region(scope: RegionScope.korea, code: '30', name: '대전광역시'),
  Region(scope: RegionScope.korea, code: '31', name: '울산광역시'),
  Region(scope: RegionScope.korea, code: '36', name: '세종특별자치시'),
  Region(scope: RegionScope.korea, code: '41', name: '경기도'),
  Region(scope: RegionScope.korea, code: '43', name: '충청북도'),
  Region(scope: RegionScope.korea, code: '44', name: '충청남도'),
  Region(scope: RegionScope.korea, code: '12', name: '전남광주통합특별시'),
  Region(scope: RegionScope.korea, code: '47', name: '경상북도'),
  Region(scope: RegionScope.korea, code: '48', name: '경상남도'),
  Region(scope: RegionScope.korea, code: '50', name: '제주특별자치도'),
  Region(scope: RegionScope.korea, code: '51', name: '강원특별자치도'),
  Region(scope: RegionScope.korea, code: '52', name: '전북특별자치도'),
];
