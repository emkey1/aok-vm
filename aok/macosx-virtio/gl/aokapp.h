/*
 * aokapp.h -- an application's own OpenGL on the host's GPU (stage 5, feasibility; 10.5.8 only).
 *
 * Off unless /tmp/aokgld-appgpu exists when the program starts. GLEngine does the geometry on the
 * CPU (transform, light, clip) and calls the renderer with finished vertices; those are drawn here,
 * with depth, into a render target of the program's own. When the program swaps or reads pixels,
 * the picture is copied back into Float's colour buffer (the window's backing store), and Float
 * presents it. One context for each program. At anything not done here the picture so far
 * goes to Float and it draws everything from then on (its depth buffer starts empty, so that one
 * frame may be wrong).
 */
#ifndef AOK_TIGER
enum { V_CLEAR = 7, VF_Z24S8 = 20, VF_RGBA8 = 67 };
enum { A_CLEAR = 1, A_POLY = 10, A_TRIS = 11, A_FAN = 12, A_STRIP = 13, A_QUADSTRIP = 15 };     /* procedures, beside P_QUADS and P_POLY */
enum { S_DEPTHON = 0x2eb4, S_DEPTHFUNC = 0x2eb0, S_DEPTHMASK = 0x2f44, S_CLEARDEPTH = 0x2e6c, S_CLEARCOLOUR = 0x2e84, S_COLOURMASK = 0x2f40,
       S_FOG = 0x2ef6, S_CULL = 0x328e, S_OFFSET = 0x3291, S_STENCIL = 0x32dc, S_SHADE = 0x32a8, S_POLYMODE = 0x3284,
       C_WIDTH = 0x23c, C_HEIGHT = 0x240, C_ROW = 0x244, C_BITS = 0x208, C_BUFFER = 0x294 };
