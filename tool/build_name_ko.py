"""해외 지역의 영문 이름을 한국어로 바꾼다.

1) 사전 만들기(발음 도구가 필요): python3 tool/build_name_ko.py build
   - data/boundaries/name_ko_manual.json(손으로 정한 이름)을 먼저 쓰고, 나머지는 tool/translit_ko.py로 옮긴다.
   - 영어는 CMU 발음 사전(pip install cmudict, 없는 말은 g2p_en), 인도네시아어, 말레이어, 호주 원주민어는 철자 규칙.
   - 중국어(병음), 태국어, 캄보디아어, 라오어, 몽골어는 tool/translit_asia.py.
   - 베트남어, 독일어, 필리핀(스페인어식 철자)은 hangulize(github.com/hangulize/hangulize, 외래어 표기법 규칙)를 쓴다.
     줄마다 '언어<TAB>낱말'을 읽어 한 줄씩 답하는 작은 프로그램을 HANGULIZE_BIN에 둔다(README 참고).
   - 결과: data/boundaries/name_ko.json ({나라 코드: {원래 이름: 한국어}})
2) 자산에 넣기: python3 tool/build_name_ko.py apply
   - assets/maps/adm1/*.json, assets/maps/world_regions.json의 이름을 바꾼다(코드는 그대로라 기록은 유지).
   - 한 파일 안에서 이름이 겹치면 미국은 작은 쪽(독립시)에 '시'를, 그 밖은 번호를 붙인다.
   그다음 tool/build_search_index.py로 찾기 색인을 다시 만든다(원래 영문 이름은 별칭으로 남는다).
"""
import glob
import json
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(__file__), '..')
ADM = os.path.join(ROOT, 'assets/maps/adm1')
REGIONS = os.path.join(ROOT, 'assets/maps/world_regions.json')
MANUAL = os.path.join(ROOT, 'data/boundaries/name_ko_manual.json')
OUT = os.path.join(ROOT, 'data/boundaries/name_ko.json')
WORLD = os.path.join(ROOT, 'assets/maps/world.json')
FIX = os.path.join(ROOT, 'data/boundaries/name_fix.json')  # 코드 → 한국에서 흔히 쓰는 이름(대만, 중국, 북한 등). 맨 마지막에 덮어쓴다
ORIG = os.path.join(ROOT, 'data/boundaries/name_orig.json')  # 코드 → 원래 이름(다시 돌려도 원래 이름에서 시작)

HAN = re.compile('[가-힣]')
DEDUPE = re.compile(r' \((\d+)\)$')
STATE = re.compile(r' \((NSW|Vic\.|Qld|Tas\.|SA|WA|NT|ACT)\)$')

ID_DIR = {'Barat Daya': '남서', 'Timur Laut': '북동', 'Tenggara Barat': '남동서', 'Tenggara': '남동', 'Barat': '서',
          'Timur': '동', 'Utara': '북', 'Selatan': '남', 'Tengah': '중'}
ID_WORD = {'Besar': '대', 'Jaya': '자야', 'Dan': '', 'dan': ''}
MYS_EXTRA = {'Cameron Highlands': '캐머런하일랜즈', 'Port Dickson': '포트딕슨', 'Beaufort': '뷰포트',
             'Johor Bahru': '조호르바루', 'Kota Kinabalu': '코타키나발루', 'Kota Bharu': '코타바루', 'Klang': '클랑',
             'Petaling': '프탈링', 'Langkawi': '랑카위', 'Kuching': '쿠칭', 'Miri': '미리', 'Sandakan': '산다칸',
             'Melaka Tengah': '중부 믈라카', 'Seremban': '스렘반', 'Gombak': '곰박', 'Sepang': '세팡', 'Sik': '식',
             'Song': '송', 'Yan': '얀', 'Bau': '바우', 'Pusa': '푸사', 'Kinta': '킨타', 'Ipoh': '이포'}
