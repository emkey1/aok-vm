# PowerPC bc side exit: measured slower, not committed (2026-12-20)

`bcgo.diff` (against emkey1/qemu aok-vm at the time of 48138840b5) lets a conditional `bc` whose
decrement isn't used leave its gadget stream through a side exit of its own (`ppc_bc_t_go` /
`ppc_bc_f_go`) instead of ending the stream. That needs four jump slots a block (TB_MAX_JMP 2 -> 4,
TB_EXIT_MASK 7, `orr x0,x0,#7` in aok-entry.S) and `AokGen.fix[16]`. `QEMU_AOK_NO_BC_GO=1` turns the
side exits off in the same binary.

Gates (MBP5, `~/aok-hr/bcgo-gates.sh`): ARM64, RISC-V and x86 identical; the PowerPC kit identical
(166 lines) with and without the side exits; ctxtest passes, and its control (the side exit's b.eq
flipped) fails.

Timing (m6, Tiger whole-system suite `ws.sh bcgo2 3 1 wc: wc:QEMU_AOK_NO_BC_GO=1`, medians of
three, `m6-bcgo2.txt`): 45.97 s with the side exits against 44.09 s without, +4.3%. Faster:
bunzip2 -8%, gzip -8%, python -6.5%. Slower: shloop +18.5%, tar +16%, forkexec +14.5%, find +11%,
sqlite +8%. Every checksum the same, no lost runs. The losers are the translation-heavy tests:
more exits to link and unlink, and bigger blocks to translate, cost more than the branches save.
Both columns are the TB_MAX_JMP 4 build, so against the committed engine it is likely worse still.

Not tried: side exits only for backward `bc` (loops), which keeps the benefit where bunzip2 and
gzip get it without paying on straight-line code.
