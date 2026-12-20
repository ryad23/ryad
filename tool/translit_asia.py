"""중국어(병음), 태국어, 캄보디아어, 라오어, 몽골어 로마자 지명을 한글로 옮긴다.

- 병음: 외래어 표기법 중국어 표(주음 부호와 한글 대조표)를 따른다. 붙여 쓴 병음은 음절로 나눠 읽는다
  (음절 수가 가장 적게, 같으면 모음으로 시작하는 음절이 적게. 병음은 그런 곳에 ' 를 쓰기 때문).
- 태국어: 외래어 표기법 태국어 표(ㄲ ㄸ ㅃ, 받침 ㄱ ㅅ ㅂ ㄴ ㅁ ㅇ)를 왕립 로마자(RTGS)에 맞춰 쓴다.
- 캄보디아어, 라오어, 몽골어는 표기법이 없어 언론에서 흔히 쓰는 꼴에 가깝게 철자 규칙으로 옮긴다.
"""
import re

CHO = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ'
JUNG = 'ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ'
JONG = ['', 'ㄱ', 'ㄲ', 'ㄳ', 'ㄴ', 'ㄵ', 'ㄶ', 'ㄷ', 'ㄹ', 'ㄺ', 'ㄻ', 'ㄼ', 'ㄽ', 'ㄾ', 'ㄿ', 'ㅀ', 'ㅁ', 'ㅂ', 'ㅄ', 'ㅅ',
        'ㅆ', 'ㅇ', 'ㅈ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ']


def syl(c, v, f=''):
    return chr(0xAC00 + (CHO.index(c) * 21 + JUNG.index(v)) * 28 + JONG.index(f))


