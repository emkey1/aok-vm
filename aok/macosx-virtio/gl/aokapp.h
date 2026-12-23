/*
 * aokapp.h -- an application's own OpenGL on the host's GPU (stage 5; 10.5.8 only).
 *
 * Off unless /tmp/aokgld-appgpu exists when the program starts. GLEngine does the geometry on the
 * CPU (transform, light, clip, cull, polygon modes) and calls the renderer with finished vertices;
 * those are drawn here, with depth and stencil, into a render target of the context's own. When the
 * program swaps or reads pixels, the picture is copied back into Float's colour buffer (the
 * window's backing store), and Float presents it. A program has one virgl context for all its GL
 * contexts, so one lock.
 *
 * GLEngine's state is taken at gldUpdateDispatch, as Float does: primitives from before a change can
 * still arrive after GLEngine has changed its own copy. Textures are uploaded there too.
 *
 * What is not done here Float draws. Without depth and stencil the picture goes to Float for that
 * and comes back after it. With them Float keeps the context for good, since its depth buffer has
 * nothing of what was drawn here: that one frame may be wrong.
 */
#ifndef AOK_TIGER
enum { V_CLEAR = 7, V_CONSTANTS = 12, V_STENCILREF = 13, V_BLENDCOLOUR = 14, VF_Z24S8 = 20, VF_RGBA8 = 67 };
enum { A_CLEAR = 1, A_POINTS = 6, A_LINES = 7, A_LINESTRIP = 8, A_LINELOOP = 9, A_POLY = 10, A_TRIS = 11, A_FAN = 12, A_STRIP = 13, A_QUADSTRIP = 15,
       A_POINTSPTR = 20, A_LINESPTR = 21 };                     /* procedures, beside P_QUADS and P_POLY */
enum { S_DEPTHON = 0x2eb4, S_DEPTHFUNC = 0x2eb0, S_DEPTHMASK = 0x2f44, S_CLEARDEPTH = 0x2e6c, S_CLEARCOLOUR = 0x2e84, S_CLEARSTENCIL = 0x2e98,
       S_COLOURMASK = 0x2f40, S_BLENDCOLOUR = 0x2e50, S_BLENDEQ = 0x2e60, S_LOGICON = 0x2f1f,
       S_FOG = 0x2ef6, S_FOGCOLOUR = 0x2ecc,
       S_OFFSET = 0x3291, S_OFFSETLINE = 0x3290, S_OFFSETPOINT = 0x328f, S_OFFSETFACTOR = 0x327c, S_OFFSETUNITS = 0x3280,
       S_STENCIL = 0x32dc, S_STENCILFRONT = 0x32ac, S_STENCILBACK = 0x32cc, S_STENCILMASK = 0x2f24,   /* front, back: mask, reference, function, three operations */
       S_SHADE = 0x32a8, S_POLYMODE = 0x3284, S_FRONTFACE = 0x3288, S_POLYSTIPPLE = 0x328c, S_POLYSMOOTH = 0x328d, S_SECONDARY = 0x2ef7,
       S_LINEWIDTH = 0x2f0c, S_STIPPLEFACTOR = 0x2f10, S_STIPPLE = 0x2f14, S_STIPPLEON = 0x2f18, S_LINESMOOTH = 0x2f19,
       S_POINTSIZE = 0x31cc, S_POINTSMOOTH = 0x31ec, L_NEXT = 0x1c, R_LEVELS = 0x18, R_LEVEL = 0x60, R_DATA = 0x48,
       C_FBO = 0x1bc, C_WIDTH = 0x23c, C_HEIGHT = 0x240, C_ROW = 0x244, C_BITS = 0x208, C_FLIP = 0x22a, C_SAMPLES = 0x22c, C_SCALE = 0x234, C_BUFFER = 0x294, C_DOUBLE = 0x2b0 };
enum { V_SECOND = 24, V_FOG = 29, V_EDGE = 31, /* float indices in a vertex: the fog factor, a byte that says an edge starts here */
       A_BYTES = 80, A_BATCH = 768,                             /* our vertex: position, colour, two texture coordinates, secondary colour and fog */
       A_VS = H_FIRST, A_VE, A_HANDLES };
enum { S_FROM = 0x2e00, S_TO = 0x36c0 };                        /* the part of the state that is kept */

static struct actx {
    uint32_t ctx, w, h, target, depth, surface, zsurface, *backing;
    uint32_t **slot, *to, row, bits, up;                        /* Float's colour buffer */
    float scale;                                                /* anti-aliased formats: a buffer so many times as wide and high */
    int off, dirty, stale, fbo, program, taken;
    struct { struct otex *t; uint32_t cls, env, rect, mip; float su, sv; } u[2];
    const char *cannot; uint32_t cannotv;                       /* a texture problem, found at the update */
    uint32_t front, shown;                                      /* the picture the WindowServer takes; it is there and not in Float's buffer */
    uint32_t frames, draws, softs, resolves, shares;
    uint8_t st[S_TO - S_FROM];
} actxs[16];
static struct actx *abound;                                     /* whose target is bound */
static int aoff;                                                /* no virgl, or it failed */
static pthread_mutex_t alock = PTHREAD_MUTEX_INITIALIZER;

static int appOn(void)
{
    static int on = -1;
    if (on < 0) on = !inWindowServer() && access("/tmp/aokgld-appgpu", 0) == 0;
    return on && !aoff;
}
static int shareOff(void) { static int off = -1; if (off < 0) off = access("/tmp/aokgld-noshare", 0) == 0; return off; }      /* test switch */
static struct actx *appCtx(uint32_t ctx)
{
    struct actx *f = 0;
    for (int i = 0; i < 16; i++) { if (actxs[i].ctx == ctx) return &actxs[i]; if (!f && !actxs[i].ctx) f = &actxs[i]; }
    if (f) { memset(f, 0, sizeof *f); f->ctx = ctx; }
    return f;
}

/* Host state objects by key, made when first used; the oldest goes when a kind's places run out. */
enum { AO_BLEND, AO_RS, AO_DSA, AO_SAMPLER, AO_FS, AO_KINDS, AO_PLACES = 48 };
static const uint8_t aovirgl[AO_KINDS] = { VO_BLEND, VO_RS, VO_DSA, VO_SAMPLER, VO_SHADER };
static struct { uint32_t key[4], h; } aobj[AO_KINDS][AO_PLACES];
static uint32_t aonext[AO_KINDS], aobound[AO_KINDS], asamp[2], aview[2], ascissor[2], aref = ~0u;
static float aconst[16], ablend[4];
static uint32_t apipefactor(uint32_t f) { switch (f) { case 0x308: return 6; case 0x8001: return 7; case 0x8002: return 0x17; case 0x8003: return 8; case 0x8004: return 0x18; } return gfactor(f); }
static uint32_t apipeeq(uint32_t e) { return e == 0x800a ? 1 : e == 0x800b ? 2 : e == 0x8007 ? 3 : e == 0x8008 ? 4 : 0; }
static uint32_t apipestencil(uint32_t o) { switch (o) { case 0: return 1; case 0x1e01: return 2; case 0x1e02: return 3; case 0x1e03: return 4; case 0x8507: return 5; case 0x8508: return 6; case 0x150a: return 7; } return 0; }

