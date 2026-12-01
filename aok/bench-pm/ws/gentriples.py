#!/usr/bin/env python3
# gentriples.py -- PowerPC's triples: an op or a load, then a compare and a branch on a CR bit already fused
# (f2_ or f2n_CMP__BC). The first half steps _ip on to the compare's operands; the rest is f2_cmpbc's body.
TRIPLES = """lwz_d cmpi; addi cmpl; lbzu_d cmp; lwz_d cmp; add cmp; lbz_d cmp; lbz_d cmpi; lwz_d cmpl; mov cmpi;
addi cmp; lbz_x cmp; addi cmpli"""
ALU = {'add': ('rr', 'add'), 'addi': ('ri', 'add'), 'mov': ('r1', 'mov')}
MEM = {'lwz_d': '32, ldr, rev, , d, 0', 'lbz_d': '8, ldrb, , , d, 0', 'lbz_x': '8, ldrb, , , x, 0',
       'lbzu_d': '8, ldrb, , , d, 1'}
CMP = {'cmp': ('rr', 'lt', 'gt'), 'cmpi': ('ri', 'lt', 'gt'), 'cmpl': ('rr', 'lo', 'hi'), 'cmpli': ('ri', 'lo', 'hi')}
def words(g):
    return (3 + (ALU[g][0] != 'r1')) if g in ALU else 5
def first(g):
    if g in ALU:
        k, op = ALU[g]
        return [k, f'op_{op}', 'str w10, [_cpu, x9]', f'add _ip, _ip, #{(words(g) - 1) * 8}']
    return [f'load_body {MEM[g]}, , 1', '7:']
out = ['/*', ' * Triples (gentriples.py): an op or a load, then a compare and a branch on a CR bit that are already',
       " * one gadget: [f3][the first's operands][the compare's][the branch's]. f3n_ has the pair's forwarding.", ' */']
lst = []
for t in TRIPLES.replace('\n', ' ').split(';'):
    a, cmp = t.split()
    k, lt, gt = CMP[cmp]
    for bc, cond in (('bc_t', 'b.eq'), ('bc_f', 'b.ne')):
        for fw in ('', 'n'):
            name = f'f3{fw}_{a}__{cmp}__{bc}'
            out.append(f'.gadget ppc_{name}')
            body = first(a) + [f'cmp_body {k}, {lt}, {gt}']
            body += (['ldr x10, [_ip, #32]', 'tst w12, w10'] if fw else
                     ['ldp x9, x10, [_ip, #24]', 'ldr w9, [_cpu, x9]', 'tst w9, w10'])
            body += [f'{cond} 1f', 'leave 40', '1:  leave 56']
            out += [l if l[:2] in ('1:', '7:') else '    ' + l for l in body]
            lst.append((a, f'f2{fw}_{cmp}__{bc}', name, words(a)))
open('gentriples.S', 'w').write('\n'.join(out) + '\n')
c = ['/* Triples (gentriples.py): [first, fused compare+branch, triple, first\'s words] */', '#define TRIPLES(X) \\']
for i in range(0, len(lst), 3):
    c.append('    ' + ' '.join(f'X({a}, {b}, {n}, {w})' for a, b, n, w in lst[i:i + 3]) + (' \\' if i + 3 < len(lst) else ''))
open('gentriples.h', 'w').write('\n'.join(c) + '\n')
print(len(lst), 'triples')
