"""나라 안 지역(1단계, 미국 주 등)을 geoBoundaries 2단계 행정구역(카운티 등)으로 한 번 더 나눈다.

사용: build_adm2_assets.py grouped.geojson world_kor_4pct.geojson OUT_DIR A3=simplified.geojson[:출처] ...

- simple.geojson: 앱의 1단계 지역 경계(mapshaper로 묶은 결과, 경도·위도). 2단계 지역의 대표점이 어느
  1단계 지역에 드는지 찾고, 2단계 지역들이 그 경계를 빈틈없이 채우도록 잘라 맞추는 데 쓴다.
- simplified.geojson: geoBoundaries gbOpen ADM2를 mapshaper로 줄인 것
  (npx mapshaper geoBoundaries-USA-ADM2_simplified.geojson -simplify 12% keep-shapes -o s_USA.geojson precision=0.0001)
- 지역 코드는 '<1단계 코드>-<번호>'이고 data/boundaries/adm1_ids.json에 '<1단계 코드>|<이름>'으로 고정한다.
- 한국어 이름이 없어 원래 이름(영문)을 쓴다. 공유 조건(SA, ODbL)이 붙은 나라는 넣지 않는다.
"""
import collections
import json
import os
import sys

from shapely.geometry import mapping, shape
from shapely.ops import unary_union
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(__file__))
from build_adm1_assets import IDS, _polys, proj_world, world_frame, write_children  # noqa: E402


def _fit(parent, children):
    """안쪽 지역들이 바깥 지역을 빈틈없이, 넘치지 않게 채우도록 맞춘다.
    바깥 지역 밖으로 나간 부분은 잘라 내고, 남은 빈 곳은 가장 가까운 안쪽 지역에 붙인다.
    (자료 출처가 달라 생기는 해안선 어긋남을 없앤다.)"""
    fitted = [c.intersection(parent) for c in children]
    rest = parent.difference(unary_union([f for f in fitted if not f.is_empty]))
    pieces = [rest] if rest.geom_type == 'Polygon' else list(getattr(rest, 'geoms', []))
    extra = collections.defaultdict(list)
    for piece in pieces:
        if piece.is_empty or piece.geom_type != 'Polygon' or piece.area <= 0:
            continue
        best = min(range(len(fitted)), key=lambda j: fitted[j].distance(piece) if not fitted[j].is_empty else 1e9)
        extra[best].append(piece)
    out = []
    for j, f in enumerate(fitted):
        g = unary_union([f, *extra[j]]) if extra[j] else f
        if not g.is_empty and g.geom_type == 'GeometryCollection':
            g = unary_union([p for p in g.geoms if p.geom_type in ('Polygon', 'MultiPolygon')])
        out.append(g.buffer(0) if not g.is_empty else None)
    return out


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
        kids = collections.defaultdict(list)  # parent index -> [(name, key, geom)]
        seen = collections.Counter()
        for f in json.load(open(path, encoding='utf-8'))['features']:
            if not f['geometry']:
                continue
            g = shape(f['geometry']).buffer(0)
            pt = g.representative_point()
            hits = [i for i in tree.query(pt) if ps[i][1].contains(pt)]
            if hits:
                i = hits[0]
            else:
                i = int(tree.nearest(pt))
                if ps[i][1].distance(pt) > 0.3:
                    continue  # 1단계 지역이 따로 없는 곳(미국령 괌 등 다른 나라로 그린 곳)
            name = f['properties'].get('shapeName') or ''
            if not name:
                continue
            key = f'{ps[i][0]}|{name}'
            seen[key] += 1
            if seen[key] > 1:
                key += f'|{seen[key]}'
            kids[i].append((name, key, g))
        by = collections.defaultdict(list)
        for i in list(kids):
            # 같은 이름의 작은 조각(섬, 떨어진 땅)은 큰 쪽에 합친다. 크기가 비슷하면 다른 곳(중국의 웨이현 셋 등)
            items = kids[i]
            byname = collections.defaultdict(list)
            for it in items:
                byname[it[0]].append(it)
            merged = []
            for name, its in byname.items():
                its.sort(key=lambda t: t[2].area, reverse=True)
                big = its[0][2].area
                main = [its[0][2]] + [g for _, _, g in its[1:] if g.area < big * 0.2]
                merged.append((name, its[0][1], unary_union(main) if len(main) > 1 else main[0]))
                merged += [t for t in its[1:] if t[2].area >= big * 0.2]
            kids[i] = merged
        for i, items in kids.items():
            if len(items) < 2:
                continue  # 안쪽이 하나뿐이면(베를린 등) 나눌 것이 없다
            parent, P = ps[i]
            fitted = _fit(P, [g for _, _, g in items])
            for (name, key, _), g in zip(items, fitted):
                if g is None or g.is_empty:
                    continue
                polys = _polys(mapping(g), T)
                if polys:
                    by[parent].append((name, polys, key))
        before = len(index)
        write_children(by, ids, out_dir, index, W, H, f'geoBoundaries, {source}')
        print(a3, sum(len(v) for v in by.values()), 'regions in', len(index) - before, 'files')
    json.dump(index, open(os.path.join(out_dir, 'index.json'), 'w'), separators=(',', ':'))
    json.dump(dict(sorted(ids.items())), open(IDS, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)


if __name__ == '__main__':
    main()
