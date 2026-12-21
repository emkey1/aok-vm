/*
 * virtio_gpu_proto.h -- the parts of the virtio 1.0 PCI transport and the virtio-gpu
 * device protocol this driver uses, written from the virtio 1.1 specification
 * (OASIS, sections 4.1 and 5.7).
 *
 * Everything the device sees is little-endian. Mac OS X on PowerPC is big-endian, so
 * every field below is stored through VLE16/VLE32/VLE64 and read back through the
 * same macros (a byte swap on PowerPC). The structs are packed so that the compiler's
 * PowerPC alignment rules cannot move a 64-bit field; their sizes are checked below.
 */
#ifndef VIRTIO_GPU_PROTO_H
#define VIRTIO_GPU_PROTO_H

#include <libkern/OSByteOrder.h>
#include <libkern/OSTypes.h>

#define VLE16(x) OSSwapHostToLittleInt16(x)
#define VLE32(x) OSSwapHostToLittleInt32(x)
#define VLE64(x) OSSwapHostToLittleInt64(x)

/* PCI vendor capability (cap id 0x09) cfg_type values */
enum {
    kVirtioPCICapCommon = 1,
    kVirtioPCICapNotify = 2,
    kVirtioPCICapISR    = 3,
    kVirtioPCICapDevice = 4,
};

/* Offsets in the common configuration structure */
enum {
    kVCommonDeviceFeatureSelect = 0,   /* le32 */
    kVCommonDeviceFeature       = 4,   /* le32 */
    kVCommonDriverFeatureSelect = 8,   /* le32 */
    kVCommonDriverFeature       = 12,  /* le32 */
    kVCommonMSIXConfig          = 16,  /* le16 */
    kVCommonNumQueues           = 18,  /* le16 */
    kVCommonDeviceStatus        = 20,  /* u8 */
    kVCommonConfigGeneration    = 21,  /* u8 */
    kVCommonQueueSelect         = 22,  /* le16 */
    kVCommonQueueSize           = 24,  /* le16 */
    kVCommonQueueMSIXVector     = 26,  /* le16 */
    kVCommonQueueEnable         = 28,  /* le16 */
    kVCommonQueueNotifyOff      = 30,  /* le16 */
    kVCommonQueueDesc           = 32,  /* le64 */
    kVCommonQueueDriver         = 40,  /* le64 */
    kVCommonQueueDevice         = 48,  /* le64 */
};

enum {
    kVStatusAcknowledge = 1,
    kVStatusDriver      = 2,
    kVStatusDriverOK    = 4,
    kVStatusFeaturesOK  = 8,
    kVStatusNeedsReset  = 64,
    kVStatusFailed      = 128,
};

enum {
    kVirtioFVersion1Word = 1,          /* VIRTIO_F_VERSION_1 is feature bit 32 */
    kVirtioFVersion1Bit  = 1u << 0,
    kVirtioGPUFVirgl     = 1u << 0,    /* feature bits 0.. in word 0 */
    kVirtioGPUFEDID      = 1u << 1,
};

enum { kVirtioNoVector = 0xffff };

/* Split virtqueue layout */
struct vring_desc {
    UInt64 addr;
    UInt32 len;
    UInt16 flags;
    UInt16 next;
} __attribute__((packed));
enum { kVRingDescFNext = 1, kVRingDescFWrite = 2 };
enum { kVRingAvailFNoInterrupt = 1 };

struct vring_used_elem {
    UInt32 id;
    UInt32 len;
} __attribute__((packed));

/* virtio-gpu device configuration */
enum {
    kVGPUCfgEventsRead  = 0,
    kVGPUCfgEventsClear = 4,
    kVGPUCfgNumScanouts = 8,
    kVGPUCfgNumCapsets  = 12,
};
enum { kVGPUEventDisplay = 1 };

enum {
    VIRTIO_GPU_CMD_GET_DISPLAY_INFO        = 0x0100,
    VIRTIO_GPU_CMD_RESOURCE_CREATE_2D      = 0x0101,
    VIRTIO_GPU_CMD_RESOURCE_UNREF          = 0x0102,
    VIRTIO_GPU_CMD_SET_SCANOUT             = 0x0103,
    VIRTIO_GPU_CMD_RESOURCE_FLUSH          = 0x0104,
    VIRTIO_GPU_CMD_TRANSFER_TO_HOST_2D     = 0x0105,
    VIRTIO_GPU_CMD_RESOURCE_ATTACH_BACKING = 0x0106,
    VIRTIO_GPU_CMD_RESOURCE_DETACH_BACKING = 0x0107,
    VIRTIO_GPU_CMD_GET_CAPSET_INFO         = 0x0108,
    VIRTIO_GPU_CMD_GET_CAPSET              = 0x0109,
    VIRTIO_GPU_CMD_GET_EDID                = 0x010a,

