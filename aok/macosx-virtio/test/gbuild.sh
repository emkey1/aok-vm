#!/bin/bash
# gbuild.sh -- on m6: send ~/osx-vgpu/src/VirtioGPU to the guest (Tiger, or Leopard with OS=leo) and make it there.
cd ~/osx-vgpu
GS=./gs.sh; VM=./tvm.sh; [ "$OS" = leo ] && { GS=./lgs.sh; VM=./lvm.sh; }   # OS=leo: the Leopard machine
tar -C src -cf - VirtioGPU | $GS "rm -rf /tmp/vg && mkdir -p /tmp/vg && tar -C /tmp/vg -xf - && cd /tmp/vg/VirtioGPU && make 2>&1 | grep -v '^ *$' | tail -40 && ls -la build/VirtioGPU.kext/Contents/MacOS"
