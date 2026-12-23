/* VirtioGPU3D.cpp -- see VirtioGPU3D.h */
#include "VirtioGPU3D.h"
#include "VirtioGPU.h"

#define VLOG(fmt, args...) IOLog("VirtioGPU3D: " fmt "\n", ## args)

#define super IOUserClient
OSDefineMetaClassAndStructors(org_aokvm_VirtioGPUContextClient, IOUserClient)

static void hdr3D(struct vgpu_ctrl_hdr * h, UInt32 len, UInt32 type, UInt32 ctx)
{
    bzero(h, len);
    h->type = VLE32(type);
    h->ctx_id = VLE32(ctx);
}

/* A command that is a header, a resource (or capset) number and padding. */
IOReturn VirtioGPUContextClient::simple(UInt32 type, UInt32 ctx, UInt32 id)
{
    struct vgpu_ctx_resource c;
    hdr3D(&c.hdr, sizeof(c), type, ctx);
    c.resource_id = VLE32(id);
    return fGPU->command3D(&c, sizeof(c), 0, 0, 0, sizeof(struct vgpu_ctrl_hdr));
}

bool VirtioGPUContextClient::start(IOService * provider)
{
    if (!super::start(provider))
        return false;
    fGPU = OSDynamicCast(VirtioGPU, provider->getProvider());
    if (!fGPU || !fGPU->has3D())
        return false;
    fLock = IOLockAlloc();
    if (!fLock)
        return false;

    /* the best virgl capset the host has (2 = virgl2, 1 = virgl) */
    for (UInt32 i = 0; i < fGPU->capsetCount(); i++) {
        struct vgpu_ctx_resource c;
        struct vgpu_resp_capset_info r;
        hdr3D(&c.hdr, sizeof(c), VIRTIO_GPU_CMD_GET_CAPSET_INFO, 0);
        c.resource_id = VLE32(i);
        if (fGPU->command3D(&c, sizeof(c), 0, 0, &r, sizeof(r)) != kIOReturnSuccess)
            continue;
        UInt32 id = VLE32(r.capset_id);
        if ((id == 1 || id == 2) && id > fInfo.capset) {
            fInfo.capset = id;
            fInfo.capsetVersion = VLE32(r.capset_max_version);
            fInfo.capsetBytes = VLE32(r.capset_max_size);
        }
    }

    fCommands = IOBufferMemoryDescriptor::inTaskWithOptions(kernel_task,
                    kIODirectionInOut | kIOMemoryPhysicallyContiguous | kIOMemoryKernelUserShared,
                    kVGPU3DCommandBytes, PAGE_SIZE);
    if (!fCommands || fCommands->prepare() != kIOReturnSuccess) {
        if (fCommands) { fCommands->release(); fCommands = 0; }
        return false;
    }

    struct vgpu_ctx_create c;
    UInt32 ctx = fGPU->new3DID();
    hdr3D(&c.hdr, sizeof(c), VIRTIO_GPU_CMD_CTX_CREATE, ctx);
    c.nlen = VLE32(8);
    bcopy("Mac OS X", c.debug_name, 8);
    if (fGPU->command3D(&c, sizeof(c), 0, 0, 0, sizeof(struct vgpu_ctrl_hdr)) != kIOReturnSuccess) {
        fCommands->complete(); fCommands->release(); fCommands = 0;
        return false;
    }
    fContext = ctx;
    fInfo.context = ctx;
    fInfo.commandBytes = kVGPU3DCommandBytes;

    const struct { IOMethod f; IOOptionBits flags; IOByteCount c0, c1; } m[kVGPU3DMethods] = {
        { (IOMethod) &VirtioGPUContextClient::info,     kIOUCScalarIStructO, 0, sizeof(VGPU3DInfo) },
        { (IOMethod) &VirtioGPUContextClient::create,   kIOUCStructIStructO, sizeof(VGPU3DCreate), sizeof(VGPU3DResource) },
        { (IOMethod) &VirtioGPUContextClient::destroy,  kIOUCScalarIScalarO, 1, 0 },
        { (IOMethod) &VirtioGPUContextClient::transfer, kIOUCScalarIStructI, 0, sizeof(VGPU3DTransfer) },
        { (IOMethod) &VirtioGPUContextClient::submit,   kIOUCScalarIScalarO, 2, 0 },
        { (IOMethod) &VirtioGPUContextClient::present,  kIOUCScalarIScalarO, 1, 0 },
        { (IOMethod) &VirtioGPUContextClient::share,    kIOUCScalarIScalarO, 3, 0 },
        { (IOMethod) &VirtioGPUContextClient::find,     kIOUCScalarIScalarO, 1, 4 },
        { (IOMethod) &VirtioGPUContextClient::borrow,   kIOUCScalarIScalarO, 1, 0 },
        { (IOMethod) &VirtioGPUContextClient::giveBack, kIOUCScalarIScalarO, 1, 0 },
    };
    for (int i = 0; i < kVGPU3DMethods; i++) {
        fMethods[i].object = this;
        fMethods[i].func = m[i].f;
        fMethods[i].flags = m[i].flags;
        fMethods[i].count0 = m[i].c0;
        fMethods[i].count1 = m[i].c1;
    }
    VLOG("context %lu, capset %lu version %lu (%lu bytes)", (unsigned long) ctx, (unsigned long) fInfo.capset,
         (unsigned long) fInfo.capsetVersion, (unsigned long) fInfo.capsetBytes);
    return true;
}

