# Hot guest registers: what they could save (x86-64)

A count, not a timing: how much of what the x86 gadgets run is guest-register
traffic through `CPUX86State`, and how much of it a cache of guest registers in
host registers, kept for the length of a block, would skip.

## How it was counted (2026-12-04, Mac, engine c8a3a536bb)

1. `tbcount-operands.diff` (not committed to the engine): `QEMU_AOK_TBCOUNT`
   also writes each gadget's operand words, each gadget's words after a
   `ffffffffffffffff` marker. Words are recorded before pairs are fused.
2. The `lws` bench, one pass, x86-64, one CPU, with that build and
   `QEMU_AOK_TBCOUNT=tbc64.txt`. All checksums agreed.
3. `gstat.py dis.txt g.json`: `dis.txt` is `objdump -d --no-show-raw-insn`
   of the gadget range of the binary. For each gadget it follows the fast path
   (at a branch, the way with the shortest distance to a `br`) and notes the
   instructions, the operand fetches from the stream (`x28`), and every access
   to `env` (`x20`), with which operand gives its offset.
4. `dyn.py g.json tbc64.txt <nm address of aok_gadget_x86_lookup>`: weights
   each TB's gadgets by its entries, and per TB models an unbounded cache: a
   load of a register already loaded or stored in that TB is skipped, and the
   stores collapse to one write-back per register written.

A TB is counted as running to its end; x86 TBs end at their branch, so that is
close.

## Result (`lws-x86_64-mac.txt`)

Per gadget dispatched: 12.3 host instructions on the fast path, of which

| What | per gadget | share of instructions |
|---|--:|--:|
| dispatch (`ldr`, `add`, `br`) | 3.00 | 24.4% |
| operand fetches from the stream | 2.26 | 18.4% |
| guest register loads | 1.03 | 8.3% |
| guest register stores | 0.61 | 5.0% |
| lazy-flags stores (`cc_dst`, `cc_src`, `cc_op`) | 0.62 | 5.1% |

A block-length register cache would skip 0.68 loads and 0.31 stores per gadget:
about **8% of the instructions**. Fixed operand words for registers would also
go if each gadget had per-register forms, but that multiplies the 2,709 x86
gadgets by the register choices, the way TCTI's gadgets reached 320 MB.

Register accesses by register: rax 21%, rdx 17%, rcx 12%, rsp 11%, rsi 8%,
rdi 5%, r8 5%, rbx 5%, the rest 3% or less each. Four registers cover 61%.

Instruction counts are not time: the loads hit L1 and out-of-order execution
hides much of them, but a guest value that passes from one instruction to the
next goes through a store and a load, which costs store-to-load forwarding
latency on every hop. A timing prototype is the next step before any design.

## The prototype, timed (2026-12-04): no gain, dropped

`prototype.patch` (engine branch `hotregs-proto`, 45a6c9cb65, not merged; run
`genhr.py` in `target/i386/tcg/aok` for `hr.S.inc`): rax, rcx, rdx and rsp in
x1-x4, which the slow paths already save around C. 39 common gadgets (mov,
the rr and ri ALU forms, 32/64-bit loads and stores, ea, lea, push, pop) get
a form per choice of their register operands, plus an L form that loads the
four first. A run of such gadgets keeps the cache; any other gadget ends it.
Registers are written through to env, so only loads are saved.
`QEMU_AOK_HR=1` turns it on. `hrsim.py` (on the counts above): 55% of
dispatches would be such forms, 39% of those the start of a run.

Correct: all 19 lws checksums, and all eight x86 gates identical (`x86test`,
`check`, `fptest`, `memtest`, `stress` at 4 CPUs, `fptestv`, 32- and 64-bit).

Timed on the M4 Mac mini (`m4-proto-ab.sh`, 5 interleaved rounds, one CPU;
the Air's runs were noise, up to 3x). Times relative to the current engine:

| | geomean |
|---|--:|
| same binary, cache off | 0.954 (the noise floor: same code) |
| cache on | 1.046 |
| pairs off | 1.061 |
| pairs off, cache on | 1.068 |

Cache on is about 10% slower than the same binary with it off: the cached
forms cannot be fused into pairs. With pairs off on both sides the cache gains
nothing (1.007). Only md5, a long chain of register arithmetic, gains (about
15%); coremark loses. The loads it removes hit L1 and overlap with other work,
and the reloads at the start of each run pay back what is saved.

What a real version would need: every gadget aware of the cache, so runs do not
end (the 2,709 gadgets times the register choices), stores deferred to the
end of a block with exceptions made precise, and pairs regenerated over the
new forms. On this evidence that is not worth its size.
