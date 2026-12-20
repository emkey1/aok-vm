#!/bin/bash
# gload.sh -- on m6: kextload the guest's freshly built /tmp/vg/VirtioGPU/build/VirtioGPU.kext and show its log.
cd ~/osx-vgpu
./gs.sh 'P=password; echo $P | sudo -S -p "" rm -rf /tmp/VirtioGPU.kext; echo $P | sudo -S -p "" cp -R /tmp/vg/VirtioGPU/build/VirtioGPU.kext /tmp/; echo $P | sudo -S -p "" chown -R root:wheel /tmp/VirtioGPU.kext; echo $P | sudo -S -p "" kextload -t /tmp/VirtioGPU.kext 2>&1 | tail -15; sleep 3; kextstat | grep -i virtio; grep VirtioGPU /var/log/system.log | tail -40'
