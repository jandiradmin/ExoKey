#!/usr/bin/env python3
"""Word forms of a Hunspell dictionary, for the ones `unmunch` can't read (UTF-8 or two-letter flags: fr, pt_BR, pt_PT):
tools/expand_hunspell.py data/raw/fr > data/raw/fr_forms.txt
Endings (also an ending after an ending) and prefixes of the bare word. Left out: forms with a clitic or an elision ("amá-lo",
"l'homme"; the keyboard takes those apart itself) and words marked as forbidden or as a stem only."""
import re, sys

base = sys.argv[1]
flag_mode, special = '', {}
sfx, pfx = {}, {}


def flags(s):
    if flag_mode == 'long':
        return [s[i:i + 2] for i in range(0, len(s) - 1, 2)]
    if flag_mode == 'num':
        return s.split(',')
    return list(s)


with open(base + '.aff', encoding='utf-8-sig') as f:
    for line in f:
        t = line.split()
        if len(t) < 2:
            continue
        if t[0] == 'FLAG':
            flag_mode = t[1].lower()
        elif t[0] in ('NEEDAFFIX', 'FORBIDDENWORD', 'ONLYINCOMPOUND'):
            special[t[0]] = t[1]
        elif t[0] in ('SFX', 'PFX') and len(t) >= 5:
            strip = '' if t[2] == '0' else t[2]
            add, _, more = t[3].partition('/')
            add = '' if add == '0' else add
            if '-' in add or "'" in add:
                continue
            cond = '' if t[4] == '.' else t[4]
            rx = re.compile(cond + '$' if t[0] == 'SFX' else cond) if cond else None
            (sfx if t[0] == 'SFX' else pfx).setdefault(t[1], []).append((strip, add, flags(more), rx))

bad = {special[k] for k in ('FORBIDDENWORD', 'ONLYINCOMPOUND') if k in special}
stem_only = special.get('NEEDAFFIX')
out = set()


def endings(w, fl, depth):
    for x in fl:
        for strip, add, more, rx in sfx.get(x, ()):
            if strip and not w.endswith(strip) or rx and not rx.search(w):
                continue
            n = w[:len(w) - len(strip)] + add
            if stem_only not in more:
                out.add(n)
            if more and depth < 2:
                endings(n, more, depth + 1)


with open(base + '.dic', encoding='utf-8-sig') as f:
    next(f)
    for line in f:
        head = re.split(r'[\t ]', line.rstrip('\n'), maxsplit=1)[0]
        w, _, fl = head.partition('/')
        if not w or not any(c.isalpha() for c in w):
            continue
        fl = flags(fl)
        if bad & set(fl):
            continue
        if stem_only not in fl:
            out.add(w)
        endings(w, fl, 1)
        for x in fl:
            for strip, add, _, rx in pfx.get(x, ()):
                if w.startswith(strip) and not (rx and not rx.match(w)):
                    out.add(add + w[len(strip):])
sys.stdout.write('\n'.join(sorted(out)) + '\n')
