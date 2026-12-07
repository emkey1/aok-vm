#!/usr/bin/env python3
# linkgen.py [OUT.bin] -- unagen.py's PowerPC "firmware" (-M mac99 -bios), here for the indirect branches' links
# (target/ppc/tcg/aok/gadgets.S aok_ppc_lookup_link): one bctrl site in a loop calls small functions, each
# returning by blr, while the test rewrites a function's code, remaps the page a function is called at to other
# physical code (its PTE, then tlbie), and alternates targets at the site. A link that outlived any of those
# would run the old code: each call's r3 is a result, checked and compared with TCG's.
import struct, sys

# MAIN past 0xfff04000-0xfff07fff, where mac99 maps its NVRAM over the ROM
ROM, MAIN, FAIL, RES, HTAB = 0xfff00000, 0x8000, 0x1800, 0x8000, 0x100000
def sprf(n): return (n & 0x1f) << 16 | (n >> 5) << 11
def mtspr(n, rs): return 0x7C0003A6 | rs << 21 | sprf(n)
def mfspr(rd, n): return 0x7C0002A6 | rd << 21 | sprf(n)
def lis(rd, v): return 0x3C000000 | rd << 21 | (v & 0xffff)
def ori(ra, rs, v): return 0x60000000 | rs << 21 | ra << 16 | (v & 0xffff)
def li32(rd, v): return [lis(rd, v >> 16), ori(rd, rd, v & 0xffff)]
def li(rd, v): return 0x38000000 | rd << 21 | (v & 0xffff)
def addi(rd, ra, v): return 0x38000000 | rd << 21 | ra << 16 | (v & 0xffff)
def D(op, rt, d, ra): return op << 26 | rt << 21 | ra << 16 | (d & 0xffff)
def X(xo, rt, ra, rb): return 31 << 26 | rt << 21 | ra << 16 | rb << 11 | xo << 1
def mtsr(sr, rs): return 0x7C0001A4 | rs << 21 | sr << 16
def bdnz(off): return 0x42000000 | (off & 0xfffc)
def b(off): return 0x48000000 | (off & 0x03fffffc)
SPIN, ISYNC, SYNC, RFI = 0x48000000, 0x4C00012C, 0x7C0004AC, 0x4C000064
SDR1, SRR0, SRR1, CTR, DAR = 25, 26, 27, 9, 19
IBAT0U, IBAT0L, IBAT1U, IBAT1L, DBAT0U, DBAT0L, DBAT1U, DBAT1L = 528, 529, 530, 531, 536, 537, 538, 539
STW, STFD, LWZ = 36, 54, 32

used = {}
def pte(vsid, ea, pa):
    h = (vsid & 0x7ffff) ^ ((ea >> 12) & 0xffff)
    g = HTAB + ((h & 0x3ff) << 6)
    slot = used.get(g, 0); used[g] = slot + 1
    return g + 8 * slot, 0x80000000 | vsid << 7 | ((ea >> 22) & 0x3f), pa | 0x180 | 2


m = []
def here(): return ROM + MAIN + 4 * len(m)
def put(addr, val): m.extend(li32(3, addr) + li32(4, val) + [D(STW, 4, 0, 3)])
def LI3(v): return 0x38600000 | (v & 0xffff)
BLR = 0x4E800020

F, T, G = 0x40000000, 0x40001000, 0x40002000          # the functions' EAs
PF, PT1, PT2, PG = 0x210000, 0x250000, 0x260000, 0x270000
TABLE = 0x300000                                        # the loop's steps (real addresses, the DBAT's)

# real mode: the page table, the functions, the steps
m.extend(li32(3, HTAB) + li32(4, 0x4000) + [mtspr(CTR, 4), li(5, 0), D(STW, 5, 0, 3), addi(3, 3, 4), bdnz(-8)])
ptes = {}
for ea, pa in ((F, PF), (T, PT1), (G, PG)):
    a, w0, w1 = pte(0x104, ea, pa)
    ptes[ea] = a
    put(a, w0); put(a + 4, w1)
for pa, v in ((PF, 1), (PT1, 10), (PT2, 20), (PG, 7)):
    put(pa, LI3(v)); put(pa + 4, BLR)

steps = []                       # (store address or 0, value, tlbie EA or 0, call target, expected r3)
code = {PF: 1, PT1: 10, PT2: 20, PG: 7}
where = {F: PF, T: PT1, G: PG}
def call(t, n=1):
    for _ in range(n):
        steps.append((0, 0, 0, t, code[where[t]]))
def write_code(ea, v):           # the function's first insn, through its real address
    pa = where[ea]; code[pa] = v
    steps.append((pa, LI3(v), 0, 0, None))