/* Fragment shader. Key word 0, a byte for each unit: 1 on, 2 has colour, 4 has alpha, 8 intensity,
 * environment << 4 (0 modulate, 1 replace, 2 blend, 3 add, 4 decal); word 1: 1 fog, 2 secondary colour.
 * CONST[0] is the fog colour, 1 and 2 the units' environment colours. */
static void appFragment(uint32_t h, const uint32_t *k)
{
    char b[2400]; int n, l = 0;
#define P(...) (n += snprintf(b + n, sizeof b - n, __VA_ARGS__))
#define L(...) (P("  %d: ", l++), P(__VA_ARGS__), P("\n"))
    n = snprintf(b, sizeof b, "FRAG\nPROPERTY FS_COLOR0_WRITES_ALL_CBUFS 1\nDCL IN[0], COLOR, PERSPECTIVE\nDCL IN[1], GENERIC[0], PERSPECTIVE\n"
                 "DCL IN[2], GENERIC[1], PERSPECTIVE\nDCL IN[3], GENERIC[2], PERSPECTIVE\nDCL OUT[0], COLOR\n");
    for (int u = 0; u < 2; u++) if (k[0] >> 8 * u & 1) P("DCL SAMP[%d]\nDCL SVIEW[%d], 2D, FLOAT\n", u, u);
    P("DCL CONST[0..2]\nDCL TEMP[0..1]\n");
    L("MOV TEMP[0], IN[0]");
    for (int u = 0; u < 2; u++) {
        uint32_t e = k[0] >> 8 * u & 255, c = e & 2, a = e & 4;
        if (!(e & 1)) continue;
        L("TXP TEMP[1], IN[%d], SAMP[%d], 2D", u + 1, u);
        switch (e >> 4) {
        case 0: if (c) L("MUL TEMP[0].xyz, TEMP[0], TEMP[1]"); if (a) L("MUL TEMP[0].w, TEMP[0], TEMP[1]"); break;
        case 1: if (c) L("MOV TEMP[0].xyz, TEMP[1]"); if (a) L("MOV TEMP[0].w, TEMP[1]"); break;
        case 2: if (c) L("LRP TEMP[0].xyz, TEMP[1], CONST[%d], TEMP[0]", u + 1);
                if (e & 8) L("LRP TEMP[0].w, TEMP[1], CONST[%d], TEMP[0]", u + 1); else if (a) L("MUL TEMP[0].w, TEMP[0], TEMP[1]"); break;
        case 3: if (c) L("ADD_SAT TEMP[0].xyz, TEMP[0], TEMP[1]");
                if (e & 8) L("ADD_SAT TEMP[0].w, TEMP[0], TEMP[1]"); else if (a) L("MUL TEMP[0].w, TEMP[0], TEMP[1]"); break;
        case 4: if (c && a) L("LRP TEMP[0].xyz, TEMP[1].wwww, TEMP[1], TEMP[0]"); else if (c) L("MOV TEMP[0].xyz, TEMP[1]"); break;
        }
    }
    if (k[1] & 2) L("ADD_SAT TEMP[0].xyz, TEMP[0], IN[3]");
    if (k[1] & 1) { L("MOV_SAT TEMP[1].x, IN[3].wwww"); L("LRP TEMP[0].xyz, TEMP[1].xxxx, TEMP[0], CONST[0]"); }
    L("MOV OUT[0], TEMP[0]"); L("END");
#undef L
#undef P
    gshader(h, 1, b);
}
static uint32_t appObject(int kind, uint32_t k0, uint32_t k1, uint32_t k2, uint32_t k3)
{
    uint32_t key[4] = { k0, k1, k2, k3 }, i;
    for (i = 0; i < AO_PLACES && aobj[kind][i].h; i++) if (!memcmp(aobj[kind][i].key, key, sizeof key)) return aobj[kind][i].h;
    if (i == AO_PLACES) {
        i = aonext[kind]++ % AO_PLACES;
        if (aobound[kind] == aobj[kind][i].h) aobound[kind] = 0;
        for (int u = 0; u < 2 && kind == AO_SAMPLER; u++) if (asamp[u] == aobj[kind][i].h) asamp[u] = 0;
        groom(2); gh(V_DESTROY, aovirgl[kind], 1); gp(aobj[kind][i].h);
    }
    uint32_t h = aobj[kind][i].h = ghandle++;
    memcpy(aobj[kind][i].key, key, sizeof key);
    groom(16);
    union { uint32_t u; float f; } a = { k1 }, b = { k2 };
    switch (kind) {
    case AO_BLEND: gh(V_CREATE, VO_BLEND, 11); gp(h); gp(0); gp(0); gp(k0); for (int j = 1; j < 8; j++) gp(0); break;
    case AO_RS:    /* key: offset on, factor, units */
        gh(V_CREATE, VO_RS, 9); gp(h); gp(1 << 1 | 1 << 14 | 1 << 29 | k0 << 20); gpf(1); gp(0); gp(0); gpf(1); gpf(b.f); gpf(a.f); gpf(0); break;
    case AO_DSA:   gh(V_CREATE, VO_DSA, 5); gp(h); gp(k0); gp(k1); gp(0); gp(k2); break;
    case AO_SAMPLER: gh(V_CREATE, VO_SAMPLER, 9); gp(h); gp(k0); gpf(0); gpf(0); gpf(k1); for (int j = 0; j < 4; j++) gp(0); break;
    case AO_FS:    appFragment(h, key); break;
    }
    return h;
}
static void appBind(int kind, uint32_t h)
{
    if (aobound[kind] == h) return;
    aobound[kind] = h; groom(4);
    if (kind == AO_FS) { gh(V_BINDSHADER, 0, 2); gp(h); gp(1); } else gbind(aovirgl[kind], h);
}
static int appOpen(void)
{
    if (gx) return 1;
    if (!gpuOpen()) { aoff = 1; return 0; }
    ghandle = A_HANDLES;
    gshader(A_VS, 0, "VERT\nDCL IN[0]\nDCL IN[1]\nDCL IN[2]\nDCL IN[3]\nDCL IN[4]\nDCL OUT[0], POSITION\nDCL OUT[1], COLOR\nDCL OUT[2], GENERIC[0]\nDCL OUT[3], GENERIC[1]\nDCL OUT[4], GENERIC[2]\n"
            "  0: MOV OUT[0], IN[0]\n  1: MOV OUT[1], IN[1]\n  2: MOV OUT[2], IN[2]\n  3: MOV OUT[3], IN[3]\n  4: MOV OUT[4], IN[4]\n  5: END\n");
    gh(V_CREATE, VO_VE, 21); gp(A_VE);
    for (int i = 0; i < 5; i++) { gp(i * 16); gp(0); gp(0); gp(VF_RGBA32F); }
    gbind(VO_VE, A_VE);
    gh(V_BINDSHADER, 0, 2); gp(A_VS); gp(0);
    gh(V_VERTEXBUFS, 0, 3); gp(A_BYTES); gp(0); gp(G.vb);
    return 1;
}

