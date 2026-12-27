#!/usr/bin/env python3
"""Builds ExoKey binary dictionaries (.exd) from frequency lists + hunspell forms.

Sources (place into data/raw):
  {en,ru,uk}_full.txt          hermitdave/FrequencyWords (CC-BY-SA 4.0)
  {en_US,ru_RU,uk_UA}_forms.txt hunspell `unmunch` output of LibreOffice dictionaries

Format EXD2 (little-endian):
  magic 'EXD2', u32 nWords, u32 nBlocks, u32 blockSize, u32 dataLen
  u32 blockOffsets[nBlocks]
  u32 blockCum[nBlocks+1]        cumulative frequency before each block
  data: block = word0(varint len, bytes, varint freq) + rest(u8 shared, varint sufLen, bytes, varint freq)
Words: normalized, lowercase, sorted by UTF-8 bytes. Frequency: parts per billion (min 1).
"""
import os, re, shutil, struct, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, 'data', 'raw')
OUT = os.path.join(ROOT, 'data', 'dict')
BLOCK = 32

ALPHA = {
    'en': set("abcdefghijklmnopqrstuvwxyz'-"),
    'ru': set("абвгдежзийклмнопрстуфхцчшщъыьэюя-"),
    'uk': set("абвгґдеєжзиіїйклмнопрстуфхцчшщьюя'-"),
    'es': set("abcdefghijklmnopqrstuvwxyzñáéíóúü-"),
}
HUN = {'en': ['en_US'], 'ru': ['ru_RU'], 'uk': ['uk_UA'], 'es': ['es_ES', 'es_MX']}
MINCOUNT = {'en': 5, 'ru': 3, 'uk': 2, 'es': 5}   # for words absent from hunspell
REPEAT3 = re.compile(r'(.)\1\1')
REPEAT4 = re.compile(r'(.)\1\1\1')
COLLAPSE = re.compile(r'(.)\1+')
# short words (2-3 letters) are the main source of false layout matches ("гг", "дл", "кл"):
# keep only Hunspell words with a vowel and at least SHORT_MIN ppb, plus tools/dict_rules/<lang>.keep;
# tools/dict_rules/<lang>.ban removes words of any length.
RULES = os.path.join(ROOT, 'tools', 'dict_rules')
VOWELS = {'en': set('aeiouy'), 'ru': set('аеиоуыэюя'), 'uk': set('аеєиіїоуюя'), 'es': set('aeiouyáéíóú')}
# letters people leave without their mark: "cancion" is "canción" (a letter of its own, ñ, too: "manana")
ACCENTS = {'es': {'a': 'á', 'e': 'é', 'i': 'í', 'o': 'ó', 'u': 'úü', 'n': 'ñ'}}
SHORT_MIN = 1000
APOS = str.maketrans({'\u2019': "'", '\u02bc': "'", '`': "'", '\u00b4': "'"})


def norm(w, lang):
    w = w.strip().lower().translate(APOS)
    if lang == 'ru':
        w = w.replace('ё', 'е')
    return w


def ok(w, lang):
    if not w or len(w) > 32:
        return False
    if w[0] in "'-" or w[-1] in "'-" or '--' in w or "''" in w:
        return False
    return all(c in ALPHA[lang] for c in w)


def rule_list(lang, kind):
    p = os.path.join(RULES, lang + '.' + kind)
    if not os.path.exists(p):
        return set()
    with open(p, encoding='utf-8') as f:
        return {norm(l.split('#')[0], lang) for l in f if l.split('#')[0].strip()}


def varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def merge_unaccented(counts, hun, marks):
    """A word no spelling dictionary has, which becomes one of its words with one or two marks added, is that word
    written without them: it goes, its count is added to the right word (the most frequent one)."""
    def marked(w):
        for i, c in enumerate(w):
            for m in marks.get(c, ''):
                yield w[:i] + m + w[i + 1:]
    n = 0
    for w in [w for w in counts if w not in hun]:
        one = list(marked(w))
        good = [v for v in one if v in hun] or [v for o in one for v in marked(o) if v in hun]
        if good:
            best = max(good, key=lambda v: counts.get(v, 0))
            counts[best] = counts.get(best, 0) + counts.pop(w)
            n += 1
    print('without marks', n, end=' | ')


# unmunch leaves out forms with two endings ("pasta" → "pastilla" → "pastillas"): Hunspell itself is asked about them
CHECK = {'es'}


def accepted(lang, words):
    """Those of the words that Hunspell takes, in lower case."""
    exe = shutil.which('hunspell') or sys.exit('hunspell is needed: brew install hunspell')
    good = set()
    for h in HUN[lang]:
        out = subprocess.run([exe, '-i', 'utf-8', '-l', '-d', os.path.join(RAW, h)], input='\n'.join(words) + '\n',
                             capture_output=True, text=True, check=True).stdout
        bad = set(out.split('\n'))
        good |= {w.lower() for w in words if w not in bad}
    return good


