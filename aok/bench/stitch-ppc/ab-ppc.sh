#!/bin/bash
# ab-ppc.sh REPS: the PowerPC kit's workloads on the engine before stitching (base), the stitched engine with
# QEMU_AOK_STITCH=0 (off) and with it (st), interleaved; host cycles per workload (cycwrap's WL lines).
W=$HOME/aok-vm-bench; reps=${1:-5}; list=coremark,nbody,xz,sha256,awk
A="-M mac99,via=pmu -cpu g4 -m 1024 -L $W/src/pc-bios -kernel $W/kit/ppc/vmlinux -initrd $W/kit/ppc/initramfs.cpio -display none -monitor none -serial stdio -no-reboot"
echo "START $(date) $(sysctl -n vm.loadavg)"
for r in $(seq $reps); do
  for v in base off st; do
    case $v in base) q=$HOME/aok-hr/qa/q-pp-base; e= ;; off) q=$HOME/aok-hr/qa/q-pp-st; e=QEMU_AOK_STITCH=0 ;; st) q=$HOME/aok-hr/qa/q-pp-st; e= ;; esac
    env QEMU_AOK=1 $e "$W/cycwrap" -q "$v-$r" $q $A -append "console=ttyS0 rdinit=/init quiet bench=$list" < /dev/null 2>&1 | grep -a "^WL \|CHECKSUM\|^SUM"
  done
  echo "ROUND $r $(date +%T) $(sysctl -n vm.loadavg)"
done
echo AB-PPC-DONE
