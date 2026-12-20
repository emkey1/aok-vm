#!/bin/bash
# rot.sh TAG W1xH1 W2xH2 ... -- on m6: resize the virtio display through VNC (port 5917) to each size in
# turn; after each, the driver's last log line, what CoreGraphics reports, and a picture shots/TAG-WxH.png.
cd ~/osx-vgpu; T=$1; shift
for s in "$@"; do
    python3 -I vncresize.py 127.0.0.1:5917 ${s%x*} ${s#*x} > /dev/null; sleep 10
    echo "== $s"
    ./gs.sh "grep -E 'VirtioGPU: ' /var/log/system.log | tail -1 | sed 's/.*kernel.0.: //'; ~/vg/tools/dispctl list | grep -A1 'display 1' | cut -c1-150"
    ./shot.sh $T $T-$s vgpu > /dev/null
done
