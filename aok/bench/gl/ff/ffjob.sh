#!/bin/sh
# ffjob.sh -- run by "Devuan Ultimate"'s aokjob= hook as root: fixed-function GL cases on virgl (ffgl.c),
# their TGSI (ST_DEBUG/VIRGL_DEBUG), a fixed-function game for 20 s if the desktop starts; log to /dev/vdc.
L=/run/aokjob/ff.log
exec > "$L" 2>&1
t() { echo "FF $(cut -d' ' -f1 /proc/uptime) $*"; }
t start "$(uname -r)"
need=""
for h in /usr/include/EGL/egl.h /usr/include/GL/gl.h /usr/include/gbm.h; do [ -e $h ] || need=1; done
command -v gcc > /dev/null || need=1
if [ -n "$need" ]; then
    t apt
    apt-get update -qq > /dev/null 2>&1
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends gcc libc6-dev libegl-dev libgl-dev libgbm-dev > /dev/null 2>&1
    t apt rc=$?
fi
rm -f /root/ffgl; gcc -O1 -o /root/ffgl /run/aokjob/ffgl.c -lEGL -lGL -lgbm && t built || t BUILD-FAILED
R=$(ls /dev/dri/renderD* | head -1)
t render "$R"
/root/ffgl "$R"; t ffgl rc=$?
ST_DEBUG=tgsi VIRGL_DEBUG=tgsi,verbose /root/ffgl "$R" > /run/aokjob/tgsi.txt 2>&1
t tgsi lines $(wc -l < /run/aokjob/tgsi.txt)
grep -n "decl_var shader_in.*\]\|shader_in.*\[\|indirect" /run/aokjob/tgsi.txt | head -20
# the fixed-function games themselves, full screen on the GPU through SDL's KMS/DRM driver
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends chromium-bsu blobby armagetronad > /dev/null 2>&1
t games-apt rc=$?
# the desktop (labwc on the GPU), as root, as the console's `desktop` does
HOME=/root setsid sh -c 'PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin /usr/local/bin/desktop > /run/aokjob/desktop.txt 2>&1' < /dev/null &
for i in $(seq 1 60); do
    S=$(ls /root/.cache/ish-display/*/wayland-[0-9] 2>/dev/null | head -1); [ -n "$S" ] && break; sleep 1
done
t desktop socket "$S"
export XDG_RUNTIME_DIR=$(dirname "$S") WAYLAND_DISPLAY=$(basename "$S") HOME=/root
sleep 5
X=$(ls /tmp/.X11-unix/ 2>/dev/null | head -1); t xwayland "$X"
for g in chromium-bsu blobby armagetronad; do
    [ -x /usr/games/$g ] || { t $g missing; continue; }
    echo "FFGAME $g start" > /dev/kmsg
    t $g start
    SDL_VIDEODRIVER=wayland timeout -s KILL 25 /usr/games/$g > /run/aokjob/$g.txt 2>&1
    t $g rc=$?
    [ -n "$X" ] && { DISPLAY=:${X#X} SDL_VIDEODRIVER=x11 timeout -s KILL 20 /usr/games/$g > /run/aokjob/$g-x11.txt 2>&1; t $g x11 rc=$?; }
done
cd /run/aokjob && tar -cf /dev/vdc ff.log tgsi.txt *.txt 2>/dev/null
sync
