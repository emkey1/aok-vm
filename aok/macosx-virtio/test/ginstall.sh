#!/bin/bash
# ginstall.sh -- on m6: build in the guest, install into /System/Library/Extensions, shut the guest down.
cd ~/osx-vgpu
GS=./gs.sh; VM=./tvm.sh; [ "$OS" = leo ] && { GS=./lgs.sh; VM=./lvm.sh; }   # OS=leo: the Leopard machine
OS=$OS ./gbuild.sh 2>&1 | grep -E "error|warning|VirtioGPU$" ; $GS 'P=password; cd /tmp/vg/VirtioGPU && test -f build/VirtioGPU.kext/Contents/MacOS/VirtioGPU || exit 1; echo $P | sudo -S -p "" rm -rf /System/Library/Extensions/VirtioGPU.kext; echo $P | sudo -S -p "" cp -R build/VirtioGPU.kext /System/Library/Extensions/; echo $P | sudo -S -p "" chown -R root:wheel /System/Library/Extensions/VirtioGPU.kext; echo $P | sudo -S -p "" touch /System/Library/Extensions; echo INSTALLED; echo $P | sudo -S -p "" shutdown -h now' 2>&1 | grep -E "INSTALLED|rror"
for i in $(seq 1 30); do sleep 3; pgrep -f "[q]emu-system-ppc.*osx-vgpu" > /dev/null || { echo "GUEST-DOWN"; exit 0; }; done; echo "still running"
