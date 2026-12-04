#!/usr/bin/env python3
# dyn.py g.json tbc.txt LOOKUP_NM_ADDR: weight each gadget's fast path by how
# often its TB was entered; model an in-block cache of guest registers.
import json, sys, collections
g = {int(k, 16): v for k, v in json.load(open(sys.argv[1])).items()}
f = open(sys.argv[2])
base = int(f.readline().split()[1], 16)
slide = base - int(sys.argv[3], 16)
GPR_END = 16 * 8
def kind(off):
    if off is None: return 'unk'
    if 0 <= off < GPR_END: return 'gpr'
    if 0x108 <= off < 0x138: return 'flags'
    if 0x138 <= off < 0x150: return 'tmp'
    if 0x3e0 <= off < 0xd30: return 'xmm'
    return 'other'
T = collections.Counter()
regfreq = collections.Counter()
byg = collections.Counter()
unknown = collections.Counter()
for line in f:
    w = line.split()
    n = int(w[0]); words = [int(x, 16) for x in w[2:]]
    segs = []; cur = None
    for j, x in enumerate(words):
        if x == 0xffffffffffffffff and j + 1 < len(words) and (words[j + 1] - slide) in g:
            cur = []; segs.append(cur)
        elif cur is not None:
            cur.append(x)
    cache = set(); dirty = set()
    flagdirty = 0
    tb = collections.Counter()
    for s in segs:
        ga = s[0] - slide; ops = s[1:]
        G = g.get(ga)
        if G is None:
            unknown[hex(ga)] += n; continue
        tb['disp'] += 1; tb['insn'] += G['n']; tb['opf'] += G['opf']
        byg[G['name']] += n
        for (a, k, fix, wd) in G['acc']:
            off = ops[k] if (k is not None and k < len(ops)) else fix
            if k is not None and k >= len(ops): off = None
            kd = kind(off)
            if kd == 'gpr':
                r = off // 8
                regfreq[r] += n
                if a == 'ld':
                    tb['gpr_ld'] += 1
                    if r in cache: tb['gpr_ld_hit'] += 1
                    cache.add(r)
                else:
                    tb['gpr_st'] += 1
                    cache.add(r); dirty.add(r)
                if k is None: tb['gpr_fixed'] += 1
            elif kd == 'flags':
                tb['fl_' + a] += 1
            else:
                tb[kd + '_' + a] += 1
    tb['gpr_wb'] += len(dirty)
    for k, v in tb.items():
        T[k] += v * n
    T['tb_entries'] += n
print('TB entries %d, gadget dispatches %d (%.1f per entry)' % (T['tb_entries'], T['disp'], T['disp'] / T['tb_entries']))
I = T['insn']
print('host insns on gadget fast paths: %d (%.1f per gadget)' % (I, I / T['disp']))
def pc(x): return '%d (%.1f%% of insns, %.2f per gadget)' % (x, 100 * x / I, x / T['disp'])
print('operand fetches from the stream:', pc(T['opf']))
print('guest GPR loads :', pc(T['gpr_ld']))
print('guest GPR stores:', pc(T['gpr_st']))
print('  of which at fixed offsets (rsp etc.):', pc(T['gpr_fixed']))
print('GPR loads an in-block cache would skip:', pc(T['gpr_ld_hit']))
print('GPR stores left after merging to one write-back per reg per TB:', pc(T['gpr_wb']), ' skipped', pc(T['gpr_st'] - T['gpr_wb']))
for k in sorted(T):
    if k.startswith(('fl_', 'tmp_', 'xmm_', 'other_', 'unk_')):
        print('%-10s' % k, pc(T[k]))
print('dispatch (ldr+add+br per gadget):', pc(3 * T['disp']))
names = 'rax rcx rdx rbx rsp rbp rsi rdi r8 r9 r10 r11 r12 r13 r14 r15'.split()
tot = sum(regfreq.values())
print('GPR accesses by register:', ' '.join('%s %.0f%%' % (names[r], 100 * c / tot) for r, c in regfreq.most_common()))
print('top gadgets:', ' '.join('%s %.1f%%' % (k, 100 * v / T['disp']) for k, v in byg.most_common(25)))
if unknown: print('unknown gadget addrs', unknown.most_common(5))
