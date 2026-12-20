/*
 * VirtioPCI.h -- a virtio 1.0 ("modern") PCI transport for a Mac OS X 10.4/10.5 PowerPC
 * kext: capability walk, feature negotiation, split virtqueues. A plain C++ helper owned
 * by the driver; it holds no locks, so the caller serialises access to each queue.
 */
#ifndef VIRTIO_PCI_H
#define VIRTIO_PCI_H

#include <IOKit/IOLib.h>
#include <IOKit/IOBufferMemoryDescriptor.h>
#include <IOKit/pci/IOPCIDevice.h>
#include "virtio_gpu_proto.h"

class VirtioQueue {
public:
    UInt16                     index;
    UInt16                     size;
    IOBufferMemoryDescriptor * mem;
    UInt8 *                    va;
    UInt32                     pa;
    struct vring_desc *        desc;
    UInt8 *                    avail;       /* flags le16, idx le16, ring[size] le16 */
    UInt8 *                    used;        /* flags le16, idx le16, ring[size] {le32 id, le32 len} */
    volatile UInt8 *           notify;
    UInt16                     availIdx;    /* next avail index we will publish (host order) */
    UInt16                     usedSeen;    /* used index we have consumed up to */

    void   setDesc(UInt16 i, UInt32 addr, UInt32 len, UInt16 flags, UInt16 next);
    void   publish(UInt16 head);            /* put a chain head in the avail ring */
    void   kick(void);                      /* notify the device */
    UInt16 usedIdx(void);                   /* the device's used index */
};

class VirtioPCI {
public:
    bool   init(IOPCIDevice * pci);
    void   free(void);

    void   reset(void);
    void   setStatus(UInt8 bits);           /* ORs bits into device_status */
    UInt8  status(void);
    UInt32 deviceFeatures(UInt32 word);
    void   driverFeatures(UInt32 word, UInt32 bits);
    bool   setupQueue(VirtioQueue * q, UInt16 index, UInt16 maxSize);
    void   teardownQueue(VirtioQueue * q);
    UInt8  readISR(void);

    UInt32 cfgRead32(UInt32 off);
    void   cfgWrite32(UInt32 off, UInt32 v);

private:
    IOPCIDevice *    fPCI;
    IOMemoryMap *    fMaps[6];
    volatile UInt8 * fCommon;
    volatile UInt8 * fNotifyBase;
    UInt32           fNotifyMul;
    volatile UInt8 * fISR;
    volatile UInt8 * fDevice;

    volatile UInt8 * mapCap(UInt8 bar, UInt32 offset);
    void   w8(UInt32 off, UInt8 v);
    void   w16(UInt32 off, UInt16 v);
    void   w32(UInt32 off, UInt32 v);
    UInt8  r8(UInt32 off);
    UInt16 r16(UInt32 off);
    UInt32 r32(UInt32 off);
};

/* Full barrier: normal-memory ring writes become visible before the doorbell. */
static inline void vbarrier(void) { __asm__ volatile("sync" ::: "memory"); }

#endif
