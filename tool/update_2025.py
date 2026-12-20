"""2022~2025년에 바뀐 나라 안 행정구역을 이미 만든 해외 지도 자산에 반영한다(2026-12-20).

사용: update_2025.py <geoBoundaries-VNM-ADM1_simplified.geojson>

원자료(Natural Earth, geoBoundaries)가 아직 옛 구역이라 바뀐 구역을 손으로 맞춘다. 모양은 자산 좌표 그대로 합친다.
- 베트남: 2025-07-01 성급 63곳 → 34곳(국회 결의 202/2025/QH15). 옛 지방 묶음(홍강 삼각주 등)을 없애고
  나라 바로 아래를 새 34개 성, 시로 둔다. 안쪽(세부)은 옛 현급 단위를 그대로 새 성 아래로 옮긴다.
  현이 어느 옛 성에 있었는지는 geoBoundaries VNM ADM1(퍼블릭 도메인) 모양으로 정한다(Natural Earth 묶음에 잘못 들어간 곳이 있다).
- 인도네시아: 2022년 파푸아 분할(남파푸아, 중앙파푸아, 파푸아 고원, 서남파푸아).
- 노르웨이: 2024-01-01 기준 주(fylke). 2020년에 합쳐진 뒤 그대로인 인란데트, 아그데르, 베스틀란, 트뢰넬라그를 합친다
  (Natural Earth는 2019년 이전 19개 주이고, 2024년에 다시 나뉜 비켄 등은 옛 주와 같다).
- 필리핀: 2022년 마긴다나오주 분할(공화국법 11550호, 북마긴다나오 12개 정).
옮긴 코드는 code_moves.json(옛 → 새)에 남아 앱이 켜질 때 기록을 옮긴다. move_regions.py 다음에 한 번만 돌린다.
"""
import collections
import json
import os
import sys

from shapely.geometry import Point, shape
from shapely.ops import unary_union

sys.path.insert(0, os.path.dirname(__file__))
import move_regions as mr  # noqa: E402
from build_adm1_assets import proj_world, world_frame  # noqa: E402

ADM, WR, IDS = mr.ADM, mr.WR, mr.IDS
ORIG = os.path.join(mr.ROOT, 'data/boundaries/name_orig.json')
WORLD_SRC = os.path.join(mr.ROOT, 'data/boundaries/world_from_adm1.geojson')

# 새 34개 성급 단위: (한국어 이름, 영문 이름, [합쳐진 옛 성(geoBoundaries 이름)])
VNM = [
    ('하노이', 'Ha Noi', ['Hà Nội']),
    ('후에', 'Hue', ['Thừa Thiên Huế']),
    ('라이쩌우성', 'Lai Chau', ['Lai Châu']),
    ('디엔비엔성', 'Dien Bien', ['Điện Biên']),
    ('선라성', 'Son La', ['Sơn La']),
    ('랑선성', 'Lang Son', ['Lạng Sơn']),
    ('꽝닌성', 'Quang Ninh', ['Quảng Ninh']),
    ('타인호아성', 'Thanh Hoa', ['Thanh Hóa']),
    ('응에안성', 'Nghe An', ['Nghệ An']),
    ('하띤성', 'Ha Tinh', ['Hà Tĩnh']),
    ('까오방성', 'Cao Bang', ['Cao Bằng']),
    ('뚜옌꽝성', 'Tuyen Quang', ['Tuyên Quang', 'Hà Giang']),
    ('라오까이성', 'Lao Cai', ['Lào Cai', 'Yên Bái']),
    ('타이응우옌성', 'Thai Nguyen', ['Thái Nguyên', 'Bắc Kạn']),
    ('푸토성', 'Phu Tho', ['Phú Thọ', 'Vĩnh Phúc', 'Hòa Bình']),
    ('박닌성', 'Bac Ninh', ['Bắc Ninh', 'Bắc Giang']),
    ('흥옌성', 'Hung Yen', ['Hưng Yên', 'Thái Bình']),
    ('하이퐁', 'Hai Phong', ['Hải Phòng', 'Hải Dương']),
    ('닌빈성', 'Ninh Binh', ['Ninh Bình', 'Hà Nam', 'Nam Định']),
    ('꽝찌성', 'Quang Tri', ['Quảng Trị', 'Quảng Bình']),
    ('다낭', 'Da Nang', ['Đà Nẵng', 'Quảng Nam']),
    ('꽝응아이성', 'Quang Ngai', ['Quảng Ngãi', 'Kon Tum']),
    ('잘라이성', 'Gia Lai', ['Gia Lai', 'Bình Định']),
    ('카인호아성', 'Khanh Hoa', ['Khánh Hòa', 'Ninh Thuận']),
    ('럼동성', 'Lam Dong', ['Lâm Đồng', 'Đắk Nông', 'Bình Thuận']),
    ('닥락성', 'Dak Lak', ['Đắk Lắk', 'Phú Yên']),
    ('호찌민시', 'Ho Chi Minh', ['Ho Chi Minh', 'Bình Dương', 'Bà Rịa–Vũng Tàu', 'Côn Đảo']),
    ('동나이성', 'Dong Nai', ['Đồng Nai', 'Bình Phước']),
    ('떠이닌성', 'Tay Ninh', ['Tây Ninh', 'Long An']),
    ('껀터시', 'Can Tho', ['Cần Thơ', 'Sóc Trăng', 'Hậu Giang']),
    ('빈롱성', 'Vinh Long', ['Vĩnh Long', 'Bến Tre', 'Trà Vinh']),
    ('동탑성', 'Dong Thap', ['Đồng Tháp', 'Tiền Giang']),
    ('까마우성', 'Ca Mau', ['Cà Mau', 'Bạc Liêu']),
    ('안장성', 'An Giang', ['An Giang', 'Kiên Giang']),
]

