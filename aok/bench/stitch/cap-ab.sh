cd ~/aok-hr; Q=$HOME/aok-hr/q-st2; S=QEMU_AOK_STITCH=1,QEMU_AOK_STITCH_MAXLEN
W=~/aok-hr/w SMP=1 bash lws/lws.sh cap 3 x86_64 base=$HOME/aok-hr/q-base all=$Q:QEMU_AOK_STITCH=1 m16=$Q:$S=16 m32=$Q:$S=32 m64=$Q:$S=64 > cap.log 2>&1
echo CAP-DONE >> cap.log
