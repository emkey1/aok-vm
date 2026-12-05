#!/usr/bin/env python3
# stitch-a64.py NM PAIRS_H HOST_H PROFILE... [--boot=BOOT] [--dump=K:OUT] [--maxlen=32] [--no-shape]
# The arm64/riscv64 engines' stitch table from QEMU_AOK_TBCOUNT profiles (translate-a64.c's format):
# "base LOOKUP REG_BASE", then "entries pc" and each step as ~0 and its words. Runs are steps of one
# gadget and its operands (NP_ of pairs.h), the last may be any gadget with a body; each step after a
# run's first gets "+n"/"+m" when its operand names the register the step before wrote (aok_gen_stitch).
import sys, re, collections
nmf, pairsf, hostf = sys.argv[1:4]; files = [a for a in sys.argv[4:] if not a.startswith('--')]
opt = lambda k, d: next((a[len(k) + 3:] for a in sys.argv if a.startswith('--' + k + '=')), d)
MAXLEN = int(opt('maxlen', '32')); ANYLAST = '--any-last' in sys.argv; SHAPES = '--no-shape' not in sys.argv
PREFIX = opt('prefix', 'aok_gadget_a64_')
src = open(pairsf).read()
fam = dict(re.findall(r'^#define F_(\w+) (.*)$', src, re.M))  # (riscv64: F_ is 1)
np = {k: int(v) for k, v in re.findall(r'^#define NP_(\w+) (\d+)\s*$', src, re.M)}
res = {k: v.strip() for k, v in re.findall(r'^#define R_(\w+) (.*)$', src, re.M)}
for k, v in re.findall(r'^#define HR_(\w+) (\d+)\s*$', src, re.M):     # (riscv64: HR_ only; the result is in x12)
    if v == '1': res.setdefault(k, '12')
kk = {k: int(v) for k, v in re.findall(r'^#define K_(\w+) (\d+)\s*$', src, re.M)}
ops = {k: [(int(i), t) for i, t in re.findall(r'\{(\d+), (PAIR_OP_\w+)\}', v)] for k, v in re.findall(r'^#define OPS_(\w+) (.*)$', src, re.M)}
host = {k for k, v in re.findall(r'^#define HOST_(\w+) (\d)', open(hostf).read(), re.M) if v == '1'}
P = {p for p in re.findall(r'^FUSE2\((\w+), (\w+)\)', src, re.M) if p[0] in host and p[1] in host}
body = lambda g: g in fam and g in host
sym = {}
for l in open(nmf):
    p = l.split()
    if len(p) == 3 and p[1] in 'Tt': sym[int(p[0], 16)] = p[2].lstrip('_')
look = [a for a, n in sym.items() if n == PREFIX + 'lookup'][0]
M = 0xffffffffffffffff
def opslot(w, kind, rb):
    if kind == 'PAIR_OP_SLOT': return w
    if kind == 'PAIR_OP_REG': return rb + 8 * (w & 31)
    if kind == 'PAIR_OP_REG8': return rb + 8 * ((w >> 8) & 31)
    if kind == 'PAIR_OP_REG_NOT31': return None if (w & 31) == 31 else rb + 8 * (w & 31)
def load(path):
    f = open(path); h = f.readline().split(); slide = int(h[1], 16) - look; rb = int(h[2], 16)
    def name(a):
        n = sym.get(a - slide)
        return n[len(PREFIX):] if n and n.startswith(PREFIX) else None
    out = []
    for line in f:
        w = line.split()
        if len(w) < 3: continue
        n = int(w[0]); words = [int(x, 16) for x in w[2:]]
        steps = []; cur = None
        for x in words:
            if x == M: cur = []; steps.append(cur)
            elif cur is not None: cur.append(x)
        S = []                  # (token or None, single)
        for i, st in enumerate(steps):
            g = name(st[0]) if st else None
            if g is None or (not body(g) and not ANYLAST): S.append((None, False)); continue
            single = g in np and len(st) == 1 + np[g]
            t = g
            if SHAPES and i and S[-1][0] is not None and S[-1][1]:
                pg = S[-1][0].split('+')[0]; prev = steps[i - 1]
                if res.get(pg, '_') != '_':
                    for k, (idx, kind) in enumerate(ops.get(g, [])[:kk.get(g, 0)]):
                        if 1 + idx < len(st) and opslot(st[1 + idx], kind, rb) == prev[1]:
                            t = g + ('+n' if k == 0 else '+m'); break
            S.append((t, single))
        out.append((n, S))
    return out
def runs(S):                    # (a, b): S[a:b-1] single middles, S[b-1] the last
    out = []; i = 0
    while i < len(S):
        if S[i][0] is None or not S[i][1]: i += 1; continue
        j = i
        while j < len(S) and S[j][0] is not None and S[j][1]: j += 1
        if j < len(S) and S[j][0] is not None and (ANYLAST or S[j][0].split('+')[0] in np or j == len(S) - 1): j += 1
        if j - i >= 2: out.append((i, j))
        i = j
    return out
def pairmarks(toks):
    fused = [False] * len(toks); i = 0
    while i + 1 < len(toks):
        if (toks[i].split('+')[0], toks[i + 1].split('+')[0]) in P: fused[i + 1] = True; i += 2
        else: i += 1
    return fused
def chunks(key):                # keys of at most MAXLEN, the first token without a shape
    out = []
    for a in range(0, len(key), MAXLEN):
        c = list(key[a:a + MAXLEN])
        if len(c) >= 2: c[0] = c[0].split('+')[0]; out.append(tuple(c))
    return out
def blocks(path):
    c = collections.Counter()
    for n, S in load(path):
        for a, b in runs(S):
            key = [t for t, _ in S[a:b]]; key[0] = key[0].split('+')[0]
            c[tuple(key)] += n
    return c
BOOT = blocks(opt('boot', '')) if opt('boot', '') else collections.Counter()
sc = collections.Counter(); summ = []
for path in files:
    tag = path.split('/')[-1].rsplit('.', 1)[0]
    c = blocks(path); disp = 0; sav = collections.Counter()
    for key, n in c.items():
        n -= BOOT.get(key, 0)
        if n <= 0: continue
        for ch in chunks(key):
            fm = pairmarks(ch); pd = sum(1 for k in range(len(ch)) if not (k and fm[k]))
            sav[ch] += n * (pd - 1)
    tot = sum(sav.values()) or 1
    for k, v in sav.items(): sc[k] += v / tot
    summ.append((tag, tot))
for tag, tot in summ: print('%-10s dispatches a full table would save: %.1fM' % (tag, tot / 1e6))
K, out = opt('dump', '1024:stitch-table.txt').split(':')
top = [k for k, _ in sc.most_common(int(K))]
open(out, 'w').write(''.join(' '.join(k) + '\n' for k in top))
L = [len(k) for k in top]; F = sum(1 for k in top for t in k if '+' in t)
print('wrote %s: %d runs, mean length %.1f, longest %d, %d bodies, %d forwarding' % (out, len(top), sum(L) / max(1, len(L)), max(L or [0]), sum(L), F))