IDN_EXTRA = {'Yogyakarta': '욕야카르타', 'Danau': '호수', 'Hutan': '숲', 'Danau Toba': '토바호',
             'Waduk Cirata': '치라타 저수지', 'Wadung Kedungombo': '크둥옴보 저수지', 'Pegunungan Arfak': '아르팍산맥',
             'Pegunungan Bintang': '빈탕산맥', 'Seram Bagian Barat': '서스람', 'Seram Bagian Timur': '동스람',
             'Pangkajene Dan Kepulauan': '팡카제네 제도', 'Boven Digoel': '보벤디굴', 'Fakfak': '팍팍',
             'Lima Puluh Kota': '리마풀루코타', 'Empat Lawang': '엠팟라왕'}
EN_WORD = {'st.': '세인트', 'st': '세인트', 'ste.': '세인트', 'mt.': '마운트', 'and': '앤드', 'of': '오브', 'the': '더',
           'de': '드', 'la': '라', 'le': '르', 'du': '뒤', 'des': '데', 'o\'day': '오데이', 'mc': '맥'}


def _names():
    """{나라: {원래 이름}}"""
    orig = json.load(open(ORIG, encoding='utf-8')) if os.path.exists(ORIG) else {}
    out = {}
    for f in sorted(glob.glob(os.path.join(ADM, '*.json'))) + [REGIONS]:
        if f.endswith(('index.json', 'grouped.json')):
            continue
        for r in json.load(open(f, encoding='utf-8'))['regions']:
            n = orig.get(r['code'], r['name'])
            if HAN.search(n):
                continue
            out.setdefault(r['code'].split('-')[0], set()).add(n)
    return out


def _base(a3, n):
    n = DEDUPE.sub('', n)
    if a3 == 'AUS':
        n = STATE.sub('', n)
    if a3 == 'NZL':
        n = re.sub(r' (Local Board Area|District)$', '', n)
    return n


DEU_WHOLE = {'Region Hannover': '하노버 광역', 'Städteregion Aachen': '아헨 광역',
             'Regionalverband Saarbrücken': '자르브뤼켄 광역', 'Rhein-Kreis Neuss': '라인노이스군'}


def _hangulize(pairs):
    """[(언어, 낱말)] → [한글]. 같은 것은 한 번만 묻는다."""
    import subprocess
    uniq = sorted(set(pairs))
    if not uniq:
        return {}
    out = subprocess.run([os.environ.get('HANGULIZE_BIN', 'hangulize-lines')], input='\n'.join(f'{a}\t{b}' for a, b in uniq),
                         capture_output=True, text=True, check=True).stdout.splitlines()
    return dict(zip(uniq, out))


def _vie_prep(n):
    n = re.sub(r' District$', '', n)
    words = []
    for w in n.split():
        if w[0] == 'D':
            w = 'Đ' + w[1:]  # 지명에는 Đ가 훨씬 많다(동, 다낭, 득)
        w = re.sub('uyen', 'uyên', w)
        w = re.sub('(?<=[iyIY])e', 'ê', w)
        w = re.sub('uon(?!g)', 'uôn', w)
        w = re.sub('uo', 'ươ', w)
        words.append(w)
    return ' '.join(words)


def _vie(n, hz):
    m = re.fullmatch(r'Quan (\d+)', n)
    if m:
        return m.group(1) + '군'
    suffix = ''
    if n.startswith('Thi xa '):
        n, suffix = n[7:], '시'
    return hz[('vie', _vie_prep(n))].replace(' ', '').replace('-', '') + suffix


def _phl_split(n):
    n = re.sub(r'\s*\(.*?\)', '', n).strip()
    suffix = ''
    m = re.match(r'^(?:Island Garden )?City of (.+)$', n) or re.match(r'^(.+) City$', n)
    if m:
        n, suffix = m.group(1), '시'
    w = re.sub(r'(?i)g(?=[ei])', 'gu', n)  # 필리핀 말의 g는 늘 [g]
    w = re.sub(r"['’.]", '', w)
    w = re.sub(r'\b[A-Z]\b', '', w)  # 가운데 이름 머리글자
    return re.sub(r'\s+', ' ', w).strip(), suffix


