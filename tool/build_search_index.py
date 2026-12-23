"""지역 찾기용 이름 색인을 만든다. 앱 자산(assets/maps)을 읽어 같은 폴더에 쓴다.

사용: build_search_index.py [assets/maps] [grouped.geojson]

grouped.geojson(build_adm1_assets.py prep 결과)을 주면, 묶인 지역의 원래 이름(오사카부, 교토부 등)을
그 묶음(간사이)의 별칭으로 넣어 도시나 현 이름으로도 찾게 한다.

- 시군구 이름의 '용인시처인구'처럼 붙은 일반구 이름은 '용인시 처인구'로 띄운다(코드는 그대로).
- search_korea.json: [[코드, 이름, 상위 경로], ...] 시도, 시군구, 읍면동, 리
- search_world.json: [[코드, 이름, 상위, 별칭], ...] 나라와 지역, 나라 안 지역, 그 안 지역(현, 카운티 등)
"""
import json
import os
import re
import sys

# 예전 이름이나 다른 표기로도 찾게 한다(지도에는 한국에서 흔히 쓰는 이름을 쓴다).
ALIASES = {'TWN': '대만 타이완 중화민국', 'CHN': '중국 중화인민공화국', 'USA': '미국 미합중국', 'GBR': '영국 잉글랜드',
           'PRK': '북한 조선민주주의인민공화국', 'CZE': '체코 체코공화국', 'VAT': '바티칸 교황청', 'NLD': '네덜란드 홀란드',
           'AUS': '호주 오스트레일리아', 'TUR': '튀르키예 터키', 'MMR': '미얀마 버마', 'SWZ': '에스와티니 스와질란드',
           'MKD': '북마케도니아 마케도니아', 'CIV': '코트디부아르 아이보리코스트'}

# 원래 이름(영문)만 있는 2단계 지역 중 잘 알려진 곳은 한국어로도 찾게 한다. (위 단계 경로, 이름) → 별칭
# 코드별 찾기 별칭(옛 이름, 한자, 영문, 흔한 다른 표기)
CODE_ALIASES = {
    'CHN-8': '북경 北京 北京市 Beijing Peking', 'CHN-8-1': '북경 北京 Beijing Peking',
    'JPN-1-5': '대판 大阪 大阪府 Osaka', 'JPN-1-5-28': '大阪 大阪市 Osaka',
    'JPN-2-4': '동경 東京 東京都 Tokyo', 'TWN-17': '타이페이 台北 臺北 Taipei',
    'THA-6-6': '끄룽텝 Bangkok', 'JPN-1-1': '경도 京都 京都府 Kyoto', 'JPN-1-1-6': '京都 京都市 Kyoto', 'CHN-12': '상해 上海 Shanghai',
    'HKG': '香港 Hong Kong', 'MAC': '澳門 Macau Macao', 'SGP': 'Singapore 싱가폴',
    'VNM-41': '사이공 Saigon', 'VNM-15': 'Hanoi', 'VNM-35': '호이안 Hoi An', 'VNM-38': '나트랑 냐짱 Nha Trang',
}

ALIASES3 = {
    ('미국 캘리포니아', 'Los Angeles'): '로스앤젤레스 LA 엘에이 할리우드',
    ('미국 캘리포니아', 'San Francisco'): '샌프란시스코',
    ('미국 캘리포니아', 'San Diego'): '샌디에이고',
    ('미국 캘리포니아', 'Orange'): '오렌지카운티 애너하임 디즈니랜드',
    ('미국 네바다', 'Clark'): '라스베이거스',
    ('미국 뉴욕', 'New York'): '뉴욕시 맨해튼',
    ('미국 뉴욕', 'Kings'): '브루클린',
    ('미국 일리노이', 'Cook'): '시카고',
    ('미국 워싱턴', 'King'): '시애틀',
    ('미국 플로리다', 'Miami-Dade'): '마이애미',
    ('미국 플로리다', 'Orange'): '올랜도',
    ('미국 하와이', 'Honolulu'): '호놀룰루 오아후 와이키키',
    ('미국 하와이', 'Maui'): '마우이',
    ('미국 하와이', 'Hawaii'): '하와이섬 빅아일랜드',
    ('캐나다 온타리오', 'Toronto'): '토론토',
    ('호주 뉴사우스웨일스', 'Sydney'): '시드니',
    ('호주 빅토리아', 'Melbourne'): '멜버른',
    ('호주 퀸즐랜드', 'Brisbane'): '브리즈번',
    ('호주 퀸즐랜드', 'Gold Coast'): '골드코스트',
    ('호주 퀸즐랜드', 'Cairns'): '케언스',
    ('뉴질랜드 오타고 지방', 'Queenstown-Lakes District'): '퀸스타운',
    ('뉴질랜드 캔터베리 지방', 'Christchurch City'): '크라이스트처치',
    ('인도네시아 발리', 'Badung'): '쿠타 스미냑 누사두아',
    ('인도네시아 발리', 'Gianyar'): '우붓',
    ('인도네시아 발리', 'Kota Denpasar'): '덴파사르',
    ('말레이시아 사바', 'Kota Kinabalu'): '코타키나발루',
}


