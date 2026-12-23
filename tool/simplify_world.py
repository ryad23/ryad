"""해외 지도 자산의 점 수를 줄인다(경계를 서로 맞춘 채로).

사용: python3 tool/simplify_world.py [assets/maps] [허용 오차, 기본 0.002]

reconcile_world.py로 안쪽 지역을 바깥 모양에 맞추면 바깥의 고운 해안선이 안쪽 지역마다 그대로 복사되어 점이 크게
늘어난다(v0.25에서 60만 개 → 130만 개). 같은 파일 안의 지역들은 서로 맞닿은 선을 함께 줄이므로(coverage_simplify)
지역 사이에 틈이나 겹침이 생기지 않는다. 오차 0.002는 지도 너비 1000 기준이라 아주 크게 확대해야 겨우 보인다.
같은 자리를 오가는 점(뾰족한 가시)과 넓이 없는 고리도 이때 없어진다.

순서: simplify_world.py → reconcile_world.py → simplify_world.py --inner.
줄인 뒤에는 단계 사이(나라와 지역, 지역과 안쪽 지역)가 오차만큼 어긋날 수 있으므로 꼭 reconcile_world.py를 다시 돌린다.
"""
import glob
import json
import os
import sys

from shapely import coverage_simplify, set_precision
from shapely.validation import make_valid

sys.path.insert(0, os.path.dirname(__file__))
from reconcile_world import geom, put  # noqa: E402


def count(d):
    return sum(len(x) // 2 for r in d['regions'] for x in r['rings'])


def simplify_regions(regions, tol, boundary=True):
    gs = [set_precision(make_valid(geom(r)), 1e-4) for r in regions]
    idx = [i for i, g in enumerate(gs) if not g.is_empty]
    try:
        out = coverage_simplify([gs[i] for i in idx], tol, simplify_boundary=boundary)
    except Exception:
        return 0
    n = 0
    for i, g in zip(idx, out):
        g = make_valid(g)
        if g.is_empty or g.area < gs[i].area * 0.5:
            continue  # 너무 작은 섬 지역이 사라지면 그대로 둔다
        if put(regions[i], g, 3):
            n += 1
    return n


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    base = args[0] if args else os.path.join(os.path.dirname(__file__), '..', 'assets', 'maps')
    tol = float(args[1]) if len(args) > 1 else 0.002
    # --inner: 바깥 테두리는 그대로 두고 지역 사이 선만 줄인다(reconcile 뒤 빈 곳 메우며 늘어난 점 정리용).
    boundary = '--inner' not in sys.argv
    before = after = 0
    p = os.path.join(base, 'world_regions.json')
    d = json.load(open(p, encoding='utf-8'))
    before += count(d)
    by = {}
    for r in d['regions']:
        by.setdefault(r['group'], []).append(r)
    for rs in by.values():
        if boundary:  # --inner일 때 지역 단계는 안쪽 파일의 바깥 테두리라 건드리지 않는다
            simplify_regions(rs, tol, boundary)
    after += count(d)
    json.dump(d, open(p, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    for p in sorted(glob.glob(os.path.join(base, 'adm1', '*.json'))):
        name = os.path.basename(p)
        if name in ('index.json', 'grouped.json'):
            continue
        d = json.load(open(p, encoding='utf-8'))
        if not isinstance(d, dict) or 'regions' not in d:
            continue
        before += count(d)
        if not boundary and any(os.path.exists(os.path.join(base, 'adm1', r['code'] + '.json')) for r in d['regions']):
            continue  # 더 안쪽 파일이 있는 단계도 그대로(안쪽 파일 테두리와 어긋나지 않게)
        simplify_regions(d['regions'], tol, boundary)
        after += count(d)
        json.dump(d, open(p, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print('점 수', before, '→', after)


if __name__ == '__main__':
    main()
