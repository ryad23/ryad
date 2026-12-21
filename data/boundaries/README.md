# 색칠지도 경계 데이터 (2026-12-19 확보)

## 한눈에

| 파일 | 내용 | 개수 | 크기 (gzip) | 키 |
|---|---|---|---|---|
| sgg_5pct.geojson | 시군구 경계 (일반구 단위, 5% 단순화) | 256 | 382 KB (90 KB) | `sgg`(5자리), `code10` |
| sgg_5pct.topojson | 위와 같음, TopoJSON | 256 | 157 KB (47 KB) | 같음 |
| parent_city_5pct.geojson | 일반구를 둔 시 13곳 (수원·성남·안양·부천·안산·고양·용인·화성·청주·천안·포항·창원·전주) | 13 | 22 KB | `city`, `code10` |
| sido_5pct.geojson | 시도 경계 | 16 | 172 KB (49 KB) | `sido`(2자리) |
| world_kor_4pct.geojson | 세계 국가 경계, 한국 시점(KOR worldview) | 250 | 481 KB (166 KB) | `ADM0_A3`, `ISO_A2_EH`, `NAME_KO` |
| world_kor_4pct.topojson | 위와 같음, TopoJSON | 250 | 248 KB (80 KB) | 같음 |
| sgg_mapping.csv | 목록 파일의 시/군/구 268개 + 세종 → 경계 파일·키 매핑 | 269 | | |
| old_new_codes.csv | 옛 코드(29·46·42·45, 인천 개편 전) → 새 코드 | | | |

좌표계는 모두 WGS84 (EPSG:4326).

## 출처와 라이선스

### 국내: vuski/admdongkor `ver20261001` (2026-10-01 기준)
- https://github.com/vuski/admdongkor
- 원자료: 통계청 SGIS 행정동 경계, **공공누리 제1유형(출처표시)**. 저장소 가공 데이터는 **CC BY 4.0**.
- 상업적 이용(구글 플레이 유료 앱 포함) 가능. 조건은 출처표시뿐.
- 앱 안 "정보/라이선스" 화면에 표기 예:
  `행정구역 경계: 통계청 SGIS(공공누리 제1유형), vuski/admdongkor (CC BY 4.0) 가공`
- 자세한 문구는 LICENSE-DATA-admdongkor.txt §3 참고.
- 행정동 3,559개를 `sgg` 기준으로 합쳐(dissolve) 시군구로 만들었음. 전남광주통합특별시(12), 강원(51), 전북(52), 인천 2026.7 개편(제물포구·영종구·서해구·검단구)이 이미 반영됨.

### 해외: Natural Earth 10m admin 0 countries, KOR 시점 (v5.2.0-pre)
- https://github.com/nvkelso/natural-earth-vector (`geojson/ne_10m_admin_0_countries_kor.geojson`)
- **퍼블릭 도메인**. 출처표시 의무 없음 (권장: "Made with Natural Earth").
- KOR 시점 파일은 분쟁지역 경계를 한국 정부 입장에 맞춘 버전.
- 원본 13 MB → 4% 단순화. `NAME_KO`(한국어 국가명) 포함.
- 주의: `ISO_A2`가 -99인 곳이 있어(프랑스·노르웨이·코소보 등) 키는 `ISO_A2_EH` 또는 `ADM0_A3`을 쓸 것.

## 법정동코드와의 매칭 결과
- 목록 파일 시/군/구 268개 중 **255개는 앞 5자리가 경계의 `sgg`와 그대로 일치**. 이름 차이 0건.
- 나머지 13개는 일반구를 둔 "시" 자체(예: 수원시 41110). 경계에는 하위 구만 있어서 하위 구를 합친 parent_city_5pct.geojson을 따로 만듦.
- 세종특별자치시: 목록엔 시/도(36)만 있고, 경계엔 sgg 36110 하나. 시도 단위로 칠하면 됨.
- 조인 규칙: `법정동코드.slice(0,5) == sgg`.
- 참고: 경계는 행정동 기준이지만 시군구 단계에선 행정기관코드와 법정동코드 앞 5자리가 같아서 바로 조인됨.

