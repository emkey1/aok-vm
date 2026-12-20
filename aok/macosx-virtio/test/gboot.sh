#!/bin/bash
# gboot.sh TAG -- on m6: start the build machine and wait until ssh answers and the driver logged "enabled".
cd ~/osx-vgpu
GS=./gs.sh; VM=./tvm.sh; [ "$OS" = leo ] && { GS=./lgs.sh; VM=./lvm.sh; }   # OS=leo: the Leopard machine
$VM "$@" > /dev/null
for i in $(seq 1 60); do sleep 5; $GS true 2>/dev/null && break; done
for i in $(seq 1 12); do sleep 5; $GS "grep -q 'VirtioGPU: enabled' /var/log/system.log" 2>/dev/null && break; done
$GS "grep VirtioGPU /var/log/system.log | grep -v sudo | tail -4"
