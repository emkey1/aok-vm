#!/bin/bash
# ws-rss.sh ENV -- Tiger on build-wc with ENV, the suite once, then QEMU's resident and footprint memory.
export PATH=/opt/homebrew/bin:$PATH
W=~/aok-vm-bench; cd $W/macosx; x=$1
O=(-o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=30)
rm -f run-ws.log
(KEEP=1 IMG=${WS_IMG:-$PWD/work/tiger-final5.qcow2} nohup env $x bash ../osx-run.sh ws wc 60 app -smp ${SMP:-1} -netdev user,id=n0,hostfwd=tcp:127.0.0.1:2224-:22 -device sungem,netdev=n0,mac=52:54:00:A0:C0:FA > run-ws.log 2>&1 &)
until grep -q "left running" run-ws.log 2>/dev/null; do sleep 2; done
pid=$(grep "left running" run-ws.log | sed 's/.*pid //')
for i in $(seq 1 30); do ssh -n "${O[@]}" -p 2224 mke@127.0.0.1 true 2>/dev/null && break; sleep 10; done
sleep 30
scp -q -P 2224 "${O[@]}" $W/ws-guest.sh mke@127.0.0.1:/tmp/ws-guest.sh
ssh -n "${O[@]}" -p 2224 mke@127.0.0.1 'sh /tmp/ws-guest.sh' > /dev/null 2>&1
echo "$x: rss $(ps -o rss= -p $pid) KB, footprint $(footprint $pid 2>/dev/null | grep -i "phys_footprint:" | head -1)"
kill $pid; sleep 3; rm -f run/ws.qcow2
