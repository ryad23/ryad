"""해외 지도 자산의 단계별 경계가 서로 딱 맞도록 맞춘다(앱 좌표 그대로 고침).

사용: python3 tool/reconcile_world.py [assets/maps]

1. 나라(world.json) 모양이 그 나라 지역들(world_regions.json)을 합친 모양과 다르면 지역을 합친 모양으로 바꾼다.
   (일본은 지역을 더 고운 자료로 다시 만들어, 나라 해안선과 지역 해안선이 어긋나 바다 위에 선이 보였다.)
2. 지역마다 안쪽 지역(adm1/<코드>.json)을 바깥 지역 모양에 맞춰 자른다. 밖으로 나간 부분은 잘라 내고
   남은 빈 곳은 가장 가까운 안쪽 지역에 붙인다. 한 단계 더 나눈 곳(adm1/<코드>-<번호>.json)도 같은 방법으로.
   (바깥 지역을 나중에 고친 뒤 안쪽을 다시 맞추지 않아 국경 근처에 선이 두 겹으로 보였다.)

지역 코드와 이름은 그대로 두므로 저장된 기록은 바뀌지 않는다. 고친 뒤 build_search_index.py는 다시 돌릴 필요 없다
(이름과 코드가 그대로라서). 이름표 자리는 새 모양 밖으로 나간 경우에만 다시 잡는다.
"""
import json
import os
import sys

from shapely import prepare as prep, segmentize, set_precision
from shapely.geometry import MultiPoint, Point, Polygon
from shapely.ops import unary_union, voronoi_diagram
from shapely.strtree import STRtree
from shapely.validation import make_valid

sys.path.insert(0, os.path.dirname(__file__))
from build_map_asset import label_point  # noqa: E402


def _drop_slivers(fitted, parent):
    """다른 지역을 따라 감싸는 얇은 띠(옛 맞추기에서 엉뚱한 지역에 붙은 조각)를 떼어 낸다.
    띠가 제 지역보다 다른 지역과 더 길게 맞닿아 있을 때만 뗀다(좁고 긴 해안 지역은 그대로 둔다)."""
    tree = STRtree([f if not f.is_empty else Point(0, 0) for f in fitted])
    edge = parent.boundary.buffer(0.03)
    prep(edge)
    out = list(fitted)
    for i, f in enumerate(fitted):
        if f.is_empty or f.area <= 0:
            continue
        try:
            out[i] = _unsliver(f, i, fitted, tree, edge)
        except Exception:  # 꼬인 도형은 그대로 둔다
            pass
    return out


def _unsliver(f, i, fitted, tree, edge):
    if True:
        e = min(0.06, (f.area ** 0.5) * 0.12)
        opened = _poly(f.buffer(-e).buffer(e).intersection(f))
        if opened.is_empty:
            return f
        thin = _poly(f.difference(opened))
        if thin.is_empty:
            return f
        others = [fitted[j] for j in tree.query(f.buffer(e)) if j != i and not fitted[j].is_empty]
        if not others:
            return f
        near_other = unary_union(others).buffer(e * 0.2)
        near_own = opened.buffer(e * 0.2)
        keep = f
        for piece in getattr(thin, 'geoms', [thin]):
            if piece.geom_type != 'Polygon' or piece.area <= 0:
                continue
            ring = piece.exterior
            other = ring.intersection(near_other).length
            own = ring.intersection(near_own).length
            if piece.area > f.area * 0.3 or not edge.intersects(piece):
                continue  # 큰 조각이나 바깥 경계에 닿지 않는 조각은 그대로 둔다
            if other > own and other > ring.length * 0.3:
                keep = keep.difference(piece.buffer(1e-6))
        return set_precision(_poly(keep), 1e-4)