/* The host lets go of a resource's guest memory before we free it. */
void VirtioGPUContextClient::destroySlot(UInt32 slot)
{
    UInt32 id = fRes[slot].id;
    IOBufferMemoryDescriptor * mem = fRes[slot].mem;
    if (!id)
        return;
    fGPU->hide3D(id);
    simple(VIRTIO_GPU_CMD_CTX_DETACH_RESOURCE, fContext, id);
    if (fRes[slot].shared && !fGPU->release3D(id)) {
        fRes[slot].id = 0;                      /* a borrower still has it; it has no guest memory */
        fRes[slot].shared = false;
        return;
    }
    IOReturn r = simple(VIRTIO_GPU_CMD_RESOURCE_UNREF, 0, id);
    if (mem) {
        if (r == kIOReturnSuccess || !fGPU->has3D()) {
            mem->complete();
            mem->release();
        } else
            VLOG("resource %lu: unref failed, its memory stays allocated", (unsigned long) id);
    }
    fRes[slot].id = 0;
    fRes[slot].mem = 0;
    fRes[slot].shared = false;
}

void VirtioGPUContextClient::returnSlot(UInt32 slot)
{
    UInt32 id = fBorrowed[slot];
    if (!id)
        return;
    fBorrowed[slot] = 0;
    simple(VIRTIO_GPU_CMD_CTX_DETACH_RESOURCE, fContext, id);
    if (fGPU->release3D(id))
        simple(VIRTIO_GPU_CMD_RESOURCE_UNREF, 0, id);
}

void VirtioGPUContextClient::closeContext(void)
{
    if (!fLock)
        return;
    IOLockLock(fLock);
    if (fContext) {
        for (UInt32 i = 0; i < kVGPU3DMaxResources; i++)
            destroySlot(i);
        for (UInt32 i = 0; i < kVGPU3DMaxBorrowed; i++)
            returnSlot(i);
        simple(VIRTIO_GPU_CMD_CTX_DESTROY, fContext, 0);
        fContext = 0;
    }
    IOLockUnlock(fLock);
}

IOReturn VirtioGPUContextClient::clientClose(void)
{
    closeContext();
    if (!isInactive())
        terminate();
    return kIOReturnSuccess;
}

void VirtioGPUContextClient::stop(IOService * provider)
{
    closeContext();
    super::stop(provider);
}

void VirtioGPUContextClient::free(void)
{
    if (fCommands) { fCommands->complete(); fCommands->release(); fCommands = 0; }
    if (fLock) { IOLockFree(fLock); fLock = 0; }
    super::free();
}

IOExternalMethod * VirtioGPUContextClient::getTargetAndMethodForIndex(IOService ** target, UInt32 index)
{
    if (index >= kVGPU3DMethods)
        return 0;
    *target = this;
    return &fMethods[index];
}