/* Between Float's buffer and the target's guest memory, whose first row is the top. */
static void appCopy(struct actx *a, int back)
{
    for (uint32_t y = 0; y < a->h; y++) {
        uint32_t *s = a->backing + y * a->w, r = (a->up ? y : a->h - 1 - y) * a->row;
        if (a->bits == 128) {
            float *f = (float *)a->to + r * 4;
            for (uint32_t x = 0; x < a->w; x++, f += 4) {
                if (back) { uint32_t p = s[x]; f[0] = (p >> 16 & 255) / 255.f; f[1] = (p >> 8 & 255) / 255.f; f[2] = (p & 255) / 255.f; f[3] = (p >> 24) / 255.f; continue; }
                uint32_t p = 0;
                for (int i = 0; i < 4; i++) { float v = f[(i + 3) & 3]; p = p << 8 | (v <= 0 ? 0 : v >= 1 ? 255 : (uint32_t)(v * 255 + .5f)); }
                s[x] = p;
            }
        } else if (back) memcpy(a->to + r, s, a->w * 4); else memcpy(s, a->to + r, a->w * 4);
    }
}
/* What is drawn so far goes to where Float would have drawn it. */
static void appResolve(struct actx *a)
{
    if (!a->dirty && !a->shown) return;
    if (a->shown) IOConnectMethodScalarIScalarO(gx, kVGPU3DShare, 3, 0, a->front, 0, 0);
    a->dirty = a->shown = 0; a->resolves++;
    if (!a->to) return;
    if (!gsubmit(0)) { aoff = 1; return; }
    VGPU3DTransfer t = { a->target, 1, 0, 0, 0, 0, a->w, a->h, 1, 0, a->w * 4, 0 };
    kern_return_t r = IOConnectMethodScalarIStructureI(gx, kVGPU3DTransfer, 0, sizeof t, &t);
    if (r) { dwsay("app: resolve %x\n", r); a->off = 1; return; }
    appCopy(a, 1);
}
/* The picture is finished and the WindowServer will take it. A window's buffer is shared memory it makes
 * a texture of; instead of the pixels it gets a note there (gnote) and takes them on the GPU, from a
 * copy, since the program goes on drawing. Otherwise, and when the WindowServer does not
 * draw on the GPU, the pixels go there. */
static void appShow(struct actx *a)
{
    if (!a->dirty) return;
    if (a->up && a->bits == 32 && a->scale == 1 && a->w >= 4 && (uint32_t)a->to >> 28 == 0xb && !((const uint8_t *)a->ctx)[C_DOUBLE] && !shareOff()) {
        if (!a->front) a->front = gcreate(2, VF_ARGB, 1 << 1 | 1 << 3, a->w, a->h, 0, 0);
        if (a->front && !IOConnectMethodScalarIScalarO(gx, kVGPU3DShare, 3, 0, a->front, (uint32_t)a->to, a->row)) {
            gcopy(a->front, 0, 0, a->target, 0, 0, a->w, a->h);
            if (!gsubmit(1)) { aoff = 1; return; }
            a->to[0] = NOTE0; a->to[1] = NOTE1; a->to[2] = a->front; a->to[3] = ~a->front;
            a->dirty = 0; a->shown = 1; a->shares++;
            return;
        }
    }
    appResolve(a);
}
static void appFree(struct actx *a)
{
    if (!a->target) return;
    groom(8);
    if (abound == a) { gh(V_FRAMEBUFFER, 0, 2); gp(0); gp(0); abound = 0; }
    gh(V_DESTROY, VO_SURFACE, 1); gp(a->surface); gh(V_DESTROY, VO_SURFACE, 1); gp(a->zsurface); gsubmit(1);
    IOConnectUnmapMemory(gx, a->target, mach_task_self(), (vm_address_t)a->backing);
    gdestroy(a->target); gdestroy(a->depth); gdestroy(a->front);
    a->target = a->depth = a->front = 0; a->dirty = a->shown = 0;
}
static int appStop(struct actx *a, const char *why, uint32_t v)
{
    dwsay("app: not done: %s %x; Apple's renderer from here (frames %u, draws %u)\n", why, v, a->frames, a->draws);
    appResolve(a); appFree(a); a->off = 1;
    return 0;
}
/* The target, bound, with what Float has drawn since; whole: the caller fills all of it. */
static int appTarget(struct actx *a, int whole)
{
    if (!a->w || !a->h || !a->to) return 0;
    if (!appOpen()) return 0;
    if (a->w > 4096 || a->h > 4096) return appStop(a, "size", a->w << 16 | a->h);
    if (a->bits != 32 && a->bits != 128) return appStop(a, "colour bits", a->bits);
    if (!a->target) {
        a->target = gcreate(2, VF_ARGB, 1 << 1 | 1 << 3, a->w, a->h, a->w * a->h * 4, (void **)&a->backing);
        a->depth = gcreate(2, VF_Z24S8, 1 << 0, a->w, a->h, 0, 0);
        if (!a->target || !a->depth) { gdestroy(a->target); gdestroy(a->depth); a->target = 0; return appStop(a, "no target", 0); }
        a->surface = ghandle++; a->zsurface = ghandle++; a->stale = 1;
        groom(12);
        gh(V_CREATE, VO_SURFACE, 5); gp(a->surface); gp(a->target); gp(VF_ARGB); gp(0); gp(0);
        gh(V_CREATE, VO_SURFACE, 5); gp(a->zsurface); gp(a->depth); gp(VF_Z24S8); gp(0); gp(0);
        dwsay("app: context %x: target %ux%u, %u bits\n", a->ctx, a->w, a->h, a->bits);
    }
    if (abound != a) {
        abound = a; ascissor[1] = 0; groom(12);
        gh(V_FRAMEBUFFER, 0, 3); gp(1); gp(a->zsurface); gp(a->surface);
        gh(V_VIEWPORT, 0, 7); gp(0); gpf(a->w / 2.f); gpf(a->h / 2.f); gpf(0.5f); gpf(a->w / 2.f); gpf(a->h / 2.f); gpf(0.5f);
    }
    if (a->stale) {
        a->stale = 0;
        if (!whole) {
            appCopy(a, 0);
            if (!gsubmit(0)) { aoff = 1; return 0; }
            VGPU3DTransfer t = { a->target, 0, 0, 0, 0, 0, a->w, a->h, 1, 0, a->w * 4, 0 };
            IOConnectMethodScalarIStructureI(gx, kVGPU3DTransfer, 0, sizeof t, &t);
        }
    }
    return 1;
}