## 옛 코드 → 새 코드
- 강원 42→51, 전북 45→52: 앞 2자리만 바꾸면 됨.
- 광주(29)·전남(46) → 12: **27개 중 20개는 뒤 3자리도 바뀜** (예: 광양 46230→12190, 고흥 46770→12740, 광주 5개 구 전부). 목포·여수·순천·나주·담양·곡성·구례 7곳만 앞 2자리 교체로 맞음. old_new_codes.csv 사용.
- 인천 중구·동구·서구는 2026.7.1에 경계가 바뀌어 1:1 대응이 없음.

## 다시 만드는 법
```
npx mapshaper HangJeongDong_ver20261001.geojson -dissolve sgg copy-fields=sggnm,sido,sidonm \
  -each 'code10=sgg+"00000"' -simplify 5% keep-shapes -o sgg_5pct.geojson precision=0.0001
```

## 읍·면·동(행정동) 경계 — emd_8pct.geojson
- vuski/admdongkor `HangJeongDong_ver20261001.geojson`(3,559개)을 `npx mapshaper -simplify 8% keep-shapes`로 줄인 것.
- 앱 자산은 `python3 tool/build_emd_assets.py data/boundaries/emd_8pct.geojson data/boundaries/sido_5pct.geojson <법정동 목록.txt> assets/maps`
  로 만든다(시·군·구별 `assets/maps/emd/<sgg>.json`, 리 색인 `assets/maps/ri.json`).
- 리는 공개 경계(모양) 데이터가 없어 지도에는 그리지 않고, 법정동 목록으로 읍·면 아래 리를 고르게 한다.
  북한 지역 읍·면(파주 군내·진동·진서면, 철원 근동면 등 8곳)의 리는 경계가 없어 빠진다.

## 해외 나라 안 지역 (assets/maps/adm1/)
- Natural Earth `ne_10m_admin_1_states_provinces` (퍼블릭 도메인), 1단계 행정구역(주, 도, 성 등).
- 지역이 40곳 넘게 잘게 나뉜 나라는 Natural Earth `region` 열로 묶었다(예: 일본 9개 지방, 프랑스 18개 레지옹, 이탈리아 20개 주, 영국 12개 지역). 미국은 주 그대로.
- 주요 여행지 나라의 묶음 이름은 한국어로 바꿨다. 만드는 법은 `tool/build_adm1_assets.py` 맨 위 설명 참고(mapshaper 10% 단순화).
- 파일마다 세계 지도(world.json)와 같은 좌표 틀을 쓴다. 지역 코드는 `<ADM0_A3>-<번호>`, 저장 키는 `world:<코드>`.

## v0.8 변경 (점검 보고서 반영)
- 세계 지도: Miller 도법(`--proj miller`), 남극(ATA) 제외(`--drop ATA`), 좌표 소수 3자리(`--digits 3`)로 바티칸, 투발루 같은 아주 작은 나라도 넓이가 0이 되지 않게 함.
- 나라 안 지역 코드는 `data/boundaries/adm1_ids.json`(묶음 키 → 코드)에 고정한다. split 때 이 파일을 먼저 읽어 같은 지역은 같은 코드를 받으므로, 다시 만들어도 저장된 기록이 다른 지역으로 옮겨가지 않는다.
- 한국(KOR)은 국내 탭이 따로 있어 해외 탭에서 나누지 않는다. 남극도 나누지 않는다.
- 이름이 없는 'MEX+99?' 같은 곳은 '부속 섬', 한 나라 안 같은 이름은 '산시성 (Shaanxi)'처럼 구별한다. `adm1/index.json`은 `{나라코드: 지역 수}`.
- 지역 찾기 색인: `python3 tool/build_search_index.py assets/maps grouped.geojson`
  (`search_korea.json`, `search_world.json`). 묶인 지역의 원래 이름(오사카부 등)은 별칭으로 들어간다. 세계나 해외 지역 자산을 다시 만든 뒤에 꼭 다시 돌린다.

