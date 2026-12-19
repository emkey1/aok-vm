#!/bin/bash
# build.sh [OUT] -- QEMU's Mac VGA driver (qemu_vga.ndrv) with AOK VM's changes, built with Retro68.
#
# Needs Retro68 built for PowerPC (github.com/autc04/Retro68: build-toolchain.bash --no-68k --no-carbon,
# with Homebrew's boost gmp mpfr libmpc bison texinfo), at $RETRO68 (default ~/Retro68-build/toolchain).
# Fetches QemuMacDrivers at the commit QEMU pins (roms/QemuMacDrivers), turns its Mac line endings into
# Unix ones, applies qemu_vga-aok.patch, and builds with compat/ standing in for the Universal Interfaces
# headers that Retro68's Multiversal Interfaces lack. The driver lands in OUT (default ./qemu_vga.ndrv).
set -e
H=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$H/qemu_vga.ndrv}
RETRO68=${RETRO68:-$HOME/Retro68-build/toolchain}
COMMIT=90c488d5f4a407342247b9ea869df1c2d9c8e266
W=${W:-$HOME/aok-vm-work/ndrv-build}
export PATH=/opt/homebrew/bin:$PATH
mkdir -p "$W"
[ -d "$W/QemuMacDrivers" ] || git clone -q https://gitlab.com/qemu-project/QemuMacDrivers.git "$W/QemuMacDrivers"
git -C "$W/QemuMacDrivers" checkout -q $COMMIT
rm -rf "$W/src" "$W/build"; mkdir -p "$W/src" "$W/build"
Q=$W/QemuMacDrivers
for f in "$Q"/QemuVGADriver/src/* "$Q"/shared/MacDriverUtils.c "$Q"/shared/MacDriverUtils.h "$Q"/shared/logger.h; do
    tr '\r' '\n' < "$f" > "$W/src/$(basename "$f")"
done
patch -s -d "$W/src" -p1 < "$H/qemu_vga-aok.patch"
cp "$H/CMakeLists.txt" "$W/"; rm -rf "$W/compat"; cp -R "$H/compat" "$W/"
cd "$W/build"
cmake .. -DCMAKE_TOOLCHAIN_FILE="$RETRO68/powerpc-apple-macos/cmake/retroppc.toolchain.cmake" > /dev/null
make 2>&1 | grep -E "error|warning" || true
cp qemu_vga.pef "$OUT"
echo "built $OUT ($(wc -c < "$OUT") bytes)"
