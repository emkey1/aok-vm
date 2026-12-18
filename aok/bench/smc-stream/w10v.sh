#!/bin/bash
# w10v.sh TAG BINARY CPU SMP SECONDS [ENV=..]: Windows 10 setup ISO boot; watches the screen every 10 s:
# "SETUP t" when Setup's purple shows, "BSOD t" when the blue screen shows (then stops). PASS = setup and no BSOD.
export PATH=/opt/homebrew/bin:$PATH
cd ~/aok-vm-bench/win10; T=$1; Q=$2; C=$3; P=$4; N=$5; shift 5
L=$HOME/aok-hr/src-st/pc-bios; d=v-$T; rm -rf $d; mkdir -p $d
$HOME/aok-vm-bench/build-wsa/qemu-img create -f qcow2 $d/disk.qcow2 40G > /dev/null
env QEMU_AOK=1 "$@" perl -e "alarm $N; exec @ARGV" $Q -M q35 -cpu $C -smp $P -m 4096 -L $L \
  -drive file=$d/disk.qcow2,if=none,id=d0 -device ahci,id=ahci -device ide-hd,drive=d0,bus=ahci.0 \
  -drive file=Win10_22H2_English_x64v1.iso,media=cdrom,if=none,id=cd,readonly=on -device ide-cd,drive=cd,bus=ahci.1 \
  -boot d -vga std -display none -nic none -no-reboot \
  -monitor unix:$d/mon.sock,server,nowait $QARGS > $d/qemu.log 2>&1 &
q=$!; t0=$(date +%s); seen=
while kill -0 $q 2>/dev/null; do
  sleep 10; t=$(( $(date +%s) - t0 ))
  echo "screendump $PWD/$d/s.ppm" | nc -U -w 2 $d/mon.sock > /dev/null 2>&1; sleep 1
  c=$(python3 -c '
import sys
b=open(sys.argv[1],"rb").read(); parts=b.split(maxsplit=4); w=int(parts[1]); off=len(b)-int(parts[1])*int(parts[2])*3
p=off+(50*w+50)*3; print(*b[p:p+3])' $d/s.ppm 2>/dev/null)
  case "$c" in
    "0 119 214"|"0 120 215") echo "BSOD $t"; cp $d/s.ppm $d/bsod.ppm; sips -s format png $d/bsod.ppm --out $d/bsod.png >/dev/null 2>&1; kill $q; break;;
    "24 0 82") [ -z "$seen" ] && { echo "SETUP $t"; seen=1; };;
  esac
done
wait $q 2>/dev/null
[ -n "$seen" ] && ! [ -f $d/bsod.ppm ] && echo "PASS $T" || echo "FAIL $T"
