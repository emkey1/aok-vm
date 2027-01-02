/* vsel.c -- two faults of virglrenderer on ANGLE (Metal), from inside a guest: gcc -O1 -o vsel vsel.c -lEGL -lGLESv2 -lgbm -lm
 * 1. integers picked by a condition (TGSI UCMP) must keep their bits: small ones, denormal as floats, came back 0;
 * 2. S3TC textures: is the format offered, are its texels right (against a decoder here), what does an upload cost. */
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <fcntl.h>
#include <gbm.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#define N 64
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
static GLuint prog(const char *fs) {
    const char *vs = "#version 300 es\nvoid main(){vec2 p=vec2(float((gl_VertexID&1)*4-1),float((gl_VertexID>>1)*4-1));gl_Position=vec4(p,0.,1.);}";
    GLuint p = glCreateProgram(); const char *s[2] = { vs, fs }; GLint ok; char log[800];
    for (int i = 0; i < 2; i++) {
        GLuint o = glCreateShader(i ? GL_FRAGMENT_SHADER : GL_VERTEX_SHADER);
        glShaderSource(o, 1, &s[i], 0); glCompileShader(o); glGetShaderiv(o, GL_COMPILE_STATUS, &ok);
        if (!ok) { glGetShaderInfoLog(o, 800, 0, log); printf("COMPILE %s\n", log); exit(3); }
        glAttachShader(p, o);
    }
    glLinkProgram(p); glUseProgram(p); return p;
}
static void c565(unsigned v, int *o) { int r = v >> 11, g = v >> 5 & 63, b = v & 31; o[0] = r << 3 | r >> 2; o[1] = g << 2 | g >> 4; o[2] = b << 3 | b >> 2; }
/* one 4x4 block to RGBA; kind 1: DXT1 with alpha, 3, 5 */
static void dec(const uint8_t *b, int kind, uint8_t out[16][4]) {
    const uint8_t *c = kind == 1 ? b : b + 8; unsigned a = c[0] | c[1] << 8, d = c[2] | c[3] << 8; int p[4][4];
    uint32_t ix = c[4] | c[5] << 8 | c[6] << 16 | (uint32_t)c[7] << 24;
    c565(a, p[0]); c565(d, p[1]); for (int i = 0; i < 4; i++) p[i][3] = 255;
    for (int k = 0; k < 3; k++)
        if (kind != 1 || a > d) { p[2][k] = (2 * p[0][k] + p[1][k] + 1) / 3; p[3][k] = (p[0][k] + 2 * p[1][k] + 1) / 3; }
        else { p[2][k] = (p[0][k] + p[1][k]) / 2; p[3][k] = 0; }
    if (kind == 1 && a <= d) p[3][3] = 0;
    int al[8] = { b[0], b[1] }; uint64_t ai = 0;
    for (int i = 0; i < 6; i++) ai |= (uint64_t)b[2 + i] << (8 * i);
    if (al[0] > al[1]) for (int i = 1; i < 7; i++) al[i + 1] = ((7 - i) * al[0] + i * al[1] + 3) / 7;
    else { for (int i = 1; i < 5; i++) al[i + 1] = ((5 - i) * al[0] + i * al[1] + 2) / 5; al[6] = 0; al[7] = 255; }
    for (int t = 0; t < 16; t++) {
        for (int k = 0; k < 4; k++) out[t][k] = p[ix >> (2 * t) & 3][k];
        if (kind == 3) out[t][3] = (b[t / 2] >> (t & 1 ? 4 : 0) & 15) * 17;
        if (kind == 5) out[t][3] = al[ai >> (3 * t) & 7];
    }
}
int main(int c, char **v) {
    int fd = open(v[1], O_RDWR); struct gbm_device *g = gbm_create_device(fd);
    EGLDisplay d = eglGetPlatformDisplay(EGL_PLATFORM_GBM_KHR, g, 0); eglInitialize(d, 0, 0); eglBindAPI(EGL_OPENGL_ES_API);
    EGLint ca[] = { EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_NONE }, n; EGLConfig cf; eglChooseConfig(d, ca, &cf, 1, &n);
    EGLint xa[] = { EGL_CONTEXT_MAJOR_VERSION, 3, EGL_NONE }; EGLContext x = eglCreateContext(d, cf, 0, xa);
    if (!eglMakeCurrent(d, 0, 0, x)) { printf("no context\n"); return 3; }
    printf("renderer %s | %s\n", glGetString(GL_RENDERER), glGetString(GL_VERSION));
    GLuint va, rt, fb; glGenVertexArrays(1, &va); glBindVertexArray(va);
    glGenTextures(1, &rt); glBindTexture(GL_TEXTURE_2D, rt); glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA8, N, N);
    glGenFramebuffers(1, &fb); glBindFramebuffer(GL_FRAMEBUFFER, fb); glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, rt, 0);
    glViewport(0, 0, N, N); glDisable(GL_DITHER); static uint8_t px[N * N * 4];
    int bad = 0;
    /* 1 */
    GLuint p = prog("#version 300 es\nprecision highp float;precision highp int;uniform int s,a,b;out vec4 o;void main(){"
                    "int q=int(gl_FragCoord.x)+s;int r=(q>=0)?a:b;o=vec4(float(r&255),float((r>>8)&255),float((r>>16)&255),float((r>>24)&255))/255.;}");
    static const uint32_t val[] = { 1, 2, 3, 7, 255, 256, 65535, 0x7fffff, 0x800000, 0x12345678, 0x3f800000, 0x7f800000, 0x7fc00001, 0x7f800001, 0x80000000, 0x80000001, 0xffffffff, 0 };
    int nv = sizeof val / 4, sb = 0;
    for (int i = 0; i < nv; i++) for (int k = 0; k < 2; k++) {
        uint32_t w = val[i], other = val[(i + 5) % nv];
        glUniform1i(glGetUniformLocation(p, "s"), k ? 0 : -1000); glUniform1i(glGetUniformLocation(p, "a"), k ? w : other); glUniform1i(glGetUniformLocation(p, "b"), k ? other : w);
        glDrawArrays(GL_TRIANGLES, 0, 3); uint32_t got = 0; glReadPixels(5, 5, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, &got);
        if (got != w) { sb++; printf("SELECT %s %08x came back %08x\n", k ? "first" : "second", w, got); }
    }
    printf("SELECT %d of %d wrong, gl error %x\n", sb, 2 * nv, glGetError()); bad |= sb > 0;
    /* 2 */
    const char *e = (const char *)glGetString(GL_EXTENSIONS); printf("EXT");
    static const char *en[] = { "GL_EXT_texture_compression_s3tc ", "GL_EXT_texture_compression_s3tc_srgb", "GL_EXT_texture_compression_dxt1", "GL_ANGLE_texture_compression_dxt3", "GL_ANGLE_texture_compression_dxt5" };
    for (int i = 0; i < 5; i++) printf(" %s=%d", en[i] + 3, strstr(e, en[i]) != 0);
    printf("\n");
    p = prog("#version 300 es\nprecision highp float;uniform sampler2D t;out vec4 o;void main(){o=texelFetch(t,ivec2(gl_FragCoord.xy),0);}");
    static const struct { GLenum f; int kind; const char *n; } F[] = { { 0x83F1, 1, "DXT1" }, { 0x83F2, 3, "DXT3" }, { 0x83F3, 5, "DXT5" } };
    for (int f = 0; f < 3; f++) {
        int bs = F[f].kind == 1 ? 8 : 16, sz = N / 4 * N / 4 * bs, wrong = 0, worst = 0; static uint8_t blk[1 << 20]; srand(7);
        for (int i = 0; i < sizeof blk; i++) blk[i] = rand() >> 7;
        GLuint t; glGenTextures(1, &t); glBindTexture(GL_TEXTURE_2D, t); while (glGetError());
        glTexStorage2D(GL_TEXTURE_2D, 1, F[f].f, N, N); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glCompressedTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, N, N, F[f].f, sz, blk); GLenum er = glGetError();
        glDrawArrays(GL_TRIANGLES, 0, 3); glReadPixels(0, 0, N, N, GL_RGBA, GL_UNSIGNED_BYTE, px);
        for (int by = 0; by < N / 4; by++) for (int bx = 0; bx < N / 4; bx++) {
            uint8_t o[16][4]; dec(blk + (by * N / 4 + bx) * bs, F[f].kind, o);
            for (int i = 0; i < 16; i++) for (int k = 0; k < 4; k++) {
                int q = abs(o[i][k] - px[((by * 4 + i / 4) * N + bx * 4 + i % 4) * 4 + k]); if (q > worst) worst = q; if (q > 3) wrong++; }
        }
        /* 1024x1024 (DXT1 half the bytes), each upload followed by a draw and a finish */
        int big = 1024, bz = big / 4 * big / 4 * bs; GLuint u; glGenTextures(1, &u); glBindTexture(GL_TEXTURE_2D, u); glTexStorage2D(GL_TEXTURE_2D, 1, F[f].f, big, big);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST); double b0 = 1e9;
        for (int r = 0; r < 8; r++) { double t0 = now(); glCompressedTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, big, big, F[f].f, bz, blk); glDrawArrays(GL_TRIANGLES, 0, 3); glReadPixels(0, 0, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, px); double q = now() - t0; if (q < b0) b0 = q; }
        printf("%s gl error %x; %d of %d values off by more than 3 (worst %d); 1024x1024 upload and draw %.1f ms\n", F[f].n, er, wrong, N * N * 4, worst, b0);
        bad |= wrong > 0 || er;
    }
    printf("VSEL %s\n", bad ? "FAIL" : "PASS"); return bad;
}
