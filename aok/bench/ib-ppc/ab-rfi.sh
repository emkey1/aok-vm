#!/bin/bash
# on MBP5: ab-rfi.sh ROUNDS -- os9-work.sh's Mac OS 9 workload, interleaved: ua (q-pp-ua, 197cee6338) against rfi
# (q-pp-rfi: the same with ppc_maybe_interrupt() skipping the BQL when nothing is pending)
H=$HOME/aok-hr; R=${1:-3}; cd $H
for r in $(seq $R); do
  for c in ua rfi; do
    case $c in ua) b=$H/qa/q-pp-ua ;; rfi) b=$H/qa/q-pp-rfi ;; esac
    bash os9-work.sh rf$c$r $b QEMU_AOK_X=1 > os9run/rf$c$r.out 2>&1
    echo "$c $r $(grep -h "^rf$c$r \(boot\|loop\|copy\)" os9run/rf$c$r.out | awk '{printf "%s=%s ", $2, ($2=="boot" ? $3 : $4)}') $(grep -h ' mem ' os9run/rf$c$r.out | awk '{printf "%s ", $3}')$(tail -1 os9run/rf$c$r.out)"
  done
done
echo AB-RFI-DONE
