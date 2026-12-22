# guest-modes-pic.sh -- in the guest, with VirtioGPUFixedModes 1 in the kext plist (read at boot): resolution changes on the main virtio display while the GPU draws; pictures /tmp/x-m*.raw
open -a Calculator; cd ~/glre; W=$(ps axc | awk '/WindowServer/{print $1}'); S() { echo password | sudo -S -p "" "$@"; }
cnt() { S cat /tmp/aokdw-$W.log | grep -E '^-- gpu' | tail -1; }
n() { ./dispctl list | awk '/vendor 0x4914/{print $2}'; }
pic() { touch /tmp/aokgld-grab; for i in 1 2; do osascript -e "tell app \"Finder\" to activate"; sleep 1; osascript -e "tell app \"Calculator\" to activate"; sleep 1; done; rm -f /tmp/aokgld-grab; cp /tmp/aokgld-grab.raw /tmp/x-$1.raw; echo "$1: picture $(od -A n -t d4 -N 8 /tmp/x-$1.raw)  screen $(./dispctl list | awk '/vendor 0x4914/{print $6}' | head -1) $(./dispctl list | grep 'vendor 0x4914' | cut -d: -f2 | cut -d, -f1-2)"; }
cnt; ./dispctl list | grep -A1 "vendor 0x4914" | cut -c1-300
for m in "1024 768" "640 480" "1280 1024" "1360 1024"; do set -- $m; ./dispctl mode $(n) $1 $2; sleep 2; pic m$1; done
echo "WindowServer before $W now $(ps axc | awk '/WindowServer/{print $1}')"; cnt; S dmesg | grep -E 'VirtioGPU(3D)?: ' | tail -12
cd /tmp; tar cf - x-m*.raw | gzip -1 > /tmp/x-m.tgz
