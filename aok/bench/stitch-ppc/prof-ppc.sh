#!/bin/bash
# prof-ppc.sh: QEMU_AOK_TBCOUNT profiles of the PowerPC engine (build-pst), pairs and stitches off: the kit's
# workloads one per boot (boot = no workload), then Mac OS 9.2.2 booting for 120 s (os9-try.sh).
W=$HOME/aok-vm-bench; D=$HOME/aok-hr/spp; mkdir -p $D; cd $W
export QBIN=$W/build-pst/qemu-system-ppc-unsigned QEMU_AOK_STITCH=0 QEMU_AOK_NO_PAIRS=1
for J in none coremark nbody xz sha256 awk check memtest; do
  n=$J; [ $J = none ] && n=boot
  QEMU_AOK_TBCOUNT=$D/$n.txt ./ppc-run.sh 1 $J $D/$n.log 900 > /dev/null
  echo "JOB $n $(ls -l $D/$n.txt 2>/dev/null | awk '{print $5}') $(tr -d '\r' < $D/$n.log | grep -a "^RESULT $J" | cut -c1-60)"
done
QEMU_AOK_TBCOUNT=$D/os9.txt STEP=30 bash $HOME/aok-hr/os9-try.sh pst 120 > $D/os9.log 2>&1
echo "JOB os9 $(ls -l $D/os9.txt 2>/dev/null | awk '{print $5}') $(tail -1 $D/os9.log)"
echo PROF-DONE
