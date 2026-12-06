#!/bin/bash
# prof-mac.sh: QEMU_AOK_TBCOUNT profiles (pairs and stitches off) of Mac OS 9 doing os9-work.sh's workload, and of
# Mac OS X 10.4 running Xbench's CPU, thread and memory tests, then its Quartz and user interface tests (xb-auto.sh).
export PATH=/opt/homebrew/bin:$PATH
H=$HOME/aok-hr; W=$HOME/aok-vm-bench; D=$H/smac; mkdir -p $D
E="QEMU_AOK_STITCH=0 QEMU_AOK_NO_PAIRS=1"
bash $H/os9-work.sh p9 $H/qa/q-pp-st $E QEMU_AOK_TBCOUNT=$D/os9w.txt > $D/os9w.log 2>&1 &
xb() { # TAG MODE
  ( export QEMU_AOK_STITCH=0 QEMU_AOK_NO_PAIRS=1 QEMU_AOK_TBCOUNT=$D/$1.txt; cd $W; XB_MODE=$2 bash xb-auto.sh $1:pst > $D/$1.log 2>&1 )
  python3 -I $W/qmp.py $W/macosx/run/qmp-$1.sock hmp quit > /dev/null 2>&1; sleep 20
  echo "$1 $(ls -l $D/$1.txt 2>/dev/null | awk '{print $5}') $(tail -1 $D/$1.log)"
}
xb tcpu cpu; xb tui ui
wait; echo "os9w $(ls -l $D/os9w.txt | awk '{print $5}') $(tail -1 $D/os9w.log)"
echo PROF-MAC-DONE
