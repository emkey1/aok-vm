#!/bin/bash
# on MBP5: ib-run.sh TAG QEMU -- os9-work.sh on a measurement engine, its lines stamped with seconds since start;
# the engine's own "aok ib" lines kept in os9run/TAG.ib
H=$HOME/aok-hr; T=$1; Q=$2; cd $H; t0=$(date +%s)
bash os9-work.sh $T $Q QEMU_AOK_X=1 2>&1 | while IFS= read -r l; do echo "$(( $(date +%s)-t0 )) $l"; done > os9run/$T.out
grep -a "aok ib" os9run/qemu-$T.log > os9run/$T.ib 2>/dev/null
echo IB-DONE
