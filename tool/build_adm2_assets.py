"""나라 안 지역(1단계, 미국 주 등)을 geoBoundaries 2단계 행정구역(카운티 등)으로 한 번 더 나눈다.

사용: build_adm2_assets.py grouped.geojson world_kor_4pct.geojson OUT_DIR A3=simplified.geojson[:출처] ...

- grouped.geojson: build_adm1_assets.py prep 결과(경도·위도). 2단계 지역의 대표점이 어느 1단계 지역에
  드는지 찾는 데 쓴다. 어느 곳에도 들지 않으면(해안 오차) 가장 가까운 지역에 넣는다.
- simplified.geojson: geoBoundaries gbOpen ADM2를 mapshaper로 줄인 것
  (npx mapshaper geoBoundaries-USA-ADM2_simplified.geojson -simplify 12% keep-shapes -o s_USA.geojson precision=0.0001)
- 지역 코드는 '<1단계 코드>-<번호>'이고 data/boundaries/adm1_ids.json에 '<1단계 코드>|<이름>'으로 고정한다.
- 한국어 이름이 없어 원래 이름(영문)을 쓴다. 공유 조건(SA, ODbL)이 붙은 나라는 넣지 않는다.
"""
import collections
import json
import os
import sys

from shapely.geometry import shape
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(__file__))
from build_adm1_assets import IDS, _polys, proj_world, world_frame, write_children  # noqa: E402


def main():
    grouped, world, out_dir = sys.argv[1:4]
    jobs = []
    for arg in sys.argv[4:]:
        a3, rest = arg.split('=', 1)
        path, _, source = rest.partition(':')
        jobs.append((a3, path, source))
    minx, miny, s, W, H = world_frame(world)

    def T(lon, lat):
        x, y = proj_world(lon, lat)
        return (round((x - minx) * s, 3), round((y - miny) * s, 3))

    ids = json.load(open(IDS, encoding='utf-8'))
    index = json.load(open(os.path.join(out_dir, 'index.json')))
    want = {a3 for a3, _, _ in jobs}
    parents = collections.defaultdict(list)  # a3 -> [(code, geom)]
    for f in json.load(open(grouped, encoding='utf-8'))['features']:
        p = f['properties']
        if p['adm0'] not in want or not f['geometry']:
            continue
        code = ids.get(p['grp'])
        if code:
            parents[p['adm0']].append((code, shape(f['geometry']).buffer(0)))
    for a3, path, source in jobs:
        ps = parents[a3]
        tree = STRtree([g for _, g in ps])
        by = collections.defaultdict(list)
        seen = collections.Counter()
        for f in json.load(open(path, encoding='utf-8'))['features']:
            if not f['geometry']:
                continue
            g = shape(f['geometry'])
            pt = g.representative_point()
            hits = [i for i in tree.query(pt) if ps[i][1].contains(pt)]
            if hits:
                i = hits[0]
            else:
                i = int(tree.nearest(pt))
                if ps[i][1].distance(pt) > 0.3:
                    continue  # 1단계 지역이 따로 없는 곳(미국령 괌 등 다른 나라로 그린 곳)
            parent = ps[i][0]
            polys = _polys(f['geometry'], T)
            name = f['properties'].get('shapeName') or ''
            if polys and name:
                key = f'{parent}|{name}'
                seen[key] += 1
                if seen[key] > 1:
                    key += f'|{seen[key]}'
                by[parent].append((name, polys, key))
        before = len(index)
        write_children(by, ids, out_dir, index, W, H, f'geoBoundaries, {source}')
        print(a3, sum(len(v) for v in by.values()), 'regions in', len(index) - before, 'files')
    json.dump(index, open(os.path.join(out_dir, 'index.json'), 'w'), separators=(',', ':'))
    json.dump(dict(sorted(ids.items())), open(IDS, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)


if __name__ == '__main__':
    main()
