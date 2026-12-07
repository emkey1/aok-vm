#!/bin/bash
# on MBP5: atom-test.sh QEMU... -- atomtest.bin (atomgen.py) on each PowerPC engine, with the gadgets and with TCG;
# each checked against big-endian memory (unacheck.py), and the two engines' words compared.
T=$HOME/aok-vm-bench/una; cd $T
clean() { tr -d '\r' | sed 's/\x1b\[[0-9;]*[A-Za-z]//g'; }
N=$(python3 -I -c "import json; print(len(json.load(open('$T/atomtest.bin.want.json'))) + 4)")
one() {  # label words-file binary env...
    l=$1; w=$2; q=$3; shift 3
    ( sleep ${WAIT:-10}; echo "xp /${N}wx 0x8000"; sleep 2; echo quit ) |
        env QEMU_AOK_STATS=1 "$@" $q -L $HOME/aok-vm-bench/src-aok/pc-bios -M mac99 -m 128 -bios $T/atomtest.bin -display none -serial none -monitor stdio 2>&1 |
        clean | UNA_WORDS=$w python3 -I $T/unacheck.py $T/atomtest.bin.want.json "$l"
}
for q in "$@"; do
    b=$(basename $q)
    one "$b gadgets" /tmp/atom-a.$$ $q QEMU_AOK=1
    one "$b TCG" /tmp/atom-t.$$ $q QEMU_AOK=0
    echo "$b: gadgets and TCG $(cmp -s /tmp/atom-a.$$ /tmp/atom-t.$$ && echo IDENTICAL || echo DIFFER) ($(wc -l < /tmp/atom-a.$$ | tr -d ' ') words)"
    rm -f /tmp/atom-a.$$ /tmp/atom-t.$$
done
echo ATOM-TEST-DONE
