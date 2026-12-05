#!/bin/bash
# gates-ppc.sh BUILD: the PowerPC gates on ~/aok-vm-bench/BUILD's engine, each with the gadgets against TCG:
# the kit's transcripts (check, fptest, memtest, fpstress, heapstress, tlbfold) and tlbfold twelve at once,
# vectest, the single-precision FP stress, and ctxtest.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; cd $W; B=$1
ext() { tr -d "\r" < "$1" | sed -n "/^BENCH-START/,/^BENCH-END/p" | grep -av "^RESULT\|^aok:\|^BENCH-START\|^WL "; }
QEMU_AOK_STITCH_STATS=1 bash fp/ppc-gates.sh $B 2>&1 | grep -v "many-.*TLBFOLD ok"
ext logs/$B/ppc-a.log > /tmp/g-a.$$; ext logs/$B/ppc-t.log > /tmp/g-t.$$
echo "kit: $(wc -l < /tmp/g-a.$$ | tr -d ' ') lines, $(cmp -s /tmp/g-a.$$ /tmp/g-t.$$ && echo IDENTICAL || echo DIFFERENT)"; rm -f /tmp/g-a.$$ /tmp/g-t.$$
grep -a "aok stitch\|pairs fused" logs/$B/ppc-a.log | tr -d "\r"
bash i3/vec-gate.sh $B 2>&1 | grep -a "lines with the gadgets\|gadgets:\|TCG:"
bash fp/gate.sh $B 2>&1 | head -2 | cut -c1-200
bash ctx/ctx-test.sh $B 2>&1 | grep -v "^    "
echo GATES-PPC-DONE
