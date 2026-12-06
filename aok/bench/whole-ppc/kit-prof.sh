#!/bin/bash
# on MBP5: kit-prof.sh -- QEMU_AOK_TBCOUNT profile of the PowerPC kit (stress initramfs) on b-pp, stitching off
W=$HOME/aok-vm-bench; H=$HOME/aok-hr; mkdir -p $H/smac
export INITRD=$W/kit/ppc/initramfs-stress.cpio
QEMU_AOK_TBCOUNT=$H/smac/kit.txt QEMU_AOK_STITCH=0 QEMU_AOK_NO_PAIRS=1 QBIN=$H/b-pp/qemu-system-ppc-unsigned \
  $W/ppc-run.sh 1 check,fptest,memtest,fpstress,heapstress,tlbfold $H/smac/kit.log 1500
ls -la $H/smac/kit.txt; echo KIT-PROF-DONE
