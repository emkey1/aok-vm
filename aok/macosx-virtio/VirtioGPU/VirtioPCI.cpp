/*
 * VirtioPCI.cpp -- see VirtioPCI.h.
 */
#include "VirtioPCI.h"

#define VLOG(fmt, args...) IOLog("VirtioGPU: " fmt "\n", ## args)

/* ---- MMIO accessors: little-endian device registers through lhbrx/lwbrx/sthbrx/stwbrx ---- */

void VirtioPCI::w8(UInt32 off, UInt8 v)    { fCommon[off] = v; OSSynchronizeIO(); }
void VirtioPCI::w16(UInt32 off, UInt16 v)  { OSWriteLittleInt16((void *) fCommon, off, v); OSSynchronizeIO(); }
void VirtioPCI::w32(UInt32 off, UInt32 v)  { OSWriteLittleInt32((void *) fCommon, off, v); OSSynchronizeIO(); }
UInt8  VirtioPCI::r8(UInt32 off)           { return fCommon[off]; }
UInt16 VirtioPCI::r16(UInt32 off)          { return OSReadLittleInt16((void *) fCommon, off); }
UInt32 VirtioPCI::r32(UInt32 off)          { return OSReadLittleInt32((void *) fCommon, off); }

UInt32 VirtioPCI::cfgRead32(UInt32 off)    { return OSReadLittleInt32((void *) fDevice, off); }
void   VirtioPCI::cfgWrite32(UInt32 off, UInt32 v)
{
    OSWriteLittleInt32((void *) fDevice, off, v);
    OSSynchronizeIO();
}

UInt8 VirtioPCI::readISR(void) { return fISR ? *fISR : 0; }

/* ---- setup ---- */

volatile UInt8 * VirtioPCI::mapCap(UInt8 bar, UInt32 offset)
{
    if (bar > 5)
        return 0;
    if (!fMaps[bar]) {
        fMaps[bar] = fPCI->mapDeviceMemoryWithRegister(kIOPCIConfigBaseAddress0 + bar * 4);
        if (!fMaps[bar]) {
            VLOG("cannot map BAR%d", bar);
            return 0;
        }
        VLOG("BAR%d phys 0x%08lx len 0x%lx at %p", bar,
             (unsigned long) fMaps[bar]->getPhysicalAddress(),
             (unsigned long) fMaps[bar]->getLength(),
             (void *) fMaps[bar]->getVirtualAddress());
    }
    if (offset >= fMaps[bar]->getLength())
        return 0;
    return (volatile UInt8 *) (fMaps[bar]->getVirtualAddress() + offset);
}

bool VirtioPCI::init(IOPCIDevice * pci)
{
    bzero(this, sizeof(*this));
    fPCI = pci;

    fPCI->setMemoryEnable(true);
    fPCI->setBusMasterEnable(true);

    /* Walk the capability list for the virtio vendor capabilities. */
    UInt8 ptr = fPCI->configRead8(0x34) & 0xfc;
    int guard = 48;
    while (ptr && guard--) {
        UInt8 id   = fPCI->configRead8(ptr);
        UInt8 next = fPCI->configRead8(ptr + 1) & 0xfc;
        if (id == 0x09) {
            UInt8  type = fPCI->configRead8(ptr + 3);
            UInt8  bar  = fPCI->configRead8(ptr + 4);
            UInt32 off  = fPCI->configRead32(ptr + 8);
            UInt32 len  = fPCI->configRead32(ptr + 12);
            VLOG("cap type %d bar %d off 0x%lx len 0x%lx", type, bar,
                 (unsigned long) off, (unsigned long) len);
            switch (type) {
            case kVirtioPCICapCommon:
                if (!fCommon) fCommon = mapCap(bar, off);
                break;
            case kVirtioPCICapNotify:
                if (!fNotifyBase) {
                    fNotifyBase = mapCap(bar, off);
                    fNotifyMul  = fPCI->configRead32(ptr + 16);
                }
                break;
            case kVirtioPCICapISR:
                if (!fISR) fISR = mapCap(bar, off);
                break;
            case kVirtioPCICapDevice:
                if (!fDevice) fDevice = mapCap(bar, off);
                break;
            }
        }
        ptr = next;
    }

    if (!fCommon || !fNotifyBase || !fISR || !fDevice) {
        VLOG("missing virtio capabilities (common %p notify %p isr %p device %p)",
             fCommon, fNotifyBase, fISR, fDevice);
        free();
        return false;
    }
    return true;
}

void VirtioPCI::free(void)
{
    for (int i = 0; i < 6; i++) {
        if (fMaps[i]) {
            fMaps[i]->release();
            fMaps[i] = 0;
        }
    }
    fCommon = fNotifyBase = fISR = fDevice = 0;
}

