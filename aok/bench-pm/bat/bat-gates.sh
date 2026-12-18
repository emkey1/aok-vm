#!/bin/bash
# bat-gates.sh: BAT mtspr/mfspr in the PowerPC streams: ctxtest T11 on the engine before, Homebrew's QEMU and
# the new one; three deliberate faults; every PowerPC gate; then src-st put back.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; cd ~/aok-hr; S=src-st; F=$S/target/ppc/tcg/aok/translate.c
b() { (cd b-pp && ninja qemu-system-ppc > ninja-bat.log 2>&1) || { grep -E "error|FAILED" b-pp/ninja-bat.log | head; echo BUILD-FAIL; return 1; }; }
echo "== before (182da19cb2), and Homebrew's QEMU"
bash $W/ctx/ctx-test.sh build-pst 2>&1 | grep -v "^    "
(cd $W/ctx; out=$( ( sleep 4; echo 'xp /52wx 0x3000'; sleep 1; echo quit ) | qemu-system-ppc -M mac99 -m 128 -bios ctxtest.bin -display none -serial none -monitor stdio 2>&1 | tr -d '\r' | sed 's/\x1b\[[0-9;]*[A-Za-z]//g'); echo "$out" | python3 -I ctxcheck.py "Homebrew QEMU TCG")
cp $S/include/qemu/timer.h /tmp/bat-timer.h.keep; cp $S/util/qemu-timer-common.c /tmp/bat-tc.c.keep; cp $F /tmp/bat-tr.c.keep
for d in clock.diff bat.diff; do patch -p1 -d $S < $d > /dev/null || { echo PATCH-FAIL $d; exit 1; }; done
b || exit 1; grep -h "warning:" b-pp/ninja-bat.log | grep -v "ld: warning" | head -5
cp b-pp/qemu-system-ppc-unsigned qa/q-ppc-bat; cp b-pp/qemu-system-ppc qa/q-ppc-bat-signed 2>/dev/null
echo "== new"; bash $W/ctx/ctx-test.sh $HOME/aok-hr/qa/q-ppc-bat 2>&1 | grep -v "^    "
cp $F /tmp/bat-tr.c.new
ctl() {  # name perl-expr
  cp /tmp/bat-tr.c.new $F; perl -0pi -e "$2" $F
  cmp -s $F /tmp/bat-tr.c.new && { echo "control $1: UNCHANGED"; return; }
  b && cp b-pp/qemu-system-ppc-unsigned qa/q-ppc-batctl && \
    bash $W/ctx/ctx-test.sh $HOME/aok-hr/qa/q-ppc-batctl 2>&1 | grep "gadgets, contexts" | sed "s/^/control $1: /"
}
ctl noflush 's/\(sprn & 1 \? helper_store_dbatl : helper_store_dbatu\)\(env, nr, v\);/env->DBAT[sprn & 1][nr] = v;/; s/\(sprn & 1 \? helper_store_ibatl : helper_store_ibatu\)\(env, nr, v\);/env->IBAT[sprn & 1][nr] = v;/'
ctl otherhalf 's/offsetof\(CPUPPCState, IBAT\[!upper\]\[nr\]\)/offsetof(CPUPPCState, IBAT[upper][nr])/'
ctl wrongnr 's/uint32_t nr = \(off & 7\) \/ 2 \+ \(high \? 4 : 0\);\n    target_ulong v/uint32_t nr = (off & 7) \/ 2 + 1;\n    target_ulong v/'
cp /tmp/bat-tr.c.new $F; b || exit 1
cmp -s b-pp/qemu-system-ppc-unsigned qa/q-ppc-bat && echo REBUILT-IDENTICAL || echo REBUILT-DIFFERS
echo "== PowerPC gates, new"; bash gates-ppc.sh build-pst 2>&1 | tail -16
cp /tmp/bat-timer.h.keep $S/include/qemu/timer.h; cp /tmp/bat-tc.c.keep $S/util/qemu-timer-common.c; cp /tmp/bat-tr.c.keep $F
b && echo RESTORED
echo BAT-GATES-DONE
