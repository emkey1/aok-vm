/*
 * aokgpu.h -- the compositor's quads and polygons on the host's GPU, as virgl commands
 * (stage 4). Included by the plugin gen.py writes; uses its struct otex, cur and dwsay.
 *
 * The WindowServer draws into one render target of the display's size, which the kext shows
 * instead of the framebuffer (kVGPU3DPresent). Texel row 0 is the top of the screen. Commands
 * are little-endian; pixels stay in Mac OS X's order (A8R8G8B8). Texture uploads go through
 * one staging buffer in the command stream (COPY_TRANSFER3D), so they are in order with the
 * draws and a window's tiles need no guest memory of their own. The kext returns from a
 * submission when the host has read it, so the staging buffer is free again then; the vertex
 * buffer is written unsynchronised, so it is reused only after waiting for the GPU.
 */
#include <libkern/OSByteOrder.h>
typedef struct VGPU3DInfo VGPU3DInfo; typedef struct VGPU3DCreate VGPU3DCreate;
typedef struct VGPU3DResource VGPU3DResource; typedef struct VGPU3DTransfer VGPU3DTransfer;
#include "VirtioGPU3D.h"

enum { V_CREATE = 1, V_BIND = 2, V_DESTROY = 3, V_VIEWPORT = 4, V_FRAMEBUFFER = 5, V_VERTEXBUFS = 6,
       V_DRAW = 8, V_INLINE = 9, V_VIEWS = 10, V_SCISSOR = 15, V_COPYREGION = 17, V_SAMPLERS = 18, V_BINDSHADER = 31, V_COPYXFER = 45 };
enum { VO_BLEND = 1, VO_RS = 2, VO_DSA = 3, VO_SHADER = 4, VO_VE = 5, VO_VIEW = 6, VO_SAMPLER = 7, VO_SURFACE = 8 };
enum { VF_ARGB = 3, VF_RGBA32F = 31, VF_R8 = 64 };
enum { H_VS = 1, H_FS_COLOUR, H_FS_TEX, H_RS = H_FS_TEX + 16, H_DSA, H_VE, H_FIRST };
enum { G_STAGE = 2 << 20, G_VB = 1 << 20, G_DWORDS = kVGPU3DCommandBytes / 4,
       V_BYTES = 64 };      /* our vertex: position, colour, unit 0 and unit 1 coordinates */

static io_connect_t gx;
static uint32_t *gcmd, gn, ghandle = H_FIRST;
static struct {
    int failed;
    uint32_t w, h, target, surface, *backing;       /* the render target */
    uint32_t scratch;                               /* as large, for aokMoveDisplay */
    uint32_t vb, vboff, stage, stageoff; uint8_t *stagep;
    uint32_t blend, fs, made, view[2], sampler[2], sx, sy, sw, sh;  /* what is bound */
    uint32_t draws, bails, submits, uploads, upbytes, frames, borrows;
} G;
static struct { uint32_t sf, df, h; } gblend[16];
static struct { uint32_t key, h; } gsamp[16];

static inline void gp(uint32_t v) { OSWriteLittleInt32(gcmd, gn * 4, v); gn++; }
static inline void gpf(float f) { union { float f; uint32_t u; } v; v.f = f; gp(v.u); }
static inline void gh(uint32_t op, uint32_t obj, uint32_t len) { gp(op | obj << 8 | len << 16); }
static int gsubmit(int wait)
{
    if (!gn && !wait) return 1;
    if (!gn) gp(0);                         /* NOP: something to put the fence on */
    kern_return_t r = IOConnectMethodScalarIScalarO(gx, kVGPU3DSubmit, 2, 0, gn * 4, wait);
    gn = 0; G.stageoff = 0; G.submits++;
    if (r) {
        /* back to Float and the framebuffer: destroying the target takes it off the display */
        dwsay("gpu: submit failed 0x%x\n", r); G.failed = 1;
        if (G.target) IOConnectMethodScalarIScalarO(gx, kVGPU3DDestroy, 1, 0, G.target);
    }
    return !r;
}
static inline void groom(uint32_t dwords) { if (gn + dwords > G_DWORDS) gsubmit(0); }

