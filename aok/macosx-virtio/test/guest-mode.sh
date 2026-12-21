# mode.sh float|own|virgl -- restart the WindowServer drawing with Float, our CPU path or the GPU
S() { echo password | sudo -S -p "" "$@"; }
rm -f /tmp/aokgld-owndraw /tmp/aokgld-blind /tmp/aokgld-novirgl /tmp/aokgld-grab; S rm -f /tmp/aokgld-grab.raw
[ $1 = own ] && touch /tmp/aokgld-owndraw /tmp/aokgld-blind
[ $1 = float ] && touch /tmp/aokgld-novirgl
S rm -f /tmp/aokgld-*.log /tmp/aokdw-*.log
killall Calculator TextEdit 2>/dev/null
S killall -KILL WindowServer
for i in $(jot 40); do sleep 2; ps axc | grep -q Finder && ps axc | grep -q Dock && break; done; sleep 12
open -a Calculator; sleep 6
echo "mode $1"; S cat /tmp/aokdw-*.log 2>/dev/null | grep -E "^gpu|^-- gpu|fell|^--" | sort | uniq -c | sort -rn | head -14
dmesg_tail() { S dmesg | grep -i virtio | tail -4; }; dmesg_tail
