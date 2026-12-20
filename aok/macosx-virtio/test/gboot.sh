#!/bin/bash
# gboot.sh TAG -- on m6: start the build machine and wait until ssh answers and the driver logged "enabled".
cd ~/osx-vgpu; ./tvm.sh "$@" > /dev/null
for i in $(seq 1 60); do sleep 5; ./gs.sh true 2>/dev/null && break; done
for i in $(seq 1 12); do sleep 5; ./gs.sh "grep -q 'VirtioGPU: enabled' /var/log/system.log" 2>/dev/null && break; done
./gs.sh "grep VirtioGPU /var/log/system.log | grep -v sudo | tail -4"