/* Textures. The base format decides what of a texel counts: bits as in the shader's key. */
static uint32_t appClass(uint32_t f)
{
    if (f == 1 || f == 0x1909 || (f >= 0x803f && f <= 0x8042)) return 2;                       /* luminance */
    if (f == 2 || f == 0x190a || (f >= 0x8043 && f <= 0x8048)) return 6;
    if (f == 3 || f == 0x1907 || f == 0x2a10 || (f >= 0x804f && f <= 0x8054)) return 2;        /* RGB */
    if (f == 4 || f == 0x1908 || (f >= 0x8055 && f <= 0x805b)) return 6;
    if (f == 0x1906 || (f >= 0x803b && f <= 0x803e)) return 4;
    if (f >= 0x8049 && f <= 0x804d) return 14;
    return 0;
}
/* the bytes of a texel in memory, 0 if appTexels cannot read it */
static uint32_t appBytes(uint32_t f, uint32_t t)
{
    uint32_t n = f == 0x1906 || f == 0x1909 || f == 0x1903 ? 1 : f == 0x190a ? 2 : f == 0x1907 || f == 0x80e0 ? 3 : f == 0x1908 || f == 0x80e1 || f == 0x8000 ? 4 : 0;
    if (t == 0x1401) return n;
    if (t == 0x8363 || t == 0x8364) return n == 3 ? 2 : 0;
    if (t == 0x8033 || t == 0x8365 || t == 0x8034 || t == 0x8366) return n == 4 && f != 0x8000 ? 2 : 0;
    if (t == 0x8035 || t == 0x8367) return n == 4 ? 4 : 0;
    return 0;
}
static int appDirect(uint32_t f, uint32_t t) { return (f == 0x80e1 && t == 0x8367) || (f == 0x1908 && t == 0x1401) || (f == 0x1908 && t == 0x8035); }
/* a row of n texels to R, G, B, A bytes */
static void appTexels(uint8_t *d, const uint8_t *s, uint32_t n, uint32_t f, uint32_t t, int intensity)
{
    int bgr = f == 0x80e1 || f == 0x80e0;
    for (; n--; d += 4) {
        uint32_t c[4] = { 0, 0, 0, 255 }, v;                    /* in the order of the format */
        switch (t) {
        case 0x1401:
            if (f == 0x1906) { c[0] = c[1] = c[2] = 0; c[3] = *s++; }
            else if (f == 0x1909 || f == 0x1903) c[0] = c[1] = c[2] = *s++;
            else if (f == 0x190a) { c[0] = c[1] = c[2] = s[0]; c[3] = s[1]; s += 2; }
            else if (f == 0x8000) { c[3] = s[0]; c[2] = s[1]; c[1] = s[2]; c[0] = s[3]; s += 4; }
            else { c[0] = s[0]; c[1] = s[1]; c[2] = s[2]; s += 3; if (f == 0x1908 || f == 0x80e1) c[3] = *s++; }
            break;
        case 0x8035: case 0x8367:
            v = *(const uint32_t *)s; s += 4;
            for (int i = 0; i < 4; i++) c[i] = v >> (t == 0x8035 ? 24 - 8 * i : 8 * i) & 255;
            if (f == 0x8000) { v = c[0]; c[0] = c[3]; c[3] = v; v = c[1]; c[1] = c[2]; c[2] = v; }
            break;
        default:
            v = *(const uint16_t *)s; s += 2;
            if (t == 0x8363 || t == 0x8364) { int rev = t == 0x8364; c[0] = (rev ? v & 31 : v >> 11) * 255 / 31; c[1] = (v >> 5 & 63) * 255 / 63; c[2] = (rev ? v >> 11 : v & 31) * 255 / 31; }
            if (t == 0x8033) for (int i = 0; i < 4; i++) c[i] = (v >> (12 - 4 * i) & 15) * 17;
            if (t == 0x8365) for (int i = 0; i < 4; i++) c[i] = (v >> 4 * i & 15) * 17;
            if (t == 0x8034) { for (int i = 0; i < 3; i++) c[i] = (v >> (11 - 5 * i) & 31) * 255 / 31; c[3] = v & 1 ? 255 : 0; }
            if (t == 0x8366) { for (int i = 0; i < 3; i++) c[i] = (v >> 5 * i & 31) * 255 / 31; c[3] = v >> 15 ? 255 : 0; }
        }
        d[0] = c[bgr ? 2 : 0]; d[1] = c[1]; d[2] = c[bgr ? 0 : 2]; d[3] = intensity ? d[0] : c[3];
    }
}
static void appDrop(struct otex *t)
{
    for (int u = 0; u < 2; u++) if (t->gres && aview[u] == t->gview) aview[u] = 0;
    for (int i = 0; i < 16; i++) for (int u = 0; u < 2; u++) if (actxs[i].u[u].t == t) actxs[i].u[u].t = 0;
    gpuForget(t);
}
/* The texture's levels in a host texture; 0 if it is one we cannot draw. */
static const char *appTexture(struct otex *t, int mip, uint32_t *v)
{
    const uint8_t *o = (const uint8_t *)t->obj, *l = o + O_LEVEL;
    uint32_t w = U16(l + L_W), h = U16(l + L_H), f = U16(l + L_FMT), ty = U16(l + L_TYPE), n = 1;
    if (!h) h = 1;
    *v = f << 16 | ty;
    if (U16(o) & 0x400) return "a surface texture";
    if (t->drawn) { f = 0x80e1; ty = 0x8367; }                  /* Float's own copy counts, native ARGB */
    if (!w || w > 4096 || h > 4096) return "texture size";
    if (!appBytes(f, ty)) return "texture format";
    if (mip) while ((w | h) >> n) n++;
    int direct = appDirect(f, ty);
    uint32_t cls = appClass(U16(o + O_IFMT)), argb = direct && f == 0x80e1, kind = (w | h << 13 | n << 26) ^ argb << 31;
    if (cls == 14 || cls == 4) direct = 0;
    if (t->gres && t->gkind != kind) appDrop(t);
    if (!t->gres) {
        VGPU3DCreate c = { 2, argb ? VF_ARGB : VF_RGBA8, 1 << 3, w, h, 1, 1, n - 1, 0, 0, 0 }; VGPU3DResource r = { 0, 0 }; IOByteCount len = sizeof r;
        if (IOConnectMethodStructureIStructureO(gx, kVGPU3DCreate, sizeof c, &len, &c, &r)) return "no room for a texture";
        t->gres = r.id; t->gkind = kind; t->gview = ghandle++; t->ldirty = ~0u;
        groom(8);
        gh(V_CREATE, VO_VIEW, 6); gp(t->gview); gp(t->gres); gp(c.format | 2 << 24); gp(0); gp((n - 1) << 8);
        gp(0 | 1 << 3 | 2 << 6 | 3 << 9);
    }
    for (uint32_t i = 0; i < n; i++, l += L_NEXT) {
        if (!(t->ldirty >> i & 1)) continue;
        uint32_t lw = w >> i ? w >> i : 1, lh = h >> i ? h >> i : 1, lf = U16(l + L_FMT), lt = U16(l + L_TYPE), b = appBytes(lf, lt), row = U16(l + L_ROW);
        const uint8_t *s = *(const uint8_t *const *)(l + L_DATA);
        *v = i;
        if (t->drawn) {
            const uint32_t *own = (const uint32_t *)(((const uint32_t *)t->rec)[R_LEVELS / 4] + i * R_LEVEL);
            s = (const uint8_t *)own[R_DATA / 4]; row = own[4]; lf = f; lt = ty; b = 4;
            if (!s || own[0] != lw || own[1] != lh) return "a framebuffer's texture";
        }
        if (!s && !i) { t->ldirty &= ~1u; continue; }           /* no pixels given: anything goes */
        if (!s || U16(l + L_W) != lw || (U16(l + L_H) ? U16(l + L_H) : 1) != lh || !b) return "an incomplete texture";
        if (direct && (lf != f || lt != ty)) return "levels of several formats";
        if (!row) row = lw;
        for (uint32_t y = 0; y < lh; ) {
            uint32_t rows = G_STAGE / 2 / (lw * 4);
            if (rows > lh - y) rows = lh - y;
            uint32_t bytes = (rows * lw * 4 + 15) & ~15u;
            if (G.stageoff + bytes > G_STAGE) gsubmit(0);
            groom(16);
            uint8_t *d = G.stagep + G.stageoff;
            for (uint32_t r = 0; r < rows; r++, d += lw * 4) {
                const uint8_t *from = s + (y + r) * row * b;
                if (direct) memcpy(d, from, lw * 4); else appTexels(d, from, lw, lf, lt, cls == 14);
            }
            gh(V_COPYXFER, 0, 14); gp(t->gres); gp(i); gp(0); gp(lw * 4); gp(0);
            gp(0); gp(y); gp(0); gp(lw); gp(rows); gp(1); gp(G.stage); gp(G.stageoff); gp(1);
            G.stageoff += bytes; G.uploads++; G.upbytes += bytes;
            y += rows;
        }
        t->ldirty &= ~(1u << i);
    }
    return 0;
}