def _phl(n, hz):
    w, suffix = _phl_split(n)
    out = []
    for word, ko in zip(w.split(' '), hz[('spa', w)].split(' ')):
        if word.lower().endswith('ng') and ko.endswith('그'):
            ko = ko[:-1]  # 필리핀 말의 끝 ng는 받침 ㅇ(바탕가스, 랑)
        out.append(ko)
    return ''.join(out).replace('-', '') + suffix


def _deu_split(n):
    if n in DEU_WHOLE:
        return None, DEU_WHOLE[n]
    n = re.sub(r'\s*\(.*?\)', '', n).strip()
    suffix = '군'
    m = re.match(r'^(.+), (Kreisfreie Stadt|Stadtkreis|Stadt)$', n)
    if m:
        n, suffix = m.group(1), '시'
    else:
        n = re.sub(r', (Landkreis|Kreis)$', '', n)
        n = re.sub(r'^Landkreis ', '', n)
        n = re.sub(r'-?[Kk]reis$', '', n)
    n = n.replace('Rh', 'R').replace('St. ', 'Sankt ').replace(' a.d. ', ' an der ').replace(' i.d. ', ' in der ')
    n = n.replace(' i. ', ' im ').replace(' a. ', ' am ')
    return n, suffix


def build():
    sys.path.insert(0, os.path.dirname(__file__))
    import cmudict
    from translit_ko import arpabet_to_hangul, english_to_hangul, spell_to_hangul
    cmu = cmudict.dict()
    manual = json.load(open(MANUAL, encoding='utf-8'))

    def en_word(w, aus):
        lw = w.lower()
        if lw in EN_WORD:
            return EN_WORD[lw]
        if lw in cmu:
            return arpabet_to_hangul(cmu[lw][0], lw)
        # 두 낱말을 붙인 이름(Blacktown = black + town)
        for k in range(4, len(lw) - 3):
            a, b = lw[:k], lw[k:]
            if a in cmu and b in cmu:
                return arpabet_to_hangul(cmu[a][0], a) + arpabet_to_hangul(cmu[b][0], b)
        # 원주민어처럼 보이는 긴 말은 철자대로, 그 밖은 발음 추정
        if re.search(r'tj|^ng|^ny|rr|aa', lw) or len(re.findall(r'[aeiou]+', lw)) >= 4:
            return spell_to_hangul(re.sub(r'e$', '', lw), english=True)
        return english_to_hangul(w)

    def english(n, aus=False):
        parts = re.findall(r"[A-Za-zÀ-ÿ'’.]+", n)
        return ''.join(en_word(p, aus) for p in parts)

    def indo(n, a3):
        extra = IDN_EXTRA if a3 == 'IDN' else MYS_EXTRA
        if n in extra:
            return extra[n]
        suffix = ''
        if a3 == 'IDN' and n.startswith('Kota '):
            n, suffix = n[5:], '시'
        if n.startswith('Kepulauan '):
            n, suffix = n[10:], ' 제도'
        if n.startswith('Pulau '):
            n, suffix = n[6:], '섬'
        prefix = ''
        for k, v in ID_DIR.items():
            if n.endswith(' ' + k):
                n, prefix = n[:-len(k) - 1], v
                break
            if n == k:
                n, prefix = '', v + ('부' if len(v) == 1 else '')
                break
        if n in extra:
            body = extra[n]
        else:
            body = ''.join(ID_WORD.get(w, spell_to_hangul(w)) for w in re.split(r'[\s\-]+', n) if w)
        return prefix + body + suffix

    import translit_asia as ta
    allnames = _names()
    pairs = []
    for n in allnames.get('VNM', ()):
        if not HAN.search(n):
            pairs.append(('vie', _vie_prep(re.sub(r'^Thi xa ', '', n))))
    for n in allnames.get('PHL', ()):
        pairs.append(('spa', _phl_split(n)[0]))
    for n in allnames.get('DEU', ()):
        w = _deu_split(n)[0]
        if w:
            pairs.append(('deu', w))
    hz = _hangulize(pairs)
    asia = {'CHN': ta.chinese_place, 'THA': ta.thai_place, 'KHM': ta.khmer_place, 'LAO': ta.lao_place,
            'MNG': ta.mongol_place}

    out = {}
    for a3, names in sorted(allnames.items()):
        m = manual.get(a3, {})
        d = {}
        for n in sorted(names):
            b = _base(a3, n)
            if n in m:
                d[n] = m[n]
            elif b in m:
                d[n] = m[b]
            elif a3 in ('IDN', 'MYS'):
                d[n] = indo(b, a3)
            elif a3 in ('USA', 'AUS', 'CAN', 'NZL'):
                d[n] = english(b, aus=a3 == 'AUS')
            elif a3 in asia and asia[a3](b):
                d[n] = asia[a3](b)
            elif a3 == 'VNM':
                d[n] = _vie(b, hz)
            elif a3 == 'PHL':
                d[n] = _phl(b, hz)
            elif a3 == 'DEU':
                w, suf = _deu_split(b)
                d[n] = (hz[('deu', w)].replace(' ', '').replace('-', '') if w else '') + suf
            else:
                print('번역 없음', a3, n)
        out[a3] = d
        print(a3, len(d))
    json.dump(out, open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)


