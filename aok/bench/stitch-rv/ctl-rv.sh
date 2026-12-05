#!/bin/bash
# ctl-rv.sh: the riscv64 engine with stitching's forward check removed must fail the gates.
cd ~/aok-hr; f=src-st/accel/tcg/aok.c; cp $f /tmp/aok.c.keep
perl -0pi -e 's/if \(f && aok_op_slot\(/if (0 && f && aok_op_slot(/' $f; grep -c "if (0 && f" $f
export PATH=/opt/homebrew/bin:$PATH; (cd b-st && ninja qemu-system-riscv64 > ninja-ctl.log 2>&1) || { echo CTL-BUILD-FAIL; cp /tmp/aok.c.keep $f; exit 1; }
cp b-st/qemu-system-riscv64-unsigned qa/q-rv-ctl; cp /tmp/aok.c.keep $f
(cd b-st && ninja qemu-system-riscv64 > ninja.log 2>&1) && echo RESTORED
cmp -s b-st/qemu-system-riscv64-unsigned qa/q-rv-st && echo RESTORED-MATCHES
QBIN=$HOME/aok-hr/qa/q-rv-ctl bash gates-rv.sh ctl 2>&1 | tail -5; echo CTL-DONE