static uint32_t gcreate(uint32_t target, uint32_t fmt, uint32_t bind, uint32_t w, uint32_t h, uint32_t bytes, void **mem)
{
    VGPU3DCreate a = { target, fmt, bind, w, h, 1, 1, 0, 0, 0, bytes };
    VGPU3DResource o = { 0, 0 };
    IOByteCount len = sizeof o;
    kern_return_t r = IOConnectMethodStructureIStructureO(gx, kVGPU3DCreate, sizeof a, &len, &a, &o);
    if (!r && mem) {
        vm_address_t at = 0; vm_size_t size = 0;
        r = IOConnectMapMemory(gx, o.id, mach_task_self(), &at, &size, kIOMapAnywhere);
        *mem = (void *)at;
    }
    if (r) { dwsay("gpu: resource %ux%u format %u: 0x%x\n", w, h, fmt, r); return 0; }
    return o.id;
}
static void gdestroy(uint32_t id) { if (id) IOConnectMethodScalarIScalarO(gx, kVGPU3DDestroy, 1, 0, id); }

static void gshader(uint32_t h, uint32_t type, const char *text)
{
    uint32_t len = strlen(text) + 1, dw = (len + 3) / 4;
    groom(dw + 6);
    gh(V_CREATE, VO_SHADER, 5 + dw); gp(h); gp(type); gp(len); gp(300); gp(0);
    memset(gcmd + gn, 0, dw * 4); memcpy(gcmd + gn, text, len);     /* bytes, not numbers: no swap */
    gn += dw;
}
static void gbind(uint32_t obj, uint32_t h) { gh(V_BIND, obj, 1); gp(h); }

/* The fragment shader for kind, made when first used. The texture's channels are chosen here, not
 * with the view's swizzle, which the simulator's ANGLE ignores. Kinds: 0 = as it is, 1 = no
 * alpha, 2 = an alpha texture kept in R8; the same + 3 = replace (an alpha
 * texture never replaces: gpuRender gives the vertices alpha 1). 5 and 6 = an intensity texture
 * kept in R8, and that replacing. 7 = only its alpha is used (own.flat). + 8 = times unit 1's texture, an R8 mask. */
static uint32_t gfragment(uint32_t kind)
{
    uint32_t h = H_FS_TEX + kind, k = kind & 7;
    static const char *const pick[8] = { 0, "MOV TEMP[0].w, IMM[0].xxxx", "MOV TEMP[0].w, TEMP[0].xxxx", 0, "MOV TEMP[0].w, IMM[0].xxxx",
        "MOV TEMP[0], TEMP[0].xxxx", "MOV TEMP[0], TEMP[0].xxxx", "MOV TEMP[0].xyz, IMM[0].xxxx" };
    if (G.made >> kind & 1) return h;
    char b[900]; int n = 0, l = 0;
#define L(...) (n += snprintf(b + n, sizeof b - n, "  %d: ", l++), n += snprintf(b + n, sizeof b - n, __VA_ARGS__), n += snprintf(b + n, sizeof b - n, "\n"))
    n = snprintf(b, sizeof b, "FRAG\nPROPERTY FS_COLOR0_WRITES_ALL_CBUFS 1\nDCL IN[0], COLOR, LINEAR\nDCL IN[1], GENERIC[0], LINEAR\n%sDCL OUT[0], COLOR\n"
                 "DCL SAMP[0]\n%sDCL SVIEW[0], 2D, FLOAT\n%sDCL TEMP[0..1]\nIMM[0] FLT32 { 1.0, 0.0, 0.0, 0.0}\n",
                 kind & 8 ? "DCL IN[2], GENERIC[1], LINEAR\n" : "", kind & 8 ? "DCL SAMP[1]\n" : "", kind & 8 ? "DCL SVIEW[1], 2D, FLOAT\n" : "");
    L("TXP TEMP[0], IN[1], SAMP[0], 2D");
    if (pick[k]) L("%s", pick[k]);
    if (k == 2) L("MOV TEMP[0].xyz, IMM[0].xxxx");
    if (k != 3 && k != 4 && k != 6) L("MUL TEMP[0], TEMP[0], IN[0]");
    if (kind & 8) { L("TXP TEMP[1], IN[2], SAMP[1], 2D"); L("MUL TEMP[0], TEMP[0], TEMP[1].xxxx"); }
    L("MOV OUT[0], TEMP[0]"); L("END");
#undef L
    gshader(h, 1, b);
    G.made |= 1u << kind;
    return h;
}

