#!/bin/bash
# lvm.sh TAG [EXTRA QEMU ARGS...] -- on m6: the Leopard 10.5.8 test machine. Overlays leopard-build.qcow2 and
# leopard-data.qcow2 sit on osx-vgpu/leopard-ipad/{leopard,data}.qcow2, the user's iPad VM "Mac OS X Leopard
# (Tiger upgrade)" copied 2026-12-20 (kept as copied). Disks as the app attaches them (ide.0 units 0 and 1),
# std VGA + virtio-gpu-pci, ssh on 127.0.0.1:2291, QMP osx-vgpu/TAG.qmp. Same variables as tvm.sh
# (CD, GPU, GPUFIRST, ENGINE, CPUS, MEM, PORT).
W=~/aok-vm-bench; V=~/osx-vgpu; cd $V; T=$1; shift
for d in leopard data; do
  [ -f leopard-$d-ovl.qcow2 ] || $W/build-tl/qemu-img create -q -f qcow2 -b $V/leopard-ipad/$d.qcow2 -F qcow2 leopard-$d-ovl.qcow2
done
rm -f $T.qmp
CDA=(); [ -n "$CD" ] && CDA=(-device ide-cd,bus=ide.1,unit=0,drive=cd0 -drive if=none,id=cd0,media=cdrom,readonly=on,format=raw,file=$CD)
G=(-device ${GPU:-virtio-gpu-pci,id=vgpu}); [ "$GPU" = none ] && G=()
GF=(); GL=("${G[@]}"); [ -n "$GPUFIRST" ] && { GF=("${G[@]}"); GL=(); }
nohup ${ENGINE:-$W/build-doze/qemu-system-ppc} -L $W/src-doze/pc-bios -nodefaults -vga none -display none \
  -device sungem,netdev=net0 -netdev user,id=net0,hostfwd=tcp:127.0.0.1:${PORT:-2291}-:22 \
  "${GF[@]}" -device VGA,edid=on "${GL[@]}" -smp cpus=${CPUS:-2} -machine mac99,via=pmu -accel tcg,tb-size=512 \
  -device loader,addr=0x4000000,file=$W/engines/UTM/sysroot-ios-tci-arm64/share/qemu/ppc-ndrvloader \
  -prom-env "boot-command=init-program go" -m ${MEM:-2048} -audio none -usb -device usb-kbd -device usb-tablet \
  -device ide-hd,bus=ide.0,unit=0,drive=d0,bootindex=0 -drive if=none,id=d0,file=${DISK:-$V/leopard-leopard-ovl.qcow2} \
  -device ide-hd,bus=ide.0,unit=1,drive=d1 -drive if=none,id=d1,file=$V/leopard-data-ovl.qcow2 "${CDA[@]}" \
  -serial file:$V/$T.serial -qmp unix:$V/$T.qmp,server=on,wait=off "$@" > $V/$T.out 2>&1 < /dev/null &
echo "STARTED $!"
