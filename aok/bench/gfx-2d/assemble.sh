#!/bin/bash
# assemble.sh -- build 17's signed device app with the five engine frameworks from m6's wrap-dev.sh in place of
# its own (stripped -S -x as Xcode strips them), signed again with the same identity and entitlements.
set -e
G=$HOME/aok-vm-work/gfx-m4; B="$HOME/aok-vm-work/dd/Build/Products/Release-iphoneos/AOK VM.app"; T="$G/AOK VM.app"
rsync -a --delete m6:aok-vm-bench/gfx-fw/ $G/fw/
rm -rf "$T"; cp -R "$B" "$T"
codesign -d --entitlements - --xml "$B" > $G/app.entitlements 2>/dev/null
ID=$(codesign -dvv "$B" 2>&1 | sed -n 's/^Authority=\(Apple Development.*\)/\1/p')
for a in riscv64 aarch64 x86_64 ppc ppc64; do
    f="$T/Frameworks/qemu-$a-softmmu.framework/qemu-$a-softmmu"
    cp "$G/fw/qemu-$a-softmmu.framework/qemu-$a-softmmu" "$f"; xcrun strip -S -x "$f"
    codesign -f -s "$ID" "$T/Frameworks/qemu-$a-softmmu.framework" 2>&1 | grep -v "replacing existing" || true
done
codesign -f -s "$ID" --entitlements $G/app.entitlements "$T" 2>&1 | grep -v "replacing existing" || true
codesign --verify --deep --strict "$T" && echo "ASSEMBLED $(strings "$T/Frameworks/qemu-riscv64-softmmu.framework/qemu-riscv64-softmmu" | grep -c QEMU_SPICE_REFRESH_MS)"
