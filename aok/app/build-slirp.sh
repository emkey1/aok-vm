#!/bin/bash
# build-slirp.sh TARBALL [ios-tci|ios_simulator-tci] -- build libslirp with patches/libslirp-v4.9.1.patch (UTM's
# change plus ours: a 169.254 client of a port forward, such as a Mac on the USB cable, reaches the guest as
# 10.0.2.2) and put it in this repository's sysroot in place of UTM's. UTM's is kept once, in
# SLIRP_WORK/stock-PLATFORM. No engine needs rebuilding: they load slirp.0.framework.
#
# TARBALL is libslirp-v4.9.1.tar.gz (the URL is SLIRP_SRC in patches/sources).
# Needs Xcode and Homebrew's meson, ninja and pkg-config. The compiler setup is build-engines.sh's.
set -e
R=$(cd "$(dirname "$0")/../.." && pwd)
TAR=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
PLAT=${2:-ios-tci}
WORK=${SLIRP_WORK:-$HOME/aok-vm-work/slirp}/build-$PLAT
PREFIX=$R/sysroot-$PLAT-arm64
STOCK=$(dirname "$WORK")/stock-$PLAT
[ "$(shasum -a 256 "$TAR" | cut -d' ' -f1)" = 3970542143b7c11e6a09a4d2b50f30a133473c41f15ed0bdcc3b7a1c450d9a5c ] ||
    { echo "$TAR is not libslirp 4.9.1" >&2; exit 1; }
[ -f "$PREFIX/lib/libslirp.0.dylib" ] || { echo "no libslirp in $PREFIX" >&2; exit 1; }
if [ ! -d "$STOCK" ]; then
    mkdir -p "$STOCK"
    cp -p "$PREFIX/lib/libslirp.0.dylib" "$STOCK/"
    cp -a "$PREFIX/Frameworks/slirp.0.framework" "$STOCK/"
fi
mkdir -p "$WORK"
B=$(mktemp -d "$WORK/b.XXXXXX")
mkdir "$B/src" "$B/pc"
tar xzf "$TAR" -C "$B/src" --strip-components 1
patch -d "$B/src" -p1 < "$R/patches/libslirp-v4.9.1.patch"
for f in "$PREFIX"/lib/pkgconfig/*.pc; do sed "s|^prefix=.*|prefix=$PREFIX|" "$f" > "$B/pc/$(basename "$f")"; done
case $PLAT in
    ios-tci)           SDK=iphoneos;        T=arm64-apple-ios15.0 ;;
    ios_simulator-tci) SDK=iphonesimulator; T=arm64-apple-ios15.0-simulator ;;
    *) echo "unknown platform $PLAT" >&2; exit 1 ;;
esac
S=$(xcrun --sdk $SDK --show-sdk-path)
cat > "$B/cross" <<X
[binaries]
c = ['$(xcrun --sdk $SDK --find clang)', '-target', '$T', '-isysroot', '$S']
ar = '$(xcrun --sdk $SDK --find ar)'
strip = '$(xcrun --sdk $SDK --find strip)'
pkg-config = '/opt/homebrew/bin/pkg-config'
[built-in options]
c_args = ['-I$PREFIX/include']
c_link_args = ['-L$PREFIX/lib']
[properties]
pkg_config_libdir = '$B/pc'
[host_machine]
system = 'darwin'
cpu_family = 'aarch64'
cpu = 'arm64'
endian = 'little'
X
export PATH=/opt/homebrew/bin:$PATH
unset PKG_CONFIG_PATH
meson setup "$B/out" "$B/src" --buildtype=release --prefix="$B/inst" --cross-file "$B/cross"
meson compile -C "$B/out"
meson install -C "$B/out" > /dev/null
# The same functions as UTM's, and nothing else, or the engines would not load.
N=$B/inst/lib/libslirp.0.dylib
diff <(nm -gU "$STOCK/libslirp.0.dylib" | awk '{print $3}' | sort) <(nm -gU "$N" | awk '{print $3}' | sort) ||
    { echo "the new libslirp's exported names differ from UTM's" >&2; exit 1; }
install_name_tool -id "$PREFIX/lib/libslirp.0.dylib" "$N"
cp -p "$N" "$PREFIX/lib/libslirp.0.dylib"
"$R/scripts/fixup.sh" -p "$PLAT" -s "$PREFIX" -m 15.0 "$PREFIX/lib/libslirp.0.dylib"
otool -L "$PREFIX/Frameworks/slirp.0.framework/slirp.0"
vtool -show-build "$PREFIX/Frameworks/slirp.0.framework/slirp.0" | grep -E 'platform|minos'
