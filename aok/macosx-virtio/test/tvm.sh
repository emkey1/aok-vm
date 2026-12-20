#!/bin/bash
# tvm.sh TAG [EXTRA QEMU ARGS...] -- on m6: the Tiger build machine (osx-vgpu/tiger-build.qcow2, an overlay on
# macosx/work/tiger-final5.qcow2, kept), std VGA + virtio-gpu-pci, ssh on 127.0.0.1:2290, QMP osx-vgpu/TAG.qmp.
# DISK=... another disk; CD=file.cdr attaches a CD. GPU=none drops the virtio-gpu; GPU=dev,opts another one.
# ENGINE=path another qemu-system-ppc (build-vnc for -vnc); GPUFIRST=1 makes the virtio-gpu console 0 (VNC's).
W=~/aok-vm-bench; V=~/osx-vgpu; cd $V; T=$1; shift
[ -f tiger-build.qcow2 ] || $W/build-tl/qemu-img create -q -f qcow2 -b $W/macosx/work/tiger-final5.qcow2 -F qcow2 tiger-build.qcow2
rm -f $T.qmp
CDA=(); [ -n "$CD" ] && CDA=(-device ide-cd,bus=ide.1,unit=0,drive=cd0 -drive if=none,id=cd0,media=cdrom,readonly=on,format=raw,file=$CD)
G=(-device ${GPU:-virtio-gpu-pci,id=vgpu}); [ "$GPU" = none ] && G=()
GF=(); GL=("${G[@]}"); [ -n "$GPUFIRST" ] && { GF=("${G[@]}"); GL=(); }   # GPUFIRST=1: virtio-gpu is console 0
nohup ${ENGINE:-$W/build-doze/qemu-system-ppc} -L $W/src-doze/pc-bios -nodefaults -vga none -display none \
  -device sungem,netdev=net0 -netdev user,id=net0,hostfwd=tcp:127.0.0.1:${PORT:-2290}-:22 \
  "${GF[@]}" -device VGA,edid=on "${GL[@]}" -smp cpus=${CPUS:-2} -machine mac99,via=pmu -accel tcg,tb-size=512 \
  -device loader,addr=0x4000000,file=$W/engines/UTM/sysroot-ios-tci-arm64/share/qemu/ppc-ndrvloader \
  -prom-env "boot-command=init-program go" -m ${MEM:-1536} -audio none -usb -device usb-kbd -device usb-tablet \
  -device ide-hd,bus=ide.0,unit=0,drive=d0 -drive if=none,id=d0,file=${DISK:-tiger-build.qcow2} "${CDA[@]}" \
  -serial file:$V/$T.serial -qmp unix:$V/$T.qmp,server=on,wait=off "$@" > $V/$T.out 2>&1 < /dev/null &
echo "STARTED $!"
