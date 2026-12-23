"""해외 나라 안의 큰 지역(1단계 행정구역) 경계를 나라별 앱 자산으로 만든다.

두 단계로 쓴다.

1) prep: Natural Earth admin-1에 묶음 열(grp, gname)을 붙인다.
   build_adm1_assets.py prep ne_10m_admin_1_states_provinces.geojson grouped.geojson

   지역이 너무 잘게 나뉜 나라(40곳 넘음)는 Natural Earth의 region 열로 묶는다.
   미국은 주(州)가 익숙하므로 묶지 않는다. 주요 여행지 나라의 묶음 이름은 한국어로 바꾼다.

2) mapshaper로 묶고 단순화한 뒤 나라별로 나눈다.
   npx mapshaper grouped.geojson -dissolve grp copy-fields=gname,adm0 \
       -simplify 4% keep-shapes -o simple.geojson
   build_adm1_assets.py split simple.geojson world_kor_4pct.geojson OUT_DIR

   world_kor_4pct.geojson은 world.json(Miller 도법, 남극 제외)과 같은 좌표 틀(위치·축척)을 다시 구하는 데 쓴다.
   결과: OUT_DIR/<ADM0_A3>.json (지역 코드 "<ADM0_A3>-<번호>", group은 나라 코드),
         OUT_DIR/index.json (나눠 칠할 수 있는 나라 코드 목록)
"""
import collections
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from build_map_asset import label_point, proj_miller as proj_world, ring_area  # noqa: E402

