#!/bin/bash
# a10x-app.sh DIR -- on the Mac the iPad is connected to: a copy of the last device build of AOK VM (or SRC) in DIR with
# the frameworks of a10x-wrap.sh (m6 ~/osx-vgpu/a10x-fw: the device PowerPC engine and the patched
# virglrenderer), signed again with the build's identity and entitlements. The build itself is not changed.
set -e
D=${1:?DIR}; SRC=${SRC:-"$HOME/aok-vm-work/dd/Build/Products/Release-iphoneos/AOK VM.app"}
ID=$(codesign -dvv "$SRC" 2>&1 | sed -n 's/^Authority=\(Apple Development: .*\)/\1/p' | head -1)
mkdir -p "$D" && cd "$D" && rm -rf fw "AOK VM.app"
scp -q -r m6:osx-vgpu/a10x-fw fw
ditto "$SRC" "AOK VM.app"; A="$D/AOK VM.app"
for n in qemu-ppc-softmmu virglrenderer.1; do
    cp "fw/$n.framework/$n" "$A/Frameworks/$n.framework/$n"
    codesign -f -s "$ID" "$A/Frameworks/$n.framework"
done
codesign -d --entitlements :- "$SRC" > ent.plist 2>/dev/null
codesign -f -s "$ID" --entitlements ent.plist "$A"
codesign --verify --deep --strict "$A" && echo "SIGNED $A"
