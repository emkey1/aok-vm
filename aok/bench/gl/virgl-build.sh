#!/bin/bash
# virgl-build.sh [ios-tci|ios_simulator-tci] -- build UTM's virglrenderer (patched) the way
# build_dependencies.sh does, against the engines/UTM sysroot, into virgl/out-PLAT; then make
# virgl/fw-PLAT/virglrenderer.1.framework with the sysroot framework's install names.
# Needs: virgl/src (utmapp/virglrenderer at patches/sources' commit, virglrenderer-fence-pipe.patch applied),
# virgl/venv (python3 -m venv, pip install PyYAML: the format tables are generated), gfx-build.sh's pc-PLAT.
set -e
W=$HOME/aok-vm-bench; E=$W/engines; V=$W/virgl
PLAT=${1:-ios-tci}
PREFIX=$E/UTM/sysroot-$PLAT-arm64
export PATH=$HOME/aok-vm-bench/virgl/venv/bin:/opt/homebrew/bin:$PATH
export PKG_CONFIG_LIBDIR=$E/pc-$PLAT PKG_CONFIG_PATH=
ARCH=arm64; SDKMINVER=15.0
case $PLAT in
  ios-tci) SDK=iphoneos; T="-target $ARCH-apple-ios$SDKMINVER"; SUB=ios ;;
  ios_simulator-tci) SDK=iphonesimulator; T="-target $ARCH-apple-ios$SDKMINVER-simulator"; SUB=ios-simulator ;;
esac
S=$(xcrun --sdk $SDK --show-sdk-path)
CC="$(xcrun --sdk $SDK --find clang)"; CXX="$(xcrun --sdk $SDK --find clang++)"
CF="-arch $ARCH -isysroot $S -I$PREFIX/include -F$PREFIX/Frameworks $T"
LF="-arch $ARCH -isysroot $S -L$PREFIX/lib -F$PREFIX/Frameworks $T"
q() { local o=""; for a in $*; do o="$o'$a', "; done; echo "${o%, }"; }
X=$V/cross-$PLAT.txt
cat > $X <<C
[properties]
needs_exe_wrapper = true
has_function_pipe2 = false
has_function_dup3 = false
[built-in options]
c_args = [$(q $CF)]
cpp_args = [$(q $CF)]
objc_args = [$(q $CF)]
c_link_args = [$(q $LF)]
cpp_link_args = [$(q $LF)]
objc_link_args = [$(q $LF)]
[binaries]
c = ['$CC']
cpp = ['$CXX']
objc = ['$CC']
ar = ['$(xcrun --sdk $SDK --find ar)']
nm = ['$(xcrun --sdk $SDK --find nm)']
strip = ['$(xcrun --sdk $SDK --find strip)', '-x']
pkgconfig = ['/opt/homebrew/bin/pkg-config']
python = ['/Users/mke/aok-vm-bench/virgl/venv/bin/python3']
python3 = ['/Users/mke/aok-vm-bench/virgl/venv/bin/python3']
[host_machine]
system = 'darwin'
kernel = 'xnu'
subsystem = '$SUB'
cpu_family = 'aarch64'
cpu = 'arm64'
endian = 'little'
C
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
cd $V/src
B=$V/build-$PLAT; O=$V/out-$PLAT
[ -f $B/build.ninja ] || meson setup $B --prefix=$O --buildtype=release --cross-file $X \
  -Dtests=false -Dcheck-gl-errors=false -Dvenus=true -Dneptune=true -Dvulkan-dload=false -Drender-server-mode=thread
meson compile -C $B
meson install -C $B >/dev/null
# framework, with the shipped framework's names
F=$V/fw-$PLAT/virglrenderer.1.framework; rm -rf $F; mkdir -p $F
cp $PREFIX/Frameworks/virglrenderer.1.framework/Info.plist $F/
cp $O/lib/libvirglrenderer.1.dylib $F/virglrenderer.1
chmod u+w $F/virglrenderer.1
args="-id @rpath/virglrenderer.1.framework/virglrenderer.1"
for d in $(otool -L $F/virglrenderer.1 | awk 'NR>2{print $1}'); do
  case $d in
    *libepoxy.0.dylib) args="$args -change $d @rpath/epoxy.0.framework/epoxy.0" ;;
    *libvulkan.1.dylib) args="$args -change $d @rpath/vulkan.1.framework/vulkan.1" ;;
    /usr/*|/System/*) ;;
    *) echo "UNMAPPED $d"; exit 1 ;;
  esac
done
install_name_tool $args $F/virglrenderer.1 2>&1 | grep -v "invalidate the code signature" || true
otool -L $F/virglrenderer.1
nm -gU $PREFIX/Frameworks/virglrenderer.1.framework/virglrenderer.1 | awk '{print $3}' | sort > $V/syms-old.txt
nm -gU $F/virglrenderer.1 | awk '{print $3}' | sort > $V/syms-new.txt
diff $V/syms-old.txt $V/syms-new.txt && echo "SYMBOLS SAME"
echo VIRGL BUILT $PLAT
