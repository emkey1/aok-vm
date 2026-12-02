#!/bin/bash
cd ~/aok-vm-bench; export PATH=/opt/homebrew/bin:$PATH; B=$PWD/build-l4
for a in aarch64 x86_64 riscv64; do Q=$B/qemu-system-$a-unsigned
 echo "== $a, two CPUs"; SMP=2 bash lws/lws.sh floor2-$a 3 $a base=$Q:QEMU_AOK_X=0 min12=$Q:QEMU_AOK_TLB_MIN_BITS=12 min13=$Q:QEMU_AOK_TLB_MIN_BITS=13; done
cd src-l4 && git diff > ../l4-switch.diff && git checkout -q -- accel && git apply ../lws/floor-final.diff && git diff --stat && cd ../build-l4 && ninja > ninja2.out 2>&1 && echo BUILD-OK; grep -c warning: ninja2.out
cd ~/aok-vm-bench; caffeinate -i bash flush-gates.sh build-l4
echo FLOOR2-ALL-DONE
