"""외국 지명을 한글로 옮기는 도구(국립국어원 외래어 표기법을 따르되 단순화).

- 영어: CMU 발음 사전(ARPAbet) 발음을 한글로 옮긴다. 사전에 없는 말은 g2p_en으로 발음을 추정한다.
- 인도네시아어, 말레이어, 마오리어, 호주 원주민어처럼 철자대로 읽는 말: 철자 규칙으로 옮긴다.

이 파일은 이름 사전(data/boundaries/name_ko.json)을 만들 때만 쓴다. 앱은 만들어진 이름만 읽는다.
"""
import re

_L = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ'
_V = 'ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ'
_T = ' ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ'

Y_V = {'ㅏ': 'ㅑ', 'ㅓ': 'ㅕ', 'ㅗ': 'ㅛ', 'ㅜ': 'ㅠ', 'ㅔ': 'ㅖ', 'ㅐ': 'ㅒ', 'ㅣ': 'ㅣ', 'ㅡ': 'ㅣ'}
W_V = {'ㅏ': 'ㅘ', 'ㅓ': 'ㅝ', 'ㅗ': 'ㅝ', 'ㅜ': 'ㅜ', 'ㅔ': 'ㅞ', 'ㅐ': 'ㅙ', 'ㅣ': 'ㅟ', 'ㅡ': 'ㅜ'}


def compose(sylls):
    out = []
    for l, v, t in sylls:
        out.append(chr(0xAC00 + (_L.index(l) * 21 + _V.index(v)) * 28 + _T.index(t or ' ')))
    return ''.join(out)


# ---------- 영어 (ARPAbet) ----------
VOW = {
    'AA': ['ㅏ'], 'AE': ['ㅐ'], 'AH': ['ㅓ'], 'AO': ['ㅗ'], 'AW': ['ㅏ', 'ㅜ'], 'AY': ['ㅏ', 'ㅣ'],
    'EH': ['ㅔ'], 'ER': ['ㅓ'], 'EY': ['ㅔ', 'ㅣ'], 'IH': ['ㅣ'], 'IY': ['ㅣ'], 'OW': ['ㅗ'],
    'OY': ['ㅗ', 'ㅣ'], 'UH': ['ㅜ'], 'UW': ['ㅜ'],
}
SHORT = {'AE', 'EH', 'IH', 'UH', 'AH', 'AA'}
ONSET = {'P': 'ㅍ', 'B': 'ㅂ', 'T': 'ㅌ', 'D': 'ㄷ', 'K': 'ㅋ', 'G': 'ㄱ', 'F': 'ㅍ', 'V': 'ㅂ', 'TH': 'ㅅ',
         'DH': 'ㄷ', 'S': 'ㅅ', 'Z': 'ㅈ', 'SH': 'ㅅ', 'ZH': 'ㅈ', 'CH': 'ㅊ', 'JH': 'ㅈ', 'M': 'ㅁ', 'N': 'ㄴ',
         'L': 'ㄹ', 'R': 'ㄹ', 'HH': 'ㅎ', 'NG': 'ㅇ'}
# 모음 없이 남는 자음: (첫소리, 모음)
LONE = {'P': ('ㅍ', 'ㅡ'), 'B': ('ㅂ', 'ㅡ'), 'T': ('ㅌ', 'ㅡ'), 'D': ('ㄷ', 'ㅡ'), 'K': ('ㅋ', 'ㅡ'),
        'G': ('ㄱ', 'ㅡ'), 'F': ('ㅍ', 'ㅡ'), 'V': ('ㅂ', 'ㅡ'), 'TH': ('ㅅ', 'ㅡ'), 'DH': ('ㄷ', 'ㅡ'),
        'S': ('ㅅ', 'ㅡ'), 'Z': ('ㅈ', 'ㅡ'), 'SH': ('ㅅ', 'ㅣ'), 'ZH': ('ㅈ', 'ㅣ'), 'CH': ('ㅊ', 'ㅣ'),
        'JH': ('ㅈ', 'ㅣ'), 'HH': ('ㅎ', 'ㅡ'), 'M': ('ㅁ', 'ㅡ'), 'N': ('ㄴ', 'ㅡ'), 'L': ('ㄹ', 'ㅡ'),
        'R': ('ㄹ', 'ㅡ')}
