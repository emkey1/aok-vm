#!/bin/bash
# smctest.sh BINARY [ENV..]: the x86_64 bench kernel runs /smc1 and /smc2 (code written in its own block); prints their errors
W=$HOME/aok-vm-bench; x=$(mktemp -d); Q=$1; shift
cp ~/aok-hr/smcbin/smc1 ~/aok-hr/smcbin/smc2 $x/; chmod +x $x/smc1 $x/smc2
cat > $x/chk <<'I'
#!/bin/sh
mkdir -p /proc /dev; mount -t proc proc /proc; mount -t devtmpfs dev /dev
/smc1; echo "SMC1 errors $?"; /smc2; echo "SMC2 errors $?"
echo o > /proc/sysrq-trigger; sleep 5
I
chmod +x $x/chk; (cd $x && printf 'chk\nsmc1\nsmc2\n' | cpio -o -H newc 2>/dev/null) > $x/e.cpio
cp $W/initramfs-x86_64.cpio $x/i.cpio; python3 -c "
import sys;p=sys.argv[1];n=len(open(p,'rb').read());open(p,'ab').write(b'\0'*((-n)%512))" $x/i.cpio; cat $x/e.cpio >> $x/i.cpio
env QEMU_AOK=1 "$@" perl -e 'alarm 400; exec @ARGV' $Q -M q35 -cpu max -L $HOME/aok-hr/src-st/pc-bios -nic none -kernel $W/kernel/vmlinuz-virt-x86_64 \
  -append "console=ttyS0 rdinit=/chk quiet" -initrd $x/i.cpio -m 1024 -smp ${SMP:-1} -display none -monitor none -serial stdio -no-reboot < /dev/null 2>&1 | tr -d '\r' | grep -a -E "SMC|Kernel panic|error" | tail -5
rm -rf $x