## 해외 세 번째 단계 (v0.9)
- 묶어 둔 17개 나라(일본, 프랑스, 영국, 이탈리아, 스페인 등)는 묶음 안을 원래의 1단계 행정구역으로 한 번 더 나눈다(간사이 → 오사카부 등).
  파이프라인: `prep` → `npx mapshaper grouped.geojson -simplify 10% keep-shapes -o members.geojson`
  → `npx mapshaper members.geojson -dissolve grp copy-fields=gname,adm0 -o simple.geojson`
  → `split simple.geojson ...` → `split3 members.geojson ...` (먼저 단순화한 뒤 합쳐서 두 단계의 경계가 정확히 겹친다)
- 미국(카운티), 캐나다, 호주, 뉴질랜드, 인도네시아, 말레이시아, 독일은 geoBoundaries gbOpen ADM2
  (`media.githubusercontent.com/media/wmgeolab/geoBoundaries/main/releaseData/gbOpen/<A3>/ADM2/geoBoundaries-<A3>-ADM2_simplified.geojson`)
  를 `-simplify 12% keep-shapes`로 줄여 `tool/build_adm2_assets.py`로 넣는다. 이름은 원래 이름(영문), 잘 알려진 곳만 찾기용 한국어 별칭.
  공유 조건이 붙은 나라(대만 CC BY-SA, 튀르키예 ODbL)와 중국(현 단위라 너무 잘다)은 넣지 않았다.
- 파일은 `assets/maps/adm1/<부모 코드>.json`(예: JPN-1.json), 코드는 `<부모 코드>-<번호>`, `index.json`에 부모 코드별 지역 수.

## v0.9: 해외 기본 지역별, 국내 경계 맞추기
- 해외 바탕 지도 `assets/maps/world_regions.json`: 나눈 나라는 지역들로, 안 나눈 나라는 나라 그대로(group = 나라 코드).
  `build_adm1_assets.py merge assets/maps/world.json assets/maps/adm1 assets/maps/world_regions.json`(split, split3, adm2 다음에).
  나라별 파일은 지우고 `adm1/index.json`에는 한 번 더 나뉘는 지역만 남는다. 안 나눈 이웃 나라와 겹치는 부분(모로코 지역과 서사하라 등)은 잘라 낸다.
- 국내 시도, 시군구 경계는 읍면동 경계(emd_8pct.geojson)를 합쳐서 만든다(`sido_from_emd.geojson`, `sgg_from_emd.geojson`).
  세 단계 경계가 정확히 겹친다. 좌표는 소수 2자리.
  `npx mapshaper emd_8pct.geojson -dissolve sgg copy-fields=sggnm,sido,sidonm -o sgg_from_emd.geojson`
  `npx mapshaper emd_8pct.geojson -dissolve sido copy-fields=sidonm -o sido_from_emd.geojson`
  `build_map_asset.py sido_from_emd.geojson assets/maps/korea_sido.json --code sido --name sidonm --digits 2 --source ...`
  `build_map_asset.py sgg_from_emd.geojson assets/maps/korea_sgg.json --code sgg --name sggnm --group sido --digits 2 --source ...`
  그다음 `build_emd_assets.py emd_8pct.geojson sido_from_emd.geojson <목록.txt> assets/maps`, `build_search_index.py`.

## v0.11: 해외 경계 맞추기
- 나라 모양도 지역 경계에서 만든다: `npx mapshaper members.geojson -dissolve adm0 -o countries.geojson` 후
  world_kor_4pct.geojson의 나라 모양을 바꿔 `data/boundaries/world_from_adm1.geojson`(없는 3곳은 원래 모양).
  world.json, split, split3, adm2는 모두 이 파일을 좌표 틀로 쓴다.
- 2단계(geoBoundaries)는 `build_adm2_assets.py simple.geojson ...`: 바깥 지역 밖은 잘라 내고 빈 곳은 가까운 안쪽 지역에 붙여
  세 단계 경계가 정확히 겹친다.

