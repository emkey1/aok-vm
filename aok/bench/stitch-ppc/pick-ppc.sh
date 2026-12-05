#!/bin/bash
cd ~/aok-hr; D=spp
F=$(ls $D/*.txt | grep -v -E "boot|nm.txt|tab")
/opt/homebrew/bin/python3.12 $D/stitch-ppc.py $D/nm.txt $D/desc.h $D/desc.h $F --boot=$D/boot.txt --dump=1024:$D/tab.txt --maxlen=32 --prefix=aok_gadget_ppc_ --any-last 2>&1 | tail -12
head -4 $D/tab.txt
echo "last gadgets:"; awk '{print $NF}' $D/tab.txt | sed 's/+.//' | sort | uniq -c | sort -rn | head -12 | tr '\n' ' '; echo
echo "all tokens:"; tr ' ' '\n' < $D/tab.txt | sed 's/+.//' | sort | uniq -c | sort -rn | head -30 | tr '\n' ' '; echo
