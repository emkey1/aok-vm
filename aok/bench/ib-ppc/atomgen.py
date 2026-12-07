#!/usr/bin/env python3
# atomgen.py [OUT.bin] -- unagen.py's PowerPC "firmware" (-M mac99 -bios), here trying lwarx and stwcx. (the
# gadgets ppc_lwarx and ppc_stwcx, target/ppc/tcg/aok/gadgets.S): a reservation kept and lost, the word changed
# between the two, CR0 with XER[SO] clear and set, rA 0 and not. Each case twice: the first time the page's
# entry is not in the TLB (the C path), the second it is (the gadget's own). Translation on through a hashed
# page table, as unagen.py's:
#   EA 0x40000000 -> PA 0x210000, EA 0x40001000 -> PA 0x250000  (the loads' pair; 0x211000 holds other bytes)
#   EA 0x40002000 -> PA 0x260000, EA 0x40003000 -> PA 0x220000  (the stores' pair; 0x261000 is watched)
# Each observation is a word from 0x8000 on; unacheck.py reads them from the monitor's "xp" and checks each
# against what big-endian memory must give (and the two engines against each other).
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

mem = {}                                        # what physical memory holds: the oracle's copy
def byte(pa): return (pa * 7 + 0x13) & 0xff
def fill(pa, n):
    for a in range(pa, pa + n, 4):
        w = byte(a) << 24 | byte(a + 1) << 16 | byte(a + 2) << 8 | byte(a + 3)
        put(a, w)
        for i in range(4):
            mem[a + i] = byte(a + i)

LP = {0x40000000: 0x210000, 0x40001000: 0x250000}
SP = {0x40002000: 0x260000, 0x40003000: 0x220000}
def pa_of(ea):
    for t in (LP, SP):
        if ea & ~0xfff in t:
            return t[ea & ~0xfff] | ea & 0xfff
    raise ValueError(hex(ea))

# real mode: the page table, the data, the result area
m.extend(li32(3, HTAB) + li32(4, 0x4000) + [mtspr(CTR, 4), li(5, 0), D(STW, 5, 0, 3), addi(3, 3, 4), bdnz(-8)])
for ea, pa in list(LP.items()) + list(SP.items()):
    a, w0, w1 = pte(0x104, ea, pa)
    put(a, w0); put(a + 4, w1)
fill(0x210fc0, 64); fill(0x211000, 64); fill(0x250000, 64)      # 0x211000: what a probe gone wrong would read
fill(0x260fc0, 64); fill(0x261000, 64); fill(0x220000, 64)
m.extend(li32(3, HTAB) + [mtspr(SDR1, 3)])
for n in range(16):
    m.extend(li32(5, 0x100 + n) + [mtsr(n, 5)])
for u, l, vu, vl in ((IBAT0U, IBAT0L, 0xfff0001f, 0xfff00002), (IBAT1U, IBAT1L, 0x00001fff, 0x00000002),
                     (DBAT0U, DBAT0L, 0x00001fff, 0x00000002), (DBAT1U, DBAT1L, 0xfff0001f, 0xfff00002)):
    m.extend(li32(3, vl) + [mtspr(l, 3)] + li32(3, vu) + [mtspr(u, 3)])
m.append(ISYNC)
m.extend(li32(3, here() + 4 * 8) + [mtspr(SRR0, 3)] + li32(3, 0x2070) + [mtspr(SRR1, 3), RFI, SPIN])  # FP IR DR IP

# r30: the next result's address
m.extend(li32(30, RES))
want = []                                       # (what, expected word or None: only the engines compared)
def res(reg, what, exp):
    m.extend([D(STW, reg, 0, 30), addi(30, 30, 4)]); want.append((what, exp))
def resf(freg, what, exp):                      # an FPR's 64 bits, as two words
    m.extend([D(STFD, freg, 0, 30), addi(30, 30, 8)])
    want.append((what + ' hi', None if exp is None else exp >> 32))
    want.append((what + ' lo', None if exp is None else exp & 0xffffffff))