void VirtioPCI::reset(void)
{
    w8(kVCommonDeviceStatus, 0);
    for (int i = 0; i < 1000 && r8(kVCommonDeviceStatus) != 0; i++)
        IODelay(100);
}

void  VirtioPCI::setStatus(UInt8 bits) { w8(kVCommonDeviceStatus, r8(kVCommonDeviceStatus) | bits); }
UInt8 VirtioPCI::status(void)          { return r8(kVCommonDeviceStatus); }

UInt32 VirtioPCI::deviceFeatures(UInt32 word)
{
    w32(kVCommonDeviceFeatureSelect, word);
    return r32(kVCommonDeviceFeature);
}

void VirtioPCI::driverFeatures(UInt32 word, UInt32 bits)
{
    w32(kVCommonDriverFeatureSelect, word);
    w32(kVCommonDriverFeature, bits);
}

bool VirtioPCI::setupQueue(VirtioQueue * q, UInt16 index, UInt16 maxSize)
{
    bzero(q, sizeof(*q));
    w16(kVCommonQueueSelect, index);
    UInt16 size = r16(kVCommonQueueSize);
    if (size == 0) {
        VLOG("queue %d does not exist", index);
        return false;
    }
    if (size > maxSize)
        size = maxSize;              /* the spec lets the driver pick any power of two <= max */
    /* desc (16/entry) | avail (4 + 2/entry, +2 used_event) | used at 4-aligned (4 + 8/entry, +2) */
    UInt32 descBytes  = 16 * size;
    UInt32 availBytes = 6 + 2 * size;
    UInt32 usedOff    = (descBytes + availBytes + 3) & ~3;
    UInt32 total      = usedOff + 6 + 8 * size;
    total = (total + PAGE_SIZE - 1) & ~(PAGE_SIZE - 1);

    q->mem = IOBufferMemoryDescriptor::inTaskWithOptions(kernel_task,
                kIODirectionInOut | kIOMemoryPhysicallyContiguous, total, PAGE_SIZE);
    if (!q->mem || q->mem->prepare() != kIOReturnSuccess) {
        VLOG("queue %d: no memory", index);
        if (q->mem) q->mem->release();
        q->mem = 0;
        return false;
    }
    q->va = (UInt8 *) q->mem->getBytesNoCopy();
    bzero(q->va, total);
    IOByteCount segLen;
    q->pa = q->mem->getPhysicalSegment(0, &segLen);
    q->index = index;
    q->size  = size;
    q->desc  = (struct vring_desc *) q->va;
    q->avail = q->va + descBytes;
    q->used  = q->va + usedOff;

    /* Used-buffer interrupts are not wanted: completions are polled. */
    OSWriteLittleInt16(q->avail, 0, kVRingAvailFNoInterrupt);

    w16(kVCommonQueueSize, size);
    w16(kVCommonQueueMSIXVector, kVirtioNoVector);
    w32(kVCommonQueueDesc, q->pa);
    w32(kVCommonQueueDesc + 4, 0);
    w32(kVCommonQueueDriver, q->pa + descBytes);
    w32(kVCommonQueueDriver + 4, 0);
    w32(kVCommonQueueDevice, q->pa + usedOff);
    w32(kVCommonQueueDevice + 4, 0);
    UInt16 noff = r16(kVCommonQueueNotifyOff);
    q->notify = fNotifyBase + noff * fNotifyMul;
    w16(kVCommonQueueEnable, 1);

    VLOG("queue %d: %d entries at phys 0x%08lx, notify +0x%lx", index, size,
         (unsigned long) q->pa, (unsigned long) (noff * fNotifyMul));
    return true;
}

void VirtioPCI::teardownQueue(VirtioQueue * q)
{
    if (q->mem) {
        q->mem->complete();
        q->mem->release();
    }
    bzero(q, sizeof(*q));
}

/* ---- queue operations ---- */

void VirtioQueue::setDesc(UInt16 i, UInt32 addr, UInt32 len, UInt16 flags, UInt16 next)
{
    struct vring_desc * d = &desc[i];
    d->addr  = VLE64((UInt64) addr);
    d->len   = VLE32(len);
    d->flags = VLE16(flags);
    d->next  = VLE16(next);
}

void VirtioQueue::publish(UInt16 head)
{
    OSWriteLittleInt16(avail, 4 + 2 * (availIdx % size), head);
    vbarrier();
    availIdx++;
    OSWriteLittleInt16(avail, 2, availIdx);
    vbarrier();
}

void VirtioQueue::kick(void)
{
    OSWriteLittleInt16((void *) notify, 0, index);
    OSSynchronizeIO();
}

UInt16 VirtioQueue::usedIdx(void)
{
    vbarrier();
    return OSReadLittleInt16(used, 2);
}
