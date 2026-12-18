# A stream's store into its own code (2026-12-18)

emkey1/qemu aok-vm 182da19cb2. Windows 10 setup (22H2 ISO) on an x86-64
machine blue-screened under the gadget engine within 20-290 s, with varying
codes; TCG ran on (TestFlight feedback 2026-11-25 saw the same).

**Cause.** The front ends' helpers sync the guest's state and pass no return
address, so `tb_invalidate_phys_page_range__locked()` never found the TB a
store came from. A stream that wrote into code it was running kept running the
old bytes. PatchGuard's self-decrypting code does exactly that.

**Fix.** `aok_in_stream` (cpu-exec.c) and `aok_smc_pre` (cputlb.c,
`notdirty_write()`'s invalidation before the store) let a store that removes a
TB end the stream, as TCG does: the insn is made again alone. Only the
pre-store invalidation stops it, so a read-modify-write is never applied twice.

## Evidence

- `mksmc.py` makes `smc1` (a store patches the next insn's imm32) and `smc2`
  (an `xor` into it); `smctest.sh` runs them under the bench kernel. Exit code
  = errors, capped at 255. Before: 255 and 255. TCG: 0 and 0. Fixed: 0 and 0,
  on 1 and 2 CPUs. With the stop removed (`smc-fix-gates.sh`'s control): 255 and 255.
- `w10v.sh`, `w10-variants.txt`: the bisect. Every engine feature off in turn,
  Skylake-Client, one CPU: all blue-screened. Three runs of the fix stayed at
  Setup 79 min and were stopped (`w10-smc1-79min.png`). The runner's alarm
  never fires (QEMU takes SIGALRM); runs end when killed.
- `smc-fix-gates.sh`, `smc-fix-gates.log`: the ARM64, RISC-V, PowerPC (kit,
  vector, FP, contexts) and x86 (all eight sets) gates are identical to TCG.
  RESTORED-DIFFERS is header only: `otool -t` is identical.

## Speed (m6, nothing else running, lws.sh, 19 workloads, five rounds)

`m6-smc.sh`, `lws-smcx-m6*.txt`: the fix against c2bfa4c017 is 1.000, all
sums agree; no job is more than 2.6% either way (treecopy, 0.4 s).
