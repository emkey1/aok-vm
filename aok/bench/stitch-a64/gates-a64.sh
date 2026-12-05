#!/bin/bash
# gates-a64.sh TAG [ENV...]: the arm64 gates on QBIN (default b-st), each set with the gadgets and with TCG.
T=${1:-st}; shift; X="$*"
W=$HOME/aok-vm-bench; cd $W; export QBIN=${QBIN:-$HOME/aok-hr/b-st/qemu-system-aarch64-unsigned}
a() { ./a64run.sh "$@" > /dev/null 2>&1; }
a $T-a1 check,fptest,memtest 1500 QEMU_AOK=1 QEMU_AOK_STITCH_STATS=1 $X & a $T-t1 check,fptest,memtest 1500 QEMU_AOK=0 &
A64_SMP=4 a $T-a4 check,stress,memtest 1500 QEMU_AOK=1 $X & A64_SMP=4 a $T-t4 check,stress,memtest 1500 QEMU_AOK=0 &
wait
A64_CPU=max a $T-amax check,fptest 1500 QEMU_AOK=1 $X & A64_CPU=max a $T-tmax check,fptest 1500 QEMU_AOK=0 &
A64_MACH=virt,virtualization=on,gic-version=3 a $T-av check,memtest 1500 QEMU_AOK=1 $X & A64_MACH=virt,virtualization=on,gic-version=3 a $T-tv check,memtest 1500 QEMU_AOK=0 &
wait
a $T-asimd simdtest 1500 QEMU_AOK=1 $X & a $T-tsimd simdtest 1500 QEMU_AOK=0 &
wait
for p in 1 4 max v simd; do ./a64cmp.sh $T-a$p $T-t$p; done
grep -a "aok stitch" logs/a64/$T-a1.log
echo GATES-DONE
