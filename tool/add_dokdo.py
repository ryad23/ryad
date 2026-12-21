"""국내 지도 자산에 독도(동도, 서도)를 넣는다.

사용: python3 tool/add_dokdo.py [assets/maps]

admdongkor 행정동 경계에는 독도가 빠져 있어(울릉읍 안 작은 섬) 지도에서 보이지 않았다. 국내 자산과 같은 좌표 틀
(위도 36도 등장방형, 원자료 sgg_from_emd.geojson 범위로 1000 맞춤)로 두 섬을 작은 다각형으로 그려 울릉읍(행정동),
울릉군(시군구), 경상북도(시도)에 고리로 더한다. 지도 너비(width)는 바꾸지 않는다(독도는 오른쪽 바깥에 그려지고
앱이 지역 경계 전체를 보고 화면을 그만큼 밀 수 있게 한다). 이미 들어가 있으면 다시 넣지 않는다.
"""
import json
import math
import os
import sys

# sgg_from_emd.geojson 전체 범위로 정한 변환(build_map_asset.py와 같은 식)
MINX, MINY, S = 100.81143777549339, -38.61695, 181.6695431010991
C = math.cos(math.radians(36.0))

# (경도, 위도, 반지름 m): 서도, 동도. 넓이는 실제와 비슷하게(서도 약 0.09km², 동도 약 0.07km²).
ISLETS = [(131.8648, 37.2422, 170), (131.8697, 37.2410, 150)]


def ring(lon, lat, r_m, n=10):
    out = []
    dlat = r_m / 111320.0
    for i in range(n + 1):
        a = 2 * math.pi * (i % n) / n
        lo = lon + dlat * math.cos(a) / math.cos(math.radians(lat))
        la = lat + dlat * math.sin(a)
        out += [round((lo * C - MINX) * S, 3), round((-la - MINY) * S, 3)]
    return out


def main():
    base = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), '..', 'assets', 'maps')
    rings = [ring(*x) for x in ISLETS]
    targets = [('korea_sido.json', '47'), ('korea_sgg.json', '47940'), ('emd/47940.json', 'H4794025000')]
    for fn, code in targets:
        p = os.path.join(base, fn)
        d = json.load(open(p, encoding='utf-8'))
        r = next(x for x in d['regions'] if x['code'] == code)
        if any(x[:4] == rings[0][:4] for x in r['rings']):
            continue
        r['rings'] += rings
        json.dump(d, open(p, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
        print('독도 넣음', fn, code)


if __name__ == '__main__':
    main()
