#!/bin/sh
# ffgames.sh -- run by "GL Test ARM64"'s aokjob= hook as root (ffipad.sh): the five fixed-function GL games on virgl in the
# Linux desktop, SECS each; which renderer they get; the log and each game's output to /dev/vdc, then power off.
SECS=${SECS:-22}; GAMES=${GAMES:-neverball trigger-rally chromium-bsu armagetronad blobby}; J=/run/aokjob; L=$J/gl.log
exec > "$L" 2>&1
t() { echo "FF $(cut -d' ' -f1 /proc/uptime) $*"; }
t start "$(uname -r)"
P="neverball trigger-rally chromium-bsu armagetronad blobby mesa-utils"
for p in $P; do dpkg -s $p > /dev/null 2>&1 || M="$M $p"; done
[ -n "$M" ] && { apt-get update -qq > /dev/null 2>&1; DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends $M > $J/apt.txt 2>&1; t "apt$M rc=$?"; }
rm -rf /root/.cache/ish-display   # an earlier boot's sockets: the desktop's is the only one then
HOME=/root setsid sh -c 'PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin /usr/local/bin/desktop > /run/aokjob/desktop.txt 2>&1' < /dev/null &
for i in $(seq 60); do S=$(ls /root/.cache/ish-display/*/wayland-[0-9] 2>/dev/null | head -1); [ -n "$S" ] && break; sleep 1; done
t desktop "$S"
export XDG_RUNTIME_DIR=$(dirname "$S") WAYLAND_DISPLAY=$(basename "$S") HOME=/root; sleep 4
for i in $(seq 20); do ls /tmp/.X11-unix/X* > /dev/null 2>&1 && break; sleep 1; done
X=$(ls /tmp/.X11-unix/ 2>/dev/null | head -1); export DISPLAY=:${X#X}
glxinfo -B 2>&1 | grep -i "renderer string\|version string"
export ALSOFT_DRIVERS=null   # the machine has no sound, and Trigger Rally quits without
for g in $GAMES; do
    b=$(command -v $g || ls /usr/games/$g 2>/dev/null) || { t "$g missing"; continue; }
    t "$g start"; c=/usr/local/bin/$g; [ -x $c ] || c=/usr/games/$g
    LIBGL_ALWAYS_SOFTWARE=1 timeout -s KILL $SECS $c > $J/$g.txt 2>&1; t "$g rc=$? (137: still running when stopped)"
done
dmesg | grep -i "virtio_gpu\|\*ERROR\*" | tail -5
t end; cd $J && tar -cf /dev/vdc gl.log *.txt; sync; poweroff -f
