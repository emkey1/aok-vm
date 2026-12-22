# guest-watch.sh -- in the guest: records a rotation there and back (picture and checks at each size), then sleeps Tiger twice, each
# time waiting for a wake by touch or key; log /tmp/watch.log, pictures /tmp/w-*.raw. Gives up after 20 minutes without a turn.
cd ~/glre; S() { echo password | sudo -S -p "" "$@"; }; W=$(ps axc | awk '/WindowServer/{print $1}')
L() { echo "$(date +%T) $*"; }; size() { ./dispctl list | awk '/vendor 0x4914/{for(i=1;i<=NF;i++) if ($i ~ /^[0-9]+x[0-9]+$/) {print $i; exit}}'; }
f() { osascript -e "tell app \"$1\" to activate"; sleep 1; }
pic() { touch /tmp/aokgld-grab; f Finder; f Calculator; f Finder; rm -f /tmp/aokgld-grab; cp /tmp/aokgld-grab.raw /tmp/w-$1.raw; L "picture $1 $(od -A n -t d4 -N 8 /tmp/w-$1.raw | tr -s ' ')"; }
cnt() { S cat /tmp/aokdw-$W.log | grep -E '^-- gpu' | tail -1; }; pw() { S dmesg | grep -c 'VirtioGPU: power .* -> 2'; }
rm -f /tmp/w-*.raw; s0=$(size); L "armed at $s0"; pic start; cnt
s=$s0; for i in $(jot 600); do sleep 2; s=$(size); [ -n "$s" -a "$s" != "$s0" ] && break; done; [ "$s" = "$s0" ] && { L "no turn seen"; exit; }
L "turned: $s"; sleep 3; pic turned
for i in $(jot 150); do [ "$(size)" = "$s0" ] && break; sleep 2; done; L "back: $(size)"; sleep 3; pic back; bash drag.sh | tail -1; cnt
for r in 1 2; do n=$(pw); L "sleep $r"; osascript -e 'tell app "System Events" to sleep'
  for i in $(jot 300); do sleep 1; [ "$(pw)" -gt "$n" ] && break; done
  L "woke $r (power-on lines $n -> $(pw)); screen $(size)"; f Finder; L "Finder answers"; bash drag.sh | tail -1; pic wake$r; cnt; done
S dmesg | grep -E 'VirtioGPU: (power|host|mode|enabled|showing|comm|control)' | tail -20; echo "WindowServer $W now $(ps axc | awk '/WindowServer/{print $1}')"
cd /tmp; tar cf - w-*.raw | gzip -1 > w.tgz; L WATCH-END