static int gpuOpen(void)
{
    io_service_t s = IOServiceGetMatchingService(kIOMasterPortDefault, IOServiceMatching("org_aokvm_VirtioGPUAccel"));
    if (!s) return 0;
    kern_return_t r = IOServiceOpen(s, mach_task_self(), kVirtioGPUContextClientType, &gx);
    IOObjectRelease(s);
    if (r) { dwsay("gpu: no virgl context (0x%x); drawing with the CPU\n", r); return 0; }
    vm_address_t at = 0; vm_size_t size = 0;
    if (IOConnectMapMemory(gx, 0, mach_task_self(), &at, &size, kIOMapAnywhere)) return 0;
    gcmd = (uint32_t *)at;
    G.vb = gcreate(0, VF_R8, 1 << 4, G_VB, 1, 0, 0);
    G.stage = gcreate(0, VF_R8, 1 << 19, G_STAGE, 1, G_STAGE, (void **)&G.stagep);
    if (!G.vb || !G.stage) return 0;
    gshader(H_VS, 0, "VERT\nDCL IN[0]\nDCL IN[1]\nDCL IN[2]\nDCL IN[3]\nDCL OUT[0], POSITION\nDCL OUT[1], COLOR\nDCL OUT[2], GENERIC[0]\nDCL OUT[3], GENERIC[1]\n"
            "  0: MOV OUT[0], IN[0]\n  1: MOV OUT[1], IN[1]\n  2: MOV OUT[2], IN[2]\n  3: MOV OUT[3], IN[3]\n  4: END\n");
    gshader(H_FS_COLOUR, 1, "FRAG\nPROPERTY FS_COLOR0_WRITES_ALL_CBUFS 1\nDCL IN[0], COLOR, LINEAR\nDCL OUT[0], COLOR\n  0: MOV OUT[0], IN[0]\n  1: END\n");
    gh(V_CREATE, VO_RS, 9); gp(H_RS); gp(1 << 1 | 1 << 14 | 1 << 29); gpf(1); gp(0); gp(0); gpf(1); gpf(0); gpf(0); gpf(0);
    gh(V_CREATE, VO_DSA, 5); gp(H_DSA); gp(0); gp(0); gp(0); gpf(0);
    gh(V_CREATE, VO_VE, 17); gp(H_VE);
    for (int i = 0; i < 4; i++) { gp(i * 16); gp(0); gp(0); gp(VF_RGBA32F); }
    gbind(VO_RS, H_RS); gbind(VO_DSA, H_DSA); gbind(VO_VE, H_VE);
    gh(V_BINDSHADER, 0, 2); gp(H_VS); gp(0);
    gh(V_VERTEXBUFS, 0, 3); gp(V_BYTES); gp(0); gp(G.vb);
    return 1;
}

