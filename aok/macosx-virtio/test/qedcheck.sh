# qedcheck.sh -- in the guest after boot: GPU path on; settled pictures: fresh, after QEDemo, after QEDemo with the skip
Q=$HOME/qed/demo/QEDemo.app/Contents/MacOS/QEDemo; cd ~/glre
rm -f /tmp/aokgld-skipupdate; ./vgset VirtioGPUAccelerator 1; bash mode.sh virgl 2>&1 | grep -E "gpu draws" | head -1
sh grab.sh virgl >/dev/null && mv /tmp/virgl.raw /tmp/c-fresh.raw
$Q -seconds 15 -windows 8 2>&1 | grep -E "^windows"; sleep 3
sh grab.sh virgl >/dev/null && mv /tmp/virgl.raw /tmp/c-after.raw
touch /tmp/aokgld-skipupdate; sleep 2; $Q -seconds 15 -windows 8 2>&1 | grep -E "^windows"; sleep 3
sh grab.sh virgl >/dev/null && mv /tmp/virgl.raw /tmp/c-skip.raw
rm -f /tmp/aokgld-skipupdate; ls /tmp/c-*.raw
