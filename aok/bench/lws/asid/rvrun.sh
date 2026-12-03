#!/bin/bash
# rvrun.sh BIN SMP ENV
W=$HOME/aok-vm-bench; x=$(mktemp -d); cp $W/asid/asidtest.py $W/asid/hugetest.py $x/
cat > $x/ainit <<I
#!/bin/sh
export PATH=/usr/local/bin:/usr/bin:/sbin:/bin
mkdir -p /proc /sys /dev /tmp; mount -t devtmpfs dev /dev; exec </dev/console >/dev/console 2>&1
mount -t proc proc /proc; mount -t sysfs sys /sys; mount -t tmpfs tmp /tmp
echo "THPMODE \$(cat /sys/kernel/mm/transparent_hugepage/enabled)"
python3 /hugetest.py
if [ $2 = 1 ]; then python3 /asidtest.py 400; else for k in 1 2 3 4; do (mkdir /tmp/d\$k; sed "s#/tmp/f#/tmp/d\$k/f#;s#/dev/shm/f#/tmp/d\$k/f#" /asidtest.py > /tmp/d\$k/t.py; python3 /tmp/d\$k/t.py 400) & done; wait; fi
echo o > /proc/sysrq-trigger; sleep 60
I
chmod +x $x/ainit; (cd $x; find . | cpio -o -H newc 2>/dev/null) > $x/e.cpio; cp $W/initramfs-riscv64.cpio $x/i
python3 -c "
import sys
p=sys.argv[1]; n=len(open(p,'rb').read()); open(p,'ab').write(b'\0'*((-n)%512))" $x/i; cat $x/e.cpio >> $x/i
env QEMU_AOK=1 $3 perl -e 'alarm 300; exec @ARGV' $1 -M virt -cpu rv64 -L $W/src-aok/pc-bios -kernel $W/kernel/Image-lts-riscv64 -append "console=ttyS0 root=none rdinit=/ainit quiet" -smp $2 -m 2048 -display none -monitor none -serial stdio -no-reboot -initrd $x/i < /dev/null 2>&1 | tr -d '\r' | grep -aE "ASIDTEST|HUGETEST|THPMODE|Error|panic|Traceback"
rm -rf $x