/* The render target, made at the display's size and started with what is on the screen now. */
static int gpuTarget(const uint8_t *fb, uint32_t fbrb)
{
    VGPU3DInfo info; IOByteCount len = sizeof info;
    if (IOConnectMethodScalarIStructureO(gx, kVGPU3DInfo, 0, &len, &info) || !info.displayWidth) return 0;
    if (G.target && info.displayWidth == G.w && info.displayHeight == G.h) return 1;
    if (!gsubmit(0)) return 0;
    if (G.target) {
        IOConnectUnmapMemory(gx, G.target, mach_task_self(), (vm_address_t)G.backing);
        gh(V_DESTROY, VO_SURFACE, 1); gp(G.surface); gsubmit(1);
        gdestroy(G.target); gdestroy(G.scratch); G.scratch = 0;
    }
    G.w = info.displayWidth; G.h = info.displayHeight;
    G.target = gcreate(2, VF_ARGB, 1 << 1 | 1 << 3 | 1 << 18, G.w, G.h, G.w * G.h * 4, (void **)&G.backing);
    if (!G.target) return 0;
    for (uint32_t y = 0; y < G.h; y++) {
        const uint32_t *s = (const uint32_t *)(fb + y * fbrb); uint32_t *d = G.backing + y * G.w;
        for (uint32_t x = 0; x < G.w; x++) d[x] = s[x] | 0xff000000u;
    }
    VGPU3DTransfer t = { G.target, 0, 0, 0, 0, 0, G.w, G.h, 1, 0, G.w * 4, 0 };
    IOConnectMethodScalarIStructureI(gx, kVGPU3DTransfer, 0, sizeof t, &t);
    G.surface = ghandle++;
    gh(V_CREATE, VO_SURFACE, 5); gp(G.surface); gp(G.target); gp(VF_ARGB); gp(0); gp(0);
    gh(V_FRAMEBUFFER, 0, 3); gp(1); gp(0); gp(G.surface);
    gh(V_VIEWPORT, 0, 7); gp(0); gpf(G.w / 2.f); gpf(G.h / 2.f); gpf(0.5f); gpf(G.w / 2.f); gpf(G.h / 2.f); gpf(0.5f);
    G.sw = 0;
    dwsay("gpu: target %u, %ux%u\n", G.target, G.w, G.h);
    return 1;
}

static void gcopy(uint32_t to, int x, int y, uint32_t from, int fx, int fy, int w, int h)
{
    groom(14);
    gh(V_COPYREGION, 0, 13); gp(to); gp(0); gp(x); gp(y); gp(0); gp(from); gp(0); gp(fx); gp(fy); gp(0); gp(w); gp(h); gp(1);
}
/* For the blit engine (blit/AOKVirtioGA.c), which moves what is on the screen when Leopard moves a
 * window: n rectangles of the display, inside from, whose corner goes to x, y. By way of a scratch
 * texture, since the two may overlap. Returns 0 when the GPU is not what draws the display. */
struct gbounds { int16_t x, y, w, h; };
int aokMoveDisplay(uint32_t n, const struct gbounds *r, const struct gbounds *from, int x, int y)
{
    if (!G.target || G.failed || owndraw() != 2) return 0;
    if (!n) return 1;
    int x0 = from->x, y0 = from->y, x1 = x0 + from->w, y1 = y0 + from->h, dx = x - x0, dy = y - y0;
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > (int)G.w) x1 = G.w;
    if (y1 > (int)G.h) y1 = G.h;
    if (x0 >= x1 || y0 >= y1) return 1;
    if (!G.scratch && !(G.scratch = gcreate(2, VF_ARGB, 1 << 1 | 1 << 3, G.w, G.h, 0, 0))) return 0;
    gcopy(G.scratch, x0, y0, G.target, x0, y0, x1 - x0, y1 - y0);
    for (uint32_t i = 0; i < n; i++) {
        int a = r[i].x, b = r[i].y, c = a + r[i].w, d = b + r[i].h;
        if (a < x0) a = x0;
        if (b < y0) b = y0;
        if (c > x1) c = x1;
        if (d > y1) d = y1;
        if (a + dx < 0) a = -dx;
        if (b + dy < 0) b = -dy;
        if (c + dx > (int)G.w) c = G.w - dx;
        if (d + dy > (int)G.h) d = G.h - dy;
        if (a < c && b < d) gcopy(G.target, a + dx, b + dy, G.scratch, a, b, c - a, d - b);
    }
    static int nm;
    if (nm++ < 8) dwsay("gpu: moved %u rects of %d,%d %dx%d by %d,%d\n", n, x0, y0, x1 - x0, y1 - y0, dx, dy);
    return !G.failed;
}

/* For the blit engine too: what is on the screen, into the framebuffer, for CoreGraphics to read
 * there. Returns 0 when it is there already, since the GPU is not what draws the display. */
