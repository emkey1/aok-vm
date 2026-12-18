#!/bin/bash
# smc-fix-gates.sh: the SMC fix (a stream's store into its own code ends the stream) on every engine:
# builds ARM64, RISC-V, PowerPC (x86 is built already), the four gates, the SMC test, a deliberate break.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; cd ~/aok-hr; S=src-st
cp b-x86/qemu-system-x86_64-unsigned qa/q-x86-smc-u
(cd b-st && ninja qemu-system-aarch64 qemu-system-riscv64 > ninja-smc.log 2>&1) || { grep -E "error|FAILED" b-st/ninja-smc.log | head; echo BUILD-FAIL-ST; exit 1; }
(cd b-pp && ninja qemu-system-ppc > ninja-smc.log 2>&1) || { grep -E "error|FAILED" b-pp/ninja-smc.log | head; echo BUILD-FAIL-PP; exit 1; }
grep -h "warning:" b-st/ninja-smc.log b-pp/ninja-smc.log | grep -v "ld: warning" | grep -i "aok\|tb-maint\|cputlb\|cpu-exec" | head
echo BUILT
echo "== SMC test, fixed x86"; bash smctest.sh qa/q-x86-smc; SMP=2 bash smctest.sh qa/q-x86-smc
echo "== ARM64"; bash gates-a64.sh smc 2>&1 | tail -8
echo "== RISC-V"; bash gates-rv.sh smc 2>&1 | tail -5
echo "== PowerPC"; bash gates-ppc.sh build-pst 2>&1 | tail -14
echo "== x86"; (cd $W; QEMU_AOK_STITCH_STATS=1 QBIN=$HOME/aok-hr/b-x86/qemu-system-x86_64-unsigned ./x64gate.sh 2400 2>/dev/null)
echo "== control: the store never ends the stream"
f=$S/accel/tcg/tb-maint.c; cp $f /tmp/smcctl.keep
perl -0pi -e 's/if \(aok_store\) \{/if (0 \&\& aok_store) {/' $f
echo "control: $(cmp -s $f /tmp/smcctl.keep && echo UNCHANGED || echo changed)"
(cd b-x86 && ninja qemu-system-x86_64 > ninja-ctl.log 2>&1) && cp b-x86/qemu-system-x86_64 qa/q-x86-smcctl && bash smctest.sh qa/q-x86-smcctl
cp /tmp/smcctl.keep $f; touch $f
(cd b-x86 && ninja qemu-system-x86_64 > ninja.log 2>&1) && cmp -s b-x86/qemu-system-x86_64-unsigned qa/q-x86-smc-u && echo RESTORED-IDENTICAL || echo RESTORED-DIFFERS
echo SMC-GATES-DONE