## v0.14: 일본 시정촌, 해외 이름 한국어
- 일본은 도도부현 안을 시정촌(정령시는 하나로)까지 한 번 더 나눈다. 자료: 国土数値情報 行政区域(국토교통성, 공공데이터 이용규약, 출처 표시)
  의 smartnews-smri/japan-topography `N03-21_210101_designated_city.json`(1% 간소화). 읽기(가나)는 code4fukui/localgovjp,
  한글은 `tool/kana_to_hangul.py`(일본어 표기법, 장음 생략), 끝은 시/구/정/촌.
  `npx mapshaper jp_named.geojson -simplify 25% keep-shapes -o s_JPN.geojson precision=0.0001` 뒤
  `build_adm2_assets.py jp_parents.geojson world_from_adm1.geojson assets/maps/adm1 "JPN=s_JPN.geojson:..."`
  (jp_parents는 members.geojson의 JPN 지역, grp 키 = `<묶음>|<a1>`, 묶이지 않은 홋카이도, 오키나와는 묶음 키).
  Natural Earth 도도부현 모양에 없는 작은 섬 시정촌 46곳(오가사와라 등)은 빠진다.
- 미국, 호주, 캐나다, 뉴질랜드, 인도네시아, 말레이시아, 독일과 몇 나라 2단계의 영문 이름은 `tool/build_name_ko.py`로 한국어로 바꿨다
  (`name_ko_manual.json` 손 번역 → CMU 발음 사전/철자 규칙 자동 → `name_ko.json`, 원래 이름은 `name_orig.json`에 남겨 찾기 별칭).
  지도 자산을 다시 만들면 `build_name_ko.py apply`와 `build_search_index.py`를 다시 돌린다.

## v0.15: 단계별 탭, 아시아 나라와 독일 한 단계 더
- 국내 탭은 시군구 / 읍면동 / 리, 해외 탭은 나라 / 지역 / 세부(기본 지역). 지역 탭에서 잘게 보일 곳은 `assets/maps/adm1/grouped.json`
  (안쪽 파일이 Natural Earth인 1단계 코드, 자산을 바꾸면 다시 만든다).
- geoBoundaries gbOpen: 중국 ADM2(현급, PDDL), 베트남 ADM2, 태국 ADM2, 라오스 ADM2, 몽골 ADM2(OCHA, CC BY 3.0 IGO),
  필리핀 ADM3(시정, CC BY 3.0 IGO), 캄보디아 ADM2(CC BY 4.0), 독일 ADM3(군, BKG Datenlizenz DE 2.0).
  공유 조건이 붙은 중국 ADM3, 캐나다 ADM3, 인도(ODbL)는 넣지 않는다.
  `npx mapshaper X.geojson -simplify 6~20% keep-shapes -o s_X.geojson precision=0.0001` 뒤
  `build_adm2_assets.py parents15.geojson world_from_adm1.geojson assets/maps/adm1 "CHN=s_CHN.geojson:출처" ...`.
  부모는 members.geojson의 해당 나라 지역(묶인 나라는 `<묶음>|<a1>` 키), 독일은 행정관구가 있는 주는 행정관구
  (`_fit(주, 행정관구)`로 다시 맞춘 것), 없는 주는 주. 같은 부모 안 같은 이름의 작은 조각(20% 미만)은 큰 쪽에 합친다.
- 이름: 병음, 태국어, 캄보디아어, 라오어, 몽골어는 `tool/translit_asia.py`, 베트남어, 독일어, 필리핀(스페인어식)은 hangulize
  (`HANGULIZE_BIN`: 줄마다 `언어<TAB>낱말`을 받아 `hangulize.Hangulize`로 답하는 작은 Go 프로그램).

- 나라와 몇몇 지역 이름은 `name_fix.json`(코드 → 한국에서 흔히 쓰는 이름: 대만, 중국, 북한, 호주, 튀르키예 등)을
  `build_name_ko.py apply` 마지막에 덮어쓴다. world.json도 이 단계에서 고친다.

## v0.18: 소속 바로잡기(감사 결과 대조)
- 일본: `tool/fix_jpn_assignment.py jp_parents.geojson s_JPN.geojson world_from_adm1.geojson`. 시정촌 소속을 원자료 코드(N03_007 앞 두 자리)로 정하고
  도도부현, 지방 모양은 시정촌의 합으로 다시 만든다(오사카부 43, 도쿄도 62, 오키나와 41곳, 빠졌던 작은 섬 포함).
