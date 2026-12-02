#!/bin/bash
# asidrun.sh BIN SMP ENV
W=$HOME/aok-vm-bench; x=$(mktemp -d); cp $W/asid/asidtest.py $x/
cat > $x/ainit <<I
#!/bin/sh
export PATH=/usr/local/bin:/usr/bin:/sbin:/bin
mkdir -p /proc /sys /dev /tmp; mount -t devtmpfs dev /dev; exec </dev/console >/dev/console 2>&1
mount -t proc proc /proc; mount -t tmpfs tmp /tmp
if [ $2 = 1 ]; then python3 /asidtest.py 400; else for k in 1 2 3 4; do (cd /tmp; mkdir d\$k; sed "s#/tmp/f#/tmp/d\$k/f#;s#/dev/shm/f#/tmp/d\$k/f#" /asidtest.py > d\$k/t.py; python3 d\$k/t.py 400) & done; wait; fi
echo o > /proc/sysrq-trigger; sleep 60
I
chmod +x $x/ainit; (cd $x; find . | cpio -o -H newc 2>/dev/null) > $x/e.cpio; cp $W/initramfs-aarch64.cpio $x/i
python3 -c "
import sys
p=sys.argv[1]; n=len(open(p,'rb').read()); open(p,'ab').write(b'\0'*((-n)%512))" $x/i; cat $x/e.cpio >> $x/i
env QEMU_AOK=1 QEMU_AOK_STATS=1 $3 perl -e 'alarm 600; exec @ARGV' $1 -M virt -cpu cortex-a72 -kernel $W/kernel/vmlinuz-virt-aarch64 -append "console=ttyAMA0 root=none rdinit=/ainit quiet" -smp $2 -m 2048 -display none -monitor none -serial stdio -no-reboot -initrd $x/i < /dev/null 2>&1 | tr -d '\r' | grep -aE "ASIDTEST|contexts|Error|panic|Traceback"
rm -rf $x
