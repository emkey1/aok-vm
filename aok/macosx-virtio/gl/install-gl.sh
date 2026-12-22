#!/bin/bash
# install-gl.sh -- in a Mac OS X 10.4 or 10.5 PPC guest, from this directory: build AOKVirtioGLDriver
# (the pass-through GL plugin named by the VirtioGPU accelerator's IOGLBundleName) and install
# it into /System/Library/Extensions. Needs sudo. No restart: GL loads plugins per process;
# restart the WindowServer (log out, or sudo killall -KILL WindowServer) for the server side.
set -e
B=AOKVirtioGLDriver
V=$(sw_vers -productVersion | cut -d. -f1,2)
[ -f aokgld-$V.c ] || { echo "generate first, on any machine: python3 gen.py exports-$V.txt > aokgld-$V.c"; exit 1; }
echo "building $B"
cc -std=gnu99 -O1 -bundle -DAOK_DRIVER -I. -I../VirtioGPU -o $B aokgld-$V.c -framework IOKit -framework CoreFoundation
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

# the 2D blit engine (blit/): CoreGraphics composites a display with GL only once it has one
G=AOKVirtioGA
echo "building $G"
cc -std=gnu99 -O2 -bundle -o $G blit/$G.c -framework IOKit -framework CoreFoundation
T=/tmp/$G.plugin; rm -rf $T; mkdir -p $T/Contents/MacOS
cp $G $T/Contents/MacOS/; cp blit/Info.plist $T/Contents/
echo "installing /System/Library/Extensions/$G.plugin"
sudo rm -rf /System/Library/Extensions/$G.plugin
sudo cp -R $T /System/Library/Extensions/
sudo chown -R root:wheel /System/Library/Extensions/$G.plugin

# the accelerator names this plugin, so the driver ships with it off; now it may start at boot by
# itself (2: on 10.4, when the display device has virgl). Reinstalling the driver resets this: run again.
K=/System/Library/Extensions/VirtioGPU.kext/Contents/Info.plist
if [ -f $K ]; then
    sudo perl -0pi -e 's|(<key>VirtioGPUAccelerator</key>\s*<integer>)\d+(</integer>)|${1}2${2}|' $K
    sudo touch /System/Library/Extensions
fi
echo "done; restart Mac OS X. To turn the accelerator on now: ./vgset VirtioGPUAccelerator 1, then restart the WindowServer"