int aokReadDisplay(uint8_t *to, uint32_t rb, uint32_t size)
{
    if (!G.target || G.failed || owndraw() != 2) return 0;
    if (rb < G.w * 4 || (uint64_t)rb * G.h > size || !gsubmit(1)) return 0;
    VGPU3DTransfer t = { G.target, 1, 0, 0, 0, 0, G.w, G.h, 1, 0, G.w * 4, 0 };
    kern_return_t r = IOConnectMethodScalarIStructureI(gx, kVGPU3DTransfer, 0, sizeof t, &t);
    if (!r) for (uint32_t y = 0; y < G.h; y++) memcpy(to + y * rb, G.backing + y * G.w, G.w * 4);
    static int nr;
    if (r || nr++ < 8) dwsay("gpu: display read back: %x\n", r);
    return !r;
}

/* A drawable was attached: the framebuffer at fb, the update's bounds in cur. */
static void gpuAttach(const uint8_t *fb, uint32_t fbrb)
{
    if (G.failed) return;
    if (!gx && !gpuOpen()) { G.failed = 1; return; }
    if (!gpuTarget(fb, fbrb)) { dwsay("gpu: no target\n"); G.failed = 1; return; }
    if (gn > G_DWORDS / 2) gsubmit(0);
}

/* A window whose program draws on the GPU (aokapp.h): the kext knows which resource has the picture
 * that belongs into the memory at an address, and a note at the buffer's start says it still
 * does (anything else written there takes the note away). The WindowServer makes a window of
 * tiles, so it asks once a frame and buffer. */
enum { NOTE0 = 0x414f4b67, NOTE1 = 0x70752e31, G_BORROWS = 16 };
static struct { uint32_t id, used; } gborrows[G_BORROWS];       /* used: the last frame */
static struct { uint32_t id, base, end, row, size, frame; } gfound;
static void greturn(int i)
{
    if (!gborrows[i].id) return;
    gsubmit(0);                                 /* copies from it may be waiting */
    IOConnectMethodScalarIScalarO(gx, kVGPU3DReturn, 1, 0, gborrows[i].id);
    gborrows[i].id = 0;
}
static int gfind(uint32_t at)
{
    if (at >> 28 != 0xb) return 0;              /* CoreGraphics' shared memory */
    if (gfound.frame == G.frames + 1 && at >= gfound.base && at < gfound.end) return gfound.id != 0;
    uint32_t id, base, row, size, note[4]; vm_size_t n = 0;
    if (IOConnectMethodScalarIScalarO(gx, kVGPU3DFind, 1, 4, at, &id, &base, &row, &size)) return 0;
    /* by way of the kernel, since the buffer may be gone */
    if (vm_read_overwrite(mach_task_self(), base, sizeof note, (vm_address_t)note, &n) || note[0] != NOTE0 || note[1] != NOTE1 || note[2] != id || note[3] != ~id) return 0;
    int i, old = 0;
    for (i = 0; i < G_BORROWS && gborrows[i].id != id; i++) if (!gborrows[i].id || (gborrows[old].id && gborrows[i].used < gborrows[old].used)) old = i;
    if (i == G_BORROWS) {
        greturn(i = old);
        if (IOConnectMethodScalarIScalarO(gx, kVGPU3DBorrow, 1, 0, id)) return 0;
        gborrows[i].id = id;
        static int nb;
        if (nb++ < 20) dwsay("gpu: a window from resource %u, %ux%u at %x\n", id, size >> 16, size & 0xffff, base);
    }
    gborrows[i].used = G.frames;
    gfound.id = id; gfound.base = base; gfound.end = base + row * 4 * (size & 0xffff); gfound.row = row; gfound.size = size; gfound.frame = G.frames + 1;
    return 1;
}
/* t's new pixels from a program's picture; 0 = they are in memory as usual */
static int gborrow(struct otex *t)
{
    if (!t->src || (int)t->rowlen < 0 || !gfind((uint32_t)t->src)) return 0;
    uint32_t off = ((uint32_t)t->src - gfound.base) / 4, x = off % gfound.row, y = off / gfound.row, w = gfound.size >> 16, h = gfound.size & 0xffff;
    if ((t->rowlen ? t->rowlen : t->w) != gfound.row && t->h > 1) return 0;
    w = x < w ? w - x : 0; h = y < h ? h - y : 0;
    if (w > t->w) w = t->w;
    if (h > t->h) h = t->h;
    if (w && h) gcopy(t->gres, 0, 0, gfound.id, x, y, w, h);
    G.borrows++;
    return 1;
}

