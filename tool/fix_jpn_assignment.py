"""일본 시정촌을 원자료의 도도부현 코드로 다시 나누고, 도도부현과 지방 모양을 시정촌을 합쳐 다시 만든다.

사용: fix_jpn_assignment.py jp_parents.geojson s_JPN.geojson data/boundaries/world_from_adm1.geojson

v0.14는 시정촌의 대표점이 Natural Earth 도도부현 모양 안에 드는지로 소속을 정해, 경계 근처 시정촌이
이웃 부현에 들어가고(히라카타시가 교토부 등), 모양 밖의 작은 섬(오가사와라 등)은 빠졌다.
여기서는 소속을 원자료 코드(N03_007 앞 두 자리)로 정하고, 바깥 모양을 시정촌의 합으로 바꿔 선이 정확히 겹치게 한다.

- 그대로인 시정촌은 코드(adm1_ids.json의 '<부현 코드>|<이름>')를 유지한다.
- 소속이 바뀐 시정촌은 새 부현에서 새 번호를 받고, 옛 코드 → 새 코드를 data/boundaries/code_moves.json에 남긴다.
  앱은 assets/maps/code_moves.json을 읽어 저장된 기록과 사진을 새 코드로 옮긴다. 옛 번호는 다시 쓰지 않는다.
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
from build_map_asset import label_point, ring_area  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), '..')
OUT = os.path.join(ROOT, 'assets/maps/adm1')
WR = os.path.join(ROOT, 'assets/maps/world_regions.json')
MOVES = os.path.join(ROOT, 'data/boundaries/code_moves.json')
MOVES_ASSET = os.path.join(ROOT, 'assets/maps/code_moves.json')


def load(p):
    return json.load(open(p, encoding='utf-8'))


def save(obj, p):
    json.dump(obj, open(p, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))


def next_code(ids, parent):
    n = 0
    for v in ids.values():
        if v.startswith(parent + '-') and '-' not in v[len(parent) + 1:]:
            n = max(n, int(v[len(parent) + 1:]))
    return n + 1


def main():
    parents_path, kids_path, world = sys.argv[1:4]
    minx, miny, s, W, H = world_frame(world)

    def T(lon, lat):
        x, y = proj_world(lon, lat)
        return (round((x - minx) * s, 3), round((y - miny) * s, 3))

    def region_shape(geom):
        polys = _polys(mapping(geom), T)
        biggest = max(polys, key=lambda poly: ring_area(poly[0]))
        (lx, ly), room = label_point(biggest)
        return {'label': [round(lx, 3), round(ly, 3)], 'room': round(room, 4),
                'rings': [[v for q in ring for v in q] for poly in polys for ring in poly]}

    ids = load(IDS)
    index = load(os.path.join(OUT, 'index.json'))
    ps = []
    for f in load(parents_path)['features']:
        code = ids.get(f['properties']['grp'])
        if code and f['geometry']:
            ps.append((code, shape(f['geometry']).buffer(0)))
    tree = STRtree([g for _, g in ps])
    kids = [(f['properties'], shape(f['geometry']).buffer(0)) for f in load(kids_path)['features'] if f['geometry']]

    # 1) 예전 방식(대표점)으로 정했던 소속과 키를 그대로 다시 구한다(옛 코드를 찾으려고).
    old_parent = []
    votes = collections.defaultdict(collections.Counter)
    seen_old = collections.Counter()
    old_key = []
    for props, g in kids:
        pt = g.representative_point()
        hits = [i for i in tree.query(pt) if ps[i][1].contains(pt)]
        i = hits[0] if hits else int(tree.nearest(pt))
        if not hits and ps[i][1].distance(pt) > 0.3:
            i = None
        old_parent.append(None if i is None else ps[i][0])
        if i is None:
            old_key.append(None)
            continue
        votes[ps[i][0]][props['code'][:2]] += 1
        k = f"{ps[i][0]}|{props['shapeName']}"
        seen_old[k] += 1
        old_key.append(k if seen_old[k] == 1 else f'{k}|{seen_old[k]}')

    # 2) 부현 코드(앞 두 자리) → 앱의 부현 코드: 대부분의 시정촌이 들어간 곳
    pref2code = {}
    for code, c in votes.items():
        pref = c.most_common(1)[0][0]
        assert pref not in pref2code, (pref, code, pref2code.get(pref))
        pref2code[pref] = code
    assert len(pref2code) == 47, len(pref2code)

    # 3) 원자료 코드로 다시 나눈다. 같은 이름의 작은 조각은 큰 쪽에 합친다(build_adm2_assets와 같은 규칙).
    groups = collections.defaultdict(list)  # 부현 코드 -> [(name, key, geom, old_code)]
    seen = collections.Counter()
    for n, (props, g) in enumerate(kids):
        pc = pref2code[props['code'][:2]]
        k = f"{pc}|{props['shapeName']}"
        seen[k] += 1
        if seen[k] > 1:
            k += f'|{seen[k]}'
        groups[pc].append((props['shapeName'], k, g, ids.get(old_key[n]) if old_key[n] else None))
    moves = {}
    by = collections.defaultdict(list)
    shapes = {}
    for pc, items in groups.items():
        byname = collections.defaultdict(list)
        for it in items:
            byname[it[0]].append(it)
        merged = []
        for name, its in byname.items():
            its.sort(key=lambda t: t[2].area, reverse=True)
            big = its[0][2].area
            small = [t for t in its[1:] if t[2].area < big * 0.2]
            geom = unary_union([its[0][2]] + [t[2] for t in small]) if small else its[0][2]
            merged.append((name, its[0][1], geom, [its[0][3]] + [t[3] for t in small]))
            merged += [(t[0], t[1], t[2], [t[3]]) for t in its[1:] if t[2].area >= big * 0.2]
        for name, key, geom, olds in merged:
            if key not in ids:
                ids[key] = f'{pc}-{next_code(ids, pc)}'
            for o in olds:
                if o and o != ids[key]:
                    moves[o] = ids[key]
            polys = _polys(mapping(geom), T)
            if polys:
                by[pc].append((name, polys, key))
        shapes[pc] = unary_union([g for _, _, g, _ in merged]).buffer(0)

    for pc in by:
        src = load(os.path.join(OUT, f'{pc}.json'))['source'] if os.path.exists(os.path.join(OUT, f'{pc}.json')) else ''
        write_children({pc: by[pc]}, ids, OUT, index, W, H, src)

    # 4) 부현 모양(지방 파일 또는 world_regions)과 지방 모양을 시정촌의 합으로 바꾼다.
    wr = load(WR)
    group_parts = collections.defaultdict(list)
    for pc, geom in shapes.items():
        parts = pc.split('-')
        if len(parts) == 3:
            gfile = os.path.join(OUT, f'{parts[0]}-{parts[1]}.json')
            d = load(gfile)
            for r in d['regions']:
                if r['code'] == pc:
                    r.update(region_shape(geom))
            save(d, gfile)
            group_parts[f'{parts[0]}-{parts[1]}'].append(geom)
        else:
            group_parts[pc].append(geom)
    for r in wr['regions']:
        if r['code'] in group_parts:
            r.update(region_shape(unary_union(group_parts[r['code']]).buffer(0)))
    save(wr, WR)

    json.dump(index, open(os.path.join(OUT, 'index.json'), 'w'), separators=(',', ':'))
    json.dump(dict(sorted(ids.items())), open(IDS, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    allm = load(MOVES) if os.path.exists(MOVES) else {}
    allm.update(moves)
    json.dump(dict(sorted(allm.items())), open(MOVES, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    save(allm, MOVES_ASSET)
    print('moved', len(moves), {pc: len(v) for pc, v in sorted(by.items()) if pc in ('JPN-1-5', 'JPN-2-4', 'JPN-6')})


if __name__ == '__main__':
    main()