# 새 지역으로 옮길 안쪽 지역(이름 또는 None, 부모 또는 나라 코드, [옮길 코드], 영문 이름)
SPLITS = [
    ('남파푸아', 'IDN', ['IDN-33-1', 'IDN-33-3', 'IDN-33-15', 'IDN-33-16'], 'Papua Selatan'),
    ('중앙파푸아', 'IDN', ['IDN-33-4', 'IDN-33-5', 'IDN-33-6', 'IDN-33-17', 'IDN-33-18', 'IDN-33-20', 'IDN-33-22',
                      'IDN-33-23'], 'Papua Tengah'),
    ('파푸아 고원', 'IDN', ['IDN-33-8', 'IDN-33-12', 'IDN-33-14', 'IDN-33-19', 'IDN-33-21', 'IDN-33-26', 'IDN-33-28',
                       'IDN-33-29'], 'Papua Pegunungan'),
    ('서남파푸아', 'IDN', ['IDN-24-3', 'IDN-24-6', 'IDN-24-8', 'IDN-24-9', 'IDN-24-10', 'IDN-24-11'], 'Papua Barat Daya'),
    ('북마긴다나오', 'PHL-5', ['PHL-5-2-2', 'PHL-5-2-3', 'PHL-5-2-7', 'PHL-5-2-9', 'PHL-5-2-16', 'PHL-5-2-18',
                          'PHL-5-2-19', 'PHL-5-2-23', 'PHL-5-2-28', 'PHL-5-2-29', 'PHL-5-2-32', 'PHL-5-2-33'],
     'Maguindanao del Norte'),
]
RENAME = {'PHL-5-2': ('남마긴다나오', 'Maguindanao del Sur')}

# 합칠 1단계 지역(안쪽 지역이 없는 나라): (새 이름, 영문, [옛 코드])
MERGES = [
    ('인란데트', 'Innlandet', ['NOR-20', 'NOR-15']),
    ('아그데르', 'Agder', ['NOR-5', 'NOR-13']),
    ('베스틀란', 'Vestland', ['NOR-21', 'NOR-9']),
    ('트뢰넬라그', 'Trondelag', ['NOR-1', 'NOR-10']),
]


