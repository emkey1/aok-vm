#!/bin/bash
# on the Air: ipad-ws.sh TAG [ROUNDS] -- the workload suite on the M4 iPad's own Tiger VM, no tap: AOK VM started with
# "Mac OS X Tiger" running (aok/app/start-vm.sh, AOKVM_ENV passed on for QEMU), Tiger's ssh reached over Tailscale
# at 100.80.152.33:2222 (the VM forwards guest 22 there; en1 takes DHCP at boot), 90 s after boot, ROUNDS rounds
# (default 1) in the same boot. Results in ipad-TAG.txt as ws.sh's "round engine env test value" lines.
DEV=${IPAD:-00008132-000948C93483001C}; HOST=${IPAD_HOST:-100.80.152.33}; tag=$1; rounds=${2:-1}
here=$(cd "$(dirname "$0")" && pwd); out=$here/ipad-$tag.txt; : > $out
O=(-o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=15)
bash "$here/../../app/start-vm.sh" "$DEV" "Mac OS X Tiger" > /dev/null 2>&1 || { echo "start-vm failed"; exit 1; }
echo "waiting for Tiger's ssh at $HOST:2222"
for i in $(seq 1 60); do ssh -n "${O[@]}" -p 2222 mke@$HOST true 2>/dev/null && break; sleep 10; done
scp -q -P 2222 "${O[@]}" "$here/ws-guest.sh" mke@$HOST:/tmp/ws-guest.sh || { echo "no ssh"; exit 1; }
for r in $(seq 1 $rounds); do
  ssh -n "${O[@]}" -p 2222 mke@$HOST 'until [ $(sysctl -n kern.boottime | sed "s/.*sec = \([0-9]*\).*/\1/") -lt $(( $(date +%s) - 90 )) ]; do sleep 5; done; sh /tmp/ws-guest.sh' 2>&1 |
    while read a b; do echo "$r ipad ${AOKVM_ENV:-default} $a $b" | tee -a $out; done
done
echo IPAD-WS-DONE $tag
