#!/bin/bash
# gbuild.sh -- on m6: send ~/osx-vgpu/src/VirtioGPU to the Tiger guest and make it there.
cd ~/osx-vgpu
tar -C src -cf - VirtioGPU | ./gs.sh "rm -rf /tmp/vg && mkdir -p /tmp/vg && tar -C /tmp/vg -xf - && cd /tmp/vg/VirtioGPU && make 2>&1 | grep -v '^ *$' | tail -40 && ls -la build/VirtioGPU.kext/Contents/MacOS"