- 그 밖의 나라: `tool/move_regions.py`(방콕 3구, 캄보디아 트봉크뭄주, 라오스 사이솜분주, 인도네시아 북칼리만탄주, 필리핀 네그로스섬 지역).
  자산을 처음부터 다시 만들면 두 스크립트를 다시 돌린다.
- 코드가 바뀐 곳은 `data/boundaries/code_moves.json`(옛 → 새)과 `assets/maps/code_moves.json`. 앱이 켜질 때 저장된 기록, 색, 사진을 새 코드로 옮긴다.
- 남은 것: 대만 롄장현(마쭈), 인도네시아 파푸아 분할, 베트남 2025년 개편, 오사카시 24개 구, 타이베이시 12개 구.

## v0.19: 2022~2025년 바뀐 행정구역 (2026-12-20 확인)
- 원자료 새 판 확인: 국내 vuski/admdongkor는 ver20261001이 최신(이미 반영). Natural Earth는 v5.1.2 이후 새 판 없음.
  geoBoundaries VNM, IDN, NOR, PHL, KAZ, ETH도 2023년 빌드 그대로라 바뀐 구역이 없다.
- `tool/update_2025.py <geoBoundaries-VNM-ADM1_simplified.geojson>`(move_regions.py 다음에 한 번):
  베트남 34개 성급 단위(2025-07-01, 결의 202/2025/QH15, 옛 현은 세부로 남김, 지방 묶음 없앰),
  인도네시아 파푸아 분할(2022, 남파푸아, 중앙파푸아, 파푸아 고원, 서남파푸아),
  노르웨이 주(2024, 인란데트, 아그데르, 베스틀란, 트뢰넬라그 합침), 필리핀 마긴다나오 분할(2022, 북/남마긴다나오).
  그 뒤 같은 새 성 안에 이름이 겹친 현(짜우타인 5곳)은 '짜우타인 (롱안)'처럼 옛 성 이름을 붙였고,
  새 성의 name_orig에 합쳐진 옛 성 이름(한국어, 베트남어)을 넣어 옛 이름으로도 찾게 했다.
- 찾기 별칭은 `build_search_index.py`의 CODE_ALIASES(북경, 東京, Taipei 등)에 더한다.
- 아직 못 한 것: 카자흐스탄 2022년 새 주 3곳, 에티오피아 새 주(공개 경계 자료가 옛 구역이거나 ODbL), 대만 롄장현(모양 자료 없음),
  베트남 2025년 새 사(社) 단위(공개 자료 없음).

## 단계별 경계 맞추기 (v0.25)
- `python3 tool/reconcile_world.py`: 해외 자산을 고친 뒤 마지막에 돌린다. 나라 모양을 지역 합으로 맞추고(일본),
  안쪽 지역을 바깥 지역에 다시 맞춘다(밖으로 나간 부분 자르기, 국경을 따라 엉뚱한 지역에 붙은 얇은 띠 떼기,
  빈 곳은 가장 가까운 안쪽 지역에 나눠 붙이기). 코드와 이름은 그대로라 기록과 찾기 색인은 그대로 쓴다. 10분쯤 걸린다.
- `python3 tool/simplify_world.py` (v0.26): 맞추기 뒤 바깥의 고운 해안선이 안쪽마다 복사되어 늘어난 점을 줄인다
  (같은 파일의 지역은 맞닿은 선을 함께 줄여 틈이 생기지 않음, 오차 0.002). 그다음 reconcile_world.py를 한 번 더 돌린다.
- `python3 tool/add_dokdo.py` (v0.27): admdongkor 경계에 빠진 독도(동도, 서도)를 울릉읍, 울릉군, 경상북도에 고리로 더한다.
  국내 자산을 다시 만든 뒤 꼭 돌린다(지도 틀 오른쪽 바깥에 그려지고 앱이 지역 범위까지 밀 수 있게 한다).