def _fit(parent, children):
    """안쪽 지역들이 바깥 지역을 빈틈없이, 넘치지 않게 채우도록 맞춘다.
    밖으로 나간 부분은 잘라 내고, 빈 곳은 점마다 가장 가까운 안쪽 지역에 나눠 붙인다
    (빈 곳 한 덩어리를 통째로 한 지역에 붙이면 국경을 따라 가는 띠가 엉뚱한 지역에 붙어 선이 두 겹으로 보인다)."""
    parent = set_precision(make_valid(parent), 1e-4)
    fitted = [_poly(set_precision(make_valid(c), 1e-4).intersection(parent)) for c in children]
    fitted = _drop_slivers(fitted, parent)
    rest = _poly(parent.difference(unary_union([f for f in fitted if not f.is_empty])))
    if rest.is_empty or rest.area <= parent.area * 1e-7:
        return fitted
    x0, y0, x1, y1 = rest.bounds
    step = max(max(x1 - x0, y1 - y0) / 1500, 1e-3)
    zone = rest.buffer(step * 30)
    pts, labels = [], []
    for i, f in enumerate(fitted):
        if f.is_empty or not f.intersects(zone):
            continue
        b = segmentize(f.boundary, step).intersection(zone)
        for g in getattr(b, 'geoms', [b]):
            for xy in getattr(g, 'coords', []):
                pts.append(xy)
                labels.append(i)
    if not pts:
        return fitted
    cells = voronoi_diagram(MultiPoint(pts), envelope=zone.envelope.buffer(step * 10))
    tree = STRtree([Point(p) for p in pts])
    parts = {}
    for cell in cells.geoms:
        hits = tree.query(cell, predicate='intersects')
        if len(hits) == 0:
            continue
        parts.setdefault(labels[hits[0]], []).append(cell)
    out = []
    for i, f in enumerate(fitted):
        if i in parts:
            add = _poly(set_precision(unary_union([set_precision(make_valid(c), 1e-4) for c in parts[i]]), 1e-4).intersection(rest))
            f = _poly(f.union(add))
        out.append(f)
    return out


def geom(r):
    """앱의 rings(짝홀 규칙)를 도형으로."""
    g = None
    for ring in r['rings']:
        pts = list(zip(ring[0::2], ring[1::2]))
        if len(pts) < 3:
            continue
        p = make_valid(Polygon(pts))
        g = p if g is None else g.symmetric_difference(p)
    return _poly(g)


def _poly(g):
    if g is None or g.is_empty:
        return Polygon()
    if g.geom_type == 'GeometryCollection':
        g = unary_union([x for x in g.geoms if x.geom_type in ('Polygon', 'MultiPolygon')])
    return g


def put(r, g, digits):
    """도형을 앱의 rings로 되돌려 넣는다. 이름표 자리가 밖으로 나갔으면 가장 큰 조각 안으로 옮긴다."""
    g = _poly(g)
    polys = [g] if g.geom_type == 'Polygon' else [p for p in getattr(g, 'geoms', []) if p.geom_type == 'Polygon']
    polys = [p for p in polys if p.area > 0]
    if not polys:
        return False
    rings = []
    for p in polys:
        for ring in [p.exterior, *p.interiors]:
            flat = [round(v, digits) for xy in ring.coords for v in xy]
            if len(flat) >= 6:
                rings.append(flat)
    r['rings'] = rings
    lx, ly = r['label']
    if not g.buffer(1e-6).contains(Point(lx, ly)):
        biggest = max(polys, key=lambda p: p.area)
        (lx, ly), room = label_point([list(biggest.exterior.coords)])
        r['label'] = [round(lx, digits), round(ly, digits)]
        r['room'] = round(room, 4)
    return True


def fit_file(path, parent_geom):
    d = json.load(open(path, encoding='utf-8'))
    kids = [geom(r) for r in d['regions']]
    fitted = _fit(parent_geom, kids)
    changed = 0
    for r, old, new in zip(d['regions'], kids, fitted):
        if new is None or new.is_empty:
            continue
        if old.symmetric_difference(new).area > 1e-9:
            if put(r, new, 3):
                changed += 1
    json.dump(d, open(path, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    return d, changed


def main():
    base = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), '..', 'assets', 'maps')
    world_p = os.path.join(base, 'world.json')
    regions_p = os.path.join(base, 'world_regions.json')
    world = json.load(open(world_p, encoding='utf-8'))
    regions = json.load(open(regions_p, encoding='utf-8'))

    by = {}
    for r in regions['regions']:
        by.setdefault(r['group'], []).append(geom(r))
    for c in world['regions']:
        if c['code'] not in by:
            continue
        u = unary_union(by[c['code']])
        old = geom(c)
        if u.symmetric_difference(old).area > max(old.area, 1e-9) * 1e-4:
            put(c, u, 3)
            print('나라 모양을 지역 합으로', c['code'], c['name'])
    json.dump(world, open(world_p, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))

    adm = os.path.join(base, 'adm1')
    total = 0
    for r in regions['regions']:
        p = os.path.join(adm, r['code'] + '.json')
        if not os.path.exists(p):
            continue
        d, n = fit_file(p, geom(r))
        total += n
        for kid in d['regions']:
            p2 = os.path.join(adm, kid['code'] + '.json')
            if os.path.exists(p2):
                _, n2 = fit_file(p2, geom(kid))
                total += n2
    print('안쪽 지역 고침', total)


if __name__ == '__main__':
    main()
