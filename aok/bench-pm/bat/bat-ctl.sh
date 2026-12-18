#!/bin/bash
# bat-ctl.sh: the new engine and three deliberate faults, each run from b-pp (build-pst) so the ROMs are found.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; cd ~/aok-hr; S=src-st; F=$S/target/ppc/tcg/aok/translate.c
b() { (cd b-pp && ninja qemu-system-ppc > ninja-bat.log 2>&1) || { grep -E "error|FAILED" b-pp/ninja-bat.log | head; echo BUILD-FAIL; return 1; }; }
cp $S/include/qemu/timer.h /tmp/bat-timer.h.keep; cp $S/util/qemu-timer-common.c /tmp/bat-tc.c.keep; cp $F /tmp/bat-tr.c.keep
for d in clock.diff bat.diff; do patch -p1 -d $S < $d > /dev/null || { echo PATCH-FAIL $d; exit 1; }; done
cp $F /tmp/bat-tr.c.new
b || exit 1; echo "== new"; bash $W/ctx/ctx-test.sh build-pst 2>&1
ctl() {
  cp /tmp/bat-tr.c.new $F; perl -0pi -e "$2" $F
  cmp -s $F /tmp/bat-tr.c.new && { echo "control $1: UNCHANGED"; return; }
  b && bash $W/ctx/ctx-test.sh build-pst 2>&1 | grep "gadgets, contexts" | sed "s/^/control $1: /"
}
ctl noflush 's/\(sprn & 1 \? helper_store_dbatl : helper_store_dbatu\)\(env, nr, v\);/env->DBAT[sprn & 1][nr] = v;/; s/\(sprn & 1 \? helper_store_ibatl : helper_store_ibatu\)\(env, nr, v\);/env->IBAT[sprn & 1][nr] = v;/'
ctl otherhalf 's/offsetof\(CPUPPCState, IBAT\[!upper\]\[nr\]\)/offsetof(CPUPPCState, IBAT[upper][nr])/'
ctl wrongnr 's/uint32_t nr = \(off & 7\) \/ 2 \+ \(high \? 4 : 0\);\n    target_ulong v/uint32_t nr = (off & 7) \/ 2 + 1;\n    target_ulong v/'
cp /tmp/bat-timer.h.keep $S/include/qemu/timer.h; cp /tmp/bat-tc.c.keep $S/util/qemu-timer-common.c; cp /tmp/bat-tr.c.keep $F
b && echo RESTORED
echo BAT-CTL-DONE
