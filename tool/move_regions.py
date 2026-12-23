"""이미 만든 해외 지도 자산에서 지역의 소속을 바로잡는다(공식 자료와 대조한 감사 결과, 2026-12-20).

사용: move_regions.py

Natural Earth 1단계 모양으로 소속을 정해 생긴 오류와, 새로 생긴 주를 고친다. 모양은 자산 좌표 그대로 합친다.
- 옮긴 지역(과 그 안쪽 지역 전부)은 새 부모에서 새 번호를 받고, 옛 코드 → 새 코드를 code_moves.json에 남긴다.
- 부모 모양은 안쪽 지역을 합쳐 다시 만든다(선이 정확히 겹친다).
- 지도 자산을 처음부터 다시 만들면(build_adm2_assets.py) 이 스크립트를 다시 돌린다.
"""
import collections
import json
import os
import sys

from shapely.geometry import Polygon
from shapely.ops import unary_union

sys.path.insert(0, os.path.dirname(__file__))
from build_map_asset import label_point, ring_area  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), '..')
ADM = os.path.join(ROOT, 'assets/maps/adm1')
WR = os.path.join(ROOT, 'assets/maps/world_regions.json')
IDS = os.path.join(ROOT, 'data/boundaries/adm1_ids.json')
MOVES = os.path.join(ROOT, 'data/boundaries/code_moves.json')
MOVES_ASSET = os.path.join(ROOT, 'assets/maps/code_moves.json')

# (새 1단계 지역 이름 또는 None, 새 부모 코드 또는 나라 코드, [옮길 코드])
JOBS = [
    # 방콕 50개 구 중 셋이 사뭇쁘라깐 아래에 있었다(G27, G28)
    (None, 'THA-6-6', ['THA-6-9-2', 'THA-6-9-8', 'THA-6-9-9']),
    # 캄보디아 트봉크뭄주(25번, 2013년 캄퐁참에서 분리, G12)
    ('트봉크뭄', 'KHM', ['KHM-13-4', 'KHM-13-9', 'KHM-13-10', 'KHM-13-11', 'KHM-13-12', 'KHM-13-16', 'KHM-13-17']),
    # 라오스 사이솜분주(2013년, 비엔티안주에서 분리, G14, G15)
    ('사이솜분', 'LAO', ['LAO-5-1', 'LAO-5-4', 'LAO-5-7', 'LAO-5-8', 'LAO-5-12']),
    # 인도네시아 북칼리만탄주(65, 2012년 동칼리만탄에서 분리, G10, G11)
    ('북칼리만탄', 'IDN', ['IDN-8-2', 'IDN-8-6', 'IDN-8-11', 'IDN-8-12', 'IDN-8-15']),
    # 필리핀 네그로스섬 지역(NIR, 공화국법 12000호, G18, G19)
    ('네그로스섬 지역', 'PHL', ['PHL-9-3', 'PHL-9-2', 'PHL-13-1', 'PHL-13-7']),
]
RENAME = {'KHM-13-17': '트봉크뭄'}  # 주와 같은 이름의 군은 같은 표기로


def load(p):
    return json.load(open(p, encoding='utf-8'))


def save(obj, p):
    json.dump(obj, open(p, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))


files = {}


def file_of(code):
    """코드가 들어 있는 자산 파일(1단계는 world_regions, 그 아래는 adm1/<부모>.json)."""
    parent = code.rsplit('-', 1)[0]
    p = WR if '-' not in parent else os.path.join(ADM, f'{parent}.json')
    if p not in files:
        files[p] = load(p)
    return p, files[p]


def child_file(code):
    p = os.path.join(ADM, f'{code}.json')
    if p not in files and os.path.exists(p):
        files[p] = load(p)
    return p if p in files else None


def geom(r):
    """평평한 rings(짝홀 규칙)를 shapely 모양으로."""
    g = None
    for flat in r['rings']:
        pts = list(zip(flat[0::2], flat[1::2]))
        if len(pts) < 3:
            continue
        p = Polygon(pts).buffer(0)
        g = p if g is None else g.symmetric_difference(p)
    return g


