#!/bin/bash
# PowerPC kit workloads, HEAD engine vs deep forwarding, 5 rounds, the order alternating each round; cycwrap's WL lines.
W=$HOME/aok-vm-bench; list=coremark,nbody,xz,sha256,awk
A="-M mac99,via=pmu -cpu g4 -m 1024 -L $W/src/pc-bios -kernel $W/kit/ppc/vmlinux -initrd $W/kit/ppc/initramfs.cpio -display none -monitor none -serial stdio -no-reboot"
echo "START $(date) $(sysctl -n vm.loadavg)"
for r in 1 2 3 4 5; do
  [ $((r % 2)) = 1 ] && o="head dfw" || o="dfw head"
  for v in $o; do
    env QEMU_AOK=1 "$W/cycwrap" -q "$v-$r" $HOME/aok-hr/qa/q-pp-$v $A -append "console=ttyS0 rdinit=/init quiet bench=$list" < /dev/null 2>&1 | grep -a "^WL \|CHECKSUM\|^SUM"
  done
  echo "ROUND $r $(date +%T) $(sysctl -n vm.loadavg)"
done
echo AB-PDFW-DONE
