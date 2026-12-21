#!/usr/bin/env python3
"""annot.py BASE -- annotate otool -tV PPC disassembly (BASE.dis) with resolved PIC references.

Tracks, per function, registers holding the PIC base (bcl 20,31,X ; mfspr rN,lr) and
addis results, and resolves addi/la/lwz/stw/lbz/... rD,lo(rS) to an absolute address,
named from BASE.cstr (strings) and BASE.nm (symbols). Writes BASE.ann.
"""
import re, sys, bisect

base = sys.argv[1]
syms = {}      # name -> addr
addr2sym = []  # sorted (addr, name)
for l in open(base + '.nm', errors='replace'):
    m = re.match(r'([0-9a-f]{8}) \((\S+),(\S+)\) .*? (\S+)$', l)
    if m:
        a = int(m.group(1), 16); n = m.group(4)
        syms[n] = a; addr2sym.append((a, n, m.group(3)))
addr2sym.sort()
saddr = [a for a, _, _ in addr2sym]
syms['__mh_dylib_header'] = 0; syms['__mh_bundle_header'] = 0; syms['__mh_execute_header'] = 0

cstr = {}
try:
    for l in open(base + '.cstr', errors='replace'):
        m = re.match(r'([0-9a-f]{8})\s+(.*)$', l.rstrip('\n'))
        if m: cstr[int(m.group(1), 16)] = m.group(2)
except FileNotFoundError:
    pass
caddr = sorted(cstr)

mem = {}
try:
    for l in open(base + '.consts', errors='replace'):
        m = re.match(r'([0-9a-f]{8})\t((?:[0-9a-f]{8} ?)+)', l)
        if m:
            ad = int(m.group(1), 16)
            for i, w in enumerate(m.group(2).split()):
                mem[ad + 4 * i] = int(w, 16)
except FileNotFoundError:
    pass

def cfstr(a):
    if a in mem and a + 8 in mem and (mem.get(a + 4, 0) & 0xffffff00) == 0x700 and mem[a + 8] in cstr:
        return '@"%s"' % cstr[mem[a + 8]][:80]
    return None

def name(a):
    c = cfstr(a)
    if c: return c + ' (0x%x)' % a
    if a in mem and cfstr(mem[a]): return '*0x%x -> %s' % (a, cfstr(mem[a]))
    if a in cstr: return '"%s"' % cstr[a][:100]
    i = bisect.bisect_right(caddr, a) - 1
    if i >= 0 and a - caddr[i] < len(cstr[caddr[i]]) + 1:
        return '"%s"+%d' % (cstr[caddr[i]][:60], a - caddr[i])
    i = bisect.bisect_right(saddr, a) - 1
    if i >= 0:
        sa, sn, sec = addr2sym[i]
        off = a - sa
        if off < 0x10000:
            return '%s%s [%s]' % (sn, '+0x%x' % off if off else '', sec)
    return None

def imm(s):
    s = s.strip()
    try:
        return int(s, 0)
    except ValueError:
        pass
    if s in syms: return syms[s]
    m = re.match(r'(\S+)\+(0x[0-9a-f]+|\d+)$', s)
    if m and m.group(1) in syms: return syms[m.group(1)] + int(m.group(2), 0)
    return None

def s16(v):
    v &= 0xffff
    return v - 0x10000 if v & 0x8000 else v

out = open(base + '.ann', 'w')
regs = {}
pend_bcl = None
for l in open(base + '.dis', errors='replace'):
    l = l.rstrip('\n')
    if l and not l[0].isdigit() and l.endswith(':'):
        regs = {}; pend_bcl = None; out.write(l + '\n'); continue
    m = re.match(r'([0-9a-f]{8})\t(\S+)\t?(.*)$', l)
    if not m:
        out.write(l + '\n'); continue
    pc = int(m.group(1), 16); op = m.group(2); args = m.group(3)
    a = [x.strip() for x in args.split(',')] if args else []
    note = None
    if op == 'bcl' and len(a) == 3 and a[0] == '20' and a[1] == '31':
        pend_bcl = int(a[2], 16)
    elif op == 'mfspr' and len(a) == 2 and a[1] == 'lr' and pend_bcl is not None:
        regs[a[0]] = pend_bcl; pend_bcl = None
    elif op == 'addis' and len(a) == 3:
        src = regs.get(a[1]); v = imm(a[2])
        if src is not None and v is not None:
            regs[a[0]] = (src + (s16(v) << 16)) & 0xffffffff
        elif a[1] == '0' and v is not None:
            regs[a[0]] = (s16(v) << 16) & 0xffffffff
        else:
            regs.pop(a[0], None)
    elif op in ('lis',) and len(a) == 2:
        v = imm(a[1])
        if v is not None: regs[a[0]] = (s16(v) << 16) & 0xffffffff
        else: regs.pop(a[0], None)
    elif op in ('addi', 'la') and len(a) == 3:
        src = regs.get(a[1]); v = imm(a[2])
        if src is not None and v is not None:
            t = (src + s16(v)) & 0xffffffff
            note = name(t) or '0x%x' % t
            regs[a[0]] = t
        else:
            regs.pop(a[0], None)
    elif op == 'ori' and len(a) == 3:
        src = regs.get(a[1]); v = imm(a[2])
        if src is not None and v is not None and a[0] != a[1] or (src is not None and v is not None):
            regs[a[0]] = src | (v & 0xffff)
        else:
            regs.pop(a[0], None)
    else:
        mm = re.match(r'(\S+)\((r\d+)\)$', a[-1]) if a else None
        if mm and op[0] in 'ls' and op not in ('li', 'lis', 'slwi', 'srwi', 'slw', 'srw', 'sraw', 'srawi'):
            src = regs.get(mm.group(2)); v = imm(mm.group(1))
            if src is not None and v is not None:
                t = (src + s16(v)) & 0xffffffff
                note = name(t) or '0x%x' % t
        if a and re.match(r'r\d+$', a[0]) and op not in ('stw', 'stb', 'sth', 'stmw', 'stwu', 'cmpwi', 'cmplwi', 'cmpw', 'cmplw', 'stfd', 'stfs'):
            regs.pop(a[0], None)
        if op in ('bl', 'bla'):
            for r in ('r0', 'r3', 'r4', 'r5', 'r6', 'r7', 'r8', 'r9', 'r10', 'r11', 'r12'):
                regs.pop(r, None)
    out.write(l + ('\t; ' + note if note else '') + '\n')
out.close()
