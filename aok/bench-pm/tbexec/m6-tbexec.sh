#!/bin/bash
# The suite profiled on f7d41aa9b2 (build-wc: acb0d7b2c5 + bat.diff), one and two CPUs: where cpu_tb_exec stands.
cd ~/aok-vm-bench
for n in 1 2; do
  rm -f logs-ws/prof-wc-$n.txt
  SMP=$n bash ws-prof.sh wc 120 > /dev/null 2>&1
  [ -s logs-ws/prof-wc-$n.txt ] || { echo "NO-PROFILE $n"; head -3 macosx/run/qemu-ws.log; continue; }
  cp logs-ws/prof-wc-$n.txt logs-ws/prof-tbx-$n.txt
  python3 prof/selfprof.py logs-ws/prof-tbx-$n.txt 400 > logs-ws/prof-tbx-$n-self.txt
  echo "== $n CPU"; head -2 logs-ws/prof-tbx-$n-self.txt; grep -v aok_gadget_ logs-ws/prof-tbx-$n-self.txt | sed -n 2,30p
  echo "gadgets total: $(grep aok_gadget_ logs-ws/prof-tbx-$n-self.txt | awk '{s+=$2} END{print s}')"
done
echo TBX-DONE
