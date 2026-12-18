#!/bin/bash
# gfx-install.sh -- the patched RISC-V engine (build-qemu-gfx-ios_simulator-tci) into the simulator copy of the
# app in ~/aok-vm-bench/gfx, wrapped by UTM's fixup.sh against a scratch sysroot that links to the real one
# (so the real sysroot is not touched), then the app signed again and installed in the gfx simulator.
set -e
E=$HOME/aok-vm-bench/engines; G=$HOME/aok-vm-bench/gfx
REAL=$E/UTM/sysroot-ios_simulator-tci-arm64; T=$G/sysroot-scratch
rm -rf $T; mkdir -p $T/Frameworks; ln -s $REAL/lib $T/lib
for f in $REAL/Frameworks/*.framework; do ln -s $f $T/Frameworks/; done
rm $T/Frameworks/qemu-riscv64-softmmu.framework
$E/UTM/scripts/fixup.sh -p ios_simulator-tci -s $T -m 15.0 $E/qemu-out-gfx-ios_simulator-tci/lib/libqemu-riscv64-softmmu.dylib
APP="$G/AOK VM.app"
cp "$APP/Frameworks/qemu-riscv64-softmmu.framework/qemu-riscv64-softmmu" $G/qemu-riscv64-b17 2>/dev/null || true
[ -f $G/qemu-riscv64-b17.keep ] || cp $G/qemu-riscv64-b17 $G/qemu-riscv64-b17.keep
cp $T/Frameworks/qemu-riscv64-softmmu.framework/qemu-riscv64-softmmu "$APP/Frameworks/qemu-riscv64-softmmu.framework/"
otool -L "$APP/Frameworks/qemu-riscv64-softmmu.framework/qemu-riscv64-softmmu" | grep -v "@rpath\|/usr/lib\|/System" | tail -n +2 || true
codesign -f -s - "$APP/Frameworks/qemu-riscv64-softmmu.framework" 2>&1 | tail -1
codesign -f -s - --preserve-metadata=entitlements "$APP" 2>&1 | tail -1
strings "$APP/Frameworks/qemu-riscv64-softmmu.framework/qemu-riscv64-softmmu" | grep -c QEMU_SPICE_REFRESH_MS
xcrun simctl install $(cat $G/sim.udid) "$APP" && echo GFXINSTALL-DONE
