cd ~/aok-hr
for t in aarch64:a64 riscv64:rv; do
  a=${t%%:*}; s=${t##*:}
  cp b-st/qemu-system-$a qa/q-$s-dfw.new && mv -f qa/q-$s-dfw.new qa/q-$s-dfw
done
echo "START $(date) $(sysctl -n vm.loadavg)" > dfwab-load.log
( while sleep 120; do echo "$(date +%T) $(sysctl -n vm.loadavg)" >> dfwab-load.log; done ) & lp=$!
SMP=1 bash lws/lws.sh dfwa64 5 aarch64 head=$HOME/aok-hr/qa/q-a64-head: dfw=$HOME/aok-hr/qa/q-a64-dfw: > dfwab.log 2>&1
SMP=1 bash lws/lws.sh dfwrv 5 riscv64 head=$HOME/aok-hr/qa/q-rv-head: dfw=$HOME/aok-hr/qa/q-rv-dfw: >> dfwab.log 2>&1
kill $lp; echo DFWAB-DONE >> dfwab.log
