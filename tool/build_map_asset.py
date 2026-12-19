"""GeoJSON(WGS84) -> 앱용 압축 지도 JSON.
사용: build_asset.py in.geojson out.json CODE_PROP NAME_PROP "출처문구"
좌표: 위도 36도 기준 등장방형 투영, 긴 변 1000 단위, 소수 1자리."""
import json, math, sys
src, out, cp, np_, source = sys.argv[1:6]
d = json.load(open(src))
k = math.cos(math.radians(36.0))
regions = {}; xs=[]; ys=[]
for f in d['features']:
    code, name = str(f['properties'][cp]), f['properties'][np_]
    g = f['geometry']
    polys = g['coordinates'] if g['type']=='MultiPolygon' else [g['coordinates']]
    r = regions.setdefault(code, {'code':code,'name':name,'rings':[]})
    for poly in polys:
        for ring in poly:
            pts = [(lon*k, -lat) for lon,lat in ring]
            r['rings'].append(pts); xs += [p[0] for p in pts]; ys += [p[1] for p in pts]
minx,miny = min(xs),min(ys); W=max(xs)-minx; H=max(ys)-miny; s=1000/max(W,H)
for r in regions.values():
    r['rings'] = [[v for p in ring for v in (round((p[0]-minx)*s,1), round((p[1]-miny)*s,1))] for ring in r['rings']]
json.dump({'source':source,'width':round(W*s,1),'height':round(H*s,1),
           'regions':sorted(regions.values(), key=lambda r:r['code'])}, open(out,'w'), ensure_ascii=False, separators=(',',':'))
print(len(regions), round(W*s), round(H*s))
