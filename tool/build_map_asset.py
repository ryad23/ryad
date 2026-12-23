"""GeoJSON(WGS84) -> 앱용 압축 지도 JSON.

사용:
  build_map_asset.py IN.geojson OUT.json --code PROP --name PROP [--group PROP]
                     [--proj korea|world] [--source "출처 문구"] [--drop CODE,...]

출력 형식:
  {source, width, height,
   regions: [{code, name, group?, label:[x,y], room, rings:[[x0,y0,x1,y1,...], ...]}]}
좌표는 긴 변이 1000 단위가 되도록 맞추고 소수 1자리로 반올림한다.
label 은 가장 큰 조각 안에서 경계와 가장 먼 점(라벨 위치), room 은 그 점에서 경계까지 거리다.
"""
import argparse
import json
import math

A1, A2, A3, A4 = 1.340264, -0.081106, 0.000893, 0.003796


def proj_korea(lon, lat):
    # 위도 36도 기준 등장방형: 한반도 크기에서는 왜곡이 작다.
    return lon * math.cos(math.radians(36.0)), -lat


def proj_miller(lon, lat):
    # Miller 원통도법: 지도 앱(메르카토르)에 익숙한 모양에 가깝고 극지방이 덜 부푼다.
    phi = math.radians(max(-85.0, min(85.0, lat)))
    y = 1.25 * math.log(math.tan(math.pi / 4 + 0.4 * phi))
    return lon, -math.degrees(y)


def proj_world(lon, lat):
    # Equal Earth: 면적 비율이 맞고 모양도 자연스러운 세계지도 투영.
    lam, phi = math.radians(lon), math.radians(lat)
    th = math.asin(math.sqrt(3) / 2 * math.sin(phi))
    t2 = th * th
    t6 = t2 * t2 * t2
    x = 2 * math.sqrt(3) * lam * math.cos(th) / (3 * (9 * A4 * t6 * t2 + 7 * A3 * t6 + 3 * A2 * t2 + A1))
    y = th * (A1 + A2 * t2 + t6 * (A3 + A4 * t2))
    return math.degrees(x), -math.degrees(y)


def ring_area(r):
    a = 0.0
    for i in range(len(r)):
        x1, y1 = r[i - 1]
        x2, y2 = r[i]
        a += x1 * y2 - x2 * y1
    return abs(a) / 2


def inside(p, rings):
    x, y = p
    c = False
    for r in rings:
        for i in range(len(r)):
            x1, y1 = r[i - 1]
            x2, y2 = r[i]
            if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
                c = not c
    return c


def seg_dist(p, a, b):
    px, py = p
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    L = dx * dx + dy * dy
    t = 0 if L == 0 else max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / L))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)


def edge_dist(p, rings):
    return min(seg_dist(p, r[i - 1], r[i]) for r in rings for i in range(len(r)))


def label_point(poly):
    """poly: [outer, holes...]. 격자 탐색 2단계로 경계에서 가장 먼 안쪽 점."""
    outer = poly[0]
    xs = [p[0] for p in outer]
    ys = [p[1] for p in outer]
    best, bd = None, -1
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    for _ in range(2):
        n = 16
        for i in range(n + 1):
            for j in range(n + 1):
                p = (x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * j / n)
                if inside(p, poly):
                    d = edge_dist(p, poly)
                    if d > bd:
                        best, bd = p, d
        if best is None:
            break
        w, h = (x1 - x0) / 8, (y1 - y0) / 8
        x0, x1, y0, y1 = best[0] - w, best[0] + w, best[1] - h, best[1] + h
    if best is None:
        best, bd = (sum(xs) / len(xs), sum(ys) / len(ys)), 0
    return best, bd


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('src')
    ap.add_argument('out')
    ap.add_argument('--code', required=True)
    ap.add_argument('--name', required=True)
    ap.add_argument('--group')
    ap.add_argument('--proj', default='korea', choices=['korea', 'world', 'miller'])
    ap.add_argument('--source', default='')
    ap.add_argument('--drop', default='')
    ap.add_argument('--digits', type=int, default=1, help='좌표 소수 자릿수(작은 섬나라가 점이 되지 않게 세계 지도는 3)')
    a = ap.parse_args()
    proj = {'korea': proj_korea, 'world': proj_world, 'miller': proj_miller}[a.proj]
    drop = set(filter(None, a.drop.split(',')))

    d = json.load(open(a.src, encoding='utf-8'))
    regions = {}
    for f in d['features']:
        p = f['properties']
        code = str(p[a.code])
        if code in drop or code in ('-99', ''):
            continue
        g = f['geometry']
        polys = g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]
        r = regions.setdefault(code, {'code': code, 'name': p[a.name], 'polys': []})
        if a.group:
            r['group'] = str(p[a.group])
        for poly in polys:
            r['polys'].append([[proj(lon, lat) for lon, lat in ring] for ring in poly])

    pts = [q for r in regions.values() for poly in r['polys'] for ring in poly for q in ring]
    minx = min(q[0] for q in pts)
    miny = min(q[1] for q in pts)
    W = max(q[0] for q in pts) - minx
    H = max(q[1] for q in pts) - miny
    s = 1000 / max(W, H)

    def T(q):
        return (round((q[0] - minx) * s, a.digits), round((q[1] - miny) * s, a.digits))

    out = []
    for r in sorted(regions.values(), key=lambda r: r['code']):
        polys = [[[T(q) for q in ring] for ring in poly] for poly in r['polys']]
        biggest = max(polys, key=lambda poly: ring_area(poly[0]))
        (lx, ly), room = label_point(biggest)
        item = {'code': r['code'], 'name': r['name']}
        if 'group' in r:
            item['group'] = r['group']
        item['label'] = [round(lx, 1), round(ly, 1)]
        item['room'] = round(room, 2)
        item['rings'] = [[v for q in ring for v in q] for poly in polys for ring in poly]
        out.append(item)
    json.dump({'source': a.source, 'width': round(W * s, 1), 'height': round(H * s, 1), 'regions': out},
              open(a.out, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print(a.out, len(out), round(W * s), round(H * s))


if __name__ == '__main__':
    main()