def parts(ch):
    n = ord(ch) - 0xAC00
    return CHO[n // 588], JUNG[(n % 588) // 28], JONG[n % 28]


def with_coda(s, f):
    """마지막 음절에 받침을 붙인다(받침이 이미 있으면 '으' 음절을 더한다)."""
    if not s:
        return syl('ㅇ', 'ㅡ', f)
    c, v, old = parts(s[-1])
    if old:
        return s + syl('ㅇ', 'ㅡ', f)
    return s[:-1] + syl(c, v, f)


# ---------------------------------------------------------------- 병음

PY_INIT = {'b': 'ㅂ', 'p': 'ㅍ', 'm': 'ㅁ', 'f': 'ㅍ', 'd': 'ㄷ', 't': 'ㅌ', 'n': 'ㄴ', 'l': 'ㄹ', 'g': 'ㄱ', 'k': 'ㅋ',
           'h': 'ㅎ', 'j': 'ㅈ', 'q': 'ㅊ', 'x': 'ㅅ', 'zh': 'ㅈ', 'ch': 'ㅊ', 'sh': 'ㅅ', 'r': 'ㄹ', 'z': 'ㅉ', 'c': 'ㅊ',
           's': 'ㅆ'}
# 운모: (모음, 받침, 뒤에 붙는 음절)
PY_FIN = {
    'a': ('ㅏ', '', ''), 'o': ('ㅗ', '', ''), 'e': ('ㅓ', '', ''), 'ai': ('ㅏ', '', '이'), 'ei': ('ㅔ', '', '이'),
    'ao': ('ㅏ', '', '오'), 'ou': ('ㅓ', '', '우'), 'an': ('ㅏ', 'ㄴ', ''), 'en': ('ㅓ', 'ㄴ', ''),
    'ang': ('ㅏ', 'ㅇ', ''), 'eng': ('ㅓ', 'ㅇ', ''), 'er': ('ㅓ', 'ㄹ', ''), 'ong': ('ㅜ', 'ㅇ', ''),
    'i': ('ㅣ', '', ''), 'ia': ('ㅑ', '', ''), 'ie': ('ㅖ', '', ''), 'iao': ('ㅑ', '', '오'), 'iu': ('ㅠ', '', ''),
    'ian': ('ㅖ', 'ㄴ', ''), 'in': ('ㅣ', 'ㄴ', ''), 'iang': ('ㅑ', 'ㅇ', ''), 'ing': ('ㅣ', 'ㅇ', ''),
    'iong': ('ㅠ', 'ㅇ', ''), 'u': ('ㅜ', '', ''), 'ua': ('ㅘ', '', ''), 'uo': ('ㅝ', '', ''), 'uai': ('ㅘ', '', '이'),
    'ui': ('ㅜ', '', '이'), 'uan': ('ㅘ', 'ㄴ', ''), 'un': ('ㅜ', 'ㄴ', ''), 'uang': ('ㅘ', 'ㅇ', ''),
    'ue': ('ㅞ', '', ''), 'v': ('ㅟ', '', ''), 've': ('ㅞ', '', ''),
}
# j q x 뒤의 u는 ü
PY_FIN_U = {'u': ('ㅟ', '', ''), 'uan': ('ㅟ', '', '안'), 'un': ('ㅟ', 'ㄴ', ''), 'ue': ('ㅞ', '', '')}
PY_ZERO = {
    'a': '아', 'o': '오', 'e': '어', 'ai': '아이', 'ei': '에이', 'ao': '아오', 'ou': '어우', 'an': '안', 'en': '언',
    'ang': '앙', 'eng': '엉', 'er': '얼', 'yi': '이', 'ya': '야', 'ye': '예', 'yao': '야오', 'you': '유', 'yan': '옌',
    'yin': '인', 'yang': '양', 'ying': '잉', 'yong': '융', 'yo': '요', 'yu': '위', 'yuan': '위안', 'yue': '웨', 'yun': '윈',
    'wu': '우', 'wa': '와', 'wo': '워', 'wai': '와이', 'wei': '웨이', 'wan': '완', 'wen': '원', 'wang': '왕', 'weng': '웡',
}
_SIBILANT = {'zh', 'ch', 'sh', 'r', 'z', 'c', 's'}


def _py_syllables():
    out = dict(PY_ZERO)
    for ini, c in PY_INIT.items():
        for fin, (v, f, tail) in PY_FIN.items():
            if fin == 'i' and ini in _SIBILANT:
                out[ini + fin] = syl(c, 'ㅡ')
                continue
            if ini in ('j', 'q', 'x') and fin in PY_FIN_U:
                v, f, tail = PY_FIN_U[fin]
            elif ini in ('j', 'q', 'x') and (fin.startswith('u') or fin in ('a', 'o', 'e', 'ai', 'ei', 'ao', 'ou', 'an',
                                                                            'en', 'ang', 'eng', 'ong', 'er')):
                continue
            if fin.startswith('i') and ini in _SIBILANT:
                continue
            if fin in ('v', 've') and ini not in ('n', 'l'):
                continue
            if fin == 'ui':
                v, f, tail = 'ㅜ', '', '이'
            # ㅈ ㅊ 뒤의 이중 모음은 단모음으로(자, 제, 주, 젠), ㅅ은 그대로(샤, 셰, 슈, 셴)
            if c in ('ㅈ', 'ㅊ', 'ㅉ'):
                v = {'ㅑ': 'ㅏ', 'ㅖ': 'ㅔ', 'ㅠ': 'ㅜ', 'ㅕ': 'ㅓ', 'ㅛ': 'ㅗ'}.get(v, v)
            out[ini + fin] = syl(c, v, f) + tail
    return out


PY = _py_syllables()
PY_MAX = max(len(k) for k in PY)
_VOWEL_START = set('aoe')


def pinyin_split(word):
    w = word.lower().replace("'", '').replace('ü', 'v')
    n = len(w)
    best = [None] * (n + 1)
    best[0] = (0, [])
    for i in range(n):
        if best[i] is None:
            continue
        for j in range(i + 1, min(n, i + PY_MAX) + 1):
            s = w[i:j]
            if s in PY:
                cost = best[i][0] + 10 + (1 if i and s[0] in _VOWEL_START else 0)
                if best[j] is None or cost < best[j][0]:
                    best[j] = (cost, best[i][1] + [s])
    return best[n][1] if best[n] else None


def pinyin_to_hangul(word):
    sy = pinyin_split(word)
    if sy is None:
        return None
    return ''.join(PY[s] for s in sy)


CHN_SUFFIX = [('zizhixian', '자치현'), ('zizhiqi', '자치기'), ('youyiqianqi', '우익전기'), ('youyizhongqi', '우익중기'),
              ('youyihouqi', '우익후기'), ('zuoyiqianqi', '좌익전기'), ('zuoyizhongqi', '좌익중기'),
              ('zuoyihouqi', '좌익후기'), ('youqianqi', '우전기'), ('youzhongqi', '우중기'), ('youhouqi', '우후기'),
              ('zuoqi', '좌기'), ('youqi', '우기'), ('qianqi', '전기'), ('zhongqi', '중기'), ('houqi', '후기'),
              ('linqu', '임구'), ('tequ', '특구'), ('xian', '현'), ('shi', '시'), ('qu', '구'), ('qi', '기')]


def chinese_place(name):
    """'Gongchengyaozuzizhixian' → 궁청야오족자치현"""
    w = re.sub(r'[^A-Za-zü\']', '', name).lower()
    for suf, ko in CHN_SUFFIX:
        if w.endswith(suf) and len(w) > len(suf):
            stem = w[:-len(suf)]
            sy = pinyin_split(stem)
            if sy is None:
                continue
            if suf.startswith('zizhi'):
                # 자치현 앞의 '…족'
                body = ''
                for s in sy:
                    body += '족' if s == 'zu' else PY[s]
                return body + ko
            return ''.join(PY[s] for s in sy) + ko
    return pinyin_to_hangul(w)


# ------------------------------------------------- 태국어, 캄보디아어, 라오어, 몽골어 (자음+모음 철자 규칙)

def _glide(v, g):
    if g == 'y':
        return {'ㅏ': 'ㅑ', 'ㅓ': 'ㅕ', 'ㅗ': 'ㅛ', 'ㅜ': 'ㅠ', 'ㅔ': 'ㅖ', 'ㅐ': 'ㅒ', 'ㅣ': 'ㅣ', 'ㅡ': 'ㅡ'}.get(v, v)
    if g == 'w':
        return {'ㅏ': 'ㅘ', 'ㅓ': 'ㅝ', 'ㅔ': 'ㅞ', 'ㅐ': 'ㅙ', 'ㅣ': 'ㅟ', 'ㅗ': 'ㅗ', 'ㅜ': 'ㅜ', 'ㅡ': 'ㅡ'}.get(v, v)
    return v


class Speller:
    """로마자를 자음(첫소리, 받침), 모음(한 개 이상의 한글 모음) 토큰으로 읽어 음절로 묶는다."""

    def __init__(self, cons, vowels, codas, glides=('y', 'w'), l_double=True, pre=()):
        self.cons = cons  # 로마자 → 첫소리 자모
        self.vowels = vowels  # 로마자 → 모음 자모 목록 (뒤 모음은 'ㅇ' 음절)
        self.codas = codas  # 로마자 → 받침 자모 (없으면 '으'를 붙여 따로)
        self.glides = glides
        self.l_double = l_double
        self.pre = pre
        self.keys = sorted(set(cons) | set(vowels), key=len, reverse=True)

    def tokens(self, w):
        out = []
        i = 0
        while i < len(w):
            for k in self.keys:
                if w.startswith(k, i):
                    out.append(('V' if k in self.vowels else 'C', k))
                    i += len(k)
                    break
            else:
                i += 1
        return out

    def word(self, w):
        w = w.lower()
        for a, b in self.pre:
            w = re.sub(a, b, w)
        toks = self.tokens(w)
        res = ''
        i = 0
        n = len(toks)
        while i < n:
            kind, k = toks[i]
            if kind == 'V':
                vs = self.vowels[k]
                res += syl('ㅇ', vs[0]) + ''.join(syl('ㅇ', v) for v in vs[1:])
                i += 1
                continue
            nxt = toks[i + 1] if i + 1 < n else None
            # 반모음 + 모음
            if k in self.glides and nxt and nxt[0] == 'V':
                vs = self.vowels[nxt[1]]
                res += syl('ㅇ', _glide(vs[0], k)) + ''.join(syl('ㅇ', v) for v in vs[1:])
                i += 2
                continue
            if nxt and nxt[0] == 'V':
                c = self.cons[k]
                vs = self.vowels[nxt[1]]
                after = toks[i + 2] if i + 2 < n else None
                v0 = vs[0]
                # 모음 사이의 l은 ㄹㄹ(말라, 달라이)
                if k == 'l' and res and toks[i - 1][0] == 'V' and parts(res[-1])[2] == '':
                    res = with_coda(res, 'ㄹ')
                res += syl(c, v0) + ''.join(syl('ㅇ', v) for v in vs[1:])
                i += 2
                continue
            if nxt and nxt[1] == 'w' and i + 2 < n and toks[i + 2][0] == 'V':
                c = self.cons[k]
                vs = self.vowels[toks[i + 2][1]]
                res += syl(c, _glide(vs[0], 'w')) + ''.join(syl('ㅇ', v) for v in vs[1:])
                i += 3
                continue
            # 앞 음절의 받침이 될 수 있나: 앞이 모음이고(받침 없음), 뒤가 자음이거나 끝
            prev_open = res and parts(res[-1])[2] == '' and toks[i - 1][0] == 'V'
            if prev_open and k in self.codas and (nxt is None or nxt[0] == 'C'):
                res = with_coda(res, self.codas[k])
                i += 1
                continue
            # 받침이 못 되면 '으'를 붙여 따로 소리 낸다
            c = self.cons.get(k)
            if c is None:
                i += 1
                continue
            if k == 'y' or k == 'w':
                res += syl('ㅇ', 'ㅣ' if k == 'y' else 'ㅜ')
            else:
                s = syl(c, 'ㅡ')
                if self.l_double and nxt and nxt[1] == 'l' and i + 2 < n and toks[i + 2][0] == 'V':
                    s = syl(c, 'ㅡ', 'ㄹ')  # 클롱, 플라
                res += s
            i += 1
        return res

    def name(self, n):
        return ''.join(self.word(w) for w in re.split(r"[\s\-'’]+", n) if w)


_V = {'a': ['ㅏ'], 'i': ['ㅣ'], 'u': ['ㅜ'], 'e': ['ㅔ'], 'o': ['ㅗ'], 'ae': ['ㅐ'], 'ue': ['ㅡ'], 'oe': ['ㅓ'],
      'ia': ['ㅣ', 'ㅏ'], 'ua': ['ㅜ', 'ㅏ'], 'uea': ['ㅡ', 'ㅏ'], 'ai': ['ㅏ', 'ㅣ'], 'ao': ['ㅏ', 'ㅗ'],
      'ui': ['ㅜ', 'ㅣ'], 'oi': ['ㅗ', 'ㅣ'], 'eo': ['ㅔ', 'ㅗ'], 'aeo': ['ㅐ', 'ㅗ'], 'io': ['ㅣ', 'ㅗ'],
      'iao': ['ㅣ', 'ㅏ', 'ㅗ'], 'oei': ['ㅓ', 'ㅣ'], 'ueai': ['ㅡ', 'ㅏ', 'ㅣ'], 'uai': ['ㅜ', 'ㅏ', 'ㅣ'],
      'aw': ['ㅏ', 'ㅜ'], 'ay': ['ㅏ', 'ㅣ'], 'oy': ['ㅗ', 'ㅣ'], 'uy': ['ㅜ', 'ㅣ']}

THAI = Speller(
    cons={'khr': 'ㅋ', 'kh': 'ㅋ', 'k': 'ㄲ', 'ng': 'ㅇ', 'ch': 'ㅊ', 'j': 'ㅉ', 'd': 'ㄷ', 'th': 'ㅌ', 't': 'ㄸ',
          'n': 'ㄴ', 'b': 'ㅂ', 'ph': 'ㅍ', 'p': 'ㅃ', 'f': 'ㅍ', 'm': 'ㅁ', 'y': 'ㅇ', 'r': 'ㄹ', 'l': 'ㄹ', 'w': 'ㅇ',
          's': 'ㅅ', 'h': 'ㅎ', 'v': 'ㅇ', 'g': 'ㄲ', 'c': 'ㄲ'},
    vowels={k: v for k, v in _V.items() if k not in ('aw', 'ay', 'oy', 'uy')},
    codas={'k': 'ㄱ', 't': 'ㅅ', 'p': 'ㅂ', 'n': 'ㄴ', 'm': 'ㅁ', 'ng': 'ㅇ', 'd': 'ㅅ', 'b': 'ㅂ', 'ch': 'ㅅ',
           'th': 'ㅅ', 's': 'ㅅ', 'l': 'ㄴ', 'ph': 'ㅂ', 'kh': 'ㄱ', 'j': 'ㅅ', 'r': 'ㄴ', 'g': 'ㄱ', 'c': 'ㄱ'},
    l_double=True,
    pre=[(r'dh', 'th'), (r'bh', 'ph'), (r'v', 'w'), (r'ee', 'i'), (r'oo', 'u'), (r'ou', 'u'), (r'khr', 'khr')],
)

KHMER = Speller(
    cons={'kh': 'ㅋ', 'k': 'ㄲ', 'ng': 'ㅇ', 'ch': 'ㅉ', 'chh': 'ㅊ', 'nh': 'ㄴ', 'd': 'ㄷ', 'th': 'ㅌ', 't': 'ㄸ',
          'n': 'ㄴ', 'b': 'ㅂ', 'ph': 'ㅍ', 'p': 'ㅃ', 'm': 'ㅁ', 'y': 'ㅇ', 'r': 'ㄹ', 'l': 'ㄹ', 'v': 'ㅂ', 'w': 'ㅇ',
          's': 'ㅅ', 'h': 'ㅎ', 'g': 'ㄱ', 'j': 'ㅈ', 'c': 'ㄲ', 'q': 'ㄲ', 'x': 'ㅅ', 'f': 'ㅍ', 'z': 'ㅈ'},
    vowels={**{k: v for k, v in _V.items() if k not in ('aw', 'ay', 'oy', 'uy')},
            'ea': ['ㅔ', 'ㅏ'], 'ei': ['ㅔ', 'ㅣ'], 'ey': ['ㅔ', 'ㅣ'], 'aa': ['ㅏ'], 'oa': ['ㅗ', 'ㅏ'],
            'ou': ['ㅗ', 'ㅜ'], 'au': ['ㅏ', 'ㅜ'], 'aoh': ['ㅏ', 'ㅗ'], 'ie': ['ㅣ', 'ㅔ'],
            'ueu': ['ㅡ'], 'eu': ['ㅡ'], 'oeu': ['ㅓ'], 'uo': ['ㅜ', 'ㅗ'], 'ay': ['ㅏ', 'ㅣ'], 'oy': ['ㅗ', 'ㅣ'],
            'uy': ['ㅜ', 'ㅣ'], 'aay': ['ㅏ', 'ㅣ'], 'ee': ['ㅣ'], 'oo': ['ㅜ']},
    codas={'k': 'ㄱ', 't': 'ㅅ', 'p': 'ㅂ', 'n': 'ㄴ', 'm': 'ㅁ', 'ng': 'ㅇ', 'nh': 'ㄴ', 'ch': 'ㅅ', 'l': 'ㄹ',
           'h': '', 'c': 'ㄱ', 'g': 'ㄱ', 'd': 'ㅅ', 'b': 'ㅂ'},
    l_double=True,
    pre=[(r'([^aeiouh])\1', r'\1'), (r'h$', ''), (r'oh$', 'o')],
)

LAO = Speller(
    cons={'kh': 'ㅋ', 'k': 'ㄲ', 'ng': 'ㅇ', 'ch': 'ㅉ', 'x': 'ㅅ', 'ny': 'ㄴ', 'nh': 'ㄴ', 'd': 'ㄷ', 'th': 'ㅌ',
          't': 'ㄸ', 'n': 'ㄴ', 'b': 'ㅂ', 'ph': 'ㅍ', 'p': 'ㅃ', 'f': 'ㅍ', 'm': 'ㅁ', 'y': 'ㅇ', 'r': 'ㄹ', 'l': 'ㄹ',
          'v': 'ㅂ', 'w': 'ㅇ', 's': 'ㅅ', 'h': 'ㅎ', 'g': 'ㄱ', 'j': 'ㅈ', 'z': 'ㅈ', 'c': 'ㄲ', 'q': 'ㄲ'},
    vowels={**{k: v for k, v in _V.items() if k not in ('aw', 'ay', 'oy', 'uy')},
            'ou': ['ㅜ'], 'oo': ['ㅜ'], 'ee': ['ㅣ'], 'eu': ['ㅡ'], 'eua': ['ㅡ', 'ㅏ'], 'ay': ['ㅏ', 'ㅣ'],
            'oy': ['ㅗ', 'ㅣ'], 'uy': ['ㅜ', 'ㅣ'], 'ie': ['ㅣ', 'ㅔ'], 'aa': ['ㅏ'], 'arm': ['ㅏ'], 'ar': ['ㅏ'],
            'iaw': ['ㅣ', 'ㅏ', 'ㅗ'], 'ao': ['ㅏ', 'ㅗ']},
    codas={'k': 'ㄱ', 't': 'ㅅ', 'p': 'ㅂ', 'n': 'ㄴ', 'm': 'ㅁ', 'ng': 'ㅇ', 'd': 'ㅅ', 'b': 'ㅂ', 'g': 'ㄱ',
           'c': 'ㄱ', 'h': ''},
    l_double=True,
    pre=[(r'([^aeiou])\1', r'\1'), (r'arm', 'am'), (r'ar$', 'a'), (r'(?<=[aeiou][^aeiou])e$', ''),
         (r'or(?![aeiou])', 'o'), (r'y(?![aeiou])', 'i')],
)
# 라오어는 ㄲ ㄸ ㅃ 대신 거센소리로 흔히 쓴다(팍세, 비엔티안)
for _k, _c in (('k', 'ㅋ'), ('t', 'ㅌ'), ('p', 'ㅍ'), ('ch', 'ㅊ'), ('c', 'ㅋ'), ('q', 'ㅋ')):
    LAO.cons[_k] = _c

MONGOL = Speller(
    cons={'b': 'ㅂ', 'v': 'ㅂ', 'w': 'ㅂ', 'g': 'ㄱ', 'd': 'ㄷ', 'j': 'ㅈ', 'z': 'ㅈ', 'k': 'ㅋ', 'l': 'ㄹ', 'm': 'ㅁ',
          'n': 'ㄴ', 'p': 'ㅍ', 'r': 'ㄹ', 's': 'ㅅ', 't': 'ㅌ', 'f': 'ㅍ', 'x': 'ㅎ', 'kh': 'ㅎ', 'h': 'ㅎ',
          'c': 'ㅊ', 'ch': 'ㅊ', 'sh': 'ㅅ', 'y': 'ㅇ', 'q': 'ㅊ', 'ŋ': 'ㅇ'},
    vowels={'a': ['ㅏ'], 'e': ['ㅔ'], 'i': ['ㅣ'], 'o': ['ㅗ'], 'u': ['ㅜ'], 'o\'': ['ㅜ'], 'u\'': ['ㅜ'],
            'ai': ['ㅏ', 'ㅣ'], 'ei': ['ㅔ', 'ㅣ'], 'oi': ['ㅗ', 'ㅣ'], 'ui': ['ㅜ', 'ㅣ'], 'ii': ['ㅣ'],
            'aa': ['ㅏ'], 'ee': ['ㅔ'], 'oo': ['ㅗ'], 'uu': ['ㅜ'], 'o\'o\'': ['ㅜ'], 'u\'u\'': ['ㅜ'], 'ia': ['ㅣ', 'ㅏ'],
            'ya': ['ㅑ'], 'yu': ['ㅠ'], 'ye': ['ㅖ'], 'yo': ['ㅛ']},
    codas={'n': 'ㄴ', 'm': 'ㅁ', 'l': 'ㄹ', 'ŋ': 'ㅇ', 'g': 'ㄱ', 'b': 'ㅂ'},
    glides=('y',),
    l_double=True,
    pre=[(r'([^aeiou\'])\1', r'\1'), (r'ng(?=[aeiou])', 'ŋg'), (r'ng', 'ŋ')],
)


def _mongol_word(w):
    w = w.lower().replace('’', "'")
    # 몽골어 마지막 n은 [ŋ]: 바양, 다르항 (언론 표기)
    s = MONGOL.word(w)
    return s


def mongol_place(n):
    return ''.join(_mongol_word(w) for w in re.split(r'[\s\-]+', n) if w)


def thai_place(n):
    prefix = ''
    if n.startswith('Mueang '):
        prefix, n = '므앙', n[7:]
    if n.startswith('Amphoe '):
        n = n[7:]
    return prefix + THAI.name(n)


def khmer_place(n):
    return KHMER.name(n)


def lao_place(n):
    # 라오어 낱말 첫머리 ng는 '응'(응오이, 응아)
    return ''.join(('응' + LAO.word(w[2:]) if w.lower().startswith('ng') else LAO.word(w))
                   for w in re.split(r"[\s\-'’]+", n) if w)
