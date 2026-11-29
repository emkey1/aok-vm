#!/bin/bash
# on the Air: p6.sh -- build-tl (victim TLBs of dirty modes only; tlbie flushes dirty modes only; lmw/stmw as
# lwz/stw gadgets; dcbz as a gadget) against build-old (b0b45c889e): first both Xbench sets on build-tl sampled
# from the start; then new old new old for the CPU tests and for the UI tests, one machine at a time.
W=$HOME/aok-vm-bench; cd $W/macosx
XB_WAITS=10 SAMPLE=pa SAMPLE_AT=1 SAMPLE_FOR=40 bash $W/xb-auto.sh pa:tl:QEMU_AOK_STATS=2 2>&1 | grep -a steady
cp run/sample-pa.txt run/p6-cpu.txt; cp run/qemu-pa.log run/p6-cpu.log; cp shots/pa-r.png shots/p6-cpu.png
XB_MODE=ui XB_WAITS=10 SAMPLE=pa SAMPLE_AT=1 SAMPLE_FOR=60 bash $W/xb-auto.sh pa:tl:QEMU_AOK_STATS=2 2>&1 | grep -a steady
cp run/sample-pa.txt run/p6-ui.txt; cp run/qemu-pa.log run/p6-ui.log; cp shots/pa-r.png shots/p6-ui.png
for mode in cpu ui; do n=0
  for v in new old new old; do n=$((n+1)); [ $v = new ] && e=tl || e=old
    if [ $mode = ui ]; then XB_MODE=ui XB_WAITS=10 bash $W/xb-auto.sh ta:$e:QEMU_AOK_X=0 2>&1 | grep -a steady; else XB_WAITS=10 bash $W/xb-auto.sh ta:$e:QEMU_AOK_X=0 2>&1 | grep -a steady; fi
    cp shots/ta-r.png shots/ab6-$mode-$n-$v.png; echo "$mode $n $v done"
  done
done
echo P6-DONE