CODA_STOP = {'P': 'ㅂ', 'T': 'ㅅ', 'K': 'ㄱ'}


def _align(phones, spelling):
    """모음 발음마다 철자의 모음 글자 묶음을 짝짓는다(개수가 같을 때만)."""
    if not spelling:
        return None
    w = spelling.lower()
    groups = [m.group() for m in re.finditer(r'[aeiou]+y?|(?<=[^aeiou])y', w)]
    vph = [p for p in phones if re.sub(r'\d', '', p) in VOW]
    if len(groups) == len(vph) + 1 and w.endswith('e') and not w.endswith('ee'):
        groups = groups[:-1]
    if len(groups) != len(vph):
        return None
    return groups


def arpabet_to_hangul(phones, spelling=None):
    groups = _align(phones, spelling)
    letter = []  # 각 발음 자리의 철자 모음(모음이 아니면 None)
    gi = 0
    for p in phones:
        if re.sub(r'\d', '', p) in VOW:
            letter.append(groups[gi] if groups else None)
            gi += 1
        else:
            letter.append(None)
    stress = [re.sub(r'\D', '', p) for p in phones]
    ph = [re.sub(r'\d', '', p) for p in phones]
    nph = len(ph)
    vmap = {}  # 발음 자리 → 바꿀 모음 목록
    for k, p in enumerate(ph):
        g = letter[k]
        nxt = ph[k + 1] if k + 1 < nph else None
        end_n = nxt in ('N', 'M') and k + 2 == nph
        if p == 'AA' and g and g[0] == 'o':
            vmap[k] = ['ㅗ']
        elif p == 'AA' and k > 0 and ph[k - 1] == 'W':
            vmap[k] = ['ㅓ']
        elif p == 'EH' and g == 'a':
            vmap[k] = ['ㅐ']
        elif p == 'AH' and stress[k] == '0' and g:
            if g[0] == 'i' or g == 'y':
                vmap[k] = ['ㅣ']
            elif g[0] == 'o' and nxt not in ('N', 'M'):
                vmap[k] = ['ㅗ']
            elif g[0] == 'a' and k == nph - 1:
                vmap[k] = ['ㅏ']
            elif g[0] == 'u' and k == nph - 1:
                vmap[k] = ['ㅜ']
        if p == 'AH' and stress[k] == '0' and end_n and k > 0 and ph[k - 1] in ('S', 'Z', 'T', 'D') and g and g[0] == 'o' and ph[k - 1] in ('S', 'Z'):
            vmap[k] = ['ㅡ']  # -son → 슨
        if p in ('EH', 'IH', 'UH') and nxt == 'R' and (k + 2 >= nph or ph[k + 2] not in VOW):
            vmap[k] = (vmap.get(k) or VOW[p]) + ['ㅓ']  # air 에어, beer 비어
        if p == 'AO' and nxt == 'R' and k + 2 == nph:
            vmap[k] = ['ㅗ', 'ㅓ']  # more 모어
        if p == 'AW' and nxt == 'ER':
            vmap[k] = ['ㅏ']  # Howard 하워드: 뒤 ER 이 워
            vmap[k + 1] = ['ㅝ']
        if p == 'AH' and stress[k] == '0' and nxt == 'L' and k > 0 and ph[k - 1] in ('P', 'B', 'T', 'D', 'K', 'G', 'F', 'V', 'TH', 'S', 'Z') and (k + 2 == nph or ph[k + 2] not in VOW):
            vmap[k] = ['SYL_L']  # apple 애플
    ph2 = []
    for k, p in enumerate(ph):
        ph2.append((p, vmap.get(k)))
    # 끝의 z 는 '스'
    if ph2 and ph2[-1][0] == 'Z':
        ph2[-1] = ('S', None)
    ph = ph2
    # ER → 어 + (다음이 모음이면 ㄹ)
    seq = []
    over = {}
    skip_l = set()
    for k, (p, vm) in enumerate(ph):
        if vm == ['SYL_L']:
            seq.append('SYLL')
            skip_l.add(k + 1)
            continue
        if k in skip_l:
            continue
        if p == 'ER':
            if vm:
                over[len(seq)] = vm
            seq += ['ER_V', 'R*']
        else:
            if vm:
                over[len(seq)] = vm
            seq.append(p)
    n = len(seq)

    def is_v(i):
        return 0 <= i < n and (seq[i] in VOW or seq[i] == 'ER_V')

    def vows(i):
        return over.get(i) or VOW['ER' if seq[i] == 'ER_V' else seq[i]]

    sylls = []  # [l, v, t]
    i = 0
    while i < n:
        p = seq[i]
        if p == 'R*':  # ER 뒤의 r: 모음 앞에서만 ㄹ
            if is_v(i + 1):
                seq[i] = 'R'
                continue
            i += 1
            continue
        if p == 'SYLL':  # 자음 뒤의 -le, -el: 앞 자음에 '으'를 붙이고 ㄹ 받침
            if sylls and sylls[-1][2] == ' ' and sylls[-1][1] == 'ㅡ':
                sylls[-1][2] = 'ㄹ'
            else:
                sylls.append(['ㅇ', 'ㅡ', 'ㄹ'])
            i += 1
            continue
        if is_v(i):
            vs = vows(i)
            for k, v in enumerate(vs):
                sylls.append(['ㅇ', v, ' '])
            i += 1
            continue
        # 자음
        nxt_v = is_v(i + 1)
        if p in ('Y', 'W'):
            if nxt_v:
                vs = vows(i + 1)
                tbl = Y_V if p == 'Y' else W_V
                first = tbl.get(vs[0], vs[0])
                sylls.append(['ㅇ', first, ' '])
                for v in vs[1:]:
                    sylls.append(['ㅇ', v, ' '])
                i += 2
                continue
            sylls.append(['ㅇ', 'ㅣ' if p == 'Y' else 'ㅜ', ' '])
            i += 1
            continue
        if nxt_v:
            l = ONSET[p]
            j = i + 1
            # 자음 + w/y 는 이어서: kw → 쿼 처리는 아래에서
            vs = vows(j)
            v0 = vs[0]
            if p in ('SH', 'ZH'):
                v0 = Y_V.get(v0, v0) if v0 not in 'ㅣ' else 'ㅣ'
                if v0 == 'ㅖ':
                    v0 = 'ㅔ'
            if p == 'NG':  # 응 + 모음 → ㅇ 받침 + 모음
                if sylls:
                    sylls[-1][2] = 'ㅇ'
                l = 'ㅇ'
            if p == 'L' and sylls and sylls[-1][2] == ' ' and i > 0 and (is_v(i - 1) or seq[i - 1] in ('R*',) or sylls[-1][1] == 'ㅡ'):
                sylls[-1][2] = 'ㄹ'  # 모음 사이, 자음 뒤의 l → ㄹㄹ (클린, 슬레)
            sylls.append([l, v0, ' '])
            for v in vs[1:]:
                sylls.append(['ㅇ', v, ' '])
            i = j + 1
            continue
        # 자음 + (w|y) + 모음
        if p in ('L', 'M', 'N') and i + 1 < n and seq[i + 1] in ('W', 'Y') and sylls and sylls[-1][2] == ' ' and is_v(i - 1):
            sylls[-1][2] = {'L': 'ㄹ', 'M': 'ㅁ', 'N': 'ㄴ'}[p]  # 밀워키
            i += 1
            continue
        if i + 1 < n and is_v(i + 2) and (seq[i + 1] == 'Y' or (seq[i + 1] == 'W' and p in ('K', 'G', 'HH'))):
            l = ONSET.get(p, 'ㅇ')
            vs = vows(i + 2)
            tbl = Y_V if seq[i + 1] == 'Y' else W_V
            if p == 'L' and sylls and sylls[-1][2] == ' ' and is_v(i - 1):
                sylls[-1][2] = 'ㄹ'
            sylls.append([l, tbl.get(vs[0], vs[0]), ' '])
            for v in vs[1:]:
                sylls.append(['ㅇ', v, ' '])
            i += 3
            continue
        prev_v = i > 0 and is_v(i - 1)
        prev_short = prev_v and seq[i - 1] in SHORT and sylls and sylls[-1][2] == ' '
        has_coda_room = sylls and sylls[-1][2] == ' ' and prev_v
        nxt = seq[i + 1] if i + 1 < n else None
        if p in ('M', 'N', 'NG') and has_coda_room:
            sylls[-1][2] = {'M': 'ㅁ', 'N': 'ㄴ', 'NG': 'ㅇ'}[p]
            i += 1
            continue
        if p in ('M', 'N') and sylls and sylls[-1][2] == ' ' and not prev_v and sylls[-1][1] != 'ㅡ':
            sylls[-1][2] = {'M': 'ㅁ', 'N': 'ㄴ'}[p]
            i += 1
            continue
        if p == 'NG':
            if sylls and sylls[-1][2] == ' ':
                sylls[-1][2] = 'ㅇ'
            i += 1
            continue
        if p == 'L' and sylls and sylls[-1][2] == ' ':
            sylls[-1][2] = 'ㄹ'
            i += 1
            continue
        if p == 'R':
            i += 1  # 모음 앞이 아닌 r 은 적지 않는다
            continue
        if p in CODA_STOP and prev_short and (nxt is None or nxt not in ('L', 'R', 'M', 'N', 'W', 'Y', 'SYLL')):
            sylls[-1][2] = CODA_STOP[p]
            i += 1
            continue
        l, v = LONE.get(p, ('ㅇ', 'ㅡ'))
        if p in ('SH',) and nxt is not None:
            v = 'ㅜ'
        sylls.append([l, v, ' '])
        i += 1
    return compose(sylls)


