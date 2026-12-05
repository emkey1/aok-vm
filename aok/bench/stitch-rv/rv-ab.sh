cd ~/aok-hr; cp b-st/qemu-system-riscv64 qa/q-rv-sts
echo "START $(date) $(sysctl -n vm.loadavg)" > rvab-load.log
( while sleep 120; do echo "$(date +%T) $(sysctl -n vm.loadavg)" >> rvab-load.log; done ) & lp=$!
SMP=1 bash lws/lws.sh rvab 5 riscv64 base=$HOME/aok-hr/qa/q-rv-base: off=$HOME/aok-hr/qa/q-rv-sts:QEMU_AOK_STITCH=0 st=$HOME/aok-hr/qa/q-rv-sts: > rvab.log 2>&1
kill $lp; echo RVAB-DONE >> rvab.log
