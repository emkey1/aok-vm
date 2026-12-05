#!/bin/bash
# gates-rv.sh TAG [ENV...]: the riscv64 gates on QBIN (default b-st), each set with the gadgets and with TCG.
T=${1:-st}; shift
W=$HOME/aok-vm-bench; L=$W/logs/merge; mkdir -p $L; export QBIN=${QBIN:-$HOME/aok-hr/b-st/qemu-system-riscv64-unsigned}
ext() { tr -d "\r" < "$1" | sed -n "/^BENCH-START/,/^BENCH-END/p" | grep -av "^RESULT\|^aok:\|^BENCH-START"; }
cmpv() { ext "$1" > $L/.a.$$; ext "$2" > $L/.b.$$; n=$(wc -l < $L/.a.$$ | tr -d " ")
         if [ "$n" -gt 0 ] && cmp -s $L/.a.$$ $L/.b.$$; then v=IDENTICAL; else v="DIFFERENT"; fi
         echo "$(basename $1 .log) vs $(basename $2 .log): $n lines $v; $(grep -a "^RESULT" "$1" | cut -d" " -f2,3 | tr "\n" ";")"; rm -f $L/.a.$$ $L/.b.$$; }
rv() { env "${@:5}" $W/run-aok.sh $1 $2 $L/$3.log 1500 -smp $4; }   # MODE WORKLOADS TAG SMP [ENV...]
rv 1 check,fptest,memtest $T-rv-a1 1 QEMU_AOK_STITCH_STATS=1 "$@" & rv 0 check,fptest,memtest $T-rv-t1 1 X=1 &
rv 1 check,stress $T-rv-a4 4 X=1 "$@" & rv 0 check,stress $T-rv-t4 4 X=1 &
wait
cmpv $L/$T-rv-a1.log $L/$T-rv-t1.log; cmpv $L/$T-rv-a4.log $L/$T-rv-t4.log
grep -a "aok stitch\|pairs fused" $L/$T-rv-a1.log
echo GATES-DONE
