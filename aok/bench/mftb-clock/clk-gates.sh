#!/bin/bash
# clk-gates.sh: Darwin get_clock via mach_continuous_time on every engine: build, the four gates, then restore src-st.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; cd ~/aok-hr; S=src-st
cp $S/include/qemu/timer.h /tmp/clk-timer.h.keep; cp $S/util/qemu-timer-common.c /tmp/clk-tc.c.keep
patch -p1 -d $S --dry-run < clock.diff > /dev/null && patch -p1 -d $S < clock.diff > /dev/null || { echo PATCH-FAIL; exit 1; }
for b in b-x86:qemu-system-x86_64 "b-st:qemu-system-aarch64 qemu-system-riscv64" b-pp:qemu-system-ppc; do
  d=${b%%:*}; t=${b#*:}
  (cd $d && ninja $t > ninja-clk.log 2>&1) || { grep -E "error|FAILED" $d/ninja-clk.log | head; echo BUILD-FAIL-$d; exit 1; }
  grep -h "warning:" $d/ninja-clk.log | grep -v "ld: warning" | head -5
done
echo BUILT
echo "== ARM64"; bash gates-a64.sh clk 2>&1 | tail -8
echo "== RISC-V"; bash gates-rv.sh clk 2>&1 | tail -5
echo "== PowerPC"; bash gates-ppc.sh build-pst 2>&1 | tail -14
echo "== x86"; (cd $W; QEMU_AOK_STITCH_STATS=1 QBIN=$HOME/aok-hr/b-x86/qemu-system-x86_64-unsigned ./x64gate.sh 2400 2>/dev/null)
cp /tmp/clk-timer.h.keep $S/include/qemu/timer.h; cp /tmp/clk-tc.c.keep $S/util/qemu-timer-common.c
for b in b-x86:qemu-system-x86_64 "b-st:qemu-system-aarch64 qemu-system-riscv64" b-pp:qemu-system-ppc; do
  d=${b%%:*}; t=${b#*:}; (cd $d && ninja $t > ninja-clkr.log 2>&1) || echo RESTORE-BUILD-FAIL-$d
done
echo CLK-GATES-DONE