/* gldUpdateDispatch: keep the state, look at the buffer and the textures */
static void appUpdate(uint32_t ctx)
{
    const uint32_t *c = (const uint32_t *)ctx; const uint8_t *s = (const uint8_t *)c[C_STATE / 4];
    struct actx *a = appCtx(ctx);
    if (!a || !s || a->off) return;
    memcpy(a->st, s + S_FROM, sizeof a->st); a->taken = 1;
    if (c[C_FBO / 4]) {                                         /* a framebuffer object: Float's, and so is what it draws into */
        const uint32_t *at = (const uint32_t *)((const uint32_t *)c[C_FBO / 4])[1];
        if (!a->fbo) appResolve(a);
        a->fbo = 1;
        for (int i = 0; at && i < 4; i++) { struct otex *t = at[i] ? otexFind(at[i], 0) : 0; if (t) { t->drawn = 1; t->ldirty = ~0u; } }
        return;
    }
    a->fbo = 0;
    uint32_t **slot = (uint32_t **)c[C_BUFFER / 4], *to = slot ? *slot : 0;
    if (a->w != c[C_WIDTH / 4] || a->h != c[C_HEIGHT / 4]) {    /* what was in it is undefined now */
        appFree(a); a->w = c[C_WIDTH / 4]; a->h = c[C_HEIGHT / 4]; a->stale = 1;
    } else if (to != a->to) {
        if (a->slot && *a->slot == a->to) appResolve(a);        /* the other of front and back; still there */
        a->dirty = 0; a->stale = 1;
    }
    a->slot = slot; a->to = to; a->row = c[C_ROW / 4]; a->bits = c[C_BITS / 4]; a->up = !((const uint8_t *)c)[C_FLIP];
    a->scale = c[C_SAMPLES / 4] && c[C_SCALE / 4] ? c[C_SCALE / 4] : 1;
    a->program = ownProgram(c); a->cannot = 0;
    if (a->program || !appOpen()) return;
    for (int u = 0; u < 8; u++) {
        uint32_t en = unitTargets(c, u), rec = en ? unitTexture(c, u) : 0;
        if (u < 2) a->u[u].t = 0;
        if (!rec) continue;
        if (u > 1) { a->cannot = "a third texture"; break; }
        struct otex *t = otexFind(rec, 0);
        if (!t || !t->obj || (en & 3)) { a->cannot = "a texture we do not know"; a->cannotv = en; break; }
        const uint8_t *o = (const uint8_t *)t->obj, *l = o + O_LEVEL;
        a->u[u].cls = appClass(U16(o + O_IFMT)); a->u[u].rect = __builtin_ctz(en) == 2; a->u[u].mip = U16(o + O_MIN) >= 0x2700;
        a->u[u].su = a->u[u].rect ? 1.f / U16(l + L_W) : 1; a->u[u].sv = a->u[u].rect ? 1.f / U16(l + L_H) : 1;
        if (!a->u[u].cls) { a->cannot = "a texture's internal format"; a->cannotv = U16(o + O_IFMT); break; }
        if ((a->cannot = appTexture(t, a->u[u].mip, &a->cannotv))) break;
        switch (U16(s + S_UNIT + S_UNITSIZE * u + 4)) {
        case 0x2100: a->u[u].env = 0; break; case 0x1e01: a->u[u].env = 1; break; case 0xbe2: a->u[u].env = 2; break;
        case 0x104: a->u[u].env = 3; break; case 0x2101: a->u[u].env = 4; break;
        default: a->cannot = "texture environment"; a->cannotv = U16(s + S_UNIT + S_UNITSIZE * u + 4);
        }
        a->u[u].t = t;
    }
}

static void appScissor(struct actx *a, const uint8_t *s)
{
    int x0 = 0, y0 = 0, x1 = a->w, y1 = a->h;
    if (s[S_SCISSORON]) {
        int b[4], k = a->scale;
        for (int i = 0; i < 4; i++) b[i] = ((const int *)(s + S_SCISSOR))[i] * k;
        if (b[0] > x0) x0 = b[0];
        if (b[0] + b[2] < x1) x1 = b[0] + b[2];
        if ((int)a->h - b[1] - b[3] > y0) y0 = a->h - b[1] - b[3];
        if ((int)a->h - b[1] < y1) y1 = a->h - b[1];
        if (x1 <= x0 || y1 <= y0) x0 = y0 = x1 = y1 = 0;
    }
    uint32_t p = x0 | y0 << 16, q = x1 | y1 << 16;
    if (ascissor[0] == p && ascissor[1] == q && q) return;
    groom(4); gh(V_SCISSOR, 0, 3); gp(0); gp(ascissor[0] = p); gp(ascissor[1] = q);
}
static uint32_t appColourMask(const uint8_t *s) { const uint8_t *m = s + S_COLOURMASK; return (m[0] != 0) | (m[1] != 0) << 1 | (m[2] != 0) << 2 | (m[3] != 0) << 3; }

/* Vertices, as they are finished: appBegin, appPut..., appEnd draws them. */
static uint32_t bathead, batn, adash;                           /* adash: pixels into the line stipple */
static void appBegin(void)
{
    if (G.vboff + A_BATCH * A_BYTES > G_VB) { gsubmit(1); G.vboff = 0; }
    groom(12 + A_BATCH * (A_BYTES / 4) + 13);
    bathead = gn; gn += 12; batn = 0;
}
static void appEnd(int mode)
{
    uint32_t end = gn, bytes = batn * A_BYTES;
    gn = bathead;
    if (!batn) return;
    gh(V_INLINE, 0, 11 + bytes / 4); gp(G.vb); gp(0); gp(0); gp(0); gp(0); gp(G.vboff); gp(0); gp(0); gp(bytes); gp(1); gp(1);
    gn = end;
    gh(V_DRAW, 0, 12); gp(G.vboff / A_BYTES); gp(batn); gp(mode); gp(0); gp(1); gp(0); gp(0); gp(0); gp(0); gp(0); gp(0xffffffff); gp(0);
    G.vboff += bytes; batn = 0;
}
/* v moved to x, y, with the colours of col */
static void appPut(const struct actx *a, const float *v, float x, float y, const float *col)
{
    float w = v[3] == 0 ? 1 : 1 / v[3];
    x *= a->scale; y *= a->scale;
    gpf((x / (a->w * 0.5f) - 1) * w); gpf(((a->h - y) / (a->h * 0.5f) - 1) * w); gpf((v[2] * 2 - 1) * w); gpf(w);
    gpf(col[12]); gpf(col[13]); gpf(col[14]); gpf(col[15]);
    for (int u = 0; u < 2; u++) {
        const float *t = v + V_TEX + 4 * u;
        if (!a->u[u].t) { gp(0); gp(0); gp(0); gp(0); continue; }
        gpf(t[0] * a->u[u].su); gpf(t[1] * a->u[u].sv); gp(0); gpf(t[3] == 0 ? 1 : t[3]);
    }
    gpf(col[V_SECOND]); gpf(col[V_SECOND + 1]); gpf(col[V_SECOND + 2]); gpf(v[V_FOG]);
    batn++;
}
static void appTri(const struct actx *a, const float *p, const float *q, const float *r, const float *flat)
{
    if (batn + 3 > A_BATCH) { appEnd(4); appBegin(); }
    appPut(a, p, p[0], p[1], flat ? flat : p); appPut(a, q, q[0], q[1], flat ? flat : q); appPut(a, r, r[0], r[1], flat ? flat : r);
}
static void appQuad(const struct actx *a, const float *p, const float *q, const float *x, const float *y, const float *cp, const float *cq)
{
    static const uint8_t o[6] = { 0, 1, 2, 0, 2, 3 };           /* corners 0 and 3 are p's, 1 and 2 q's */
    if (batn + 6 > A_BATCH) { appEnd(4); appBegin(); }
    for (int i = 0; i < 6; i++) { int k = o[i], e = k == 1 || k == 2; appPut(a, e ? q : p, x[k], y[k], e ? cq : cp); }
}
static void appPoint(const struct actx *a, const float *v, const uint8_t *s);
static void appLine(const struct actx *a, const float *p, const float *q, const uint8_t *s, int flat);
/* A polygon as GLEngine hands it over when glPolygonMode is not all fill: its edges or corners. The
 * renderer finds the side. all: every edge counts (strips and fans), else those with the flag. */