IOReturn VirtioGPUContextClient::clientMemoryForType(UInt32 type, IOOptionBits * options, IOMemoryDescriptor ** memory)
{
    IOBufferMemoryDescriptor * m = 0;
    IOLockLock(fLock);
    if (type == 0)
        m = fContext ? fCommands : 0;
    else
        for (UInt32 i = 0; i < kVGPU3DMaxResources && !m; i++)
            if (fRes[i].id == type) m = fRes[i].mem;
    if (m) m->retain();
    IOLockUnlock(fLock);
    if (!m)
        return kIOReturnNotFound;
    *memory = m;
    *options = 0;
    return kIOReturnSuccess;
}

IOReturn VirtioGPUContextClient::info(void * out, IOByteCount * outSize)
{
    if (*outSize < sizeof(fInfo))
        return kIOReturnBadArgument;
    UInt8 * base;
    UInt32 stride;
    if (!fGPU->displayGeometry(&base, &stride, &fInfo.displayWidth, &fInfo.displayHeight))
        fInfo.displayWidth = fInfo.displayHeight = 0;
    bcopy(&fInfo, out, sizeof(fInfo));
    *outSize = sizeof(fInfo);
    return kIOReturnSuccess;
}

/* RESOURCE_ATTACH_BACKING with the physical pieces of mem (they need not join). */
IOReturn VirtioGPUContextClient::attach(UInt32 id, IOBufferMemoryDescriptor * mem)
{
    UInt32 size = mem->getLength(), max = size / PAGE_SIZE + 2, n = 0;
    IOBufferMemoryDescriptor * list = IOBufferMemoryDescriptor::inTaskWithOptions(kernel_task,
                    kIODirectionInOut | kIOMemoryPhysicallyContiguous, max * sizeof(struct vgpu_mem_entry), PAGE_SIZE);
    if (!list || list->prepare() != kIOReturnSuccess) {
        if (list) list->release();
        return kIOReturnNoMemory;
    }
    struct vgpu_mem_entry * e = (struct vgpu_mem_entry *) list->getBytesNoCopy();
    IOReturn r = kIOReturnSuccess;
    UInt32 end = 0, run = 0;
    for (UInt32 off = 0; off < size; ) {
        IOByteCount len = 0;
        UInt32 pa = mem->getPhysicalSegment(off, &len);
        if (!pa || !len) { r = kIOReturnNoMemory; break; }
        if (len > size - off) len = size - off;
        if (n && pa == end)
            run += len;                         /* joins the last piece */
        else {
            if (n == max) { r = kIOReturnNoMemory; break; }
            e[n].addr = VLE64((UInt64) pa);
            e[n].padding = 0;
            run = len;
            n++;
        }
        e[n - 1].length = VLE32(run);
        end = pa + len;
        off += len;
    }
    if (r == kIOReturnSuccess) {
        struct vgpu_resource_attach_backing c;
        IOByteCount len;
        const UInt32 head = sizeof(c) - sizeof(c.entry);
        hdr3D(&c.hdr, sizeof(c), VIRTIO_GPU_CMD_RESOURCE_ATTACH_BACKING, 0);
        c.resource_id = VLE32(id);
        c.nr_entries = VLE32(n);
        r = fGPU->command3D(&c, head, list->getPhysicalSegment(0, &len), n * sizeof(struct vgpu_mem_entry),
                            0, sizeof(struct vgpu_ctrl_hdr));
    }
    list->complete();
    list->release();
    return r;
}

