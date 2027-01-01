#!/bin/sh
# vkdesk.sh -- a job for the GL test machine: the desktop itself (start-wayland.sh on the machine's display), and vkcube in
# it with the environment the desktop gives its terminal: to Wayland, then to X; its window is left up for a picture.
L=/run/aokjob/vk.log
exec > "$L" 2>&1
t() { echo "VK $(cut -d' ' -f1 /proc/uptime) $*"; }
save() { tar -cf /dev/vdc -C /run/aokjob vk.log; sync; }
export HOME=/root; t desktop
(cd /; setsid sh /run/aokjob/start-wayland.sh > /run/aokjob/wl.log 2>&1 < /dev/null &)
for i in $(seq 60); do f=$(pidof foot | cut -d' ' -f1); [ -n "$f" ] && break; sleep 1; done; sleep 3
[ -n "$f" ] || { t "no desktop"; tail -15 /run/aokjob/wl.log; t done; save; exit; }
tr '\0' '\n' < /proc/$f/environ | grep -E '^(WAYLAND_DISPLAY|DISPLAY|XDG_RUNTIME_DIR|MESA_VK|WLR_RENDERER|LIBGL|GSK_R)' | tee /run/env
run() { t "vkcube $*"; env $(cat /run/env) timeout -k 2 25 vkcube --use_staging "$@" > /run/v 2>&1; r=$?; grep -vE "stuck" /run/v | tail -3; t "rc $r"; save; }
run --wsi wayland --c 300; run --wsi xcb --c 300
(env $(cat /run/env) timeout 60 vkcube --use_staging --wsi wayland > /dev/null 2>&1 &) ; sleep 5
t done; save; sleep 60
