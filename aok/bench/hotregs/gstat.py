#!/usr/bin/env python3
# Static fast-path model of each x86 gadget: instructions to the first br,
# which operand words are guest-register offsets read or written in env (x20),
# fixed-offset env accesses, and operand fetches from the stream (x28).
import re, sys, json
dis = open(sys.argv[1]).read().split('\n')
syms = {}       # addr -> name
lines = []      # (addr, text)
for l in dis:
    m = re.match(r'^([0-9a-f]+) <(.*)>:$', l)
    if m:
        syms[int(m.group(1), 16)] = m.group(2); continue
    m = re.match(r'^\s*([0-9a-f]+):\s+(.*)$', l)
    if m:
        lines.append((int(m.group(1), 16), m.group(2).split('//')[0].strip()))
idx = {a: i for i, (a, _) in enumerate(lines)}
reg = r'([xw])(\d+)'
def R(s):
    m = re.fullmatch(r'[xw](\d+)', s.strip()); return int(m.group(1)) if m else None
def imm(s):
    s = s.strip().lstrip('#')
    return int(s, 0)
# distance (insns) from each line to a br, over both ways of a branch
import heapq
def succ(i):
    _, t = lines[i]
    op, _, args = t.partition('\t'); op = op.strip()
    if op in ('br', 'ret', 'blr'):
        return []
    tg = re.search(r'0x([0-9a-f]+)', args)
    if op == 'b':
        x = int(args.split()[0], 16)
        return [idx[x]] if x in idx else []
    if (op.startswith('b.') or op in ('cbz', 'cbnz', 'tbz', 'tbnz')) and tg:
        x = int(tg.group(1), 16)
        r = [i + 1]
        if x in idx: r.append(idx[x])
        return r
    if op == 'bl':
        return [i + 1]
    return [i + 1] if i + 1 < len(lines) else []
pred = {}
for i in range(len(lines)):
    for j in succ(i):
        pred.setdefault(j, []).append(i)
INF = 10**9
dist = [INF] * len(lines)
hq = []
for i, (_, t) in enumerate(lines):
    if t.split('\t')[0].strip() in ('br', 'ret'):
        dist[i] = 1; heapq.heappush(hq, (1, i))
while hq:
    d, i = heapq.heappop(hq)
    if d > dist[i]: continue
    for j in pred.get(i, []):
        c = 0 if lines[j][1].startswith('nop') else (40 if lines[j][1].startswith('bl\t') else 1)
        if d + c < dist[j]:
            dist[j] = d + c; heapq.heappush(hq, (d + c, j))
out = {}
for a, name in syms.items():
    if not name.startswith('_aok_gadget_x86_'):
        continue
    i = idx[a]
    prov = {}           # host reg -> operand index
    ipd = 0             # bytes x28 has moved
    n = 0; opf = 0; acc = []   # acc: (kind 'ld'/'st', operand index or None, fixed off or None, width)
    steps = 0
    while i < len(lines) and steps < 400:
        _, t = lines[i]; steps += 1
        op, _, args = t.partition('\t'); op = op.strip(); args = args.strip()
        if op == 'nop':
            i += 1; continue
        n += 1
        if op in ('br', 'ret', 'blr') :
            break
        sc = succ(i)
        if len(sc) > 1 or op == 'b':
            if not sc: break
            i = min(sc, key=lambda j: dist[j]); continue
        m = re.match(r'(ldp|ldr|ldur|ldrb|ldrh|ldrsw|ldrsh|ldrsb|ldurb|ldurh|ldursw|str|stur|strb|strh|stp|sturb|sturh)$', op)
        if m:
            parts = [p.strip() for p in re.split(r',(?![^\[]*\])', args)]
            mem = [p for p in parts if p.startswith('[')]
            if mem:
                mm = re.match(r'\[(x\d+|sp)(?:,\s*(#?-?[0-9a-fx]+|x\d+|w\d+)(?:,[^\]]*)?)?\](!?)(?:,\s*#(-?[0-9a-fx]+))?', mem[0])
                rest = args[args.index(mem[0]) + len(mem[0]):]
                post = re.match(r'\s*,\s*#(-?0x[0-9a-f]+|-?\d+)', rest)
                base = mm.group(1); off = mm.group(2)
                dsts = [p for p in parts if not p.startswith('[') and not p.startswith('#')]
                w = 8 if (dsts and dsts[0].startswith('x')) else 4
                if op.endswith('b') or op in ('ldrsb', 'ldurb', 'sturb'): w = 1
                if op.endswith('h') or op in ('ldrsh', 'ldurh', 'sturh'): w = 2
                ld = op.startswith('ld')
                if base == 'x28':
                    o = imm(off) if off else 0
                    if ld:
                        for k, d in enumerate(dsts):
                            r = R(d)
                            if r is not None:
                                prov[r] = (ipd + o) // 8 + k
                        opf += 1
                    if post: ipd += imm(post.group(1))
                    if mm.group(3): ipd += o
                elif base == 'x20':
                    if off and off.startswith(('x', 'w')):
                        k = prov.get(R(off))
                        acc.append(('ld' if ld else 'st', k, None, w * (2 if op in ('ldp', 'stp') else 1)))
                    else:
                        o = imm(off) if off else 0
                        acc.append(('ld' if ld else 'st', None, o, w * (2 if op in ('ldp', 'stp') else 1)))
                    if ld:
                        for d in dsts:
                            r = R(d)
                            if r is not None: prov.pop(r, None)
                else:
                    if ld:
                        for d in dsts:
                            r = R(d)
                            if r is not None: prov.pop(r, None)
                i += 1; continue
        # arithmetic on x28
        m = re.match(r'(add|sub)$', op)
        ps = [p.strip() for p in args.split(',')]
        if m and ps and ps[0] == 'x28' and len(ps) >= 3 and ps[1] == 'x28' and ps[2].startswith('#'):
            v = imm(ps[2]); ipd += v if op == 'add' else -v
        elif ps and R(ps[0]) is not None and op not in ('cmp', 'tst', 'cmn', 'ccmp', 'b.ne', 'b.eq') and not op.startswith('b.') and op not in ('cbz', 'cbnz', 'tbz', 'tbnz'):
            if op == 'mov' and len(ps) == 2 and R(ps[1]) in prov:
                prov[R(ps[0])] = prov[R(ps[1])]
            else:
                prov.pop(R(ps[0]), None)
        i += 1
    out['0x%x' % a] = dict(name=name[len('_aok_gadget_x86_'):], n=n, opf=opf, acc=acc)
json.dump(out, open(sys.argv[2], 'w'))
print(len(out), 'gadgets')
