#!/bin/bash
# pointer.sh TAG -- on m6: boot the app's Tiger, trace cursor commands from the start, use the relative mouse, move the pointer, screenshot
cd ~/osx-vgpu; TAG=$1; D=$(cat sim.udid); Q() { python3 -I qmp.py app.qmp "$@"; }; H() { Q hmp "$1"; }
G() { perl -e 'alarm shift; exec @ARGV' "$1" ./gs.sh "$2" 2>/dev/null; }
bash appgl.sh $TAG >/dev/null 2>&1; for i in $(seq 1 20); do [ -S app.qmp ] && H 'trace-event virtio_gpu_update_cursor on' >/dev/null 2>&1 && break; sleep 0.5; done
for i in $(seq 1 30); do G 6 true && break; sleep 2; done; sleep 6; echo "--- mice"; H 'info mice'
G 8 'glre/dispctl warp 400 300 | head -1'; sleep 1; xcrun simctl io $D screenshot shots/$TAG-abs.png >/dev/null 2>&1
M=$(H 'info mice' | grep -i -o "Mouse #[0-9]*: QEMU HID Mouse\|Mouse #[0-9]*: QEMU USB Mouse" | grep -o "#[0-9]*" | head -1 | tr -d '#'); echo "relative mouse: ${M:-none}"; [ -n "$M" ] && H "mouse_set $M"; sleep 1
for i in 1 2 3 4 5 6; do H 'mouse_move 12 9' >/dev/null; sleep 0.2; done; sleep 1; xcrun simctl io $D screenshot shots/$TAG-rel.png >/dev/null 2>&1
for f in abs rel; do sips -Z 1200 shots/$TAG-$f.png >/dev/null; done
L=appdata/debug.log; grep -a "update_cursor" $L | head -40; echo CURT-END