    VIRTIO_GPU_CMD_CTX_CREATE              = 0x0200,
    VIRTIO_GPU_CMD_CTX_DESTROY             = 0x0201,
    VIRTIO_GPU_CMD_CTX_ATTACH_RESOURCE     = 0x0202,
    VIRTIO_GPU_CMD_CTX_DETACH_RESOURCE     = 0x0203,
    VIRTIO_GPU_CMD_RESOURCE_CREATE_3D      = 0x0204,
    VIRTIO_GPU_CMD_TRANSFER_TO_HOST_3D     = 0x0205,
    VIRTIO_GPU_CMD_TRANSFER_FROM_HOST_3D   = 0x0206,
    VIRTIO_GPU_CMD_SUBMIT_3D               = 0x0207,

    VIRTIO_GPU_CMD_UPDATE_CURSOR           = 0x0300,
    VIRTIO_GPU_CMD_MOVE_CURSOR             = 0x0301,

    VIRTIO_GPU_RESP_OK_NODATA              = 0x1100,
    VIRTIO_GPU_RESP_OK_DISPLAY_INFO        = 0x1101,
    VIRTIO_GPU_RESP_OK_EDID                = 0x1104,
    VIRTIO_GPU_RESP_ERR_UNSPEC             = 0x1200,
};

/* Formats are named in memory byte order, so X8R8G8B8 is bytes x,R,G,B: Mac OS X's
 * own 32-bit layout on PowerPC (QEMU maps it to PIXMAN_BE_x8r8g8b8). */
enum {
    VIRTIO_GPU_FORMAT_B8G8R8A8_UNORM = 1,
    VIRTIO_GPU_FORMAT_B8G8R8X8_UNORM = 2,
    VIRTIO_GPU_FORMAT_A8R8G8B8_UNORM = 3,
    VIRTIO_GPU_FORMAT_X8R8G8B8_UNORM = 4,
};

enum { kVGPUMaxScanouts = 16 };
enum { VIRTIO_GPU_FLAG_FENCE = 1 };

struct vgpu_ctrl_hdr {
    UInt32 type;
    UInt32 flags;
    UInt64 fence_id;
    UInt32 ctx_id;
    UInt8  ring_idx;
    UInt8  padding[3];
} __attribute__((packed));

struct vgpu_rect {
    UInt32 x, y, width, height;
} __attribute__((packed));

struct vgpu_resp_display_info {
    struct vgpu_ctrl_hdr hdr;
    struct {
        struct vgpu_rect r;
        UInt32 enabled;
        UInt32 flags;
    } __attribute__((packed)) pmodes[kVGPUMaxScanouts];
} __attribute__((packed));

struct vgpu_resource_create_2d {
    struct vgpu_ctrl_hdr hdr;
    UInt32 resource_id;
    UInt32 format;
    UInt32 width;
    UInt32 height;
} __attribute__((packed));

struct vgpu_resource_unref {
    struct vgpu_ctrl_hdr hdr;
    UInt32 resource_id;
    UInt32 padding;
} __attribute__((packed));

struct vgpu_set_scanout {
    struct vgpu_ctrl_hdr hdr;
    struct vgpu_rect r;
    UInt32 scanout_id;
    UInt32 resource_id;
} __attribute__((packed));

struct vgpu_resource_flush {
    struct vgpu_ctrl_hdr hdr;
    struct vgpu_rect r;
    UInt32 resource_id;
    UInt32 padding;
} __attribute__((packed));

struct vgpu_transfer_to_host_2d {
    struct vgpu_ctrl_hdr hdr;
    struct vgpu_rect r;
    UInt64 offset;
    UInt32 resource_id;
    UInt32 padding;
} __attribute__((packed));

struct vgpu_mem_entry {
    UInt64 addr;
    UInt32 length;
    UInt32 padding;
} __attribute__((packed));