IOReturn VirtioGPUContextClient::create(void * in, void * out, IOByteCount inSize, IOByteCount * outSize)
{
    VGPU3DCreate * a = (VGPU3DCreate *) in;
    VGPU3DResource * o = (VGPU3DResource *) out;
    if (inSize < sizeof(*a) || *outSize < sizeof(*o) || !a->width || !a->height
        || a->backingBytes > 64 * 1024 * 1024)
        return kIOReturnBadArgument;

    IOBufferMemoryDescriptor * mem = 0;
    UInt32 bytes = (a->backingBytes + PAGE_SIZE - 1) & ~(PAGE_SIZE - 1);
    if (bytes) {
        mem = IOBufferMemoryDescriptor::inTaskWithOptions(kernel_task,
                    kIODirectionInOut | kIOMemoryKernelUserShared, bytes, PAGE_SIZE);
        if (!mem || mem->prepare() != kIOReturnSuccess) {
            if (mem) mem->release();
            return kIOReturnNoMemory;
        }
        bzero(mem->getBytesNoCopy(), bytes);     /* the caller maps it: no kernel data in it */
    }

    IOReturn r = kIOReturnNoResources;
    IOLockLock(fLock);
    UInt32 slot = 0;
    while (slot < kVGPU3DMaxResources && fRes[slot].id) slot++;
    if (fContext && slot < kVGPU3DMaxResources) {
        struct vgpu_resource_create_3d c;
        UInt32 id = fGPU->new3DID();
        hdr3D(&c.hdr, sizeof(c), VIRTIO_GPU_CMD_RESOURCE_CREATE_3D, 0);
        c.resource_id = VLE32(id);
        c.target = VLE32(a->target);         c.format = VLE32(a->format);
        c.bind = VLE32(a->bind);             c.width = VLE32(a->width);
        c.height = VLE32(a->height);         c.depth = VLE32(a->depth);
        c.array_size = VLE32(a->arraySize);  c.last_level = VLE32(a->lastLevel);
        c.nr_samples = VLE32(a->samples);    c.flags = VLE32(a->flags);
        r = fGPU->command3D(&c, sizeof(c), 0, 0, 0, sizeof(struct vgpu_ctrl_hdr));
        if (r == kIOReturnSuccess) {
            fRes[slot].id = id;
            fRes[slot].mem = mem;
            fRes[slot].w = a->width; fRes[slot].h = a->height;
            fRes[slot].shared = false;
            r = mem ? attach(id, mem) : kIOReturnSuccess;
            if (r == kIOReturnSuccess)
                r = simple(VIRTIO_GPU_CMD_CTX_ATTACH_RESOURCE, fContext, id);
            if (r != kIOReturnSuccess)
                destroySlot(slot);
            else {
                o->id = id;
                o->backingBytes = bytes;
                *outSize = sizeof(*o);
            }
            mem = 0;                            /* the slot's now, or freed with it */
        }
    }
    IOLockUnlock(fLock);
    if (mem) { mem->complete(); mem->release(); }
    return r;
}

IOReturn VirtioGPUContextClient::destroy(UInt32 id)
{
    IOReturn r = kIOReturnNotFound;
    IOLockLock(fLock);
    for (UInt32 i = 0; id && i < kVGPU3DMaxResources; i++)
        if (fRes[i].id == id) { destroySlot(i); r = kIOReturnSuccess; break; }
    IOLockUnlock(fLock);
    return r;
}

IOReturn VirtioGPUContextClient::transfer(void * in, IOByteCount inSize)
{
    VGPU3DTransfer * a = (VGPU3DTransfer *) in;
    if (inSize < sizeof(*a))
        return kIOReturnBadArgument;
    IOReturn r = kIOReturnNotFound;
    IOLockLock(fLock);
    for (UInt32 i = 0; fContext && a->id && i < kVGPU3DMaxResources; i++) {
        if (fRes[i].id != a->id)
            continue;
        struct vgpu_transfer_host_3d c;
        hdr3D(&c.hdr, sizeof(c), a->fromHost ? VIRTIO_GPU_CMD_TRANSFER_FROM_HOST_3D
                                             : VIRTIO_GPU_CMD_TRANSFER_TO_HOST_3D, fContext);
        c.x = VLE32(a->x); c.y = VLE32(a->y); c.z = VLE32(a->z);
        c.w = VLE32(a->w); c.h = VLE32(a->h); c.d = VLE32(a->d);
        c.offset = VLE64((UInt64) a->offset);
        c.resource_id = VLE32(a->id);
        c.level = VLE32(a->level);
        c.stride = VLE32(a->stride);
        c.layer_stride = VLE32(a->layerStride);
        r = fGPU->command3D(&c, sizeof(c), 0, 0, 0, sizeof(struct vgpu_ctrl_hdr));
        break;
    }
    IOLockUnlock(fLock);
    return r;
}