def main():
    gb_path = sys.argv[1]
    files = mr.files
    ids = mr.load(IDS)
    orig = mr.load(ORIG)
    index = mr.load(os.path.join(ADM, 'index.json'))
    grouped = set(mr.load(os.path.join(ADM, 'grouped.json')))
    taken = set(ids.values())
    for p in os.listdir(ADM):
        if p.endswith('.json') and p not in ('index.json', 'grouped.json'):
            taken.add(p[:-5])
            for r in mr.load(os.path.join(ADM, p))['regions']:
                taken.add(r['code'])
    _, wr = mr.file_of('XXX-1')
    for r in wr['regions']:
        taken.add(r['code'])
    moves = {}
    touched = set()

    def new_code(parent):
        c = f'{parent}-{mr.next_num(parent, taken)}'
        taken.add(c)
        return c

    def file_for_children(code, src):
        p = os.path.join(ADM, f'{code}.json')
        files[p] = {'source': src, 'width': wr['width'], 'height': wr['height'], 'regions': []}
        index[code] = 0
        return files[p]

    def recode(old, new):
        """old 아래 파일과 그 안쪽 코드를 모두 new로 바꾼다."""
        p = mr.child_file(old)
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
        files[os.path.join(ADM, f'{new}.json')] = d
        os.remove(p)
        index[new] = index.pop(old)
        if old in grouped:
            grouped.discard(old)
            grouped.add(new)

    def move(r, target, dst):
        """지역 r(과 그 안쪽)을 target 아래 새 번호로 옮긴다."""
        old = r['code']
        new = new_code(target)
        moves[old] = new
        ids[f'{target}|{r["name"]}'] = new
        r['code'] = new
        r['group'] = target
        dst['regions'].append(r)
        index[target] = index.get(target, 0) + 1
        recode(old, new)
        return new

    def drop(code):
        """빈 지역을 지운다(파일, 색인, 묶음 목록까지)."""
        _, d = mr.file_of(code)
        d['regions'] = [x for x in d['regions'] if x['code'] != code]
        p = os.path.join(ADM, f'{code}.json')
        files.pop(p, None)
        if os.path.exists(p):
            os.remove(p)
        index.pop(code, None)
        grouped.discard(code)
        up = code.rsplit('-', 1)[0]
        if up in index:
            index[up] -= 1

    # 1) 베트남
    minx, miny, s, _, _ = world_frame(WORLD_SRC)

    def T(lon, lat):
        x, y = proj_world(lon, lat)
        return ((x - minx) * s, (y - miny) * s)

    def tr(g):
        from shapely.ops import transform
        return transform(lambda xs, ys, z=None: tuple(zip(*[T(x, y) for x, y in zip(xs, ys)])), g)

    old_prov = {}
    for f in mr.load(gb_path)['features']:
        old_prov[f['properties']['shapeName'].strip()] = tr(shape(f['geometry'])).buffer(0)
    to_new = {o: i for i, (_, _, olds) in enumerate(VNM) for o in olds}
    assert set(old_prov) == set(to_new), set(old_prov) ^ set(to_new)
    top = [r for r in wr['regions'] if r['group'] == 'VNM']
    leaves = []  # (현 지역, 그 지역이 들어 있던 성급 코드들)
    for r in top:
        p = mr.child_file(r['code'])
        for k in files[p]['regions']:
            kp = mr.child_file(k['code'])
            if kp is None:  # 나라 바로 아래 성(껀터시 등) → 안쪽이 현
                leaves.append((k, [r['code']]))
            else:
                for d in files[kp]['regions']:
                    leaves.append((d, [k['code'], r['code']]))
    src = files[mr.child_file(leaves[0][1][0])]['source']
    new_codes = []
    dsts = []
    for name, en, olds in VNM:
        c = new_code('VNM')
        new_codes.append(c)
        wr['regions'].append({'code': c, 'name': name, 'group': 'VNM', 'label': [0, 0], 'room': 0, 'rings': []})
        dsts.append(file_for_children(c, src))
        orig[c] = ' '.join([en] + [o for o in olds if o != en])
        touched.add(c)
    votes = collections.defaultdict(collections.Counter)
    none = 0
    for d, ups in leaves:
        g = mr.geom(d)
        best, area = None, 0
        for o, pg in old_prov.items():
            a = g.intersection(pg).area if g.intersects(pg) else 0
            if a > area:
                best, area = o, a
        if best is None:
            none += 1
            pt = Point(d['label'])
            best = min(old_prov, key=lambda o: old_prov[o].distance(pt))
        i = to_new[best]
        votes[ups[0]][i] += g.area
        move(d, new_codes[i], dsts[i])
    by_name = {name: new_codes[i] for i, (name, _, _) in enumerate(VNM)}
    old_names = {k['code']: k['name'] for k, _ in leaves}
    for r in top:
        old_names[r['code']] = r['name']
        p = mr.child_file(r['code'])
        if p:
            for k in files[p]['regions']:
                old_names.setdefault(k['code'], k['name'])
    for d, ups in leaves:
        u = ups[0]  # 옛 성 코드 → 같은 이름의 새 성, 없으면 현이 가장 많이 간 새 성
        moves.setdefault(u, by_name.get(old_names.get(u)) or new_codes[votes[u].most_common(1)[0][0]])
    for r in top:
        p = mr.child_file(r['code'])
        if p:
            for k in list(files[p]['regions']):
                if mr.child_file(k['code']):
                    drop(k['code'])
        if r['code'] not in moves:
            moves[r['code']] = 'VNM'  # 옛 지방 묶음은 나라로
        drop(r['code'])

    # 2) 안쪽 지역 옮겨 새 지역 만들기
    for name, parent, codes, en in SPLITS:
        target = new_code(parent)
        _, pd = mr.file_of(target)
        a3 = parent.split('-')[0]
        pd['regions'].append({'code': target, 'name': name, 'group': parent, 'label': [0, 0], 'room': 0, 'rings': []})
        if '-' in parent:
            index[parent] += 1
        dst = file_for_children(target, files[mr.child_file(codes[0].rsplit('-', 1)[0])]['source'])
        if codes[0].rsplit('-', 1)[0] in grouped:
            grouped.add(target)
        orig[target] = en
        for code in codes:
            _, sd = mr.file_of(code)
            r = next(x for x in sd['regions'] if x['code'] == code)
            sd['regions'].remove(r)
            up = code.rsplit('-', 1)[0]
            index[up] -= 1
            touched.add(up)
            move(r, target, dst)
        touched.add(target)
        assert a3
    for code, (name, en) in RENAME.items():
        _, d = mr.file_of(code)
        next(x for x in d['regions'] if x['code'] == code)['name'] = name
        orig[code] = en

    # 3) 1단계 지역 합치기
    for name, en, codes in MERGES:
        a3 = codes[0].split('-')[0]
        target = new_code(a3)
        olds = [x for x in wr['regions'] if x['code'] in codes]
        r = {'code': target, 'name': name, 'group': a3, 'label': [0, 0], 'room': 0, 'rings': []}
        mr.set_geom(r, unary_union([mr.geom(x) for x in olds]))
        wr['regions'] = [x for x in wr['regions'] if x['code'] not in codes] + [r]
        for c in codes:
            moves[c] = target
        orig[target] = en

    # 원래 이름도 새 코드로
    for o, n in moves.items():
        if o in orig and n not in orig:
            orig[n] = orig[o]

    def rebuild(code):
        p = mr.child_file(code)
        if p is None or not files[p]['regions']:
            return
        g = unary_union([mr.geom(r) for r in files[p]['regions'] if r['rings']])
        _, d = mr.file_of(code)
        r = next(x for x in d['regions'] if x['code'] == code)
        mr.set_geom(r, g)
        up = code.rsplit('-', 1)[0]
        if '-' in up:
            rebuild(up)

    for code in sorted(touched, key=lambda c: -c.count('-')):
        rebuild(code)

    for p, d in files.items():
        mr.save(d, p)
    index = {k: v for k, v in index.items() if v > 0}
    json.dump(index, open(os.path.join(ADM, 'index.json'), 'w'), separators=(',', ':'))
    json.dump(sorted(grouped), open(os.path.join(ADM, 'grouped.json'), 'w'))
    json.dump(dict(sorted(ids.items())), open(IDS, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    json.dump(dict(sorted(orig.items())), open(ORIG, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    allm = mr.load(mr.MOVES) if os.path.exists(mr.MOVES) else {}
    # 이미 옮긴 기록이 또 옮겨지면 끝까지 따라간다
    for k, v in list(allm.items()):
        while v in moves:
            v = moves[v]
        allm[k] = v
    allm.update(moves)
    json.dump(dict(sorted(allm.items())), open(mr.MOVES, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    mr.save(allm, mr.MOVES_ASSET)
    print('moved', len(moves), 'VNM', len(new_codes), 'leaves', len(leaves), 'no overlap', none)
    for i, c in enumerate(new_codes):
        print(c, VNM[i][0], index.get(c))


if __name__ == '__main__':
    main()