# ---------- 철자대로 읽는 말 ----------
_RV = {'a': 'ㅏ', 'e': 'ㅔ', 'i': 'ㅣ', 'o': 'ㅗ', 'u': 'ㅜ'}
_RC = [('bh', 'b'), ('dh', 'd'), ('gh', 'g'), ('ngg', 'NGG'), ('ng', 'NG'), ('ny', 'NY'), ('sy', 'SY'), ('kh', 'K'), ('wh', 'WH'), ('tj', 'C'),
       ('dj', 'J'), ('ch', 'C'), ('sh', 'SY'), ('rr', 'R'), ('ll', 'L'), ('th', 'T'), ('ph', 'F')]
_RCON = {'b': 'ㅂ', 'c': 'ㅊ', 'd': 'ㄷ', 'f': 'ㅍ', 'g': 'ㄱ', 'h': 'ㅎ', 'j': 'ㅈ', 'k': 'ㅋ', 'l': 'ㄹ',
         'm': 'ㅁ', 'n': 'ㄴ', 'p': 'ㅍ', 'q': 'ㅋ', 'r': 'ㄹ', 's': 'ㅅ', 't': 'ㅌ', 'v': 'ㅂ', 'x': 'ㅅ',
         'z': 'ㅈ', 'C': 'ㅊ', 'J': 'ㅈ', 'K': 'ㅋ', 'T': 'ㅌ', 'F': 'ㅍ', 'L': 'ㄹ', 'R': 'ㄹ'}


