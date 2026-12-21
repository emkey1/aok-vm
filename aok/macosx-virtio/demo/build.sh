#!/bin/sh
# build.sh -- in a Mac OS X guest with Xcode (2.5 on Tiger or later): make QEDemo.app here from QEDemo.m.
# Built against the 10.4 SDK when it is there, so the same app runs on 10.4 and 10.5.
set -e
cd "$(dirname "$0")"
SDK=/Developer/SDKs/MacOSX10.4u.sdk
FLAGS="-O2 -arch ppc -mmacosx-version-min=10.4"
[ -d $SDK ] && FLAGS="$FLAGS -isysroot $SDK"
rm -rf QEDemo.app
mkdir -p QEDemo.app/Contents/MacOS QEDemo.app/Contents/Resources
cc $FLAGS -o QEDemo.app/Contents/MacOS/QEDemo QEDemo.m -framework Cocoa -framework OpenGL -framework ApplicationServices
cat > QEDemo.app/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple Computer//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>QEDemo</string>
<key>CFBundleIdentifier</key><string>app.ish.aok.qedemo</string>
<key>CFBundleName</key><string>QEDemo</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>10.4</string>
<key>NSPrincipalClass</key><string>DemoApp</string>
</dict></plist>
P
echo "built $(pwd)/QEDemo.app"