def load(p):
    return json.load(open(p, encoding='utf-8'))


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else 'assets/maps'
    sgg_path = os.path.join(root, 'korea_sgg.json')
    sgg = load(sgg_path)
    for r in sgg['regions']:
        r['name'] = re.sub(r'^(\S+시)(\S+구)$', r'\1 \2', r['name'])
    json.dump(sgg, open(sgg_path, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))

    sido = {r['code']: r['name'] for r in load(os.path.join(root, 'korea_sido.json'))['regions']}
    sggn = {r['code']: r['name'] for r in sgg['regions']}
    out = [[c, n, ''] for c, n in sido.items()]
    out += [[c, n, sido.get(c[:2], '')] for c, n in sggn.items()]
    emdn = {}
    for f in sorted(os.listdir(os.path.join(root, 'emd'))):
        if f == 'index.json':
            continue
        code = f[:-5]
        for r in load(os.path.join(root, 'emd', f))['regions']:
            emdn[r['code']] = r['name']
            out.append([r['code'], r['name'], f"{sido.get(code[:2], '')} {sggn.get(code, '')}".strip()])
    ri = load(os.path.join(root, 'ri.json'))
    for s, emds in ri.items():
        for emd, lst in emds.items():
            for code, name in lst:
                out.append([code, name, f"{sido.get(s[:2], '')} {sggn.get(s, '')} {emdn.get(emd, '')}".strip()])
    json.dump(out, open(os.path.join(root, 'search_korea.json'), 'w', encoding='utf-8'),
              ensure_ascii=False, separators=(',', ':'))

    world = {r['code']: r['name'] for r in load(os.path.join(root, 'world.json'))['regions']}
    wout = [[c, n, '', ALIASES.get(c, '')] for c, n in world.items()]
    members = {}
    if len(sys.argv) > 2:
        ids = load('data/boundaries/adm1_ids.json')
        for f in load(sys.argv[2])['features']:
            q = f['properties']
            code = ids.get(q['grp'])
            m = q.get('member') or ''
            if code and m and m != q['gname'] and not m.startswith(q['adm0']):
                members.setdefault(code, []).append(m)
    orig_path = 'data/boundaries/name_orig.json'
    orig = load(orig_path) if os.path.exists(orig_path) else {}
    names = dict(world)
    for r in load(os.path.join(root, 'world_regions.json'))['regions']:
        if '-' not in r['code']:
            continue  # 나누지 않은 나라는 위에서 넣었다
        names[r['code']] = r['name']
        wout.append([r['code'], r['name'], world.get(r['group'], r['group']),
                     ' '.join(sorted(set(members.get(r['code'], [])))) + (' ' + orig[r['code']] if r['code'] in orig else '')])
    orig_path = 'data/boundaries/name_orig.json'  # 한국어로 바꾼 이름의 원래 이름(영문)도 찾게 한다
    orig = load(orig_path) if os.path.exists(orig_path) else {}
    index = load(os.path.join(root, 'adm1', 'index.json'))
    for parent in sorted(index):
        up = ' '.join(names.get('-'.join(parent.split('-')[:i]), '') for i in range(1, parent.count('-') + 2))
        for r in load(os.path.join(root, 'adm1', f'{parent}.json'))['regions']:
            names[r['code']] = r['name']
            alias = ' '.join(sorted(set(members.get(r['code'], []))))
            en = orig.get(r['code'], '')
            alias = (alias + ' ' + en + ' ' + ALIASES3.get((up.strip(), en or r['name']), '')).strip()
            wout.append([r['code'], r['name'], up.strip(), alias])
    for r in wout:
        extra = CODE_ALIASES.get(r[0])
        if extra:
            r[3] = (r[3] + ' ' + extra).strip()
    json.dump(wout, open(os.path.join(root, 'search_world.json'), 'w', encoding='utf-8'),
              ensure_ascii=False, separators=(',', ':'))
    print(len(out), len(wout))


if __name__ == '__main__':
    main()
