#!/bin/bash
# shot.sh TAG NAME [DEVICE] -- on m6: PNG of a console of machine TAG into ~/osx-vgpu/shots/NAME.png
cd ~/osx-vgpu; mkdir -p shots
python3 -I qmp.py $1.qmp shot $PWD/shots/$2.ppm $3 > /dev/null && sips -s format png shots/$2.ppm --out shots/$2.png > /dev/null 2>&1 && rm -f shots/$2.ppm && echo shots/$2.png
