#!/usr/bin/env python3
"""keep-modules.py MODDIR -- leave in a kernel's MODDIR (lib/modules/VERSION) only the drivers a machine of AOK VM's
can use, and what those need (modules.dep): its VirtIO devices, its screen, keyboard and sound, the common file
systems, container networking, and Windows and NFS shares. The rest is hardware QEMU does not have. The caller runs
depmod afterwards. linux-virt 3.24 on aarch64: 885 modules, 23.5 MB gzipped, become about 341, 8 MB.
"""
import os
import sys

KEEP = """
drivers/virtio/ drivers/block/virtio_blk drivers/net/virtio_net drivers/net/net_failover net/core/failover
drivers/scsi/virtio_scsi drivers/char/virtio_console drivers/char/hw_random/virtio fs/9p/ net/9p/
fs/ext4/ fs/jbd2 fs/fat/ fs/isofs fs/fuse/ fs/overlayfs fs/nls/nls_utf8 fs/nls/nls_cp437 fs/nls/nls_iso8859-1
drivers/gpu/drm/virtio/ drivers/gpu/drm/tiny/ drivers/hid/hid.ko drivers/hid/usbhid/ drivers/hid/hid-generic
drivers/usb/host/xhci drivers/usb/host/ehci drivers/usb/host/uhci drivers/usb/storage/usb-storage
drivers/input/evdev drivers/input/mousedev sound/pci/hda/ sound/usb/snd-usb-audio sound/virtio
drivers/scsi/sd_mod drivers/scsi/sr_mod drivers/ata/ahci drivers/ata/ata_piix drivers/block/loop drivers/net/tun
drivers/net/ethernet/intel/e1000 drivers/net/ethernet/realtek/8139 net/packet/ net/ipv6/ipv6.ko net/unix/
crypto/ lib/
net/bridge/ drivers/net/veth net/netfilter/ net/ipv4/netfilter/ net/ipv6/netfilter/ net/802
drivers/net/macvlan drivers/net/vxlan
fs/smb/ fs/nfs/ fs/nfs_common fs/lockd net/sunrpc/
""".split()

d = sys.argv[1]
dep = {}
for line in open(os.path.join(d, "modules.dep")):
    name, needs = line.split(":")
    dep[name] = needs.split()
keep, todo = set(), [m for m in dep if any(("kernel/" + p) in m for p in KEEP)]
while todo:
    m = todo.pop()
    if m not in keep:
        keep.add(m)
        todo += dep[m]
for m in dep:
    if m not in keep:
        os.remove(os.path.join(d, m))
print("%d of %d modules kept" % (len(keep), len(dep)))
