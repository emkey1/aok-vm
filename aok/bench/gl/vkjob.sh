#!/bin/sh
# vkjob.sh -- run inside "Devuan Ultimate" by rc.local's aokjob= hook, as root: offscreen Vulkan on venus (Mesa's
# virtio driver, MoltenVK on the host) for VKSECS (240) seconds, vkloop.c (from the job's tar) compiled here: a
# line a second with the guest's uptime, the passes that second and the first error. vkrun.sh sends the app to
# the background partway through: the lines after it show whether Vulkan still works. (vkmark and vkcube, which
# present, die at once on venus here: "failed to import resource" on the host.) The log goes to /dev/vdc.
L=/run/aokjob/vk.log
exec > "$L" 2>&1
up() { cut -d' ' -f1 /proc/uptime; }
t() { echo "VK $(up) $*"; }
t start "$(uname -r)" "$(nproc) CPUs"
if ! command -v cc > /dev/null || [ ! -e /usr/include/vulkan/vulkan.h ] || ! command -v vulkaninfo > /dev/null; then
    t apt
    apt-get update -qq > /dev/null 2>&1
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq gcc libc6-dev libvulkan-dev vulkan-tools \
        mesa-vulkan-drivers > /dev/null 2>&1
    t apt rc=$?
fi
vulkaninfo --summary 2>&1 | grep -E "deviceName|driverName|driverInfo|apiVersion" | head -4
cc -O2 -o /root/vkloop /run/aokjob/vkloop.c -lvulkan || t cc failed
t loop
/root/vkloop ${VKSECS:-240} 2>&1 | grep -v "^MESA-VIRTIO: debug: vn_ring_submit abort"
t done
dmesg | grep -iE "virtio_gpu|venus|fence|timeout" | tail -5
tar -cf /dev/vdc -C /run/aokjob vk.log
sync
