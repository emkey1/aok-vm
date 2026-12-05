cd ~/aok-hr; d=lws-md5; mkdir -p $d; cp lws/lws.sh lws/lwssum.py $d/
sed "s/^for t in forkexec .*; do\$/for t in ${J:-md5}; do/" lws/lws-guest.sh > $d/lws-guest.sh
[ -n "$MD5N" ] && sed -i "" "s/-lt 24 ]; do md5sum/-lt $MD5N ]; do md5sum/" $d/lws-guest.sh
grep -q "^for t in ${J:-md5}; do" $d/lws-guest.sh || { echo SED-FAIL; exit 1; }
Q=$HOME/aok-hr/q-st2
W=~/aok-hr/w SMP=1 bash $d/lws.sh ${TAG:-md5a} ${R:-3} x86_64 base=$HOME/aok-hr/q-base "$@"
echo MD5-DONE
