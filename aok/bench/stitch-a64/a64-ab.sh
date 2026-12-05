cd ~/aok-hr; cp b-st/qemu-system-aarch64 qa/q-a64-st
echo "START $(date) $(sysctl -n vm.loadavg)" > a64ab-load.log
( while sleep 120; do echo "$(date +%T) $(sysctl -n vm.loadavg)" >> a64ab-load.log; done ) & lp=$!
SMP=1 bash lws/lws.sh a64ab 5 aarch64 base=$HOME/aok-hr/qa/q-a64-base: off=$HOME/aok-hr/qa/q-a64-st:QEMU_AOK_STITCH=0 st=$HOME/aok-hr/qa/q-a64-st: > a64ab.log 2>&1
kill $lp; echo A64AB-DONE >> a64ab.log