def remap(ea, pa):
    where[ea] = pa
    steps.append((ptes[ea] + 4, pa | 0x180 | 2, ea, 0, None))
call(F, 4)
write_code(F, 2); call(F, 4)
for _ in range(4):
    call(F); call(G)
call(T, 4)
remap(T, PT2); call(T, 4)
remap(T, PT1); call(T, 4)
write_code(G, 8); call(G, 3)
for _ in range(3):
    call(T); call(F); call(G)
write_code(T, 11); call(T, 3)    # T is at PT1 now: its code changes there
remap(T, PT2); call(T, 3)
for k, (a, v, tl, t, e) in enumerate(steps):
    for i, w in enumerate((a, v, tl, t)):
        put(TABLE + 16 * k + 4 * i, w)
m.extend(li32(3, HTAB) + [mtspr(SDR1, 3)])
for n in range(16):
    m.extend(li32(5, 0x100 + n) + [mtsr(n, 5)])
for u, l, vu, vl in ((IBAT0U, IBAT0L, 0xfff0001f, 0xfff00002), (IBAT1U, IBAT1L, 0x00001fff, 0x00000002),
                     (DBAT0U, DBAT0L, 0x00001fff, 0x00000002), (DBAT1U, DBAT1L, 0xfff0001f, 0xfff00002)):
    m.extend(li32(3, vl) + [mtspr(l, 3)] + li32(3, vu) + [mtspr(u, 3)])
m.append(ISYNC)
m.extend(li32(3, here() + 4 * 8) + [mtspr(SRR0, 3)] + li32(3, 0x2070) + [mtspr(SRR1, 3), RFI, SPIN])  # FP IR DR IP


# r30: the next result's address; r20: the next step; r24: steps left
m.extend(li32(30, RES))
want = []
def res(reg, what, exp):
    m.extend([D(STW, reg, 0, 30), addi(30, 30, 4)]); want.append((what, exp))
m.extend(li32(20, TABLE) + li32(24, len(steps)))
loop = len(m)
def cmpwi0(r): return 0x2C000000 | r << 16
def beq(off): return 0x41820000 | (off & 0xfffc)
DCBST, ICBI = lambda r: X(54, 0, 0, r), lambda r: X(982, 0, 0, r)
TLBIE = lambda r: 0x7C000264 | r << 11
body = [D(LWZ, 21, 0, 20), cmpwi0(21), beq(4 * 7),                       # a store?
        D(LWZ, 22, 4, 20), D(STW, 22, 0, 21), DCBST(21), SYNC, ICBI(21), ISYNC,
        D(LWZ, 21, 8, 20), cmpwi0(21), beq(4 * 4),                       # a tlbie?
        TLBIE(21), SYNC, ISYNC,
        D(LWZ, 23, 12, 20), cmpwi0(23), beq(4 * 5),                      # a call?
        mtspr(CTR, 23), 0x4E800421,                                      # bctrl
        D(STW, 3, 0, 30), addi(30, 30, 4),
        addi(20, 20, 16), addi(24, 24, -1), cmpwi0(24), 0x4082FFFF & 0]   # bne loop, below
body[-1] = 0x40820000 | ((-4 * (len(body) - 1)) & 0xfffc)
m.extend(body)
for k, (a, v, tl, t, e) in enumerate(steps):
    if t:
        want.append((f'step {k}: call {t:08x}', e))
m.extend(li32(4, 0x444f4e45)); res(4, 'done', 0x444f4e45)
m.append(SPIN)

NRES = len(want)
fail = (li32(29, RES + 4 * NRES) + [mfspr(28, SRR0), D(STW, 28, 4, 29), mfspr(28, DAR), D(STW, 28, 8, 29)] +
        [D(STW, 31, 12, 29)] + li32(28, 0x4641494c) + [D(STW, 28, 0, 29), SPIN])
rom = bytearray(MAIN + 4 * len(m))
def at(off, words):
    for i, w in enumerate(words):
        struct.pack_into('>I', rom, off + 4 * i, w)
at(0x100, [b(MAIN - 0x100)])
for v in range(0x200, 0x1800, 0x100):
    at(v, [li(31, v >> 8), b(FAIL - (v + 4))])
at(FAIL, fail)
at(MAIN, m)
assert len(rom) < 0x100000 and RES + 4 * (NRES + 4) < HTAB
out = sys.argv[1] if len(sys.argv) > 1 else 'linktest.bin'
open(out, 'wb').write(rom)
import json
json.dump(want, open(out + '.want.json', 'w'))
print(len(rom), 'bytes;', len(m), 'words of main;', NRES, 'results')
