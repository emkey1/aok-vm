#!/bin/bash
# on MBP5: prof1.sh -- the PowerPC engine as of fa91339fb7 (build-smp), one CPU, Tiger alone: Xbench's CPU, thread
# and memory tests, then its Quartz and user-interface tests, each with QEMU_AOK_STATS=2 (what still begins TCG
# TBs) and 30 s of host samples of QEMU from 60 s into the run.
W=$HOME/aok-vm-bench; cd $W/macosx
SAMPLE=pa SAMPLE_AT=60 bash $W/xb-auto.sh pa:smp:QEMU_AOK_STATS=2 2>&1 | grep -a "steady\|DONE"
cp run/qemu-pa.log run/prof-cpu.log; cp run/sample-pa.txt run/prof-cpu-sample.txt 2>/dev/null
XB_MODE=ui SAMPLE=pa SAMPLE_AT=60 bash $W/xb-auto.sh pa:smp:QEMU_AOK_STATS=2 2>&1 | grep -a "steady\|DONE"
cp run/qemu-pa.log run/prof-ui.log; cp run/sample-pa.txt run/prof-ui-sample.txt 2>/dev/null
for m in cpu ui; do echo "== $m"; grep -a "main loop entered" run/prof-$m.log | cut -c1-200; python3 -I ../i3/entries.py run/prof-$m.log 15; done
echo PROF1-DONE