static int appOutline(const struct actx *a, const float *const *v, int n, const float *flat, const uint8_t *s, int all)
{
    float area = 0;
    for (int i = 0; i < n; i++) { const float *p = v[i], *q = v[(i + 1) % n]; area += p[0] * q[1] - q[0] * p[1]; }
    int front = (area > 0) == (U16(s + S_FRONTFACE) == 0x901);
    uint32_t mode = U16(s + S_POLYMODE + (front ? 0 : 2));
    if (mode == 0x1b02) return 0;
    float c[2][76];
    for (int i = 0; i < n; i++) {
        const float *p = v[i], *q = v[(i + 1) % n];
        if (!all && !((const uint8_t *)(p + V_EDGE))[0]) continue;
        if (flat) { memcpy(c[0], p, sizeof c[0]); memcpy(c[1], q, sizeof c[1]); for (int k = 0; k < 2; k++) { memcpy(c[k] + 12, flat + 12, 16); memcpy(c[k] + V_SECOND, flat + V_SECOND, 16); } p = c[0]; q = c[1]; }
        if (mode == 0x1b01) { adash = 0; appLine(a, p, q, s, 0); } else appPoint(a, p, s);
    }
    return 1;
}
static void appFace(const struct actx *a, const float *p, const float *q, const float *r, const float *t, const float *flat, const uint8_t *s, int all)
{
    const float *v[4] = { p, q, r, t };
    if (*(const uint32_t *)(s + S_POLYMODE) != 0x1b021b02 && appOutline(a, v, t ? 4 : 3, flat, s, all)) return;
    appTri(a, p, q, r, flat);
    if (t) appTri(a, p, r, t, flat);
}
/* A point covers a square of whole pixels, a line that many pixels across its longer way, without its
 * last pixel: an end exactly on a pixel's centre belongs to the start. */
static void appPoint(const struct actx *a, const float *v, const uint8_t *s)
{
    float size = floorf(*(const float *)(s + S_POINTSIZE) + .5f), x, y;
    if (size < 1) size = 1;
    x = floorf(v[0] - ((int)size & 1 ? 0 : -.5f)) - floorf(size / 2); y = floorf(v[1] - ((int)size & 1 ? 0 : -.5f)) - floorf(size / 2);
    float px[4] = { x, x + size, x + size, x }, py[4] = { y, y, y + size, y + size };
    appQuad(a, v, v, px, py, v, v);
}
static void appPiece(const struct actx *a, const float *p, const float *q, float f, float t, float width, const float *flat)
{
    float dx = q[0] - p[0], dy = q[1] - p[1], l = fabsf(dx) >= fabsf(dy) ? fabsf(dx) : fabsf(dy), e = l > 0 ? 1 / 64.f / l : 0;
    float nx = fabsf(dx) >= fabsf(dy) ? 0 : width / 2, ny = nx ? 0 : width / 2, m[2][76];
    if (l == 0) return;
    const float *end[2] = { p, q };
    if (f > 0 || t < 1) for (int i = 0; i < 2; i++) {           /* a dash: its ends, in perspective */
        float k = i ? t : f, w0 = p[3], w1 = q[3], w = w0 + (w1 - w0) * k;
        m[i][0] = p[0] + dx * k; m[i][1] = p[1] + dy * k; m[i][2] = p[2] + (q[2] - p[2]) * k; m[i][3] = w;
        for (int j = 4; j < 76; j++) m[i][j] = w == 0 ? p[j] : (p[j] * w0 * (1 - k) + q[j] * w1 * k) / w;
        end[i] = m[i];
    }
    const float *b = end[0], *c = end[1];
    float bx = b[0] - dx * e, by = b[1] - dy * e, cx = c[0] - dx * e, cy = c[1] - dy * e;
    float x[4] = { bx - nx, cx - nx, cx + nx, bx + nx }, y[4] = { by - ny, cy - ny, cy + ny, by + ny };
    appQuad(a, b, c, x, y, flat ? flat : b, flat ? flat : c);
}
static void appLine(const struct actx *a, const float *p, const float *q, const uint8_t *s, int flat)
{
    float width = floorf(*(const float *)(s + S_LINEWIDTH) + .5f), dx = fabsf(q[0] - p[0]), dy = fabsf(q[1] - p[1]), l = dx >= dy ? dx : dy;
    if (width < 1) width = 1;
    if (!s[S_STIPPLEON]) { appPiece(a, p, q, 0, 1, width, flat ? q : 0); return; }
    uint32_t factor = *(const uint32_t *)(s + S_STIPPLEFACTOR), pat = U16(s + S_STIPPLE), n = (uint32_t)floorf(l + .5f), i = 0;
    if (!factor) factor = 1;
    while (i < n) {
        uint32_t j = i;
        int on = pat >> ((adash + i) / factor & 15) & 1;
        while (j < n && (int)(pat >> ((adash + j) / factor & 15) & 1) == on) j++;
        if (on) appPiece(a, p, q, i / l, j >= n ? 1 : j / l, width, flat ? q : 0);
        i = j;
    }
    adash += n;
}