static struct { uint32_t ctx, w, h, depth, zsurface, surface, dsa; int off, dirty; uint32_t frames, draws, verts, resolves; } app;
static struct { uint32_t key, h; } gdsa[16];
static int appOn(void)
{
    static int on = -1;
    if (on < 0) on = !inWindowServer() && access("/tmp/aokgld-appgpu", 0) == 0;
    return on && !app.off;
}
/* What is drawn so far goes to where Float would have drawn it. */
static void appResolve(void)
{
    if (!app.dirty) return;
    app.dirty = 0; app.resolves++;
    if (!gsubmit(0)) { app.off = 1; return; }
    VGPU3DTransfer t = { G.target, 1, 0, 0, 0, 0, app.w, app.h, 1, 0, app.w * 4, 0 };
    kern_return_t r = IOConnectMethodScalarIStructureI(gx, kVGPU3DTransfer, 0, sizeof t, &t);
    const uint32_t *c = (const uint32_t *)app.ctx, *b = (const uint32_t *)c[C_BUFFER / 4];
    uint32_t *d = b ? (uint32_t *)b[0] : 0, row = c[C_ROW / 4];
    static int nl;
    if (nl++ < 3) dwsay("app: resolve %x, %ux%u bits %u row %u flip %u to %p\n", r, app.w, app.h, c[C_BITS / 4], row, ((const uint8_t *)c)[0x22a], d);
    if (r || !d) return;
    int up = !((const uint8_t *)c)[0x22a];
    for (uint32_t y = 0; y < app.h; y++) {
        const uint32_t *s = G.backing + y * app.w;
        if (c[C_BITS / 4] == 128) {
            float *f = (float *)d + (up ? y : app.h - 1 - y) * row * 4;
            for (uint32_t x = 0; x < app.w; x++, f += 4) { uint32_t p = s[x]; f[0] = (p >> 16 & 255) / 255.f; f[1] = (p >> 8 & 255) / 255.f; f[2] = (p & 255) / 255.f; f[3] = (p >> 24) / 255.f; }
        } else memcpy(d + (up ? y : app.h - 1 - y) * row, s, app.w * 4);
    }
}
static int appStop(const char *why, uint32_t v)
{
    dwsay("app: not done: %s %x; Apple's renderer from here (frames %u, draws %u)\n", why, v, app.frames, app.draws);
    appResolve(); app.off = 1;
    return 0;
}
static int appTarget(uint32_t ctx)
{
    const uint32_t *c = (const uint32_t *)ctx;
    uint32_t w = c[C_WIDTH / 4], h = c[C_HEIGHT / 4];
    if (app.ctx && app.ctx != ctx) return appStop("a second context", ctx);
    if (!w || !h || w > 4096 || h > 4096) return 0;
    if (app.ctx && app.w == w && app.h == h) return 1;
    if (!gx && !gpuOpen()) { app.off = 1; return 0; }
    if (app.ctx) {
        gsubmit(1);
        IOConnectUnmapMemory(gx, G.target, mach_task_self(), (vm_address_t)G.backing);
        gh(V_DESTROY, VO_SURFACE, 1); gp(app.surface); gh(V_DESTROY, VO_SURFACE, 1); gp(app.zsurface); gsubmit(1);
        gdestroy(G.target); gdestroy(app.depth);
    }
    app.ctx = ctx; app.w = G.w = w; app.h = G.h = h;
    G.target = gcreate(2, VF_ARGB, 1 << 1 | 1 << 3, w, h, w * h * 4, (void **)&G.backing);
    app.depth = gcreate(2, VF_Z24S8, 1 << 0, w, h, 0, 0);
    if (!G.target || !app.depth) return appStop("no target", 0);
    app.surface = ghandle++; app.zsurface = ghandle++;
    gh(V_CREATE, VO_SURFACE, 5); gp(app.surface); gp(G.target); gp(VF_ARGB); gp(0); gp(0);
    gh(V_CREATE, VO_SURFACE, 5); gp(app.zsurface); gp(app.depth); gp(VF_Z24S8); gp(0); gp(0);
    gh(V_FRAMEBUFFER, 0, 3); gp(1); gp(app.zsurface); gp(app.surface);
    gh(V_VIEWPORT, 0, 7); gp(0); gpf(w / 2.f); gpf(h / 2.f); gpf(0.5f); gpf(w / 2.f); gpf(h / 2.f); gpf(0.5f);
    gh(V_SCISSOR, 0, 3); gp(0); gp(0); gp(w | h << 16);
    dwsay("app: target %ux%u\n", w, h);
    return 1;
}
static int appClear(uint32_t ctx, uint32_t mask)
{
    const uint8_t *st = (const uint8_t *)((const uint32_t *)ctx)[C_STATE / 4];
    if (!appTarget(ctx)) return 0;
    if (mask & ~0x4100u) return appStop("clear", mask);
    if (st[S_SCISSORON]) return appStop("scissor", 0);
    const float *k = (const float *)(st + S_CLEARCOLOUR);
    union { double d; uint32_t u[2]; } z; memcpy(&z, st + S_CLEARDEPTH, 8);
    groom(9);
    gh(V_CLEAR, 0, 8); gp((mask & 0x4000 ? 4 : 0) | (mask & 0x100 && st[S_DEPTHMASK] ? 1 : 0));
    gpf(k[0]); gpf(k[1]); gpf(k[2]); gpf(k[3]); gp(z.u[1]); gp(z.u[0]); gp(0);
    app.dirty = 1;
    return 1;
}
static void appDepth(const uint8_t *st)
{
    uint32_t key = st[S_DEPTHON] ? 1 | (st[S_DEPTHMASK] != 0) << 1 | (U16(st + S_DEPTHFUNC) & 7) << 2 : 0, i;
    for (i = 0; i < 15 && gdsa[i].h; i++) if (gdsa[i].key == key) break;
    if (!gdsa[i].h) { gdsa[i].key = key; gdsa[i].h = ghandle++; gh(V_CREATE, VO_DSA, 5); gp(gdsa[i].h); gp(key); gp(0); gp(0); gpf(0); }
    if (app.dsa != gdsa[i].h) gbind(VO_DSA, app.dsa = gdsa[i].h);
}
static inline void appVertex(const float *v, float su, float sv)
{
    float w = v[3] == 0 ? 1 : 1 / v[3], q = v[V_TEX + 3];
    gpf((v[0] / (app.w * 0.5f) - 1) * w); gpf(((app.h - v[1]) / (app.h * 0.5f) - 1) * w); gpf((v[2] * 2 - 1) * w); gpf(w);
    gpf(v[12]); gpf(v[13]); gpf(v[14]); gpf(v[15]);
    gpf(v[V_TEX] * su); gpf(v[V_TEX + 1] * sv); gp(0); gpf(q == 0 ? 1 : q);
    gp(0); gp(0); gp(0); gp(0);
}
/* n: the procedure; a fan's first vertex is apart from the rest */
static int appRender(int n, uint32_t ctx, uint32_t verts, uint32_t count, uint32_t first)
{
    const uint32_t *c = (const uint32_t *)ctx; const uint8_t *st = (const uint8_t *)c[C_STATE / 4];
    if (!appTarget(ctx)) return 0;
    if (ownProgram(c)) return appStop("a program", 0);
    if (st[S_FOG] || st[S_CULL] || st[S_OFFSET] || (st[S_STENCIL + 3] & 1) || st[S_ALPHATEST] || st[S_SCISSORON]) return appStop("fog, cull, offset, stencil, alpha test or scissor", st[S_FOG] | st[S_CULL] << 4 | st[S_OFFSET] << 8 | st[S_STENCIL + 3] << 12 | st[S_ALPHATEST] << 20 | st[S_SCISSORON] << 24);
    if (*(const uint32_t *)(st + S_SHADE) == 0x1d00) return appStop("flat shading", 0);
    if (*(const uint32_t *)(st + S_POLYMODE) != 0x1b021b02) return appStop("polygon mode", *(const uint32_t *)(st + S_POLYMODE));
    if (*(const uint32_t *)(st + S_COLOURMASK) != 0x01010101) return appStop("colour mask", *(const uint32_t *)(st + S_COLOURMASK));
    for (int u = 1; u < 8; u++) if (unitTargets(c, u)) return appStop("a second texture", u);
    uint32_t rec = unitTexture(c, 0), sf = U16(st + S_BLEND), df = U16(st + S_BLEND + 2), env = U16(st + S_UNIT + 4), fs = H_FS_COLOUR;
    struct otex *t = rec ? otexFind(rec, 0) : 0;
    float su = 1, sv = 1;
    if (rec) {
        if (!t || !t->src || !t->w || !t->h) return appStop("texture unknown", rec);
        if (!(isByte(t) || (t->fmt == 0x80e1 && t->type == 0x8367) || (t->fmt == 0x1908 && t->type == 0x1401))) return appStop("texture format", t->fmt << 16 | t->type);
        if (U16(t->obj + O_MIN) >= 0x2700) return appStop("mipmaps", U16(t->obj + O_MIN));
        if (env != 0x2100 && env != 0x1e01) return appStop("texture environment", env);
        if (!gsetTexture(t, 0)) return appStop("texture", rec);
        uint32_t k = t->gkind >> 26 & 3;
        fs = gfragment(k == 1 ? 2 : k == 3 ? 5 + (env == 0x1e01) : (k == 2) + (env == 0x1e01 ? 3 : 0));
        if (__builtin_ctz(unitTargets(c, 0)) == 2) { su = 1.f / t->w; sv = 1.f / t->h; }
    }
    if (!*(const uint32_t *)(st + S_BLENDON)) { sf = 1; df = 0; }
    groom(128);
    if (!gsetBlend(sf, df)) return appStop("blending", sf << 16 | df);
    if (t && !gsetSampler(t, 0)) return appStop("sampler", 0);
    if (G.fs != fs) { gh(V_BINDSHADER, 0, 2); gp(G.fs = fs); gp(1); }
    appDepth(st);
#define AV(i) (n == P_POLY ? ((const float *const *)verts)[i] : (const float *)(verts + (i) * V_STRIDE))
    static int nl;
    if (nl++ < 6) { const float *v = AV(0); dwsay("app: procedure %d, %u vertices; first %g %g %g %g | %g %g %g %g | colour %g %g %g %g | st %g %g %g %g; depth %x blend %x %x env %x\n", n, count,
        v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[12], v[13], v[14], v[15], v[V_TEX], v[V_TEX + 1], v[V_TEX + 2], v[V_TEX + 3], gdsa[0].key, sf, df, env); }
    int fan = n == P_POLY || n == A_POLY || n == A_FAN, strip = n == A_STRIP || n == A_QUADSTRIP;
    uint32_t step = fan || strip ? count : n == P_QUADS ? 512 : 768;
    if (count > 3000 && (fan || strip)) return appStop("a long strip", count);
    for (uint32_t at = 0; at < count; at += step) {
        uint32_t k = count - at < step ? count - at : step, nv = n == P_QUADS ? k / 4 * 6 : n == A_TRIS ? k / 3 * 3 : k + (n == A_FAN);
        if (nv < 3) break;
        if (G.vboff + nv * V_BYTES > G_VB) { gsubmit(1); G.vboff = 0; }
        groom(12 + nv * (V_BYTES / 4) + 13);
        gh(V_INLINE, 0, 11 + nv * (V_BYTES / 4)); gp(G.vb); gp(0); gp(0); gp(0); gp(0); gp(G.vboff); gp(0); gp(0); gp(nv * V_BYTES); gp(1); gp(1);
        if (n == A_FAN) appVertex((const float *)first, su, sv);
        if (n == P_QUADS) for (uint32_t q = at; q + 3 < at + k; q += 4) {
            static const uint8_t o[6] = { 0, 1, 2, 0, 2, 3 };
            for (int j = 0; j < 6; j++) appVertex(AV(q + o[j]), su, sv);
        } else for (uint32_t i = 0; i < nv - (n == A_FAN); i++) appVertex(AV(at + i), su, sv);
        gh(V_DRAW, 0, 12); gp(G.vboff / V_BYTES); gp(nv); gp(fan ? 6 : strip ? 5 : 4); gp(0); gp(1); gp(0); gp(0); gp(0); gp(0); gp(0); gp(0xffffffff); gp(0);
        G.vboff += nv * V_BYTES; app.verts += nv;
    }
    app.draws++; app.dirty = 1;
    return 1;
}
/* Called for each renderer procedure; 1 = done here. */
static int appProc(int n, uint32_t a, uint32_t b, uint32_t c, uint32_t d)
{
    switch (n) {
    case A_CLEAR: return appClear(a, b);
    case A_TRIS: case A_STRIP: case P_QUADS: case A_QUADSTRIP: case A_POLY: case P_POLY: return appRender(n, a, b, c, 0);
    case A_FAN: return appRender(n, a, c, d, b);
    }
    if (n >= P_SWAP && n < P_SWAP + 3) app.frames++;
    static uint32_t seen;
    if (app.dirty && n < 32 && !(seen >> n & 1)) { seen |= 1u << n; dwsay("app: Apple's procedure %d called with a picture on the GPU\n", n); }
    appResolve();
    return 0;
}
#endif