struct vgpu_resource_attach_backing {
    struct vgpu_ctrl_hdr hdr;
    UInt32 resource_id;
    UInt32 nr_entries;
    struct vgpu_mem_entry entry[1];   /* one contiguous range is all this driver uses */
} __attribute__((packed));

struct vgpu_cursor_pos {
    UInt32 scanout_id;
    UInt32 x;
    UInt32 y;
    UInt32 padding;
} __attribute__((packed));

struct vgpu_update_cursor {
    struct vgpu_ctrl_hdr hdr;
    struct vgpu_cursor_pos pos;
    UInt32 resource_id;
    UInt32 hot_x;
    UInt32 hot_y;
    UInt32 padding;
} __attribute__((packed));

struct vgpu_get_edid {
    struct vgpu_ctrl_hdr hdr;
    UInt32 scanout;
    UInt32 padding;
} __attribute__((packed));

struct vgpu_resp_edid {
    struct vgpu_ctrl_hdr hdr;
    UInt32 size;
    UInt32 padding;
    UInt8  edid[1024];
} __attribute__((packed));

/* 3D (VIRTIO_GPU_F_VIRGL) */
struct vgpu_resp_capset_info {
    struct vgpu_ctrl_hdr hdr;
    UInt32 capset_id;
    UInt32 capset_max_version;
    UInt32 capset_max_size;
    UInt32 padding;
} __attribute__((packed));

struct vgpu_ctx_create {
    struct vgpu_ctrl_hdr hdr;
    UInt32 nlen;
    UInt32 context_init;
    char   debug_name[64];
} __attribute__((packed));

struct vgpu_ctx_resource {            /* also CTX_DESTROY's and GET_CAPSET_INFO's shape */
    struct vgpu_ctrl_hdr hdr;
    UInt32 resource_id;
    UInt32 padding;
} __attribute__((packed));

struct vgpu_resource_create_3d {
    struct vgpu_ctrl_hdr hdr;
    UInt32 resource_id, target, format, bind, width, height, depth;
    UInt32 array_size, last_level, nr_samples, flags, padding;
} __attribute__((packed));

struct vgpu_transfer_host_3d {
    struct vgpu_ctrl_hdr hdr;
    UInt32 x, y, z, w, h, d;
    UInt64 offset;
    UInt32 resource_id, level, stride, layer_stride;
} __attribute__((packed));

struct vgpu_cmd_submit {              /* followed by size bytes of commands */
    struct vgpu_ctrl_hdr hdr;
    UInt32 size;
    UInt32 padding;
} __attribute__((packed));

/* Compile-time size checks against the specification's layouts. */
#define VGPU_CHECK(name, t, n) typedef char name[(sizeof(t) == (n)) ? 1 : -1]
VGPU_CHECK(vgpu_chk_desc, struct vring_desc, 16);
VGPU_CHECK(vgpu_chk_hdr, struct vgpu_ctrl_hdr, 24);
VGPU_CHECK(vgpu_chk_info, struct vgpu_resp_display_info, 24 + 16 * 24);
VGPU_CHECK(vgpu_chk_create, struct vgpu_resource_create_2d, 40);
VGPU_CHECK(vgpu_chk_scanout, struct vgpu_set_scanout, 48);
VGPU_CHECK(vgpu_chk_flush, struct vgpu_resource_flush, 48);
VGPU_CHECK(vgpu_chk_t2d, struct vgpu_transfer_to_host_2d, 56);
VGPU_CHECK(vgpu_chk_attach, struct vgpu_resource_attach_backing, 32 + 16);
VGPU_CHECK(vgpu_chk_cursor, struct vgpu_update_cursor, 56);
VGPU_CHECK(vgpu_chk_capinfo, struct vgpu_resp_capset_info, 40);
VGPU_CHECK(vgpu_chk_ctx, struct vgpu_ctx_create, 96);
VGPU_CHECK(vgpu_chk_ctxres, struct vgpu_ctx_resource, 32);
VGPU_CHECK(vgpu_chk_create3d, struct vgpu_resource_create_3d, 72);
VGPU_CHECK(vgpu_chk_t3d, struct vgpu_transfer_host_3d, 72);
VGPU_CHECK(vgpu_chk_submit, struct vgpu_cmd_submit, 32);
VGPU_CHECK(vgpu_chk_edid, struct vgpu_resp_edid, 32 + 1024);

#endif