static uint32_t gfactor(uint32_t f)
{
    switch (f) { case 0: return 0x11; case 1: return 1; case 0x300: return 2; case 0x301: return 0x12;
                 case 0x302: return 3; case 0x303: return 0x13; case 0x304: return 4; case 0x305: return 0x14;
                 case 0x306: return 5; case 0x307: return 0x15; }
    return 0;
}
static int gsetBlend(uint32_t sf, uint32_t df)
{
    int i;
    for (i = 0; i < 16 && gblend[i].h; i++) if (gblend[i].sf == sf && gblend[i].df == df) break;
    if (i == 16) return 0;
    if (!gblend[i].h) {
        uint32_t s = gfactor(sf), d = gfactor(df);
        if (!s || !d) return 0;
        gblend[i].sf = sf; gblend[i].df = df; gblend[i].h = ghandle++;
        gh(V_CREATE, VO_BLEND, 11); gp(gblend[i].h); gp(0); gp(0);
        /* colour only: the screen's alpha stays 1 */
        gp((sf == 1 && df == 0 ? 0 : 1) | s << 4 | d << 9 | s << 17 | d << 22 | 7 << 27);
        for (int k = 1; k < 8; k++) gp(0);
    }
    if (G.blend != gblend[i].h) gbind(VO_BLEND, G.blend = gblend[i].h);
    return 1;
}
static uint32_t gwrap(uint32_t w) { return w == 0x2901 ? 0 : w == 0x812d ? 3 : w == 0x8370 ? 4 : 2; }
static int gsetSampler(const struct otex *t, int unit)
{
    uint32_t mn = U16(t->obj + O_MIN), mg = U16(t->obj + O_MAG);
    uint32_t ln = mn == 0x2601 || mn == 0x2701 || mn == 0x2703, lg = mg == 0x2601;
    uint32_t key = gwrap(U16(t->obj + O_WRAPS)) | gwrap(U16(t->obj + O_WRAPT)) << 3 | 2 << 6 | ln << 9 | 2 << 11 | lg << 13;
    int i;
    for (i = 0; i < 16 && gsamp[i].h; i++) if (gsamp[i].key == key) break;
    if (i == 16) return 0;
    if (!gsamp[i].h) {
        gsamp[i].key = key; gsamp[i].h = ghandle++;
        gh(V_CREATE, VO_SAMPLER, 9); gp(gsamp[i].h); gp(key); for (int k = 0; k < 7; k++) gp(0);
    }
    if (G.sampler[unit] != gsamp[i].h) { gh(V_SAMPLERS, 0, 3); gp(1); gp(unit); gp(G.sampler[unit] = gsamp[i].h); }
    return 1;
}
static void gpuForget(struct otex *t)
{
    if (!t->gres || G.failed) { t->gres = 0; return; }
    for (int u = 0; u < 2; u++) if (G.view[u] == t->gview) G.view[u] = 0;
    groom(2);
    gh(V_DESTROY, VO_VIEW, 1); gp(t->gview);
    gsubmit(0);
    gdestroy(t->gres);
    t->gres = 0;
}
/* t's pixels in a host texture, uploaded if the client changed them */
static int gsetTexture(struct otex *t, int unit)
{
    int byte = isByte(t), bpp = byte ? 1 : 4, rgba = t->fmt == 0x1908;        /* bytes R, G, B, A: only from applications */
    uint32_t fmt = byte ? VF_R8 : rgba ? 67 : VF_ARGB;
    uint32_t rb = t->w * bpp, bytes = (rb * t->h + 15) & ~15u, rl = (t->rowlen ? t->rowlen : t->w) * bpp;
    if (bytes > G_STAGE) return 0;
    int opaque = !byte && (t->ifmt == 0x1907 || (t->ifmt >= 0x804f && t->ifmt <= 0x8054));
    uint32_t kind = t->w | t->h << 13 | byte << 26 | (opaque || isIntensity(t)) << 27 | rgba << 28;
    if (t->gres && t->gkind != kind) gpuForget(t);
    if (!t->gres) {
        t->gres = gcreate(2, fmt, 1 << 3, t->w, t->h, 0, 0);
        if (!t->gres) return 0;
        t->gkind = kind; t->gview = ghandle++; t->dirty = 1;
        groom(8);
        gh(V_CREATE, VO_VIEW, 6); gp(t->gview); gp(t->gres); gp(fmt | 2 << 24); gp(0); gp(0);
        gp(0 | 1 << 3 | 2 << 6 | 3 << 9);
    }
    if (t->dirty && fmt == VF_ARGB && gborrow(t)) t->dirty = 0;
    if (t->dirty) {
        if (G.stageoff + bytes > G_STAGE) gsubmit(0);
        groom(16);
        uint8_t *d = G.stagep + G.stageoff; const uint8_t *s = (const uint8_t *)t->src;
        if (rl == rb) memcpy(d, s, rb * t->h);
        else for (uint32_t y = 0; y < t->h; y++) memcpy(d + y * rb, s + y * rl, rb);
        gh(V_COPYXFER, 0, 14); gp(t->gres); gp(0); gp(0); gp(rb); gp(0);
        gp(0); gp(0); gp(0); gp(t->w); gp(t->h); gp(1); gp(G.stage); gp(G.stageoff); gp(1);
        G.stageoff += bytes; G.uploads++; G.upbytes += bytes;
        t->dirty = 0;
    }
    if (G.view[unit] != t->gview) { groom(4); gh(V_VIEWS, 0, 3); gp(1); gp(unit); gp(G.view[unit] = t->gview); }
    return 1;
}
static inline void gvertex(const float *v, float su, float sv, float alpha)
{
    const struct otex *m = own.mask;
    gpf((cur.x + v[0]) / (G.w * 0.5f) - 1); gpf((cur.y + cur.h - v[1]) / (G.h * 0.5f) - 1); gpf(0); gpf(1);
    gpf(v[12] * own.k[0]); gpf(v[13] * own.k[1]); gpf(v[14] * own.k[2]); gpf(alpha < 0 ? v[15] * own.k[3] : alpha);
    float q = v[V_TEX + 3] == 0 ? 1 : v[V_TEX + 3];
    gpf(v[V_TEX] * su); gpf(v[V_TEX + 1] * sv); gpf(0); gpf(q);
    if (!m) { gp(0); gp(0); gp(0); gp(0); return; }
    gpf(own.mnorm ? v[V_TEX + 4] : v[V_TEX + 4] / m->w); gpf(own.mnorm ? v[V_TEX + 5] : v[V_TEX + 5] / m->h); gpf(0); gpf(v[V_TEX + 7] == 0 ? 1 : v[V_TEX + 7]);
}
/* count vertices: quads V_STRIDE bytes apart at verts, or a polygon of vertex pointers. 1 = done */
static int gpuRender(uint32_t verts, uint32_t count, int ptrs, struct otex *t, uint32_t env, uint32_t sf, uint32_t df, int norm)
{
    if (G.failed || !G.target) return 0;
#define GV(i) (ptrs ? ((const float *const *)verts)[i] : (const float *)(verts + (i) * V_STRIDE))
    uint32_t step = ptrs ? count : 32;          /* so many vertices to a draw */
    if (count > 128 && ptrs) return 0;
    struct otex *m = own.mask;
    /* the kind of shader first: making one takes room */
    if (t && !gsetTexture(t, 0)) return 0;
    if (m && !gsetTexture(m, 1)) return 0;
    uint32_t chan = !t ? 0 : own.solid ? 2 : t->gkind >> 26;    /* gsetTexture: 1 = alpha, 2 = no alpha, 3 = intensity */
    uint32_t kind = own.flat ? (chan & 1 ? 2 : 7) : chan == 1 ? 2 : chan == 3 ? 5 + (env == 0x1e01) : (chan == 2) + (env == 0x1e01 ? 3 : 0);
    uint32_t fs = !t || (own.flat && chan == 2 && !m) ? H_FS_COLOUR : gfragment(kind | (m ? 8 : 0));
    if (m && own.flat && chan == 2) return 0;
    groom(128);                                 /* all the state below */
    if (!gsetBlend(sf, df) || (t && !gsetSampler(t, 0)) || (m && !gsetSampler(m, 1))) return 0;
    if (G.fs != fs) { gh(V_BINDSHADER, 0, 2); gp(G.fs = fs); gp(1); }
    uint32_t sx = cur.x + own.x0, sy = cur.y + own.y0, sw = own.x1 - own.x0, sh = own.y1 - own.y0;
    if (G.sx != sx || G.sy != sy || G.sw != sw || G.sh != sh) {
        G.sx = sx; G.sy = sy; G.sw = sw; G.sh = sh;
        gh(V_SCISSOR, 0, 3); gp(0); gp(sx | sy << 16); gp((sx + sw) | (sy + sh) << 16);
    }
    float su = t && !norm ? 1.f / t->w : 1, sv = t && !norm ? 1.f / t->h : 1, alpha = t && env == 0x1e01 && t->fmt == 0x1906 ? 1 : -1;
    for (uint32_t at = 0; at < count; at += step) {
        uint32_t c = count - at < step ? count - at : step, nv = ptrs ? (c < 3 ? 0 : (c - 2) * 3) : c / 4 * 6;
        if (!nv) break;
        if (G.vboff + nv * V_BYTES > G_VB) { gsubmit(1); G.vboff = 0; }
        groom(12 + nv * (V_BYTES / 4) + 13);
        gh(V_INLINE, 0, 11 + nv * (V_BYTES / 4)); gp(G.vb); gp(0); gp(0); gp(0); gp(0); gp(G.vboff); gp(0); gp(0); gp(nv * V_BYTES); gp(1); gp(1);
        if (ptrs) for (uint32_t i = 1; i + 1 < c; i++) { gvertex(GV(0), su, sv, alpha); gvertex(GV(i), su, sv, alpha); gvertex(GV(i + 1), su, sv, alpha); }
        else for (uint32_t q = at; q + 3 < at + c; q += 4) {
            gvertex(GV(q), su, sv, alpha); gvertex(GV(q + 1), su, sv, alpha); gvertex(GV(q + 2), su, sv, alpha);
            gvertex(GV(q), su, sv, alpha); gvertex(GV(q + 2), su, sv, alpha); gvertex(GV(q + 3), su, sv, alpha);
        }
        gh(V_DRAW, 0, 12); gp(G.vboff / V_BYTES); gp(nv); gp(4); gp(0); gp(1); gp(0); gp(0); gp(0); gp(0); gp(0); gp(0xffffffff); gp(0);
        G.vboff += nv * V_BYTES;
    }
    G.draws++;
    return 1;
}
/* The compositor finished a frame. Test switch: while /tmp/aokgld-grab
 * exists, every frame's pixels go to /tmp/aokgld-grab.raw (width, height, then rows of native ARGB). */
static void gpuFrame(void)
{
    if (G.failed || !G.target) return;
    if (!gsubmit(0)) return;
    G.frames++;
    if (!(G.frames & 63)) for (int i = 0; i < G_BORROWS; i++) if (gborrows[i].id && G.frames - gborrows[i].used > 64) greturn(i);
    IOConnectMethodScalarIScalarO(gx, kVGPU3DPresent, 1, 0, G.target);
    static time_t last; static int grab; time_t now = time(0);
    if (now != last) { last = now; grab = access("/tmp/aokgld-grab", 0) == 0; }
    if (grab) {
        VGPU3DTransfer t = { G.target, 1, 0, 0, 0, 0, G.w, G.h, 1, 0, G.w * 4, 0 };
        IOConnectMethodScalarIStructureI(gx, kVGPU3DTransfer, 0, sizeof t, &t);
        FILE *f = fopen("/tmp/aokgld-grab.tmp", "w");
        if (f) { fwrite(&G.w, 4, 2, f); fwrite(G.backing, 4, G.w * G.h, f); fclose(f); rename("/tmp/aokgld-grab.tmp", "/tmp/aokgld-grab.raw"); }
    }
}