/* Show a resource made by this client instead of the framebuffer, or its new contents. It is
 * hidden again when it is destroyed, when the client closes and on a mode change. */
IOReturn VirtioGPUContextClient::present(UInt32 id)
{
    IOReturn r = kIOReturnNotFound;
    IOLockLock(fLock);
    for (UInt32 i = 0; fContext && id && i < kVGPU3DMaxResources; i++)
        if (fRes[i].id == id) { r = fGPU->present3D(id); break; }
    IOLockUnlock(fLock);
    return r;
}

IOReturn VirtioGPUContextClient::share(UInt32 id, UInt32 base, UInt32 row)
{
    IOReturn r = kIOReturnNotFound;
    if (base && !fGPU->shown3D())
        return kIOReturnNotReady;
    IOLockLock(fLock);
    for (UInt32 i = 0; fContext && id && i < kVGPU3DMaxResources; i++) {
        if (fRes[i].id != id)
            continue;
        if (fRes[i].mem)
            r = kIOReturnBadArgument;
        else if (fGPU->share3D(id, (UInt32) fRes[i].w << 16 | fRes[i].h, base, row)) {
            fRes[i].shared = true;
            r = kIOReturnSuccess;
        } else
            r = kIOReturnNoResources;
        break;
    }
    IOLockUnlock(fLock);
    return r;
}

IOReturn VirtioGPUContextClient::find(UInt32 address, UInt32 * id, UInt32 * base, UInt32 * row, UInt32 * size)
{
    return fGPU->find3D(address, id, base, row, size) ? kIOReturnSuccess : kIOReturnNotFound;
}

IOReturn VirtioGPUContextClient::borrow(UInt32 id)
{
    IOReturn r = kIOReturnNoResources;
    UInt32 slot = 0;
    IOLockLock(fLock);
    while (slot < kVGPU3DMaxBorrowed && fBorrowed[slot]) slot++;
    if (fContext && id && slot < kVGPU3DMaxBorrowed) {
        r = kIOReturnNotFound;
        if (fGPU->retain3D(id)) {
            fBorrowed[slot] = id;
            r = simple(VIRTIO_GPU_CMD_CTX_ATTACH_RESOURCE, fContext, id);
            if (r != kIOReturnSuccess)
                returnSlot(slot);
        }
    }
    IOLockUnlock(fLock);
    return r;
}

IOReturn VirtioGPUContextClient::giveBack(UInt32 id)
{
    IOReturn r = kIOReturnNotFound;
    IOLockLock(fLock);
    for (UInt32 i = 0; id && i < kVGPU3DMaxBorrowed; i++)
        if (fBorrowed[i] == id) { returnSlot(i); r = kIOReturnSuccess; break; }
    IOLockUnlock(fLock);
    return r;
}

/* With wait, the answer comes when the GPU has finished (a virtio-gpu fence). */
IOReturn VirtioGPUContextClient::submit(UInt32 bytes, UInt32 wait)
{
    if (!bytes || bytes > kVGPU3DCommandBytes || (bytes & 3))
        return kIOReturnBadArgument;
    IOReturn r = kIOReturnNotReady;
    IOLockLock(fLock);
    if (fContext) {
        struct vgpu_cmd_submit c;
        IOByteCount len;
        hdr3D(&c.hdr, sizeof(c), VIRTIO_GPU_CMD_SUBMIT_3D, fContext);
        if (wait) {
            c.hdr.flags = VLE32(VIRTIO_GPU_FLAG_FENCE);
            c.hdr.fence_id = VLE64((UInt64) fGPU->new3DID());
        }
        c.size = VLE32(bytes);
        r = fGPU->command3D(&c, sizeof(c), fCommands->getPhysicalSegment(0, &len), bytes,
                            0, sizeof(struct vgpu_ctrl_hdr));
    }
    IOLockUnlock(fLock);
    return r;
}