def _tokens(word, english=False):
    w = word.lower()
    if english:
        w = re.sub(r'c(?=[eiy])', 's', w)
        w = w.replace('ck', 'k').replace('qu', 'kw').replace('x', 'ks').replace('c', 'k')
        w = re.sub(r'y$', 'i', w)
        w = w.replace('ee', 'i')
    w = re.sub(r'[āáà]', 'a', w)
    w = re.sub(r'[ēéèë]', 'e', w)
    w = re.sub(r'[īíì]', 'i', w)
    w = re.sub(r'[ōóò]', 'o', w)
    w = re.sub(r'[ūúù]', 'u', w)
    w = w.replace('oo', 'u')
    w = re.sub(r'([bcdfgjklmpqstvz])\1', r'\1', w)  # 겹자음 하나로
    toks = []
    i = 0
    while i < len(w):
        for a, b in _RC:
            if w.startswith(a, i):
                toks.append(b)
                i += len(a)
                break
        else:
            c = w[i]
            if c.isalpha():
                toks.append(c)
            i += 1
    # 겹모음 aa → a
    out = []
    for t in toks:
        if out and t in _RV and out[-1] == t:
            continue
        out.append(t)
    return out


def spell_to_hangul(word, english=False):
    t = _tokens(word, english)
    n = len(t)

    def isv(i):
        return 0 <= i < n and t[i] in _RV

    sylls = []
    i = 0
    while i < n:
        c = t[i]
        if isv(i):
            sylls.append(['ㅇ', _RV[c], ' '])
            i += 1
            continue
        if c in ('y', 'w', 'NY', 'SY', 'WH') and isv(i + 1):
            v = _RV[t[i + 1]]
            l = {'y': 'ㅇ', 'w': 'ㅇ', 'NY': 'ㄴ', 'SY': 'ㅅ', 'WH': 'ㅎ'}[c]
            v = (W_V if c in ('w', 'WH') else Y_V).get(v, v)
            if c == 'SY' and v == 'ㅖ':
                v = 'ㅔ'
            sylls.append([l, v, ' '])
            i += 2
            continue
        if c in ('NG', 'NGG'):
            if sylls and sylls[-1][2] == ' ':
                sylls[-1][2] = 'ㅇ'
            if isv(i + 1):
                sylls.append(['ㄱ', _RV[t[i + 1]], ' '])
                i += 2
            else:
                i += 1
            continue
        l = _RCON.get(c)
        if l is None:
            i += 1
            continue
        if isv(i + 1):
            if c in ('l', 'L') and sylls and sylls[-1][2] == ' ' and (isv(i - 1) or sylls[-1][1] == 'ㅡ'):
                sylls[-1][2] = 'ㄹ'
            sylls.append([l, _RV[t[i + 1]], ' '])
            i += 2
            continue
        # 받침 또는 '으'
        room = sylls and sylls[-1][2] == ' ' and isv(i - 1)
        if room and c in ('m', 'n', 'l', 'L', 'k', 'p', 't'):
            sylls[-1][2] = {'m': 'ㅁ', 'n': 'ㄴ', 'l': 'ㄹ', 'L': 'ㄹ', 'k': 'ㄱ', 'p': 'ㅂ', 't': 'ㅅ'}[c]
            i += 1
            continue
        if c == 'h' and i == n - 1:
            i += 1
            continue
        sylls.append([l, 'ㅣ' if c in ('C', 'J') else 'ㅡ', ' '])
        i += 1
    return compose(sylls)


