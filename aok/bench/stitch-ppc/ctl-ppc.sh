#!/bin/bash
# ctl-ppc.sh: the PowerPC engine with stitching's forward check removed must fail the kit's gate.
export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-hr; f=src-st/accel/tcg/aok.c; cp $f /tmp/aok.c.keep
perl -0pi -e 's/if \(f && aok_op_slot\(/if (0 && f && aok_op_slot(/' $f; grep -c "if (0 && f" $f
(cd b-pp && ninja qemu-system-ppc > ninja-ctl.log 2>&1) || { echo CTL-BUILD-FAIL; cp /tmp/aok.c.keep $f; exit 1; }
mkdir -p b-ppctl && cp b-pp/qemu-system-ppc-unsigned b-ppctl/; cp /tmp/aok.c.keep $f; touch $f
(cd b-pp && ninja qemu-system-ppc > ninja.log 2>&1) && echo RESTORED
grep -c "if (0 && f" $f
ln -sfn ~/aok-hr/b-ppctl ~/aok-vm-bench/build-ppctl
cd ~/aok-vm-bench && bash fp/ppc-gates.sh build-ppctl 2>&1 | grep -a "lines\|CHECKHASH\|TLBFOLD\|HEAP" | grep -v many- | head -6
echo CTL-DONE
