#!/bin/bash
# install-gl.sh -- in a Mac OS X 10.5 PPC guest, from this directory: build AOKVirtioGLDriver
# (the pass-through GL plugin named by the VirtioGPU accelerator's IOGLBundleName) and install
# it into /System/Library/Extensions. Needs sudo. No restart: GL loads plugins per process;
# restart the WindowServer (log out, or sudo killall -KILL WindowServer) for the server side.
set -e
B=AOKVirtioGLDriver
[ -f aokgld-10.5.c ] || { echo "generate first, on any machine: python3 gen.py exports-10.5.txt > aokgld-10.5.c"; exit 1; }
echo "building $B"
cc -std=gnu99 -O1 -bundle -DAOK_DRIVER -o $B aokgld-10.5.c
T=/tmp/$B.bundle; rm -rf $T; mkdir -p $T/Contents/MacOS $T/Contents/Resources
cp $B $T/Contents/MacOS/
# the software renderer it forwards to: a private copy, so its globals are not GLEngine's own copy's
cp /System/Library/Frameworks/OpenGL.framework/Resources/GLRendererFloat.bundle/GLRendererFloat $T/Contents/Resources/
cat > $T/Contents/Info.plist <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple Computer//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>English</string>
<key>CFBundleExecutable</key><string>$B</string>
<key>CFBundleIdentifier</key><string>org.aokvm.driver.$B</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundlePackageType</key><string>BNDL</string>
<key>CFBundleSignature</key><string>????</string>
<key>CFBundleVersion</key><string>0.1.0</string>
</dict></plist>
PL
echo "installing /System/Library/Extensions/$B.bundle"
sudo rm -rf /System/Library/Extensions/$B.bundle
sudo cp -R $T /System/Library/Extensions/
sudo chown -R root:wheel /System/Library/Extensions/$B.bundle
echo "done; turn the accelerator on with: ./vgset VirtioGPUAccelerator 1"
