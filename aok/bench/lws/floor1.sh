#!/bin/bash
cd ~/aok-vm-bench; B=$PWD/build-l4
for a in aarch64 x86_64 riscv64; do Q=$B/qemu-system-$a-unsigned
 echo "== $a"; bash lws/lws.sh floor-$a 3 $a base=$Q:QEMU_AOK_X=0 min10=$Q:QEMU_AOK_TLB_MIN_BITS=10 min12=$Q:QEMU_AOK_TLB_MIN_BITS=12; done; echo FLOOR-ALL-DONE