KO = {
    'JPN': {'Kyushu': '규슈', 'Shikoku': '시코쿠', 'Chugoku': '주고쿠', 'Kinki': '간사이', 'Chubu': '주부',
            'Tohoku': '도호쿠', 'Kanto': '간토', 'Hokkaido': '홋카이도', 'Okinawa': '오키나와'},
    'FRA': {'Guyane française': '프랑스령 기아나', 'Hauts-de-France': '오드프랑스', 'Grand Est': '그랑테스트',
            "Provence-Alpes-Côte-d'Azur": '프로방스알프코트다쥐르', 'Auvergne-Rhône-Alpes': '오베르뉴론알프',
            'Nouvelle-Aquitaine': '누벨아키텐', 'Occitanie': '옥시타니', 'Bourgogne-Franche-Comté': '부르고뉴프랑슈콩테',
            'Pays de la Loire': '페이드라루아르', 'Bretagne': '브르타뉴', 'Normandie': '노르망디',
            'Martinique': '마르티니크', 'Guadeloupe': '과들루프', 'Réunion': '레위니옹', 'Mayotte': '마요트',
            'Corse': '코르시카', 'Centre-Val de Loire': '상트르발드루아르', 'Île-de-France': '일드프랑스'},
    'ITA': {"Valle d'Aosta": '발레다오스타', 'Piemonte': '피에몬테', 'Lombardia': '롬바르디아',
            'Trentino-Alto Adige': '트렌티노알토아디제', 'Liguria': '리구리아', 'Emilia-Romagna': '에밀리아로마냐',
            'Marche': '마르케', 'Veneto': '베네토', 'Friuli-Venezia Giulia': '프리울리베네치아줄리아',
            'Abruzzo': '아브루초', 'Molise': '몰리세', 'Apulia': '풀리아', 'Basilicata': '바실리카타',
            'Calabria': '칼라브리아', 'Campania': '캄파니아', 'Lazio': '라치오', 'Toscana': '토스카나',
            'Sicily': '시칠리아', 'Sardegna': '사르데냐', 'Umbria': '움브리아'},
    'ESP': {'Ceuta': '세우타', 'Melilla': '멜리야', 'Foral de Navarra': '나바라', 'País Vasco': '바스크',
            'Aragón': '아라곤', 'Cataluña': '카탈루냐', 'Extremadura': '에스트레마두라', 'Andalucía': '안달루시아',
            'Galicia': '갈리시아', 'Castilla y León': '카스티야레온', 'Valenciana': '발렌시아', 'Murcia': '무르시아',
            'Asturias': '아스투리아스', 'Cantabria': '칸타브리아', 'Canary Is.': '카나리아 제도',
            'Islas Baleares': '발레아레스 제도', 'La Rioja': '라리오하', 'Castilla-La Mancha': '카스티야라만차',
            'Madrid': '마드리드'},
    'GBR': {'Northern Ireland': '북아일랜드', 'West Wales and the Valleys': '웨일스', 'East Wales': '웨일스',
            'Highlands and Islands': '스코틀랜드', 'North Eastern': '스코틀랜드', 'South Western': '스코틀랜드',
            'Eastern': '스코틀랜드', 'North West': '잉글랜드 북서부', 'West Midlands': '웨스트미들랜즈',
            'South West': '잉글랜드 남서부', 'North East': '잉글랜드 북동부',
            'Yorkshire and the Humber': '요크셔험버', 'East Midlands': '이스트미들랜즈', 'East': '잉글랜드 동부',
            'South East': '잉글랜드 남동부', 'Greater London': '런던'},
    'RUS': {'Siberian': '시베리아', 'Northwestern': '북서부', 'Volga': '볼가', 'Central': '중부',
            'Far Eastern': '극동', 'Urals': '우랄'},
    'THA': {'Northeastern': '동북부', 'Eastern': '동부', 'Southern': '남부', 'Northern': '북부',
            'Western': '서부', 'Central': '중부'},
    'VNM': {'Nam Trung Bộ': '남중부', 'Tây Nguyên': '중부 고원', 'Đông Nam Bộ': '동남부',
            'đồng bằng sông Cửu Long': '메콩강 삼각주', 'Tây Bắc': '서북부', 'Bắc Trung Bộ': '북중부',
            'Đông Bắc': '동북부', 'Ðông B?c': '동북부', 'Đồng Bằng Sông Hồng': '홍강 삼각주'},
    'PHL': {'Autonomous Region in Muslim Mindanao (ARMM)': '방사모로', 'Davao (Region XI)': '다바오',
            'Zamboanga Peninsula (Region IX)': '삼보앙가 반도', 'MIMAROPA (Region IV-B)': '미마로파',
            'Dinagat Islands (Region XIII)': '카라가', 'Northern Mindanao (Region X)': '북민다나오',
            'SOCCSKSARGEN (Region XII)': '소크사르겐', 'Eastern Visayas (Region VIII)': '동비사야',
            'Central Luzon (Region III)': '중부 루손', 'CALABARZON (Region IV-A)': '칼라바르손',
            'Bicol (Region V)': '비콜', 'National Capital Region': '마닐라 수도권', 'Ilocos (Region I)': '일로코스',
            'Cagayan Valley (Region II)': '카가얀밸리', 'Central Visayas (Region VII)': '중부 비사야',
            'Western Visayas (Region VI)': '서비사야', 'Cordillera Administrative Region (CAR)': '코르디예라'},
}

NO_GROUP = {'USA'}

# 세계 지도에서 뺀 나라(남극). world.json을 만들 때의 --drop과 같아야 한다.
DROP = {'ATA'}

# 해외 탭에서 나누지 않는 나라. 대한민국은 국내 탭의 최신 행정구역으로 기록한다.
NO_SPLIT = {'KOR'}

KIND_KO = {'City': '시', 'Municipality': '시', 'Region': '주', 'County': '카운티', 'Department': '주',
           'Captial District': '수도구', 'Capital District': '수도구', 'Province': '주', 'Oblast': '주'}

# 저장 키가 바뀌지 않도록 한 번 정한 지역 코드를 고정해 둔다(grp 키 → 코드).
IDS = os.path.join(os.path.dirname(__file__), '..', 'data', 'boundaries', 'adm1_ids.json')