def rd(ea, n):                                  # n bytes big-endian from the oracle's memory
    v = 0
    for i in range(n):
        v = v << 8 | mem[pa_of(ea + i)]
    return v
def sx(v, bits): return v - (1 << bits) if v >> (bits - 1) & 1 else v


def mfcr(rd): return 0x7C000026 | rd << 21
LWARX, STWCX = 20, 150
def stwcx(rs, ra, rb): return X(STWCX, rs, ra, rb) | 1
A = 0x40002010                                  # the stores' first page; PA 0x260010
PAT, VAL, OTHER = 0xa5a5a5a5, 0x11223344, 0x55667788
m.extend(li32(8, VAL) + li32(9, PAT) + li32(10, OTHER) + li32(11, A) + li32(12, A + 4) + li32(15, A - 0x100) +
         [li(16, 0x100), li(17, 0)])
def reset_words():                              # A and A + 4 to PAT
    m.extend([D(STW, 9, 0, 11), D(STW, 9, 0, 12)])
def cr(what, so, eq):
    m.append(mfcr(6)); res(6, what, (0x20000000 if eq else 0) | (0x10000000 if so else 0))
def words(what, a, b):
    m.append(D(LWZ, 6, 0, 11)); res(6, what + ' A', a)
    m.append(D(LWZ, 6, 0, 12)); res(6, what + ' A+4', b)
for rep in range(2):
    for so in (0, 1):
        m.extend(li32(14, so << 31) + [mtspr(1, 14)])          # XER: SO
        t = f'{rep}/so{so}'
        # the first time round, the page's entry out of the TLB (tlbie) just before the lwarx and again before
        # the stwcx.: both go to C (the gadgets' slow path)
        def drop():
            if rep == 0:
                m.extend([0x7C000264 | 11 << 11, SYNC])
        reset_words()
        drop(); m.extend([X(LWARX, 6, 0, 11)]); res(6, f'{t} lwarx rA0', PAT)
        drop(); m.append(stwcx(8, 0, 11)); cr(f'{t} stwcx kept', so, 1); words(f'{t} stwcx kept', VAL, PAT)
        m.append(stwcx(10, 0, 11)); cr(f'{t} stwcx none', so, 0); words(f'{t} stwcx none', VAL, PAT)
        reset_words()
        m.extend([X(LWARX, 6, 15, 16)]); res(6, f'{t} lwarx rA', PAT)
        m.append(stwcx(8, 0, 12)); cr(f'{t} stwcx other', so, 0); words(f'{t} stwcx other', PAT, PAT)
        m.extend([X(LWARX, 6, 0, 11), D(STW, 10, 0, 11)])
        m.append(stwcx(8, 0, 11)); cr(f'{t} stwcx changed', so, 0); words(f'{t} stwcx changed', OTHER, PAT)
        reset_words()
        m.extend([X(LWARX, 6, 0, 11), D(STW, 9, 0, 11)])   # the same word stored back: QEMU's compare passes
        m.append(stwcx(8, 15, 16)); cr(f'{t} stwcx same', so, 1); words(f'{t} stwcx same', VAL, PAT)
        reset_words()
        m.extend([X(LWARX, 6, 0, 11), X(LWARX, 7, 0, 12)])
        res(7, f'{t} lwarx 2nd', PAT)
        m.append(stwcx(8, 0, 11)); cr(f'{t} stwcx moved', so, 0); words(f'{t} stwcx moved', PAT, PAT)
        # the failed stwcx. gave the reservation up too: nothing reserved now
        m.append(stwcx(10, 0, 12)); cr(f'{t} stwcx after', so, 0); words(f'{t} stwcx after', PAT, PAT)
        m.extend([X(LWARX, 7, 0, 12)]); m.append(stwcx(10, 0, 12))
        cr(f'{t} stwcx 2nd', so, 1); words(f'{t} stwcx 2nd', PAT, OTHER)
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
out = sys.argv[1] if len(sys.argv) > 1 else 'unatest.bin'
open(out, 'wb').write(rom)
import json
json.dump(want, open(out + '.want.json', 'w'))
print(len(rom), 'bytes;', len(m), 'words of main;', NRES, 'results')
