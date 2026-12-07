#!/bin/bash
# on MBP5: tlbprof-run.sh TAG QEMU [SAMPLE_AT] -- os9-work.sh with QEMU_AOK_TLBPROF=1, lines stamped with seconds since
# start; with SAMPLE_AT, macOS sample(1) of QEMU for 8 s that many seconds in (os9run/TAG.sample)
H=$HOME/aok-hr; T=$1; Q=$2; cd $H; t0=$(date +%s)
if [ -n "$3" ]; then ( sleep $3; p=$(pgrep -f "[q]mp-$T.sock" | head -1); [ $p ] && sample $p 8 -file os9run/$T.sample > /dev/null 2>&1 ) & fi
bash os9-work.sh $T $Q QEMU_AOK_TLBPROF=1 2>&1 | while IFS= read -r l; do echo "$(( $(date +%s)-t0 )) $l"; done > os9run/$T.out
grep -a "aok tlbprof" os9run/qemu-$T.log > os9run/$T.tlb 2>/dev/null
wait; echo TLBPROF-DONE