def prep(src, out):
    d = json.load(open(src, encoding='utf-8'))
    by = collections.defaultdict(list)
    for f in d['features']:
        by[f['properties']['adm0_a3']].append(f)
    feats = []
    for a3, fs in by.items():
        regions = {f['properties']['region'] for f in fs if f['properties']['region']}
        group = len(fs) > 40 and 3 <= len(regions) <= 25 and a3 not in NO_GROUP
        for f in fs:
            p = f['properties']
            if a3 == 'JPN' and not p['region']:
                p['region'] = 'Kyushu'  # 나가사키현, 사가현은 region이 비어 있다
            own = p.get('name_ko') or p.get('name')
            if not own:
                # 이름 없이 'MEX+99?'처럼 임시 코드만 있는 곳은 Natural Earth 설명(minor island)대로 부른다.
                own = '부속 섬' if 'minor island' in (p.get('note') or '') else p['adm1_code']
            if group and p['region']:
                name = KO.get(a3, {}).get(p['region'], p['region'])
                key = name
            else:
                name, key = own, p['adm1_code']
            feats.append({'type': 'Feature', 'geometry': f['geometry'],
                          'properties': {'grp': f'{a3}|{key}', 'gname': name, 'adm0': a3,
                                         'alt': p.get('name_en') or p.get('name') or '', 'kind': p.get('type_en') or '',
                                         'member': own, 'a1': p['adm1_code']}})
    # 한 나라 안에서 이름이 같은 서로 다른 지역은 영문 이름이나 종류를 덧붙여 구별한다(합치지 않는다).
    by_name = collections.defaultdict(set)
    for f in feats:
        q = f['properties']
        by_name[(q['adm0'], q['gname'])].add(q['grp'])
    info = {f['properties']['grp']: f['properties'] for f in feats}
    for (a3, name), grps in by_name.items():
        if len(grps) < 2:
            continue
        alts = [info[g]['alt'] for g in grps]
        use = 'alt' if len(set(alts)) == len(alts) and all(alts) else 'kind'
        labels = [KIND_KO.get(info[g][use], info[g][use]) if use == 'kind' else info[g][use] for g in grps]
        if len(set(labels)) != len(labels) or not all(labels):
            labels = [str(i) for i, g in enumerate(sorted(grps), 1)]
        for g, lab in zip(sorted(grps) if use not in ('alt', 'kind') else grps, labels):
            for f in feats:
                if f['properties']['grp'] == g:
                    f['properties']['gname'] = f'{name} ({lab})'
    json.dump({'type': 'FeatureCollection', 'features': feats}, open(out, 'w', encoding='utf-8'), ensure_ascii=False)
    print(out, len(feats))


def world_frame(path):
    d = json.load(open(path, encoding='utf-8'))
    pts = []
    for f in d['features']:
        if f['properties'].get('ADM0_A3') in DROP:
            continue
        g = f['geometry']
        polys = g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]
        for poly in polys:
            for ring in poly:
                pts += [proj_world(lon, lat) for lon, lat in ring]
    minx = min(p[0] for p in pts)
    miny = min(p[1] for p in pts)
    W = max(p[0] for p in pts) - minx
    H = max(p[1] for p in pts) - miny
    s = 1000 / max(W, H)
    return minx, miny, s, round(W * s, 1), round(H * s, 1)


