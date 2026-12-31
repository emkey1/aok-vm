# fwd.sh UDID PORT LABEL: the RISC-V display machine with a TCP server in the guest on port 7, forwarded from PORT;
# five rounds of six connections at once (cli)
D=$1; P=$2; L=$3; W=$HOME/aok-vm-bench/b18; cd $W
xcrun simctl terminate $D app.ish.aok.vm >/dev/null 2>&1
c=$(xcrun simctl get_app_container $D app.ish.aok.vm data); M="$c/Documents/FWD Test.utm"; rm -rf "$M"; mkdir -p "$c/Documents"
cp -R "$HOME/aok-vm-bench/engines/vms/AOK RISC-V Display.utm" "$M"
J=$(mktemp -d); cat > $J/run.sh <<'J'
exec > /dev/console 2>&1
i=0; while ! ip addr 2>/dev/null | grep -q 'inet 10.0.2'; do i=$((i+1)); [ $i -gt 30 ] && break; [ $i = 3 ] && { ip link set eth0 up; udhcpc -i eth0 -n -q; }; sleep 1; done
ip addr | grep inet
cat > /tmp/s.py <<'S'
import socket, threading
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("0.0.0.0", 7)); s.listen(128)
def h(c):
    c.sendall(b"SSH-hello\n"); c.close()
while 1: threading.Thread(target=h, args=(s.accept()[0],)).start()
S
python3 /tmp/s.py &
sleep 1; netstat -ltn; echo FWD-READY; wait
J
tar -cf $J.tar -C $J run.sh; dd if=/dev/zero bs=512 count=64 >> $J.tar 2>/dev/null; cp $J.tar "$M/Data/job.img"
python3 -I - "$M" $P <<'PY'
import plistlib, sys
p=sys.argv[1]+"/config.plist"; c=plistlib.load(open(p,"rb"))
c["Information"]["Name"]="FWD Test"; c["Information"]["UUID"]="A0C0A0C0-0000-4000-8000-0000000000F7"
c["QEMU"]["AdditionalArguments"]=['-append "console=ttyS0 console=tty0 rdinit=/init quiet bench=none script=vda then=shell"','-drive "file=%s/Data/job.img,if=virtio,format=raw,readonly=on"'%sys.argv[1]]
c["Network"][0]["PortForward"]=[{"Protocol":"TCP","HostAddress":"127.0.0.1","HostPort":int(sys.argv[2]),"GuestPort":7}]
plistlib.dump(c,open(p,"wb"))
PY
SIMCTL_CHILD_AOKVM_START="FWD Test" xcrun simctl launch $D app.ish.aok.vm >/dev/null
for i in $(seq 25); do sleep 2; ./cli 127.0.0.1 $P 1 1 2>/dev/null | grep -q ok=1 && break; done; sleep 3
echo "$L up after about $((i*2)) s"
for r in 1 2; do ./cli 127.0.0.1 $P 6 5; done
xcrun simctl io $D screenshot out/$L.png >/dev/null 2>&1
xcrun simctl terminate $D app.ish.aok.vm >/dev/null 2>&1
