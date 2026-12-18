#!/bin/bash
# wrap-dev.sh -- the device engines of gfx-build.sh (qemu-out-gfx-ios-tci) wrapped as frameworks by UTM's
# fixup.sh against a scratch sysroot that links to the real one; the five frameworks land in $W/gfx-fw.
set -e
W=$HOME/aok-vm-bench; E=$W/engines; REAL=$E/UTM/sysroot-ios-tci-arm64; T=$W/gfx-sysroot-scratch
rm -rf $T $W/gfx-fw; mkdir -p $T/Frameworks $W/gfx-fw; ln -s $REAL/lib $T/lib
for f in $REAL/Frameworks/*.framework; do ln -s $f $T/Frameworks/; done
for a in riscv64 aarch64 x86_64 ppc ppc64; do
    rm -f $T/Frameworks/qemu-$a-softmmu.framework
    $E/UTM/scripts/fixup.sh -p ios-tci -s $T -m 15.0 $E/qemu-out-gfx-ios-tci/lib/libqemu-$a-softmmu.dylib > /dev/null
    cp -R $T/Frameworks/qemu-$a-softmmu.framework $W/gfx-fw/
    echo "qemu-$a: $(strings $W/gfx-fw/qemu-$a-softmmu.framework/qemu-$a-softmmu | grep -c QEMU_SPICE_REFRESH_MS) refresh string, $(nm $W/gfx-fw/qemu-$a-softmmu.framework/qemu-$a-softmmu | grep -c aok_gadget_) gadgets"
done
echo WRAP-DONE
