#!/usr/bin/env python3
"""Packs a keyboard language for downloading in the iPhone app: tools/pack_language.py es 1 → build/languages/es-1.exolang
(data/dict/<lang>.exd, .unverified, .names + .shortnames, ios/Resources/<lang>.ngr if there is one) and prints the size and
SHA-256 for ios/Shared/LanguagePack.swift."""
import hashlib, json, os, sys, zlib
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
lang, ver = sys.argv[1], int(sys.argv[2])
D = os.path.join(ROOT, 'data/dict', lang + '.')
def lines(*names):
    out = set()
    for n in names:
        with open(D + n, encoding='utf-8') as f:
            out |= {w for w in f.read().split('\n') if w}
    return '\n'.join(sorted(out, key=lambda w: w.encode())).encode() + b'\n'
files = [('exd', open(D + 'exd', 'rb').read()), ('unv', lines('unverified')), ('nam', lines('names', 'shortnames'))]
ngr = os.path.join(ROOT, 'ios/Resources', lang + '.ngr')
if os.path.exists(ngr):
    files.append(('ngr', open(ngr, 'rb').read()))
raw = json.dumps([[e, len(b)] for e, b in files]).encode() + b'\n' + b''.join(b for _, b in files)
z = zlib.compressobj(9, zlib.DEFLATED, -15)          # raw deflate: what Foundation calls .zlib
packed = z.compress(raw) + z.flush()
out = os.path.join(ROOT, 'build/languages')
os.makedirs(out, exist_ok=True)
with open(os.path.join(out, f'{lang}-{ver}.exolang'), 'wb') as f:
    f.write(packed)
print(f'{lang}-{ver}.exolang: {[(e, len(b)) for e, b in files]}\nversion: {ver}, bytes: {len(packed)}, sha256: "{hashlib.sha256(packed).hexdigest()}"')
