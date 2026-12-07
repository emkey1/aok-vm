#!/usr/bin/env python3
# unagen.py [OUT.bin] -- a PowerPC "firmware" (-M mac99 -bios), as machine code, that tries unaligned loads and
# stores at every byte offset across a page boundary, where the two pages are not adjacent in physical memory
# (the gadgets' TLB probe, target/ppc/tcg/aok/gadgets.S tlb_probe: an access inside its page is done in place,
# one that crosses goes to C). No assembler, no OS. Translation on through a hashed page table:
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

B = 0x40001000                                  # the loads' boundary
for rep in range(2):                            # the second time round, each page's entry is in the TLB
    for o in range(-12, 13):
        ea = B + o
        m.extend(li32(3, ea) + li32(4, ea - 0x100) + [li(5, 0x100)])
        m.append(D(40, 6, 0, 3)); res(6, f'lhz {o}', rd(ea, 2))
        m.append(D(42, 6, 0, 3)); res(6, f'lha {o}', sx(rd(ea, 2), 16) & 0xffffffff)
        m.append(D(32, 6, 0, 3)); res(6, f'lwz {o}', rd(ea, 4))
        m.append(X(23, 6, 4, 5)); res(6, f'lwzx {o}', rd(ea, 4))
        m.append(X(279, 6, 4, 5)); res(6, f'lhzx {o}', rd(ea, 2))
        v = rd(ea, 4); m.append(X(534, 6, 4, 5)); res(6, f'lwbrx {o}', int.from_bytes(v.to_bytes(4, 'big'), 'little'))
        v = rd(ea, 2); m.append(X(790, 6, 4, 5)); res(6, f'lhbrx {o}', int.from_bytes(v.to_bytes(2, 'big'), 'little'))
        m.extend([addi(7, 4, 0), D(33, 6, 0x100, 7)]); res(6, f'lwzu {o}', rd(ea, 4)); res(7, f'lwzu ra {o}', ea)
        m.extend([addi(7, 4, 0), D(43, 6, 0x100, 7)]); res(6, f'lhau {o}', sx(rd(ea, 2), 16) & 0xffffffff)
        res(7, f'lhau ra {o}', ea)
        m.append(D(50, 1, 0, 3)); resf(1, f'lfd {o}', rd(ea, 8))
        m.append(X(599, 1, 4, 5)); resf(1, f'lfdx {o}', rd(ea, 8))
        m.append(D(48, 1, 0, 3)); resf(1, f'lfs {o}', None)

S = 0x40003000                                  # the stores' boundary
PAT = 0xa5a5a5a5
VAL = 0x11223344
F64 = 0x1122334455667788
m.extend(li32(8, VAL) + li32(9, PAT) + li32(10, RES - 8) + li32(11, F64 >> 32) + li32(12, F64 & 0xffffffff) +
         [D(STW, 11, 0, 10), D(STW, 12, 4, 10), D(50, 2, 0, 10)])        # f2 = F64
def store_case(name, insns, ea, nbytes, value_bytes):
    # the 16 bytes from S - 8 set to PAT (aligned stores, in place), the store, the four words read back
    m.extend(li32(13, S - 8) + [D(STW, 9, 0, 13), D(STW, 9, 4, 13), D(STW, 9, 8, 13), D(STW, 9, 12, 13)])
    m.extend(li32(3, ea) + li32(4, ea - 0x100) + [li(5, 0x100)])
    m.extend(insns)
    m.extend([D(LWZ, 6, 0, 13)]);
    img = bytearray(PAT.to_bytes(4, 'big') * 4)
    for i in range(nbytes):
        img[ea - (S - 8) + i] = value_bytes[i]
    for k in range(4):
        m.append(D(LWZ, 6, 4 * k, 13)); res(6, f'{name} word {k}', int.from_bytes(img[4 * k:4 * k + 4], 'big'))
for rep in range(2):
    for o in range(-8, 8):                      # every store stays within the 16 bytes from S - 8
        ea = S + o
        v4, v2 = VAL.to_bytes(4, 'big'), (VAL & 0xffff).to_bytes(2, 'big')
        if o <= 6:
            store_case(f'sth {o}', [D(44, 8, 0, 3)], ea, 2, v2)
            store_case(f'sthbrx {o}', [X(918, 8, 4, 5)], ea, 2, v2[::-1])
        if o <= 4:
            store_case(f'stw {o}', [D(36, 8, 0, 3)], ea, 4, v4)
            store_case(f'stwx {o}', [X(151, 8, 4, 5)], ea, 4, v4)
            store_case(f'stwbrx {o}', [X(662, 8, 4, 5)], ea, 4, v4[::-1])
            store_case(f'stwu {o}', [addi(7, 4, 0), D(37, 8, 0x100, 7)], ea, 4, v4)
            res(7, f'stwu ra {o}', ea)
        if o <= 0:
            store_case(f'stfd {o}', [D(54, 2, 0, 3)], ea, 8, F64.to_bytes(8, 'big'))
            store_case(f'stfdx {o}', [X(727, 2, 4, 5)], ea, 8, F64.to_bytes(8, 'big'))
# what a probe gone wrong would have written: the page after the first store page, physically
m.extend(li32(13, 0x261000))
for k in range(4):
    m.append(D(LWZ, 6, 4 * k, 13))
    a = 0x261000 + 4 * k
    res(6, f'0x261000 untouched {k}', mem[a] << 24 | mem[a + 1] << 16 | mem[a + 2] << 8 | mem[a + 3])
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
