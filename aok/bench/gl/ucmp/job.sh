#!/bin/sh
# run by the machine's aokjob= hook as root; the log and pictures go to /dev/vdc as a tar
J=/run/aokjob; L=$J/b19.log; exec > "$L" 2>&1
t() { echo "T $(cut -d' ' -f1 /proc/uptime) $*"; }
save() { (cd $J && tar -cf /dev/vdc $(ls | grep -v 'img$')); sync; }
t start "$(uname -r)"; export DEBIAN_FRONTEND=noninteractive
apt-get update -qq > /dev/null 2>&1; apt-get install -y -qq --no-install-recommends gcc libc6-dev libegl-dev libgles-dev libgl-dev libgbm-dev glmark2-es2-drm > $J/apt.txt 2>&1; t apt $?
R=$(ls /dev/dri/renderD* | head -1)
gcc -O1 -o /root/vsel $J/vsel.c -lEGL -lGLESv2 -lgbm -lm && /root/vsel $R; t vsel $?
gcc -O1 -o /root/ffgl $J/ffgl.c -lEGL -lGL -lgbm && /root/ffgl $R; t ffgl $?
timeout -s KILL 90 glmark2-es2-drm --off-screen --validate --visual-config red=8:green=8:blue=8:alpha=0 2>&1 | grep -i 'validation\|renderer' ; t glmark2
save
apt-get install -y -qq --no-install-recommends firefox-esr > $J/apt2.txt 2>&1; t firefox $?
HOME=/root setsid sh -c 'PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin /usr/local/bin/desktop > /run/aokjob/desktop.txt 2>&1' < /dev/null &
for i in $(seq 60); do S=$(ls /root/.cache/ish-display/*/wayland-[0-9] 2>/dev/null | head -1); [ -n "$S" ] && break; sleep 1; done
export XDG_RUNTIME_DIR=$(dirname "$S") WAYLAND_DISPLAY=$(basename "$S") HOME=/root MOZ_ENABLE_WAYLAND=1; unset LIBGL_ALWAYS_SOFTWARE; t desktop "$S"
mkdir -p /root/p; cat > /root/p/user.js <<U
user_pref("gfx.webrender.all", true); user_pref("gfx.webrender.software", false); user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.aboutwelcome.enabled", false); user_pref("datareporting.policy.dataSubmissionEnabled", false); user_pref("toolkit.telemetry.reportingpolicy.firstRun", false);
U
sleep 5; firefox-esr --no-remote --profile /root/p file://$J/mask.html > $J/ff.txt 2>&1 &
for i in 1 2 3 4; do sleep 25; grim $J/ff-$i.png; t grim $i $?; save; done
t done; echo B19-DONE; save; poweroff
