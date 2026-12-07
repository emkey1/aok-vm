#!/bin/bash
# on MBP5: ab-ic.sh ROUNDS -- os9-work.sh's Mac OS 9 workload, interleaved: rfi (q-pp-rfi, a8e3f98004) against ic
# (q-pp-ic: the same with a per-site cache of the TB at each indirect branch)
H=$HOME/aok-hr; R=${1:-3}; cd $H
for r in $(seq $R); do
  for c in rfi ic; do
    case $c in rfi) b=$H/qa/q-pp-rfi ;; ic) b=$H/qa/q-pp-ic ;; esac
    bash os9-work.sh ic$c$r $b QEMU_AOK_X=1 > os9run/ic$c$r.out 2>&1
    echo "$c $r $(grep -h "^ic$c$r \(boot\|loop\|copy\)" os9run/ic$c$r.out | awk '{printf "%s=%s ", $2, ($2=="boot" ? $3 : $4)}') $(grep -h ' mem ' os9run/ic$c$r.out | awk '{printf "%s ", $3}')$(tail -1 os9run/ic$c$r.out)"
  done
done
echo AB-IC-DONE
