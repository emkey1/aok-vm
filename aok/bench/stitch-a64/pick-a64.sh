cd ~/aok-hr; D=${D:-sta}; A=${A:-src-st/target/arm/tcg/aok/shared}; X=${X:-}
F=$(ls $D/*.txt | grep -v -E "boot|nm.txt|tab")
/opt/homebrew/bin/python3.12 stitch-a64.py $D/nm.txt $A/pairs.h $A/host-gadgets.h $F --boot=$D/boot.txt --dump=1024:$D/tab$X.txt $EXTRA 2>&1 | tail -25
head -3 $D/tab$X.txt
