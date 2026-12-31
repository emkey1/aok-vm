#!/bin/sh
# gljob.sh -- run inside "Devuan Ultimate" by rc.local's aokjob= hook (aok/app/devuan-provision.sh), as root on
# the console: which GL renderer the guest gets, kmscube, and a glmark2 subset on screen and off screen (the
# gap between them is what showing a frame costs), then a short llvmpipe run beside them. The log goes to
# /dev/vdc as a tar (glrun.sh copies the disk back), and the hook powers the machine off.
L=/run/aokjob/gl.log
exec > "$L" 2>&1
t() { echo "GL $(cut -d' ' -f1 /proc/uptime) $*"; }
t start "$(uname -r)" "$(nproc) CPUs"
for c in /sys/class/drm/card*; do
    [ "$(basename "$(readlink -f "$c/device/driver")")" = virtio_gpu ] && CARD=/dev/dri/$(basename "$c")
done
[ -n "$CARD" ] || CARD=/dev/dri/card0
ls -la /sys/class/drm/ | grep card | sed "s/^/GL sysfs /"
t card "$CARD"
dmesg | grep -iE "virtio_gpu|\[drm\]" | grep -iE "features|cap|virgl|blob|error" | head -8
need=""
for p in glmark2-es2-drm kmscube eglinfo /usr/bin/time; do command -v $p > /dev/null || need=1; done
if [ -n "$need" ]; then
    t apt
    apt-get update -qq > /dev/null 2>&1
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq glmark2-es2-drm kmscube mesa-utils-bin time > /dev/null 2>&1
    t apt rc=$?
fi
eglinfo -B -p gbm 2>/dev/null | grep -iE "renderer|version string" | head -4
# kmscube: page flips on the scanout, so the display's pace shows
t kmscube
kmscube -D "$CARD" -c 900 2>&1 | grep -iE "Rendered|renderer|fail|error" | head -4
B="-b build:use-vbo=true -b texture:texture-filter=linear -b shading:shading=phong -b bump:bump-render=normals
   -b effect2d:kernel=0,1,0;1,-4,1;0,1,0; -b pulsar:quads=5:texture=false:light=false -b refract -b jellyfish
   -b terrain"
for mode in on off; do
    t glmark2 $mode
    # (alpha=0: the guest's virtio-gpu shows XR24 only, and glmark2 takes AR24, "Failed to set crtc: -22")
    o="--visual-config red=8:green=8:blue=8:alpha=0"; [ $mode = off ] && o=--off-screen
    /usr/bin/time -f "GL time %e s wall %U s user %S s sys" glmark2-es2-drm $o $B 2>&1 |
        grep -E "^\[|Score|GL_RENDERER|GL_VERSION|time|rror" | uniq -c
done
t llvmpipe
LIBGL_ALWAYS_SOFTWARE=1 /usr/bin/time -f "GL time %e s wall %U s user %S s sys" glmark2-es2-drm --off-screen \
    -b build:use-vbo=true -b texture:texture-filter=linear -b shading:shading=phong 2>&1 |
    grep -E "^\[|Score|GL_RENDERER|time|rror"
t done
dmesg | tail -5
tar -cf /dev/vdc -C /run/aokjob gl.log
sync
