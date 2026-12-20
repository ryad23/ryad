"""읍·면·동(행정동) 경계를 시·군·구별 앱 자산으로 나누고, 리 목록 색인을 만든다.

사용:
  build_emd_assets.py EMD.geojson SIDO.geojson LIST.txt OUT_DIR

- EMD.geojson : vuski/admdongkor 행정동 경계(단순화본). 속성 adm_cd2, adm_nm, sgg.
- SIDO.geojson: 좌표 틀(korea_sido.json과 같은 위치·축척)을 맞추는 데 쓴다.
- LIST.txt    : 법정동코드 목록 (`코드 | 구분 | 이름 | 전체주소`).
- 결과:
  OUT_DIR/emd/<sgg>.json  지역 코드는 "H"+행정동코드(10자리), group 은 sgg.
  OUT_DIR/emd/index.json  {sgg: 읍면동 수}
  OUT_DIR/ri.json         {sgg: {읍면 행정동코드: [["L"+리 코드, 리 이름], ...]}}
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from build_map_asset import label_point, proj_korea, ring_area  # noqa: E402


def frame_of(path):
    d = json.load(open(path, encoding='utf-8'))
    pts = []
    for f in d['features']:
        g = f['geometry']
        polys = g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]
        for poly in polys:
            for ring in poly:
                pts += [proj_korea(lon, lat) for lon, lat in ring]
    minx = min(p[0] for p in pts)
    miny = min(p[1] for p in pts)
    W = max(p[0] for p in pts) - minx
    H = max(p[1] for p in pts) - miny
    s = 1000 / max(W, H)
    return minx, miny, s, round(W * s, 1), round(H * s, 1)


def main():
    emd_path, sido_path, list_path, out_dir = sys.argv[1:5]
    minx, miny, s, W, H = frame_of(sido_path)

    def T(lon, lat):
        x, y = proj_korea(lon, lat)
        return (round((x - minx) * s, 2), round((y - miny) * s, 2))

    by_sgg = {}
    emd_names = {}  # (sgg, 이름) -> 행정동코드  (읍·면 이어 붙이기용)
    d = json.load(open(emd_path, encoding='utf-8'))
    for f in d['features']:
        p = f['properties']
        sgg = p['sgg']
        name = p['adm_nm'].split(' ')[-1]
        code = 'H' + p['adm_cd2']
        g = f['geometry']
        polys = g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]
        polys = [[[T(lon, lat) for lon, lat in ring] for ring in poly] for poly in polys]
        biggest = max(polys, key=lambda poly: ring_area(poly[0]))
        (lx, ly), room = label_point(biggest)
        by_sgg.setdefault(sgg, []).append({
            'code': code, 'name': name, 'group': sgg,
            'label': [round(lx, 2), round(ly, 2)], 'room': round(room, 3),
            'rings': [[v for q in ring for v in q] for poly in polys for ring in poly],
        })
        emd_names[(sgg, name)] = code

    os.makedirs(os.path.join(out_dir, 'emd'), exist_ok=True)
    for sgg, regions in by_sgg.items():
        regions.sort(key=lambda r: r['code'])
        json.dump({'source': '통계청 SGIS(공공누리 제1유형), vuski/admdongkor ver20261001 (CC BY 4.0) 가공',
                   'width': W, 'height': H, 'regions': regions},
                  open(os.path.join(out_dir, 'emd', f'{sgg}.json'), 'w', encoding='utf-8'),
                  ensure_ascii=False, separators=(',', ':'))
    # 앱이 확대할 때 읍면동을 보여 줄 수 있는 시군구와 그 읍면동 수.
    json.dump({k: len(v) for k, v in sorted(by_sgg.items())}, open(os.path.join(out_dir, 'emd', 'index.json'), 'w'),
              separators=(',', ':'))

    # 리 색인: 법정 읍·면과 같은 이름의 행정 읍·면에 붙인다.
    rows = {}
    for line in open(list_path, encoding='utf-8'):
        parts = [x.strip() for x in line.split('|')]
        if len(parts) < 4 or not parts[0].isdigit() or len(parts[0]) != 10:
            continue
        rows[parts[0]] = (parts[1], parts[2])
    ri = {}
    miss_emd = set()
    n_ri = 0
    for code, (kind, name) in sorted(rows.items()):
        if kind != '리':
            continue
        parent = code[:8] + '00'
        pk, pname = rows.get(parent, ('', ''))
        sgg = code[:5]
        h = emd_names.get((sgg, pname))
        if h is None:
            miss_emd.add((sgg, pname))
            continue
        ri.setdefault(sgg, {}).setdefault(h, []).append(['L' + code, name])
        n_ri += 1
    json.dump(ri, open(os.path.join(out_dir, 'ri.json'), 'w', encoding='utf-8'),
              ensure_ascii=False, separators=(',', ':'))
    print('sgg files', len(by_sgg), 'emd', sum(len(v) for v in by_sgg.values()), 'ri', n_ri,
          'unmatched 읍면', len(miss_emd), sorted(miss_emd)[:15])


if __name__ == '__main__':
    main()
