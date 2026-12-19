#!/bin/bash
# leo-trace.sh LABEL -- Leopard on the gfx engine (macOS build) with the app's PowerPC devices
# (the board's USB keyboard and mouse only, virtio-tablet-pci), USB power traces to LABEL.log,
# QMP on LABEL.qmp. The disk is opened with snapshot=on (writes are thrown away).
set -e
L=$1; D=~/aok-vm-bench/leopard; cd $D
rm -f $L.log $L.qmp $L.serial
T=""
for t in usb_set_device_feature usb_clear_device_feature 'usb_ohci_port_*' usb_ohci_remote_wakeup usb_ohci_resume \
         usb_ohci_reset usb_ohci_start usb_ohci_stop usb_ohci_set_ctl usb_hub_set_port_feature usb_hub_clear_port_feature \
         usb_hub_attach; do T="$T -trace $t"; done
nohup ~/aok-vm-bench/build-doze/qemu-system-ppc -L ~/aok-vm-bench/src-doze/pc-bios -nodefaults -vga none -display none \
  -device sungem,netdev=net0 -netdev user,id=net0 -device VGA,edid=on -smp cpus=2 -machine mac99,via=pmu \
  -accel tcg,tb-size=512 -device loader,addr=0x4000000,file=/Users/mke/aok-vm-bench/engines/UTM/sysroot-ios-tci-arm64/share/qemu/ppc-ndrvloader -prom-env "boot-command=init-program go" -prom-env "boot-args=serial=3" -serial file:$D/$L.serial -m 2048 -audio none \
  -usb -device virtio-tablet-pci \
  -device ide-hd,bus=ide.0,unit=0,drive=d0 -drive if=none,id=d0,file=leopard.qcow2,snapshot=on \
  -qmp unix:$D/$L.qmp,server=on,wait=off -msg timestamp=on $T -D $D/$L.log > $D/$L.out 2>&1 &
echo "STARTED $!"