/* Clears. The host's clear does the whole target; one with a scissor or a mask is a rectangle. */
static int appClear(struct actx *a, const uint8_t *s, uint32_t mask)
{
    uint32_t cm = appColourMask(s), smask = *(const uint32_t *)(s + S_STENCILMASK) & 255;
    int colour = (mask & 0x4000) && cm, depth = (mask & 0x100) && s[S_DEPTHMASK], stencil = (mask & 0x400) && smask;
    int whole = !s[S_SCISSORON] && (!colour || cm == 15) && (!stencil || smask == 255);
    if (mask & 0x200) return appStop(a, "the accumulation buffer", mask);
    if (!appTarget(a, whole && colour)) return 0;
    a->dirty |= colour;
    const float *k = (const float *)(s + S_CLEARCOLOUR);
    uint32_t ref = *(const uint32_t *)(s + S_CLEARSTENCIL) & 255;
    union { double d; uint32_t u[2]; } z; memcpy(&z, s + S_CLEARDEPTH, 8);
    if (whole) {
        groom(9);
        gh(V_CLEAR, 0, 8); gp((colour ? 4 : 0) | (depth ? 1 : 0) | (stencil ? 2 : 0));
        gpf(k[0]); gpf(k[1]); gpf(k[2]); gpf(k[3]); gp(z.u[1]); gp(z.u[0]); gp(ref);
        return 1;
    }
    float v[76] = { 0, 0, z.d, 1 };
    memcpy(v + 12, k, 16);
    struct otex *keep[2] = { a->u[0].t, a->u[1].t };
    a->u[0].t = a->u[1].t = 0;
    appScissor(a, s);
    appBind(AO_BLEND, appObject(AO_BLEND, (colour ? cm : 0) << 27 | 1 << 4 | 0x11 << 9 | 1 << 17 | 0x11 << 22, 0, 0, 0));
    appBind(AO_RS, appObject(AO_RS, 0, 0, 0, 0));
    appBind(AO_DSA, appObject(AO_DSA, depth ? 1 | 2 | 7 << 2 : 0, stencil ? 1 | 7 << 1 | 2 << 4 | 2 << 7 | 2 << 10 | 255 << 13 | smask << 21 : 0, 0, 0));
    appBind(AO_FS, appObject(AO_FS, 0, 0, 0, 0));
    if (stencil && aref != ref) { groom(2); gh(V_STENCILREF, 0, 1); gp(aref = ref); }
    float r = a->w / a->scale, t = a->h / a->scale, x[4] = { 0, r, r, 0 }, y[4] = { 0, 0, t, t };
    appBegin(); appQuad(a, v, v, x, y, v, v); appEnd(4);
    a->u[0].t = keep[0]; a->u[1].t = keep[1];
    return 1;
}