_G2P = None
_CMU = None


def english_to_hangul(word):
    global _CMU, _G2P
    if _CMU is None:
        import cmudict
        _CMU = cmudict.dict()
    w = word.lower().replace('’', "'")
    pr = _CMU.get(w)
    if pr:
        return arpabet_to_hangul(pr[0], w)
    if _G2P is None:
        from g2p_en import G2p
        _G2P = G2p()
    return arpabet_to_hangul([p for p in _G2P.predict(w) if p.strip()], w)


if __name__ == '__main__':
    for w in ['washington', 'franklin', 'fairfax', 'loudoun', 'allegheny', 'howard', 'charles', 'orange',
              'butler', 'york', 'adams', 'lancaster', 'kent', 'montgomery', 'jefferson', 'los', 'angeles',
              'king', 'cook', 'harris', 'clark', 'miami', 'queens', 'richmond', 'baltimore', 'boston', 'seattle',
              'chicago', 'denver', 'honolulu', 'jackson', 'smith', 'apple', 'book', 'cape', 'nest', 'milwaukee']:
        print(w, english_to_hangul(w), end=' | ')
    print()
    for w in ['Asahan', 'Batu Bara', 'Deli Serdang', 'Danau Toba', 'Kota Bharu', 'Gua Musang', 'Rotorua',
              'Tauranga', 'Whanganui', 'Ngaanyatjarraku', 'Medan', 'Aceh', 'Bandung', 'Surabaya', 'Sleman',
              'Banyuwangi', 'Kuala Lumpur', 'Wollongong', 'Toowoomba', 'Parramatta']:
        print(w, ' '.join(spell_to_hangul(x) for x in w.split()), end=' | ')
