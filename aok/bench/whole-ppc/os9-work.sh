#!/bin/bash
# on MBP5: os9-work.sh TAG QEMU [VAR=VALUE...] -- Mac OS 9.2.2 (the bench disk, on a throwaway overlay) doing what
# ipad-one.sh times on the iPad: boot to the Finder, Gauge PRO's memory test x4, an AppleScript loop of 3,000,000
# turns, the Finder's copy of the System Folder; then QMP quit, so that QEMU_AOK_TBCOUNT's profile is written.
# Driven through QMP with OCR of the guest's screen. VAR=VALUE: the engine's environment.
export PATH=/opt/homebrew/bin:$PATH
W=$HOME/aok-vm-bench; M=$W/macos9; H=$HOME/aok-hr; T=$1; QB=$2; shift 2
R=$H/os9run; mkdir -p $R; cd $R
N=$W/engines/UTM/sysroot-ios-tci-arm64/share/qemu/ppc-ndrvloader
rm -f $T.qcow2 qmp-$T.sock; qemu-img create -q -f qcow2 -b $M/hd/os9-hd.qcow2 -F qcow2 $T.qcow2
env QEMU_AOK=1 QEMU_AOK_STATS=1 "$@" $QB -L $W/src-aok/pc-bios -nodefaults -vga none -nic none -device VGA,edid=on -smp 1 \
    -machine mac99,via=pmu,usb=on -accel tcg,tb-size=128 -device loader,addr=0x4000000,file=$N -prom-env "boot-command=init-program go" \
    -m 512 -audio none -device virtio-tablet-pci -device ide-hd,bus=ide.0,unit=0,drive=hd0,bootindex=0 \
    -drive "if=none,media=disk,id=hd0,file=$T.qcow2,format=qcow2" -display none -serial none \
    -qmp unix:qmp-$T.sock,server=on,wait=off < /dev/null > qemu-$T.log 2>&1 &
qp=$!
q() { python3 -I $W/qmp.py qmp-$T.sock "$@" 2>/dev/null; }
cmd() { q keydown meta_l sleep 0.3 key $1 sleep 0.3 keyup meta_l; }
cap() { q shot $R/s-$T.ppm > /dev/null; sips -s format png $R/s-$T.ppm --out $R/$1 > /dev/null 2>&1; }
ocr() { $H/ocr $R/$1; }
t0=$(date +%s); up=
for i in $(seq 120); do sleep 2; cap b-$T.png; ocr b-$T.png | grep -aq 'Macintosh HD' && ocr b-$T.png | grep -aq 'Special' && { up=$(( $(date +%s)-t0 )); break; }; done
echo "$T boot ${up:-NEVER}"; [ $up ] || { q hmp quit; exit 1; }
sleep 12
q click 190 152 sleep 2; cmd o; sleep 4; q click 313 112 sleep 2; cmd o; sleep 10
for i in 1 2 3 4; do q click 478 326 sleep 6; cap m-$T.png; echo "$T mem $(ocr m-$T.png | grep -a 'MB/sec' | head -1)"; done
cmd q; sleep 3; q click 400 400 sleep 1 click 594 66 sleep 2; cmd o; sleep 3; q type appli sleep 2; cmd o; sleep 3; q type 'apple e' sleep 2; cmd o; sleep 3; q type applescr sleep 2; cmd o; sleep 3; q type script sleep 2; cmd o; sleep 8
scr() { # NAME TEXT: run it, read the dialog's number
 q click 100 200 sleep 1; cmd a; q type "$2" sleep 1; cmd r; s=$(date +%s)
 for i in $(seq 300); do sleep 2; cap d-$T.png; ocr d-$T.png | grep -aqE '^OK|Syntax Error|Cancel' && break; done; e=$(( $(date +%s)-s ))
 cp d-$T.png $1-$T.png; ocr d-$T.png | grep -aq Error && echo "$T $1 ERROR-BOX"
 echo "$T $1 guest $(ocr d-$T.png | grep -aE '^[0-9 ]+$' | head -1) host $e"; q key ret sleep 3; }
L='set x to 7
set b to current date
repeat 3000000 times
set x to x * 31
set x to x mod 1009
end repeat
set c to current date
set r to c - b
display dialog r
'
scr loop "$L"
C='with timeout of 900 seconds
set b to current date
tell application "Finder"
duplicate folder "System Folder" of startup disk
end tell
set c to current date
set r to c - b
end timeout
display dialog r
'
q keyup meta_l sleep 1; scr copy "$C"
q hmp quit > /dev/null; for i in $(seq 30); do kill -0 $qp 2>/dev/null || break; sleep 1; done; kill $qp 2>/dev/null
rm -f $T.qcow2 s-$T.ppm; grep -a "aok stitch\|main loop entered" qemu-$T.log | cut -c1-200
echo "$T OS9-WORK-DONE $(( $(date +%s)-t0 )) s"
