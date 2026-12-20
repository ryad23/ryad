"""지역 찾기용 이름 색인을 만든다. 앱 자산(assets/maps)을 읽어 같은 폴더에 쓴다.

사용: build_search_index.py [assets/maps] [grouped.geojson]

grouped.geojson(build_adm1_assets.py prep 결과)을 주면, 묶인 지역의 원래 이름(오사카부, 교토부 등)을
그 묶음(간사이)의 별칭으로 넣어 도시나 현 이름으로도 찾게 한다.

- 시군구 이름의 '용인시처인구'처럼 붙은 일반구 이름은 '용인시 처인구'로 띄운다(코드는 그대로).
- search_korea.json: [[코드, 이름, 상위 경로], ...] 시도, 시군구, 읍면동, 리
- search_world.json: [[코드, 이름, 상위, 별칭], ...] 나라와 지역, 나라 안 지역
"""
import json
import os
import re
import sys

ALIASES = {'TWN': '대만 타이완', 'CHN': '중국', 'USA': '미국', 'GBR': '영국 잉글랜드', 'PRK': '북한',
           'CZE': '체코', 'VAT': '바티칸', 'NLD': '네덜란드 홀란드'}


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
    index = load(os.path.join(root, 'adm1', 'index.json'))
    for a3 in index:
        for r in load(os.path.join(root, 'adm1', f'{a3}.json'))['regions']:
            wout.append([r['code'], r['name'], world.get(a3, a3), ' '.join(sorted(set(members.get(r['code'], []))))])
    json.dump(wout, open(os.path.join(root, 'search_world.json'), 'w', encoding='utf-8'),
              ensure_ascii=False, separators=(',', ':'))
    print(len(out), len(wout))


if __name__ == '__main__':
    main()
