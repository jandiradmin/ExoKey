#!/usr/bin/env python3
"""Next-word base for the iPhone keyboard: which words usually follow one or two words ("доброе" → "утро",
"спасибо большое" → "за").

Input: a plain-text corpus, one sentence or line per line (.txt / .txt.gz), or a Leipzig corpus .tar.gz
(its *-sentences.txt: "id<TAB>sentence"). Only words from the frequency list data/raw/<lang>_full.txt are counted.

Output (ios/Resources/<lang>.ngr): sorted lines "context<TAB>next1 next2 next3", most likely first.

    tools/build_ngrams.py ru corpus/ru.txt.gz
    tools/build_ngrams.py en corpus/eng.tar.gz
"""
import collections, gzip, io, os, re, sys, tarfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VOCAB = 60000            # most frequent words that may appear in pairs
MAX_TOKENS = 400_000_000  # stop after this many words (enough for stable pairs)
PRUNE_EVERY = 30_000_000  # forget pairs/triples seen once, to keep memory flat
MIN_PAIR, MIN_TRIPLE = 25, 10   # how often "ctx next" must occur
MIN_SHARE = 0.03          # and in what share of the context's occurrences
KEEP = 3                  # next words kept per context

WORD = {'ru': re.compile(r"[а-яё]+(?:-[а-яё]+)*"), 'en': re.compile(r"[a-z]+(?:['’][a-z]+)*")}
SENT = re.compile(r"[.!?…;:()\"«»]+|\s[-–—]\s")


def lines(path):
    if path.endswith('.tar.gz'):
        with tarfile.open(path) as t:
            for m in t:
                if m.name.endswith('sentences.txt'):
                    for raw in io.TextIOWrapper(t.extractfile(m), encoding='utf-8', errors='ignore'):
                        yield raw.split('\t', 1)[-1]
        return
    op = gzip.open if path.endswith('.gz') else open
    with op(path, 'rt', encoding='utf-8', errors='ignore') as f:
        yield from f


def main(lang, path):
    vocab = {}
    with open(os.path.join(ROOT, 'data/raw', lang + '_full.txt'), encoding='utf-8') as f:
        for ln in f:
            w = ln.split(' ', 1)[0]
            if WORD[lang].fullmatch(w) and w not in vocab:
                vocab[w] = len(vocab)
                if len(vocab) >= VOCAB:
                    break
    words = list(vocab)
    uni = collections.Counter()
    pairs = collections.Counter()
    triples = collections.Counter()
    word_re = WORD[lang]
    n = 0
    next_prune = PRUNE_EVERY
    t0 = time.time()
    for line in lines(path):
        for part in SENT.split(line.lower().replace('ё', 'е') if lang == 'ru' else line.lower()):
            ids = [vocab.get(w, -1) for w in word_re.findall(part)]
            if len(ids) < 2:
                continue
            n += len(ids)
            for i in range(1, len(ids)):
                b, c = ids[i - 1], ids[i]
                if b < 0 or c < 0:
                    continue
                pairs[b * VOCAB + c] += 1
                uni[b] += 1
                if i >= 2 and ids[i - 2] >= 0:
                    triples[(ids[i - 2] * VOCAB + b) * VOCAB + c] += 1
        if n >= next_prune:
            next_prune += PRUNE_EVERY
            triples = collections.Counter({k: v for k, v in triples.items() if v > 1})
            pairs = collections.Counter({k: v for k, v in pairs.items() if v > 1})
            print(f'{n / 1e6:.0f}M words, {len(pairs)} pairs, {len(triples)} triples, {time.time() - t0:.0f}s', flush=True)
        if n >= MAX_TOKENS:
            break

    # a smaller corpus (Leipzig 1M sentences ≈ 20M words) needs lower counts for the same share of text
    scale = min(1.0, n / 200_000_000)
    min_pair, min_triple = max(5, round(MIN_PAIR * scale)), max(3, round(MIN_TRIPLE * scale))
    # context → [(next, count)]
    ctx = collections.defaultdict(list)
    ctx_total = collections.Counter()
    for k, v in pairs.items():
        ctx_total[k // VOCAB] += v
        if v >= min_pair:
            ctx[words[k // VOCAB]].append((words[k % VOCAB], v, k // VOCAB))
    tri_total = collections.Counter()
    for k, v in triples.items():
        tri_total[k // VOCAB] += v
    for k, v in triples.items():
        if v >= min_triple:
            ab, c = divmod(k, VOCAB)
            a, b = divmod(ab, VOCAB)
            ctx[words[a] + ' ' + words[b]].append((words[c], v, -ab - 1))
    out = []
    for key, lst in ctx.items():
        total = tri_total[-lst[0][2] - 1] if lst[0][2] < 0 else ctx_total[lst[0][2]]
        best = [w for w, v, _ in sorted(lst, key=lambda x: -x[1]) if v >= MIN_SHARE * total][:KEEP]
        # a triple only when it says something the last word alone doesn't ("спасибо большое" → "за")
        if ' ' in key:
            single = [w for w, v, _ in sorted(ctx.get(key.split(' ')[1], []), key=lambda x: -x[1])][:KEEP]
            if best[:2] == single[:2]:
                continue
        if best:
            out.append(key + '\t' + ' '.join(best))
    out.sort(key=lambda s: s.split('\t', 1)[0].encode('utf-8'))
    dst = os.path.join(ROOT, 'ios/Resources', lang + '.ngr')
    with open(dst, 'w', encoding='utf-8') as f:
        f.write('\n'.join(out) + '\n')
    print(f'{lang}: {n / 1e6:.0f}M words → {len(out)} contexts, {os.path.getsize(dst) / 1e6:.1f} MB → {dst}')


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
