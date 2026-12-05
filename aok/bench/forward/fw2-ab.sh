cd ~/aok-hr; echo "START $(date) $(sysctl -n vm.loadavg)" > fw2-load.log
( while sleep 120; do echo "$(date +%T) $(sysctl -n vm.loadavg)" >> fw2-load.log; done ) & lp=$!
W=~/aok-hr/w SMP=1 bash lws/lws.sh fw2 5 x86_64 old=$HOME/aok-hr/q-nf:QEMU_AOK_X86_NONF=1 fw0=$HOME/aok-hr/q-fw0: fw=$HOME/aok-hr/q-fw: > fw2.log 2>&1
kill $lp; echo FW2-DONE >> fw2.log