def build(lang):
    hun = set()
    caps = set()     # forms that appear capitalized in Hunspell (proper names)
    for p in [os.path.join(RAW, h + '_forms.txt') for h in HUN[lang]]:
        if not os.path.exists(p):
            continue
        with open(p, encoding='utf-8', errors='ignore') as f:
            for line in f:
                t = line.split('/')[0].split('\t')[0].strip()
                if '=' in t:
                    t = t.rsplit('=', 1)[1]
                raw = t
                t = norm(t, lang)
                if not ok(t, lang):
                    continue
                if raw[:1].isupper() and raw[1:] == raw[1:].lower():
                    caps.add(t)
                else:
                    hun.add(t)
    counts = {}
    with open(os.path.join(RAW, lang + '_full.txt'), encoding='utf-8', errors='ignore') as f:
        for line in f:
            parts = line.rsplit(' ', 1)
            if len(parts) != 2:
                continue
            w = norm(parts[0], lang)
            try:
                c = int(parts[1])
            except ValueError:
                continue
            if not ok(w, lang):
                continue
            if c < MINCOUNT[lang] and w not in hun and w not in caps:
                continue
            # subtitle noise: "дааа", "нееет", "mmm", "chffffff" (3+ same letters in a row)
            if w not in hun and w not in caps and REPEAT3.search(w):
                continue
            counts[w] = counts.get(w, 0) + c
    if lang in CHECK:
        hun |= accepted(lang, [w for w in counts if w not in hun])
        caps |= {w for w in accepted(lang, [w.capitalize() for w in counts if w not in hun and w not in caps])}
    names = caps - hun          # only ever written with a capital letter
    hun |= caps
    if lang in ACCENTS:
        merge_unaccented(counts, hun, ACCENTS[lang])
    total = sum(counts.values()) or 1
    freq = {w: max(1, round(c * 1e9 / total)) for w, c in counts.items()}
    for w in hun:
        freq.setdefault(w, 1)
    # interjections even in Hunspell: "ааа", "бррр", "дуууже", "www" (4+ same letters, or 3+ in a short word)
    for w in [w for w in freq if REPEAT4.search(w) or (REPEAT3.search(w) and len(COLLAPSE.sub(r'\1', w)) <= 4)]:
        del freq[w]
    ban, keep = rule_list(lang, 'ban'), rule_list(lang, 'keep')
    # short names ("яша", "яшу") leave the dictionary with the other rare short words; they are kept apart in
    # <lang>.shortnames (merged into ios/Resources/<lang>.nam): a name must not be "fixed" into another word
    short_names = {n for n in names if n in freq and len(n) == 3 and n.isalpha() and n not in ban}
    dropped = 0
    for w in list(freq):
        if w in keep:
            continue
        short_bad = 2 <= len(w) <= 3 and (w not in hun or freq[w] < SHORT_MIN or not set(w) & VOWELS[lang])
        if w in ban or short_bad:
            del freq[w]
            dropped += 1
    for w in keep:
        freq[w] = max(freq.get(w, 0), SHORT_MIN)
    print(lang, 'rules: dropped', dropped, 'keep', len(keep), 'ban', len(ban), end=' | ')
    words = sorted(freq, key=lambda s: s.encode('utf-8'))

    data = bytearray()
    offsets, cums = [], []
    cum = 0
    prev = b''
    for i, w in enumerate(words):
        b = w.encode('utf-8')
        fr = freq[w]
        if i % BLOCK == 0:
            offsets.append(len(data))
            cums.append(cum)
            data += varint(len(b)) + b + varint(fr)
        else:
            s = 0
            m = min(len(b), len(prev), 255)
            while s < m and b[s] == prev[s]:
                s += 1
            data += bytes([s]) + varint(len(b) - s) + b[s:] + varint(fr)
        cum += fr
        prev = b
    cums.append(cum)
    if cum >= 2 ** 32:
        sys.exit('cum overflow for ' + lang)
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, lang + '.exd'), 'wb') as f:
        f.write(b'EXD2')
        f.write(struct.pack('<IIII', len(words), len(offsets), BLOCK, len(data)))
        f.write(struct.pack('<%dI' % len(offsets), *offsets))
        f.write(struct.pack('<%dI' % len(cums), *cums))
        f.write(data)
    # frequency-list words unknown to Hunspell: slang, rare words and typos ("првиет", "recieve")
    with open(os.path.join(OUT, lang + '.unverified'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(sorted(w for w in counts if w not in hun and w in freq)))
    with open(os.path.join(OUT, lang + '.names'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(sorted(n for n in names if n in freq)))
    with open(os.path.join(OUT, lang + '.shortnames'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(sorted(n for n in short_names if n not in freq)))
    print(lang, 'names', len(names), end=' ')
    print(lang, 'words', len(words), 'hunspell', len(hun), 'freqlist', len(counts),
          'size MB', round(os.path.getsize(os.path.join(OUT, lang + '.exd')) / 1e6, 1))


if __name__ == '__main__':
    for l in (sys.argv[1:] or ['en', 'ru', 'uk']):
        build(l)
