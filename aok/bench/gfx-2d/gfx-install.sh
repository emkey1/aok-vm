#!/bin/bash
# gfx-install.sh -- the patched engines (RISC-V; ENGINES="riscv64 ppc" adds PowerPC) (build-qemu-gfx-ios_simulator-tci) into the simulator copy of the
# app in ~/aok-vm-bench/gfx, wrapped by UTM's fixup.sh against a scratch sysroot that links to the real one
# (so the real sysroot is not touched), then the app signed again and installed in the gfx simulator.
set -e
E=$HOME/aok-vm-bench/engines; G=$HOME/aok-vm-bench/gfx
REAL=$E/UTM/sysroot-ios_simulator-tci-arm64; T=$G/sysroot-scratch
rm -rf $T; mkdir -p $T/Frameworks; ln -s $REAL/lib $T/lib
for f in $REAL/Frameworks/*.framework; do ln -s $f $T/Frameworks/; done
APP="$G/AOK VM.app"
# ENGINES: the guests whose engines to install (riscv64 by default; ppc for ppcvga.sh)
for e in ${ENGINES:-riscv64}; do
    F=qemu-$e-softmmu
    rm $T/Frameworks/$F.framework
    $E/UTM/scripts/fixup.sh -p ios_simulator-tci -s $T -m 15.0 $E/qemu-out-gfx-ios_simulator-tci/lib/lib$F.dylib
    [ -f $G/$F-b17.keep ] || cp "$APP/Frameworks/$F.framework/$F" $G/$F-b17.keep
    cp $T/Frameworks/$F.framework/$F "$APP/Frameworks/$F.framework/"
    otool -L "$APP/Frameworks/$F.framework/$F" | grep -v "@rpath\|/usr/lib\|/System" | tail -n +2 || true
    codesign -f -s - "$APP/Frameworks/$F.framework" 2>&1 | tail -1
done
codesign -f -s - --preserve-metadata=entitlements "$APP" 2>&1 | tail -1
xcrun simctl install $(cat $G/sim.udid) "$APP" && echo GFXINSTALL-DONE
