#!/bin/bash
# on the host: lws.sh TAG ROUNDS ARCH NAME=BINARY:ENV,ENV ... -- boots the bench image of ARCH (aarch64, riscv64, x86_64)
# on each variant in turn, ROUNDS times interleaved, runs lws-guest.sh (two passes; the second is the number), and writes
# logs-lws/TAG.txt: "ROUND NAME PASS TEST SECONDS" and "ROUND NAME sum TEST HASH".
# The script and the init that runs it are a second cpio after the image's own (the kernel unpacks both).
W=${W:-$HOME/aok-vm-bench}; here=$(cd "$(dirname "$0")" && pwd); tag=$1; R=$2; A=$3; shift 3
SMP=${SMP:-1}; PASSES=${PASSES:-2}; out=$W/logs-lws/$tag.txt; mkdir -p "$W/logs-lws"
x=$(mktemp -d)
mkdir -p $x/bench; cp "$here/lws-guest.sh" $x/bench/; chmod +x $x/bench/lws-guest.sh
cat > $x/lwsinit <<I
#!/bin/sh
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
mkdir -p /proc /sys /dev /tmp; mount -t devtmpfs dev /dev; exec </dev/console >/dev/console 2>&1
mount -t proc proc /proc; mount -t sysfs sys /sys; mount -t tmpfs tmp /tmp
sh /bench/lws-guest.sh $PASSES; echo 1 > /proc/sys/kernel/sysrq; echo o > /proc/sysrq-trigger; sleep 60
I
chmod +x $x/lwsinit
(cd $x && find . | cpio -o -H newc 2>/dev/null) > $x/extra.cpio
IMG=$x/i.cpio; cp "$W/initramfs-$A.cpio" $IMG
python3 -c "
import sys
p=sys.argv[1]; n=len(open(p,'rb').read()); open(p,'ab').write(b'\0'*((-n)%512))" $IMG
cat $x/extra.cpio >> $IMG
P="root=none rdinit=/lwsinit quiet"
run() { # binary env
  case $A in
  aarch64) set -- "$1" "$2" -M virt -cpu ${CPUM:-cortex-a72} -kernel $W/kernel/vmlinuz-virt-aarch64 -append "console=ttyAMA0 $P" ;;
  riscv64) set -- "$1" "$2" -M virt -cpu ${CPUM:-rv64} -L $W/src-aok/pc-bios -kernel $W/kernel/Image-lts-riscv64 -append "console=ttyS0 $P" ;;
  x86)     set -- "$1" "$2" -M q35 -cpu ${CPUM:-qemu32,+rdrand} -L $W/src-aok/pc-bios -nic none -kernel $W/kernel/vmlinuz-virt-x86 -append "console=ttyS0 random.trust_cpu=on $P" ;;
  x86_64)  set -- "$1" "$2" -M q35 -cpu ${CPUM:-qemu64,+rdrand} -L $W/src-aok/pc-bios -nic none -kernel $W/kernel/vmlinuz-virt-x86_64 -append "console=ttyS0 random.trust_cpu=on $P" ;;
  esac
  b=$1; e=$2; shift 2
  env QEMU_AOK=1 $(echo "$e" | tr , ' ') $PRE perl -e 'alarm 1500; exec @ARGV' $b "$@" -smp $SMP -m 2048 -display none -monitor none -serial stdio -no-reboot -initrd $IMG < /dev/null
}
: > $out
for r in $(seq $R); do for v in "$@"; do
  n=${v%%=*}; s=${v#*=}; b=${s%%:*}; e=; [ "$s" != "$b" ] && e=${s#*:}
  run "$b" "$e" 2>&1 | tr -d '\r' | awk -v r=$r -v n=$n '/^ROUND /{p=$2} /^T /{print r,n,p,$2,$3} /^sum /{print r,n,"sum",$2,$3} /LWS-END/{print r,n,"end"} /panic|Oops/{print r,n,"BAD",$0}' >> $out
done; done
rm -rf $x; python3 $here/lwssum.py $out; echo LWS-DONE