def set_geom(r, g):
    g = g.buffer(0)
    polys = [g] if g.geom_type == 'Polygon' else [p for p in g.geoms if p.geom_type == 'Polygon']
    out = []
    for p in polys:
        out.append([[(round(x, 3), round(y, 3)) for x, y in p.exterior.coords]] +
                   [[(round(x, 3), round(y, 3)) for x, y in h.coords] for h in p.interiors])
    biggest = max(out, key=lambda poly: abs(ring_area(poly[0])))
    (lx, ly), room = label_point(biggest)
    r['label'] = [round(lx, 3), round(ly, 3)]
    r['room'] = round(room, 4)
    r['rings'] = [[v for q in ring for v in q] for poly in out for ring in poly]


def next_num(parent, taken):
    n = 0
    for v in taken:
        if v.startswith(parent + '-') and '-' not in v[len(parent) + 1:]:
            n = max(n, int(v[len(parent) + 1:]))
    return n + 1


def main():
    ids = load(IDS)
    index = load(os.path.join(ADM, 'index.json'))
    grouped = set(load(os.path.join(ADM, 'grouped.json')))
    taken = set(ids.values())
    for p in os.listdir(ADM):
        if p.endswith('.json') and p not in ('index.json', 'grouped.json'):
            taken.add(p[:-5])
            for r in load(os.path.join(ADM, p))['regions']:
                taken.add(r['code'])
    for r in load(WR)['regions']:
        taken.add(r['code'])
    moves = {}
    touched = set()

    def recode(old, new):
        """old 아래 파일과 그 안쪽 코드를 모두 new로 바꾼다."""
        p = child_file(old)
        if p is None:
            return
        d = files.pop(p)
        for r in d['regions']:
            oc = r['code']
            nc = new + oc[len(old):]
            moves[oc] = nc
            taken.add(nc)
            r['code'] = nc
            r['group'] = new
            recode(oc, nc)
        np_ = os.path.join(ADM, f'{new}.json')
        files[np_] = d
        os.remove(p)
        index[new] = index.pop(old)
        if old in grouped:
            grouped.discard(old)
            grouped.add(new)

    for name, target, codes in JOBS:
        if name is not None:
            # 새 1단계 지역(나라 바로 아래)
            a3 = target
            target = f'{a3}-{next_num(a3, taken)}'
            taken.add(target)
            _, wr = file_of(target)
            wr['regions'].append({'code': target, 'name': name, 'group': a3, 'label': [0, 0], 'room': 0, 'rings': []})
            src_parent = codes[0].rsplit('-', 1)[0]
            src = load(os.path.join(ADM, f'{src_parent}.json'))['source']
            files[os.path.join(ADM, f'{target}.json')] = {'source': src, 'width': wr['width'], 'height': wr['height'],
                                                          'regions': []}
            index[target] = 0
            if src_parent in grouped:
                grouped.add(target)
        dst_path = child_file(target)
        dst = files[dst_path]
        for code in codes:
            sp, sd = file_of(code)
            r = next(x for x in sd['regions'] if x['code'] == code)
            sd['regions'].remove(r)
            index[code.rsplit('-', 1)[0]] -= 1
            touched.add(code.rsplit('-', 1)[0])
            new = f'{target}-{next_num(target, taken)}'
            taken.add(new)
            moves[code] = new
            ids[f'{target}|{r["name"]}'] = new
            r['code'] = new
            r['group'] = target
            r['name'] = RENAME.get(code, r['name'])
            dst['regions'].append(r)
            index[target] += 1
            recode(code, new)
        touched.add(target)

    # 바뀐 부모 모양을 안쪽 지역의 합으로 다시 만든다(위 단계까지).
    def rebuild(code):
        p = child_file(code)
        if p is None or not files[p]['regions']:
            return
        g = unary_union([geom(r) for r in files[p]['regions'] if r['rings']])
        _, d = file_of(code)
        r = next(x for x in d['regions'] if x['code'] == code)
        set_geom(r, g)
        up = code.rsplit('-', 1)[0]
        if '-' in up:
            rebuild(up)

    for code in sorted(touched, key=lambda c: -c.count('-')):
        rebuild(code)

    for p, d in files.items():
        save(d, p)
    json.dump(index, open(os.path.join(ADM, 'index.json'), 'w'), separators=(',', ':'))
    json.dump(sorted(grouped), open(os.path.join(ADM, 'grouped.json'), 'w'))
    json.dump(dict(sorted(ids.items())), open(IDS, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    allm = load(MOVES) if os.path.exists(MOVES) else {}
    allm.update(moves)
    json.dump(dict(sorted(allm.items())), open(MOVES, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    save(allm, MOVES_ASSET)
    print('moved', len(moves), sorted(touched))


if __name__ == '__main__':
    main()
