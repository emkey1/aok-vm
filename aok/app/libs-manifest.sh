#!/bin/bash
# libs-manifest.sh write            -- record in aok/LIBS the libraries of our own that the device sysroot holds
# libs-manifest.sh check [APP|DIR]  -- are they the ones in this app (or, by default, in the sysroot)?
#
# UTM's prebuilt sysroot is replaced here piece by piece: the QEMU engines, libslirp, virglrenderer, MoltenVK. A
# sysroot unpacked again brings UTM's own back without a word: builds 16 and 17 went out with UTM's libslirp that
# way, though build 16's notes promised the fix in ours. So aok/LIBS names each by its Mach-O UUID, which stripping
# and signing keep, and release.sh checks the archive against it. Write it, and commit it, after every change to
# the device sysroot; `write` refuses a library that is still UTM's.
set -e
R=$(cd "$(dirname "$0")/../.." && pwd)
SYS=$R/sysroot-ios-tci-arm64/Frameworks
LIST=$R/aok/LIBS
NAMES="qemu-aarch64-softmmu qemu-ppc-softmmu qemu-ppc64-softmmu qemu-riscv64-softmmu qemu-x86_64-softmmu slirp.0 virglrenderer.1 MoltenVK"
# UTM's own, from the sysroot of run 36090554968 (engines aside: theirs have no gadgets)
STOCK="82549692-65EB-3523-99BE-98FCBE2F485F 5C4579F6-93B3-397C-84E7-40676F923DA1 AE6CA2F8-5DDE-3395-ADCA-EAD207135258"
uuid() { dwarfdump --uuid "$1" 2> /dev/null | awk '{print $2; exit}'; }
case $1 in
write)
    trap 'rm -f "$LIST.new"' EXIT
    { echo "The libraries of our own in the device sysroot, by Mach-O UUID (aok/app/libs-manifest.sh)."
      for n in $NAMES; do
          u=$(uuid "$SYS/$n.framework/$n")
          [ -n "$u" ] || { echo "no $n in $SYS" >&2; exit 1; }
          case " $STOCK " in *" $u "*) echo "$n is still UTM's own" >&2; exit 1 ;; esac
          echo "$n $u"
      done; } > "$LIST.new"
    mv "$LIST.new" "$LIST"; cat "$LIST" ;;
check)
    D=${2:-$SYS}; [ -d "$D/Frameworks" ] && D=$D/Frameworks
    bad=0
    while read -r n u; do
        have=$(uuid "$D/$n.framework/$n")
        [ "$have" = "$u" ] || { echo "$n: aok/LIBS has $u, $D has ${have:-none}" >&2; bad=1; }
    done < <(tail -n +2 "$LIST")
    [ $bad = 0 ] && echo "libraries: all $(($(wc -l < "$LIST") - 1)) are ours (aok/LIBS)"
    exit $bad ;;
*) sed -n '2,3p' "$0" >&2; exit 2 ;;
esac
