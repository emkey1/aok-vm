#!/bin/bash
# on MBP5: ab-lk.sh ROUNDS -- os9-work.sh's Mac OS 9 workload, interleaved: ax (q-pp-ax, aa1ff63735) against lk
# (q-pp-lk2: the same with the indirect branches linked to their targets)
H=$HOME/aok-hr; R=${1:-3}; cd $H
for r in $(seq $R); do
  for c in ax lk; do
    case $c in ax) b=$H/qa/q-pp-ax ;; lk) b=$H/qa/q-pp-lk2 ;; esac
    bash os9-work.sh lk$c$r $b QEMU_AOK_X=1 > os9run/lk$c$r.out 2>&1
    echo "$c $r $(grep -h "^lk$c$r \(boot\|loop\|copy\)" os9run/lk$c$r.out | awk '{printf "%s=%s ", $2, ($2=="boot" ? $3 : $4)}') $(grep -h ' mem ' os9run/lk$c$r.out | awk '{printf "%s ", $3}')$(tail -1 os9run/lk$c$r.out)"
  done
done
echo AB-LK-DONE
