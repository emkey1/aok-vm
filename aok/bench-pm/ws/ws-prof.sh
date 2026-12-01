#!/bin/bash
# ws-prof.sh ENGINE SECONDS [ENV] (SMP=2: two CPUs; selfprof.py reads the "CPU 0" thread) -- Tiger on ENGINE with ssh; the workload suite started, and QEMU sampled for
# SECONDS from 5 s in (logs-ws/prof-ENGINE.txt; selfprof.py reads it).
export PATH=/opt/homebrew/bin:$PATH
W=~/aok-vm-bench; cd $W/macosx; e=$1; secs=$2; x=${3:-QEMU_AOK_X=0}; smp=${SMP:-1}
O=(-o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=30)
rm -f run-ws.log
(KEEP=1 IMG=${WS_IMG:-$PWD/work/tiger-final5.qcow2} nohup env $x bash ../osx-run.sh ws $e 60 app -smp $smp -netdev user,id=n0,hostfwd=tcp:127.0.0.1:2224-:22 -device sungem,netdev=n0,mac=52:54:00:A0:C0:FA > run-ws.log 2>&1 &)
until grep -q "left running" run-ws.log 2>/dev/null; do sleep 2; done
pid=$(grep "left running" run-ws.log | sed 's/.*pid //')
u=; for i in $(seq 1 30); do for n in mke timcook; do ssh -n "${O[@]}" -p 2224 $n@127.0.0.1 true 2>/dev/null && { u=$n; break 2; }; done; sleep 10; done
sleep 30
scp -q -P 2224 "${O[@]}" $W/ws-guest.sh $u@127.0.0.1:/tmp/ws-guest.sh
ssh -n "${O[@]}" -p 2224 $u@127.0.0.1 'sh /tmp/ws-guest.sh' > $W/logs-ws/prof-$e-$smp-run.txt 2>&1 &
sleep 5; sample $pid $secs -mayDie -file $W/logs-ws/prof-$e-$smp.txt > /dev/null 2>&1
wait
kill $pid; sleep 3; rm -f run/ws.qcow2
python3 $W/prof/selfprof.py $W/logs-ws/prof-$e-$smp.txt 60
echo WS-PROF-DONE
