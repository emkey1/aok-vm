#!/bin/bash
# on MBP5: ab-l2.sh ROUNDS -- os9-work.sh's Mac OS 9 workload, interleaved: whole (q-pp-wb, no L2 shown) against
# l2 (q-pp-l2: L2CR reads 1 MB enabled, and an OpenBIOS l2-cache node made in Forth by the boot-command).
H=$HOME/aok-hr; R=${1:-3}; cd $H
L2="$(cat $H/l2-forth.txt)"
for r in $(seq $R); do
  for c in whole l2; do
    case $c in
      whole) b=$H/qa/q-pp-wb; bc="" ;;
      l2) b=$H/qa/q-pp-l2; bc="$L2" ;;
    esac
    BOOTCMD="$bc" bash os9-work.sh l2$c$r $b QEMU_AOK_X=1 > os9run/l2$c$r.out 2>&1
    echo "$c $r $(grep -h "^l2$c$r \(boot\|loop\|copy\)" os9run/l2$c$r.out | awk '{printf "%s=%s ", $2, ($2=="boot" ? $3 : $4)}') $(grep -h ' mem ' os9run/l2$c$r.out | awk '{printf "%s ", $3}')$(tail -1 os9run/l2$c$r.out)"
  done
done
echo AB-L2-DONE