def split(src, world, out_dir):
    minx, miny, s, W, H = world_frame(world)

    def T(lon, lat):
        x, y = proj_world(lon, lat)
        return (round((x - minx) * s, 3), round((y - miny) * s, 3))

    by = collections.defaultdict(list)
    d = json.load(open(src, encoding='utf-8'))
    for f in d['features']:
        p = f['properties']
        g = f['geometry']
        if not g:
            continue
        polys = g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]
        polys = [[[T(lon, lat) for lon, lat in ring] for ring in poly] for poly in polys]
        polys = [poly for poly in polys if len(poly[0]) >= 4]
        if not polys:
            continue
        by[p['adm0']].append((p['gname'], polys, p['grp']))

    ids = json.load(open(IDS, encoding='utf-8')) if os.path.exists(IDS) else {}
    os.makedirs(out_dir, exist_ok=True)
    index = {}
    for a3, items in sorted(by.items()):
        if len(items) < 2 or a3 in DROP:
            continue  # 지역이 하나뿐이면 나눌 필요가 없다
        items.sort(key=lambda x: x[0])
        used = {int(ids[g].rsplit('-', 1)[1]) for _, _, g in items if g in ids}
        nxt = max(used, default=0)
        for _, _, g in items:
            if g not in ids:  # 새 지역에는 이어지는 번호를 준다
                nxt += 1
                ids[g] = f'{a3}-{nxt}'
        if a3 in NO_SPLIT:
            continue
        regions = []
        for name, polys, g in items:
            biggest = max(polys, key=lambda poly: ring_area(poly[0]))
            (lx, ly), room = label_point(biggest)
            regions.append({
                'code': ids[g], 'name': name, 'group': a3,
                'label': [round(lx, 3), round(ly, 3)], 'room': round(room, 4),
                'rings': [[v for q in ring for v in q] for poly in polys for ring in poly],
            })
        json.dump({'source': 'Natural Earth (퍼블릭 도메인)', 'width': W, 'height': H, 'regions': regions},
                  open(os.path.join(out_dir, f'{a3}.json'), 'w', encoding='utf-8'),
                  ensure_ascii=False, separators=(',', ':'))
        index[a3] = len(regions)
    # 나눠 칠할 수 있는 나라와 그 지역 수.
    json.dump(index, open(os.path.join(out_dir, 'index.json'), 'w'), separators=(',', ':'))
    json.dump(dict(sorted(ids.items())), open(IDS, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print(out_dir, len(index), 'countries')


def _polys(g, T):
    polys = g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]
    polys = [[[T(lon, lat) for lon, lat in ring] for ring in poly] for poly in polys]
    return [poly for poly in polys if len(poly[0]) >= 4]


def write_children(by_parent, ids, out_dir, index, W, H, source):
    """by_parent: {부모 코드: [(이름, polys, 고정 키)]} → OUT_DIR/<부모 코드>.json (코드 '<부모>-<번호>')."""
    for parent, items in sorted(by_parent.items()):
        if len(items) < 2:
            continue
        # 같은 이름은 번호를 붙여 구별한다
        cnt = collections.Counter(n for n, _, _ in items)
        seen = collections.Counter()
        named = []
        for n, polys, key in sorted(items, key=lambda x: (x[0], x[2])):
            if cnt[n] > 1:
                seen[n] += 1
                n = f'{n} ({seen[n]})'
            named.append((n, polys, key))
        used = {int(ids[k].rsplit('-', 1)[1]) for _, _, k in named if k in ids}
        nxt = max(used, default=0)
        for _, _, k in named:
            if k not in ids:
                nxt += 1
                ids[k] = f'{parent}-{nxt}'
        regions = []
        for name, polys, k in named:
            biggest = max(polys, key=lambda poly: ring_area(poly[0]))
            (lx, ly), room = label_point(biggest)
            regions.append({
                'code': ids[k], 'name': name, 'group': parent,
                'label': [round(lx, 3), round(ly, 3)], 'room': round(room, 4),
                'rings': [[v for q in ring for v in q] for poly in polys for ring in poly],
            })
        json.dump({'source': source, 'width': W, 'height': H, 'regions': regions},
                  open(os.path.join(out_dir, f'{parent}.json'), 'w', encoding='utf-8'),
                  ensure_ascii=False, separators=(',', ':'))
        index[parent] = len(regions)


def split3(members, world, out_dir):
    """묶음 지역(일본 간사이 등) 안을 원래의 1단계 행정구역(오사카부 등)으로 한 번 더 나눈다."""
    minx, miny, s, W, H = world_frame(world)

    def T(lon, lat):
        x, y = proj_world(lon, lat)
        return (round((x - minx) * s, 3), round((y - miny) * s, 3))

    ids = json.load(open(IDS, encoding='utf-8'))
    index = json.load(open(os.path.join(out_dir, 'index.json')))
    by = collections.defaultdict(list)
    for f in json.load(open(members, encoding='utf-8'))['features']:
        p = f['properties']
        if not f['geometry'] or p['adm0'] in DROP or p['adm0'] in NO_SPLIT:
            continue
        parent = ids.get(p['grp'])
        if not parent or parent.split('-')[0] not in index:
            continue
        if p['grp'].split('|', 1)[1] == p['a1']:
            continue  # 묶이지 않은 지역은 이미 1단계 그대로다
        polys = _polys(f['geometry'], T)
        if polys:
            by[parent].append((p['member'], polys, f"{p['grp']}|{p['a1']}"))
    write_children(by, ids, out_dir, index, W, H, 'Natural Earth (퍼블릭 도메인)')
    json.dump(index, open(os.path.join(out_dir, 'index.json'), 'w'), separators=(',', ':'))
    json.dump(dict(sorted(ids.items())), open(IDS, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print(out_dir, len(index), 'entries')


def _cut_overlaps(regions):
    """나눈 나라의 지역이 안 나눈 이웃 나라와 겹치면(모로코 지역과 서사하라 등) 겹친 부분을 뺀다.
    세계 지도의 나라 경계를 그대로 따르기 위해서다."""
    from shapely.geometry import Polygon
    from shapely.ops import unary_union
    from shapely.strtree import STRtree

    def geom(r):
        ps = []
        for ring in r['rings']:
            pts = list(zip(ring[0::2], ring[1::2]))
            if len(pts) >= 3:
                ps.append(Polygon(pts).buffer(0))
        return unary_union(ps)

    whole = [r for r in regions if '-' not in r['code']]
    wg = [geom(r) for r in whole]
    tree = STRtree(wg)
    for r in regions:
        if '-' not in r['code']:
            continue
        g = geom(r)
        cut = [wg[i] for i in tree.query(g) if whole[i]['group'] != r['group'] and g.intersection(wg[i]).area > 0.01]
        if not cut:
            continue
        g = g.difference(unary_union(cut))
        polys = [g] if g.geom_type == 'Polygon' else [p for p in getattr(g, 'geoms', []) if p.geom_type == 'Polygon']
        rings = []
        for p in polys:
            for ring in [p.exterior, *p.interiors]:
                rings.append([round(v, 3) for xy in ring.coords for v in xy])
        if rings:
            r['rings'] = rings
            biggest = max(polys, key=lambda p: p.area)
            (lx, ly), room = label_point([list(biggest.exterior.coords)])
            r['label'], r['room'] = [round(lx, 3), round(ly, 3)], round(room, 4)
        print('cut', r['code'], r['name'], 'by', [whole[i]['code'] for i in tree.query(g)])


def merge(world_asset, out_dir, dst):
    """해외 지도 바탕: 나눈 나라는 지역들로, 안 나눈 나라는 나라 그대로 한 파일에 모은다(group = 나라 코드).
    나라별 파일은 지우고, index.json에는 한 번 더 나눌 수 있는 지역만 남긴다."""
    w = json.load(open(world_asset, encoding='utf-8'))
    index = json.load(open(os.path.join(out_dir, 'index.json')))
    regions = []
    for r in w['regions']:
        a3 = r['code']
        path = os.path.join(out_dir, f'{a3}.json')
        if a3 in index and os.path.exists(path):
            regions += json.load(open(path, encoding='utf-8'))['regions']
            os.remove(path)
        else:
            regions.append(dict(r, group=a3))
    _cut_overlaps(regions)
    out = {k: v for k, v in w.items() if k != 'regions'}
    out['source'] = 'Natural Earth (퍼블릭 도메인)'
    out['regions'] = regions
    json.dump(out, open(dst, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    index = {k: v for k, v in index.items() if '-' in k}
    json.dump(index, open(os.path.join(out_dir, 'index.json'), 'w'), separators=(',', ':'))
    print(dst, len(regions), 'regions;', len(index), 'subdividable')


if __name__ == '__main__':
    if sys.argv[1] == 'merge':
        merge(sys.argv[2], sys.argv[3], sys.argv[4])
    elif sys.argv[1] == 'prep':
        prep(sys.argv[2], sys.argv[3])
    elif sys.argv[1] == 'split3':
        split3(sys.argv[2], sys.argv[3], sys.argv[4])
    else:
        split(sys.argv[2], sys.argv[3], sys.argv[4])