def _area(r):
    a = 0.0
    for ring in r['rings']:
        xs, ys = ring[0::2], ring[1::2]
        a += abs(sum(xs[i] * ys[i - 1] - xs[i - 1] * ys[i] for i in range(len(xs)))) / 2
    return a


def apply():
    ko = json.load(open(OUT, encoding='utf-8'))
    orig = json.load(open(ORIG, encoding='utf-8')) if os.path.exists(ORIG) else {}
    changed = 0
    for f in sorted(glob.glob(os.path.join(ADM, '*.json'))) + [REGIONS]:
        if f.endswith(('index.json', 'grouped.json')):
            continue
        d = json.load(open(f, encoding='utf-8'))
        touched = False
        for r in d['regions']:
            n = orig.get(r['code'], r['name'])
            a3 = r['code'].split('-')[0]
            k = ko.get(a3, {}).get(n)
            if k:
                orig[r['code']] = n
                r['_new'] = k
                touched = True
        if d.get('source', '').startswith('geoBoundaries, 国土交通省'):
            d['source'] = '국토교통성 국토수치정보(행정구역)'
            touched = True
        if not touched:
            continue
        # 한 파일 안에서 겹치는 이름 구별
        groups = {}
        for r in d['regions']:
            if '_new' in r:
                groups.setdefault((r.get('group'), r['_new']), []).append(r)
        # 이미 한국어인 이웃 이름과 겹치는지도 본다
        taken = {(r.get('group'), r['name']) for r in d['regions'] if '_new' not in r}
        for (grp, name), rs in groups.items():
            if (grp, name) in taken:
                for r in rs:
                    r['_new'] = f'{name} 지역'
                continue
            if len(rs) > 1:
                rs.sort(key=_area, reverse=True)
                for i, r in enumerate(rs):
                    if i == 0:
                        continue
                    r['_new'] = f'{name}시' if r['code'].startswith('USA') and len(rs) == 2 else f'{name} ({i + 1})'
        for r in d['regions']:
            if '_new' in r:
                r['name'] = r.pop('_new')
                changed += 1
        json.dump(d, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    json.dump(dict(sorted(orig.items())), open(ORIG, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print('바꾼 이름', changed)
    fix = json.load(open(FIX, encoding='utf-8'))
    for f in sorted(glob.glob(os.path.join(ADM, '*.json'))) + [REGIONS, WORLD]:
        if f.endswith(('index.json', 'grouped.json')):
            continue
        d = json.load(open(f, encoding='utf-8'))
        hit = [r for r in d['regions'] if r['code'] in fix and r['name'] != fix[r['code']]]
        for r in hit:
            r['name'] = fix[r['code']]
        if hit:
            json.dump(d, open(f, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
            print('고친 이름', os.path.basename(f), len(hit))


if __name__ == '__main__':
    {'build': build, 'apply': apply}[sys.argv[1]]()
