#!/bin/sh
# vkpresent.sh -- a job for vkrun.sh (JOB=.../vkpresent.sh vkrun.sh DEVICE LABEL 0): Vulkan programs presenting on
# venus, to an Xvfb (no DRI3), with only venus offered, Mesa's normal present and its copy present (MESA_VK_WSI_DEBUG=sw).
# Needs xvfb, vkmark, vulkan-tools on the machine (installed by an earlier run).
L=/run/aokjob/vk.log
exec > "$L" 2>&1
t() { echo "VK $(cut -d' ' -f1 /proc/uptime) $*"; }
Xvfb :1 -screen 0 1024x768x24 > /dev/null 2>&1 &
sleep 3
export DISPLAY=:1
ls /usr/share/vulkan/icd.d/
export VK_ICD_FILENAMES=$(ls /usr/share/vulkan/icd.d/virtio_icd*.json | head -1)
for sw in "" sw; do
    t "vkmark xcb venus only, MESA_VK_WSI_DEBUG=$sw"
    MESA_VK_WSI_DEBUG=$sw timeout 120 vkmark --winsys xcb -b cube:duration=5 -b vertex:duration=5 -b texture:duration=5 -b shading:duration=5 2>&1 | grep -vE "^MESA-VIRTIO: debug: stuck" | grep -E "Device Name|FPS|Score|rror|bort" | tail -8
    t "vkcube venus only, MESA_VK_WSI_DEBUG=$sw"
    MESA_VK_WSI_DEBUG=$sw /usr/bin/time -f "VK time %e s" timeout 60 vkcube --wsi xcb --c 300 2>&1 | grep -vE "^MESA-VIRTIO: debug: stuck" | tail -3
done
t done
tar -cf /dev/vdc -C /run/aokjob vk.log
sync