/* Not this one: Float draws it, on the picture so far, and we go on after it if that can be right. */
static int appLeave(struct actx *a, const uint8_t *s, const char *why, uint32_t v)
{
    if (s[S_DEPTHON] || (*(const uint32_t *)(s + S_STENCIL) & 1)) return appStop(a, why, v);
    if (a->softs++ < 3) dwsay("app: Apple's renderer draws one: %s %x\n", why, v);
    if (a->softs > 200 && a->softs > a->draws) return appStop(a, "mostly things not done, last", v);
    appResolve(a); a->stale = 1;
    return 0;
}
/* n: the procedure; a fan's first vertex is apart from the rest */
static int appRender(struct actx *a, int n, uint32_t verts, uint32_t count, uint32_t first)
{
    const uint8_t *s = a->st - S_FROM;
    int line = (n >= A_LINES && n <= A_LINELOOP) || n == A_LINESPTR, point = n == A_POINTS || n == A_POINTSPTR, flat = *(const uint32_t *)(s + S_SHADE) == 0x1d00;
    uint32_t stencil = *(const uint32_t *)(s + S_STENCIL), dsa = 0, dst = 0, ref = 0, blend, fs[2] = { 0, 0 }, modes = *(const uint32_t *)(s + S_POLYMODE);
    if (!a->taken) return 0;
    if (a->program) return appLeave(a, s, "a program", 0);
    if (a->cannot) return appLeave(a, s, a->cannot, a->cannotv);
    if (s[S_LOGICON]) return appLeave(a, s, "logic operation", 0);
    if (line ? s[S_LINESMOOTH] : point ? s[S_POINTSMOOTH] : modes == 0x1b011b01 ? s[S_LINESMOOTH] : modes == 0x1b001b00 ? s[S_POINTSMOOTH] : s[S_POLYSMOOTH] || s[S_POLYSTIPPLE]) return appLeave(a, s, "smoothing or polygon stipple", n);
    if (stencil & 1) {
        const uint8_t *f = s + S_STENCILFRONT;
        if ((stencil & 2) || memcmp(f, s + S_STENCILBACK, 16)) return appStop(a, "two stencil sides", stencil);
        ref = *(const uint32_t *)(f + 4) & 255;
        dst = 1 | (U16(f + 8) & 7) << 1 | apipestencil(U16(f + 0xa)) << 4 | apipestencil(U16(f + 0xe)) << 7 | apipestencil(U16(f + 0xc)) << 10
            | (*(const uint32_t *)f & 255) << 13 | (*(const uint32_t *)(s + S_STENCILMASK) & 255) << 21;
    }
    if (!appTarget(a, 0)) return 0;

    if (s[S_DEPTHON]) dsa = 1 | (s[S_DEPTHMASK] != 0) << 1 | (U16(s + S_DEPTHFUNC) & 7) << 2;
    float aref2 = 0;
    if (s[S_ALPHATEST]) { dsa |= 1 << 8 | (U16(s + S_ALPHAFUNC) & 7) << 9; aref2 = *(const float *)(s + S_ALPHAREF); }
    union { float f; uint32_t u; } ar = { aref2 }, of = { 0 }, ou = { 0 };
    blend = appColourMask(s) << 27;
    if (*(const uint32_t *)(s + S_BLENDON)) {
        uint32_t f[4];
        for (int i = 0; i < 4; i++) if (!(f[i] = apipefactor(U16(s + S_BLEND + 2 * i)))) return appLeave(a, s, "blending", U16(s + S_BLEND + 2 * i));
        blend |= 1 | apipeeq(U16(s + S_BLENDEQ)) << 1 | f[0] << 4 | f[1] << 9 | apipeeq(U16(s + S_BLENDEQ + 2)) << 14 | f[2] << 17 | f[3] << 22;
        if (memcmp(ablend, s + S_BLENDCOLOUR, 16)) { memcpy(ablend, s + S_BLENDCOLOUR, 16); groom(5); gh(V_BLENDCOLOUR, 0, 4); for (int i = 0; i < 4; i++) gpf(ablend[i]); }
    } else blend |= 1 << 4 | 0x11 << 9 | 1 << 17 | 0x11 << 22;
    if (!line && !point && s[modes == 0x1b011b01 ? S_OFFSETLINE : modes == 0x1b001b00 ? S_OFFSETPOINT : S_OFFSET]) { of.f = *(const float *)(s + S_OFFSETFACTOR); ou.f = *(const float *)(s + S_OFFSETUNITS); }
    float k[16] = { 0 };
    for (int u = 0; u < 2; u++) if (a->u[u].t) {
        const uint8_t *o = (const uint8_t *)a->u[u].t->obj;
        uint32_t mn = U16(o + O_MIN), mg = U16(o + O_MAG), mip = a->u[u].mip ? mn >= 0x2702 : 2, ln = mn == 0x2601 || mn == 0x2701 || mn == 0x2703;
        uint32_t h = appObject(AO_SAMPLER, gwrap(U16(o + O_WRAPS)) | gwrap(U16(o + O_WRAPT)) << 3 | 2 << 6 | ln << 9 | mip << 11 | (mg == 0x2601) << 13, a->u[u].mip ? 14 : 0, 0, 0);
        fs[0] |= (1 | a->u[u].cls | a->u[u].env << 4) << 8 * u;
        memcpy(k + 4 + 4 * u, s + S_ENVCOLOR + S_UNITSIZE * u, 16);
        groom(8);
        if (asamp[u] != h) { gh(V_SAMPLERS, 0, 3); gp(1); gp(u); gp(asamp[u] = h); }
        if (aview[u] != a->u[u].t->gview) { gh(V_VIEWS, 0, 3); gp(1); gp(u); gp(aview[u] = a->u[u].t->gview); }
    }
    if (s[S_FOG]) { fs[1] |= 1; memcpy(k, s + S_FOGCOLOUR, 16); }
    if (s[S_SECONDARY]) fs[1] |= 2;
    if ((fs[0] || fs[1]) && memcmp(k, aconst, sizeof k)) { memcpy(aconst, k, sizeof k); groom(20); gh(V_CONSTANTS, 0, 2 + 12); gp(1); gp(0); for (int i = 0; i < 12; i++) gpf(k[i]); }
    appBind(AO_BLEND, appObject(AO_BLEND, blend, 0, 0, 0));
    appBind(AO_RS, appObject(AO_RS, of.u || ou.u, of.u, ou.u, 0));
    appBind(AO_DSA, appObject(AO_DSA, dsa, dst, ar.u, 0));
    appBind(AO_FS, appObject(AO_FS, fs[0], fs[1], 0, 0));
    if (dst && aref != ref) { groom(2); gh(V_STENCILREF, 0, 1); gp(aref = ref); }
    appScissor(a, s);

#define AV(i) (n == P_POLY || n == A_LINESPTR || n == A_POINTSPTR ? ((const float *const *)verts)[i] : (const float *)(verts + (i) * V_STRIDE))
    const float *f = (const float *)first;
    uint32_t i;
    appBegin(); adash = 0;
    switch (n) {
    case A_POINTS: case A_POINTSPTR: for (i = 0; i < count; i++) appPoint(a, AV(i), s); break;
    case A_LINES: case A_LINESPTR: for (i = 0; i + 1 < count; i += 2) { adash = 0; appLine(a, AV(i), AV(i + 1), s, flat); } break;
    case A_LINESTRIP: case A_LINELOOP:
        for (i = 0; i + 1 < count; i++) appLine(a, AV(i), AV(i + 1), s, flat);
        if (n == A_LINELOOP && count > 1) appLine(a, AV(count - 1), AV(0), s, flat);
        break;
    case A_TRIS: for (i = 0; i + 2 < count; i += 3) appFace(a, AV(i), AV(i + 1), AV(i + 2), 0, flat ? AV(i + 2) : 0, s, 0); break;
    case P_QUADS: for (i = 0; i + 3 < count; i += 4) appFace(a, AV(i), AV(i + 1), AV(i + 2), AV(i + 3), flat ? AV(i + 3) : 0, s, 0); break;
    case A_POLY: case P_POLY:
        if (modes != 0x1b021b02 && count >= 3 && count <= 64) {
            const float *v[64];
            for (i = 0; i < count; i++) v[i] = AV(i);
            if (appOutline(a, v, count, flat ? v[0] : 0, s, 0)) break;
        }
        for (i = 1; i + 1 < count; i++) appTri(a, AV(0), AV(i), AV(i + 1), flat ? AV(0) : 0);
        break;
    case A_FAN: for (i = 0; i + 1 < count; i++) appFace(a, f, AV(i), AV(i + 1), 0, flat ? AV(i + 1) : 0, s, 1); break;
    case A_STRIP: case A_QUADSTRIP:                             /* pairs swapped: a quad's diagonal is where Float has it */
        if (!flat && count <= A_BATCH && modes == 0x1b021b02) { uint32_t swap = n == A_QUADSTRIP; for (i = 0; i < (count & ~swap); i++) { const float *v = AV(i ^ swap); appPut(a, v, v[0], v[1], v); } appEnd(5); break; }
        if (n == A_STRIP) for (i = 0; i + 2 < count; i++) appFace(a, AV(i + (i & 1)), AV(i + !(i & 1)), AV(i + 2), 0, flat ? AV(i + 2) : 0, s, 1);
        else for (i = 0; i + 3 < count; i += 2) appFace(a, AV(i), AV(i + 1), AV(i + 3), AV(i + 2), flat ? AV(i + 3) : 0, s, 1);
        break;
    }
    if (batn || gn == bathead + 12) appEnd(4);
    a->draws++; a->dirty = 1;
    return 1;
}
/* Called for each renderer procedure; 1 = done here. */
static int appProc(int n, uint32_t ctx, uint32_t b, uint32_t c, uint32_t d)
{
    int r = 0;
    pthread_mutex_lock(&alock);
    struct actx *a = ctx ? appCtx(ctx) : 0;
    if (a && !a->off && !a->fbo) switch (n) {
    case A_CLEAR: r = appClear(a, (const uint8_t *)((const uint32_t *)ctx)[C_STATE / 4], b); break;
    case A_POINTS: case A_LINES: case A_LINESTRIP: case A_LINELOOP: case A_POINTSPTR: case A_LINESPTR:
    case A_TRIS: case A_STRIP: case P_QUADS: case A_QUADSTRIP: case A_POLY: case P_POLY: r = appRender(a, n, b, c, 0); break;
    case A_FAN: r = appRender(a, n, c, d, b); break;
    case 0: case 3: case 4: case 5:     /* accumulation, pixels, bitmaps: Float draws on the picture */
        appLeave(a, a->st - S_FROM, "procedure", n); break;
    case 2: appResolve(a); break;
    case P_SWAP: case P_SWAP + 1: case P_SWAP + 2: a->frames++; appShow(a); break;
    }
    pthread_mutex_unlock(&alock);
    return r;
}
/* glFlush, glFinish: how a program without a back buffer (Chess) ends a picture */
static void appFlush(uint32_t ctx)
{
    pthread_mutex_lock(&alock);
    struct actx *a = ctx ? appCtx(ctx) : 0;
    if (a && !a->off && !a->fbo) appShow(a);
    pthread_mutex_unlock(&alock);
}
/* The context or its window goes: what others may still show belongs in the buffer. */
static void appBack(uint32_t ctx)
{
    pthread_mutex_lock(&alock);
    for (int i = 0; i < 16; i++) if (ctx && actxs[i].ctx == ctx && actxs[i].shown && actxs[i].slot && *actxs[i].slot == actxs[i].to) appResolve(&actxs[i]);
    pthread_mutex_unlock(&alock);
}
static void appSay(void)
{
    for (int i = 0; i < 16; i++) if (actxs[i].ctx) dwsay("-- app: context %x: %u frames, %u draws, %u left to Apple's renderer, %u shared, %u copies back%s\n",
        actxs[i].ctx, actxs[i].frames, actxs[i].draws, actxs[i].softs, actxs[i].shares, actxs[i].resolves, actxs[i].off ? "; it has taken over" : "");
}
static void appForget(uint32_t ctx)
{
    for (int i = 0; i < 16; i++) if (actxs[i].ctx == ctx) {
        dwsay("app: context %x gone: %u frames, %u draws, %u left to Apple's renderer, %u shared, %u copies back%s\n", ctx, actxs[i].frames, actxs[i].draws, actxs[i].softs, actxs[i].shares, actxs[i].resolves, actxs[i].off ? "; it had taken over" : "");
        appFree(&actxs[i]); actxs[i].ctx = 0;
    }
}
#endif
