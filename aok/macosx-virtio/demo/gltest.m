/*
 * gltest.m -- one small picture for each feature of fixed-function OpenGL, to compare our GPU path
 * with Apple's renderer. Every scene has a context of its own, so one that goes to Apple's
 * renderer does not hide the next. A scene is drawn twice and read back the second time.
 * gltest [-aa] DIR [SCENE...] (-aa: four samples) writes DIR/SCENE.raw: width, height (big-endian), rows of ARGB from the top.
 * cc -O2 -o gltest gltest.m -framework Cocoa -framework OpenGL
 */
#import <Cocoa/Cocoa.h>
#include <OpenGL/gl.h>
#include <OpenGL/glext.h>
#include <OpenGL/glu.h>
#include <math.h>

enum { W = 256, H = 256 };
static void ortho(void) { glMatrixMode(GL_PROJECTION); glLoadIdentity(); glOrtho(0, W, 0, H, -1, 1); glMatrixMode(GL_MODELVIEW); glLoadIdentity(); }
static void persp(void) { glMatrixMode(GL_PROJECTION); glLoadIdentity(); gluPerspective(45, 1, 1, 30); glMatrixMode(GL_MODELVIEW); glLoadIdentity(); }
static void rect(float x, float y, float w, float h, float s, float t)
{
    glBegin(GL_QUADS); glTexCoord2f(0, 0); glVertex2f(x, y); glTexCoord2f(s, 0); glVertex2f(x + w, y);
    glTexCoord2f(s, t); glVertex2f(x + w, y + h); glTexCoord2f(0, t); glVertex2f(x, y + h); glEnd();
}
static void pixels(unsigned char *p, int n, int c)        /* n x n, c bytes a pixel */
{
    int x, y, i;
    for (y = 0; y < n; y++) for (x = 0; x < n; x++) for (i = 0; i < c; i++)
        *p++ = i == 3 || (c == 2 && i == 1) ? ((x + y) * 255 / (2 * n - 2)) : (((x * 8 / n) ^ (y * 8 / n)) & 1) ? 230 - i * 50 : 30 + i * 40 + x * 100 / n;
}
static GLuint texture(GLenum target, int n, GLint in, GLenum fmt, int c, GLint min)
{
    static unsigned char p[128 * 128 * 4]; GLuint t; int k;
    glGenTextures(1, &t); glBindTexture(target, t); glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    glTexParameteri(target, GL_TEXTURE_MIN_FILTER, min); glTexParameteri(target, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    if (min < 0x2700) { pixels(p, n, c); glTexImage2D(target, 0, in, n, n, 0, fmt, GL_UNSIGNED_BYTE, p); return t; }
    for (k = 0; n; k++, n /= 2) {        /* each level a colour of its own */
        int i; for (i = 0; i < n * n * 4; i++) p[i] = (i & 3) == 3 ? 255 : ((k + 1) >> (i & 3) & 1) ? 255 - ((i / 4 % n + i / 4 / n) & 1) * 60 : 40;
        glTexImage2D(target, k, GL_RGBA, n, n, 0, GL_RGBA, GL_UNSIGNED_BYTE, p);
    }
    return t;
}
static void torus(void)
{
    int i, j, k;
    for (i = 0; i < 24; i++) {
        glBegin(GL_QUAD_STRIP);
        for (j = 0; j <= 16; j++) for (k = 0; k < 2; k++) {
            float u = (i + k) * 6.2831853f / 24, v = j * 6.2831853f / 16, r = 1 + 0.45f * cosf(v);
            glColor3f(0.5f + 0.5f * cosf(u), 0.6f, 0.5f + 0.5f * sinf(v)); glVertex3f(cosf(u) * r, sinf(u) * r, 0.45f * sinf(v));
        }
        glEnd();
    }
}
static void turned(void) { persp(); glTranslatef(0, 0, -4.2f); glRotatef(50, 1, 0.4f, 0); }

static void s_stencil(void)
{
    ortho(); glEnable(GL_STENCIL_TEST); glStencilFunc(GL_ALWAYS, 1, 255); glStencilOp(GL_KEEP, GL_KEEP, GL_REPLACE);
    glColor3f(.2f, .2f, .5f); glBegin(GL_TRIANGLES); glVertex2f(20, 20); glVertex2f(230, 40); glVertex2f(120, 230); glEnd();
    glStencilOp(GL_KEEP, GL_KEEP, GL_INCR); rect(90, 60, 60, 60, 1, 1);
    glStencilOp(GL_KEEP, GL_KEEP, GL_KEEP); glStencilFunc(GL_EQUAL, 1, 255); glColor3f(1, .6f, 0); rect(0, 40, W, 110, 1, 1);
    glStencilFunc(GL_EQUAL, 2, 255); glColor3f(0, 1, .4f); rect(0, 0, W, H, 1, 1);
}
static void s_stencil2(void)       /* shadow volume style: the two sides, depth failing */
{
    turned(); glEnable(GL_DEPTH_TEST); torus();
    glEnable(GL_STENCIL_TEST); glDepthMask(0); glColorMask(0, 0, 0, 0); glStencilFunc(GL_ALWAYS, 0, 255); glEnable(GL_CULL_FACE);
    glTranslatef(.4f, .2f, .3f); glCullFace(GL_BACK); glStencilOp(GL_KEEP, GL_INCR, GL_KEEP); torus();
    glCullFace(GL_FRONT); glStencilOp(GL_KEEP, GL_DECR, GL_KEEP); torus(); glDisable(GL_CULL_FACE);
    glColorMask(1, 1, 1, 1); glStencilFunc(GL_NOTEQUAL, 0, 255); glDisable(GL_DEPTH_TEST); ortho(); glColor3f(1, 0, 0); rect(0, 0, W, H, 1, 1); glDepthMask(1);
}
static void s_scissor(void)
{
    ortho(); glEnable(GL_SCISSOR_TEST); glScissor(30, 50, 120, 90); glClearColor(.6f, .2f, .1f, 1); glClear(GL_COLOR_BUFFER_BIT);
    glScissor(80, 100, 150, 140); glColor3f(.2f, .8f, .9f); glBegin(GL_TRIANGLES); glVertex2f(10, 10); glVertex2f(250, 60); glVertex2f(130, 250); glEnd();
}
static void s_alpha(void)
{
    ortho(); texture(GL_TEXTURE_2D, 64, GL_RGBA, GL_RGBA, 4, GL_LINEAR); glEnable(GL_TEXTURE_2D); glEnable(GL_ALPHA_TEST);
    glAlphaFunc(GL_GREATER, .5f); rect(10, 10, 110, 110, 1, 1); glAlphaFunc(GL_LESS, .4f); rect(135, 10, 110, 110, 1, 1);
    glAlphaFunc(GL_GEQUAL, .25f); rect(10, 135, 110, 110, 2, 2); glAlphaFunc(GL_NEVER, 0); rect(135, 135, 110, 110, 1, 1);
}
static void s_cull(void)
{
    int i; glEnable(GL_CULL_FACE); glEnable(GL_DEPTH_TEST);
    for (i = 0; i < 4; i++) { glViewport((i & 1) * W / 2, (i >> 1) * H / 2, W / 2, H / 2); turned(); glCullFace(i & 1 ? GL_FRONT : GL_BACK); glFrontFace(i & 2 ? GL_CW : GL_CCW); torus(); }
}
static void s_fog(void)
{
    static const GLint m[4] = { GL_LINEAR, GL_EXP, GL_EXP2, GL_LINEAR }; static const GLfloat c[4] = { .8f, .85f, .5f, 1 }; int i;
    glEnable(GL_DEPTH_TEST); glEnable(GL_FOG); glFogfv(GL_FOG_COLOR, c); glFogf(GL_FOG_START, 3); glFogf(GL_FOG_END, 6); glFogf(GL_FOG_DENSITY, .25f);
    texture(GL_TEXTURE_2D, 64, GL_RGB, GL_RGB, 3, GL_LINEAR);
    for (i = 0; i < 4; i++) {
        glViewport((i & 1) * W / 2, (i >> 1) * H / 2, W / 2, H / 2); glFogi(GL_FOG_MODE, m[i]); turned();
        if (i < 3) torus();
        else { glEnable(GL_TEXTURE_2D); glColor3f(1, 1, 1); glBegin(GL_QUADS); glTexCoord2f(0, 0); glVertex3f(-2, -2, 0); glTexCoord2f(3, 0); glVertex3f(2, -2, 0); glTexCoord2f(3, 3); glVertex3f(2, 2, 0); glTexCoord2f(0, 3); glVertex3f(-2, 2, 0); glEnd(); }
    }
}
static void s_mipmap(void)
{
    int i; glEnable(GL_TEXTURE_2D);
    for (i = 0; i < 4; i++) {
        texture(GL_TEXTURE_2D, 64, GL_RGBA, GL_RGBA, 4, GL_NEAREST_MIPMAP_NEAREST + i);
        glViewport((i & 1) * W / 2, (i >> 1) * H / 2, W / 2, H / 2); persp(); glColor3f(1, 1, 1);
        glBegin(GL_QUADS); glTexCoord2f(0, 0); glVertex3f(-2, -1, -2.5f); glTexCoord2f(4, 0); glVertex3f(2, -1, -2.5f); glTexCoord2f(4, 24); glVertex3f(2, .8f, -25); glTexCoord2f(0, 24); glVertex3f(-2, .8f, -25); glEnd();
    }
}
static void s_env(void)        /* across: the base format; up: the environment */
{
    static const GLint in[6] = { GL_RGBA, GL_RGB, GL_ALPHA, GL_LUMINANCE, GL_LUMINANCE_ALPHA, GL_INTENSITY };
    static const GLenum f[6] = { GL_RGBA, GL_RGB, GL_ALPHA, GL_LUMINANCE, GL_LUMINANCE_ALPHA, GL_LUMINANCE };
    static const int c[6] = { 4, 3, 1, 1, 2, 1 }; static const GLint e[5] = { GL_MODULATE, GL_REPLACE, GL_BLEND, GL_ADD, GL_DECAL };
    static const GLfloat k[4] = { .9f, .3f, .1f, .5f }; int i, j;
    ortho(); glEnable(GL_TEXTURE_2D); glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    for (i = 0; i < 6; i++) {
        texture(GL_TEXTURE_2D, 32, in[i], f[i], c[i], GL_LINEAR); glTexEnvfv(GL_TEXTURE_ENV, GL_TEXTURE_ENV_COLOR, k);
        for (j = 0; j < (i < 2 ? 5 : 4); j++) { glTexEnvi(GL_TEXTURE_ENV, GL_TEXTURE_ENV_MODE, e[j]); glColor4f(.4f, .7f, .9f, .8f); rect(4 + i * 42, 4 + j * 50, 38, 46, 1, 1); }
    }
}
static void two(GLint env)
{
    ortho(); glActiveTexture(GL_TEXTURE0); texture(GL_TEXTURE_2D, 64, GL_RGB, GL_RGB, 3, GL_LINEAR); glEnable(GL_TEXTURE_2D);
    glActiveTexture(GL_TEXTURE1); texture(GL_TEXTURE_2D, 32, GL_LUMINANCE, GL_LUMINANCE, 1, GL_LINEAR); glEnable(GL_TEXTURE_2D); glTexEnvi(GL_TEXTURE_ENV, GL_TEXTURE_ENV_MODE, env);
    glColor3f(1, .9f, .8f); glBegin(GL_QUADS);
#define T2(a, b, x, y) glMultiTexCoord2f(GL_TEXTURE0, a, b); glMultiTexCoord2f(GL_TEXTURE1, (a) * .4f, (b) * .3f); glVertex2f(x, y)
    T2(0, 0, 20, 20); T2(2, 0, 240, 30); T2(2, 2, 220, 240); T2(0, 2, 10, 220); glEnd();
}
static void s_two(void) { two(GL_MODULATE); }
static void s_twoadd(void) { two(GL_ADD); }
static void s_onlyunit1(void) { two(GL_MODULATE); glActiveTexture(GL_TEXTURE0); glDisable(GL_TEXTURE_2D); glColor3f(.5f, 1, .5f); glBegin(GL_QUADS); T2(0, 0, 60, 60); T2(2, 0, 190, 60); T2(2, 2, 190, 190); T2(0, 2, 60, 190); glEnd(); }
static void s_rect(void) { ortho(); texture(GL_TEXTURE_RECTANGLE_ARB, 100, GL_RGBA, GL_RGBA, 4, GL_LINEAR); glEnable(GL_TEXTURE_RECTANGLE_ARB); rect(20, 20, 200, 180, 100, 90); }
static void s_tex1d(void)
{
    static unsigned char p[32 * 4]; GLuint t; ortho(); pixels(p, 5, 4); glGenTextures(1, &t); glBindTexture(GL_TEXTURE_1D, t);
    glTexParameteri(GL_TEXTURE_1D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexImage1D(GL_TEXTURE_1D, 0, GL_RGBA, 16, 0, GL_RGBA, GL_UNSIGNED_BYTE, p);
    glEnable(GL_TEXTURE_1D); rect(20, 20, 200, 180, 2, 1);
}
static void s_formats(void)
{
    static const struct { GLint in; GLenum f, t; } a[8] = {
        { GL_RGB, GL_RGB, GL_UNSIGNED_SHORT_5_6_5 }, { GL_RGBA, GL_RGBA, GL_UNSIGNED_SHORT_4_4_4_4 }, { GL_RGBA, GL_BGRA, GL_UNSIGNED_SHORT_1_5_5_5_REV },
        { GL_RGBA, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV }, { GL_RGBA, GL_BGRA, GL_UNSIGNED_BYTE }, { GL_RGBA8, GL_RGBA, GL_UNSIGNED_INT_8_8_8_8 },
        { GL_RGB5, GL_RGB, GL_UNSIGNED_BYTE }, { GL_RGBA, GL_ABGR_EXT, GL_UNSIGNED_BYTE } };
    static unsigned char p[32 * 32 * 4]; int i;
    ortho(); glEnable(GL_TEXTURE_2D); glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA); pixels(p, 32, 4);
    for (i = 0; i < 8; i++) {
        texture(GL_TEXTURE_2D, 32, GL_RGB, GL_RGB, 3, GL_LINEAR);
        glTexImage2D(GL_TEXTURE_2D, 0, a[i].in, 32, 32, 0, a[i].f, a[i].t, p); glColor4f(1, 1, 1, 1); rect(4 + (i & 3) * 63, 20 + (i >> 2) * 110, 58, 90, 1, 1);
    }
}
static void s_subimage(void)
{
    static unsigned char p[16 * 16 * 4]; ortho(); texture(GL_TEXTURE_2D, 64, GL_RGBA, GL_RGBA, 4, GL_NEAREST); glEnable(GL_TEXTURE_2D); rect(5, 60, 120, 120, 1, 1);
    memset(p, 200, sizeof p); glTexSubImage2D(GL_TEXTURE_2D, 0, 10, 20, 16, 16, GL_RGBA, GL_UNSIGNED_BYTE, p); rect(130, 60, 120, 120, 1, 1);
}
static void s_lines(void)
{
    int i, m; static const GLenum k[3] = { GL_LINES, GL_LINE_STRIP, GL_LINE_LOOP }; ortho();
    for (m = 0; m < 3; m++) for (i = 0; i < 5; i++) {
        glLineWidth(i < 3 ? 1 : i == 3 ? 2 : 5); glBegin(k[m]);
        glColor3f(1, .3f, .2f); glVertex2f(8.5f + m * 84, 12.5f + i * 48); glColor3f(.2f, 1, .4f); glVertex2f(70.5f + m * 84, 20.5f + i * 48);
        glColor3f(.4f, .5f, 1); glVertex2f(60.5f + m * 84, 50.5f + i * 48); glColor3f(1, 1, 1); glVertex2f(14.5f + m * 84, 40.5f + i * 48); glEnd();
    }
}
static void s_stipple(void) { int i; ortho(); glEnable(GL_LINE_STIPPLE); for (i = 0; i < 8; i++) { glLineStipple(1 + i / 3, 0x3f07); glLineWidth(1 + i / 4); glColor3f(1, 1, i / 8.f); glBegin(GL_LINE_STRIP); glVertex2f(10, 10 + i * 28); glVertex2f(150, 24 + i * 28); glVertex2f(246, 10 + i * 28); glEnd(); } }
static void s_points(void) { int i; ortho(); for (i = 0; i < 9; i++) { glPointSize(1 + i); glColor3f(1, i / 9.f, 1 - i / 9.f); glBegin(GL_POINTS); glVertex2f(20 + i * 26, 60); glVertex2f(20.5f + i * 26, 120.5f); glVertex2f(20.3f + i * 26, 180.7f); glEnd(); } }
static void s_smooth(void)
{
    int i; ortho(); glEnable(GL_LINE_SMOOTH); glEnable(GL_POINT_SMOOTH); glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    for (i = 0; i < 8; i++) { glLineWidth(1 + i * .5f); glColor4f(1, 1, .5f, 1); glBegin(GL_LINES); glVertex2f(20, 20 + i * 14); glVertex2f(180, 60 + i * 20); glEnd(); glPointSize(2 + i * 2); glBegin(GL_POINTS); glVertex2f(220, 20 + i * 28); glEnd(); }
}
static void s_wire(void)
{
    int i; glEnable(GL_DEPTH_TEST);
    for (i = 0; i < 4; i++) {
        glViewport((i & 1) * W / 2, (i >> 1) * H / 2, W / 2, H / 2); turned();
        if (i == 0) { glPolygonMode(GL_FRONT_AND_BACK, GL_LINE); torus(); }
        if (i == 1) { glPolygonMode(GL_FRONT_AND_BACK, GL_POINT); glPointSize(3); torus(); }
        if (i == 2) { glPolygonMode(GL_FRONT, GL_LINE); glPolygonMode(GL_BACK, GL_FILL); torus(); }
        if (i == 3) { glPolygonMode(GL_FRONT_AND_BACK, GL_FILL); glEnable(GL_POLYGON_OFFSET_FILL); glPolygonOffset(1, 1); torus(); glDisable(GL_POLYGON_OFFSET_FILL); glPolygonMode(GL_FRONT_AND_BACK, GL_LINE); glDisableClientState(GL_COLOR_ARRAY); glDepthFunc(GL_LEQUAL); glScalef(1, 1, 1); torus(); }
    }
}
static void s_offset(void)
{
    glEnable(GL_DEPTH_TEST); turned(); glBegin(GL_QUADS); glColor3f(.2f, .3f, .8f); glVertex3f(-1.5f, -1.5f, 0); glVertex3f(1.5f, -1.5f, 0); glVertex3f(1.5f, 1.5f, 0); glVertex3f(-1.5f, 1.5f, 0); glEnd();
    glEnable(GL_POLYGON_OFFSET_FILL); glPolygonOffset(-1, -2); glColor3f(1, .8f, .2f); glBegin(GL_TRIANGLES); glVertex3f(-1.2f, -1, 0); glVertex3f(1.1f, -.7f, 0); glVertex3f(.2f, 1.2f, 0); glEnd();
    glPolygonOffset(2, 2); glColor3f(1, 0, 0); glBegin(GL_TRIANGLES); glVertex3f(-1.4f, 1.4f, 0); glVertex3f(1.4f, 1.4f, 0); glVertex3f(0, -1.4f, 0); glEnd();
}
static void s_flat(void)
{
    static const GLenum k[8] = { GL_TRIANGLES, GL_TRIANGLE_STRIP, GL_TRIANGLE_FAN, GL_QUADS, GL_QUAD_STRIP, GL_POLYGON, GL_LINE_STRIP, GL_LINE_LOOP }; int i, j; ortho(); glShadeModel(GL_FLAT); glLineWidth(3);
    for (i = 0; i < 8; i++) { glBegin(k[i]); for (j = 0; j < 8; j++) {
        float a = j * 6.2831853f / 8, x = 32 + (i & 3) * 64, y = 64 + (i >> 2) * 128; glColor3f(j & 1, (j >> 1) & 1, .3f + .1f * j);
        if (i == 1 || i == 4) glVertex2f(x - 24 + (j & 1) * 48, y - 50 + (j >> 1) * 32); else glVertex2f(x + 28 * cosf(a), y + 50 * sinf(a)); } glEnd(); }
}
static void s_mask(void) { ortho(); glColorMask(1, 0, 0, 1); glColor3f(1, 1, 1); rect(20, 20, 120, 120, 1, 1); glColorMask(0, 1, 1, 0); glColor3f(.7f, .9f, .6f); rect(80, 80, 150, 150, 1, 1); glColorMask(1, 1, 1, 1); }
static void s_blend(void)
{
    static const GLenum s[8] = { GL_ONE, GL_DST_COLOR, GL_ONE_MINUS_DST_COLOR, GL_SRC_ALPHA_SATURATE, GL_CONSTANT_COLOR, GL_ONE, GL_ONE, GL_ONE }, d[8] = { GL_ONE, GL_ZERO, GL_ONE, GL_ONE, GL_ONE_MINUS_CONSTANT_ALPHA, GL_ONE, GL_ONE, GL_ONE },
        e[8] = { GL_FUNC_ADD, GL_FUNC_ADD, GL_FUNC_ADD, GL_FUNC_ADD, GL_FUNC_ADD, GL_FUNC_SUBTRACT, GL_FUNC_REVERSE_SUBTRACT, GL_MAX }; int i; ortho();
    glColor4f(.5f, .3f, .7f, .6f); rect(0, 60, W, 60, 1, 1); glColor4f(.2f, .8f, .3f, .3f); rect(0, 140, W, 60, 1, 1); glEnable(GL_BLEND); glBlendColor(.3f, .6f, .9f, .4f);
    for (i = 0; i < 8; i++) { glBlendFunc(s[i], d[i]); glBlendEquation(e[i]); glColor4f(.6f, .4f, .2f, .5f); rect(4 + i * 32, 20, 24, 210, 1, 1); }
    glBlendEquation(GL_FUNC_ADD); glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE, GL_ZERO, GL_ONE); rect(0, 210, W, 30, 1, 1);
}
static void s_logic(void) { ortho(); glColor3f(.5f, .3f, .7f); rect(30, 30, 150, 150, 1, 1); glEnable(GL_COLOR_LOGIC_OP); glLogicOp(GL_XOR); glColor3f(1, 1, 1); rect(90, 90, 140, 140, 1, 1); }
static void s_drawpixels(void)
{
    static unsigned char p[64 * 64 * 4]; static const GLubyte b[8] = { 0x81, 0x42, 0x24, 0x18, 0x18, 0x24, 0x42, 0x81 }; int i; ortho(); pixels(p, 64, 4); glColor3f(.3f, .5f, .3f); rect(20, 20, 200, 200, 1, 1);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1); glRasterPos2i(40, 40); glDrawPixels(64, 64, GL_RGBA, GL_UNSIGNED_BYTE, p);
    glColor3f(1, 1, 0); glRasterPos2i(130, 60); for (i = 0; i < 6; i++) glBitmap(8, 8, 0, 0, 12, 4, b); glRasterPos2i(130, 130); glCopyPixels(40, 40, 64, 64, GL_COLOR);
    glColor3f(1, .2f, .2f); rect(60, 80, 90, 70, 1, 1);
}
static void s_copytex(void) { ortho(); glColor3f(.9f, .5f, .3f); rect(10, 10, 40, 50, 1, 1); glColor3f(.2f, .5f, 1); rect(30, 30, 30, 30, 1, 1); texture(GL_TEXTURE_2D, 64, GL_RGBA, GL_RGBA, 4, GL_LINEAR); glCopyTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 0, 0, 64, 64); glEnable(GL_TEXTURE_2D); glColor3f(1, 1, 1); rect(90, 90, 150, 150, 1, 1); }
static void s_combine(void)
{
    ortho(); texture(GL_TEXTURE_2D, 64, GL_RGBA, GL_RGBA, 4, GL_LINEAR); glEnable(GL_TEXTURE_2D); glTexEnvi(GL_TEXTURE_ENV, GL_TEXTURE_ENV_MODE, GL_COMBINE);
    glTexEnvi(GL_TEXTURE_ENV, GL_COMBINE_RGB, GL_INTERPOLATE); glTexEnvi(GL_TEXTURE_ENV, GL_SOURCE0_RGB, GL_TEXTURE); glTexEnvi(GL_TEXTURE_ENV, GL_SOURCE1_RGB, GL_PRIMARY_COLOR); glTexEnvi(GL_TEXTURE_ENV, GL_SOURCE2_RGB, GL_TEXTURE); glTexEnvi(GL_TEXTURE_ENV, GL_OPERAND2_RGB, GL_SRC_ALPHA);
    glColor3f(1, .6f, .1f); rect(20, 20, 200, 200, 1, 1);
}
static void s_specular(void)
{
    static const GLfloat pos[4] = { 1, 1, 2, 0 }, sp[4] = { 1, 1, 1, 1 }; persp(); glTranslatef(0, 0, -4); texture(GL_TEXTURE_2D, 64, GL_RGB, GL_RGB, 3, GL_LINEAR); glEnable(GL_TEXTURE_2D); glEnable(GL_DEPTH_TEST);
    glEnable(GL_LIGHTING); glEnable(GL_LIGHT0); glLightfv(GL_LIGHT0, GL_POSITION, pos); glMaterialfv(GL_FRONT, GL_SPECULAR, sp); glMaterialf(GL_FRONT, GL_SHININESS, 20); glLightModeli(GL_LIGHT_MODEL_COLOR_CONTROL, GL_SEPARATE_SPECULAR_COLOR);
    GLUquadric *q = gluNewQuadric(); gluQuadricTexture(q, 1); gluSphere(q, 1.3, 32, 24); gluDeleteQuadric(q);
}
static void s_pstipple(void) { static GLubyte p[128]; int i; for (i = 0; i < 128; i++) p[i] = (i / 4) & 2 ? 0xcc : 0x33; ortho(); glEnable(GL_POLYGON_STIPPLE); glPolygonStipple(p); glColor3f(1, .7f, .2f); rect(20, 20, 200, 200, 1, 1); }
static void s_program(void)
{
    static const char f[] = "!!ARBfp1.0\nTEMP t; MUL t, fragment.position, 0.0039; MOV t.w, 1; MOV result.color, t; END\n"; GLuint p; ortho(); glColor3f(.5f, .1f, .1f); rect(0, 0, 90, 90, 1, 1);
    glGenProgramsARB(1, &p); glBindProgramARB(GL_FRAGMENT_PROGRAM_ARB, p); glProgramStringARB(GL_FRAGMENT_PROGRAM_ARB, GL_PROGRAM_FORMAT_ASCII_ARB, sizeof f - 1, f); glEnable(GL_FRAGMENT_PROGRAM_ARB); rect(40, 40, 180, 180, 1, 1);
}
static void s_fbo(void)
{
    GLuint t, f; ortho(); glColor3f(.5f, .4f, .1f); rect(0, 0, 200, 90, 1, 1); t = texture(GL_TEXTURE_2D, 128, GL_RGBA, GL_RGBA, 4, GL_LINEAR);
    glGenFramebuffersEXT(1, &f); glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, f); glFramebufferTexture2DEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT, GL_TEXTURE_2D, t, 0);
    glClearColor(0, .4f, .2f, 1); glClear(GL_COLOR_BUFFER_BIT); glColor3f(1, 1, .3f); glBegin(GL_TRIANGLES); glVertex2f(10, 10); glVertex2f(120, 20); glVertex2f(60, 110); glEnd();
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, 0); glEnable(GL_TEXTURE_2D); glColor3f(1, 1, 1); rect(100, 100, 140, 140, 1, 1);
}
static void s_depth(void)       /* every depth function, a depth range, a partial clear */
{
    int i; ortho(); glEnable(GL_DEPTH_TEST); glColor3f(.3f, .3f, .3f); glBegin(GL_QUADS); glVertex3f(0, 0, -.5f); glVertex3f(W, 0, -.5f); glVertex3f(W, H, .5f); glVertex3f(0, H, .5f); glEnd();
    for (i = 0; i < 8; i++) { glDepthFunc(GL_NEVER + i); glColor3f(1, i / 8.f, .2f); glBegin(GL_QUADS); glVertex3f(4 + i * 32, 10, 0); glVertex3f(28 + i * 32, 10, 0); glVertex3f(28 + i * 32, 200, 0); glVertex3f(4 + i * 32, 200, 0); glEnd(); }
    glDepthFunc(GL_LESS); glClearDepth(.4); glClear(GL_DEPTH_BUFFER_BIT); glDepthRange(.2, .8); glColor3f(0, .5f, 1); glBegin(GL_TRIANGLES); glVertex3f(20, 150, .9f); glVertex3f(240, 150, -.9f); glVertex3f(130, 250, 0); glEnd();
}
static struct { const char *name; void (*draw)(void); } scenes[] = {
#define S(n) { #n, s_##n }
    S(stencil), S(stencil2), S(scissor), S(alpha), S(cull), S(fog), S(mipmap), S(env), S(two), S(twoadd), S(onlyunit1), S(rect), S(tex1d), S(formats), S(subimage), S(lines), S(stipple), S(points), S(smooth),
    S(wire), S(offset), S(flat), S(mask), S(blend), S(logic), S(drawpixels), S(copytex), S(combine), S(specular), S(pstipple), S(program), S(fbo), S(depth) };

int main(int argc, const char **argv)
{
    NSAutoreleasePool *pool = [NSAutoreleasePool new]; unsigned s, y; int i, pass;
    int aa = argc > 1 && !strcmp(argv[1], "-aa");
    argc -= aa; argv += aa;
    if (argc < 2) return 1;
    [NSApplication sharedApplication];
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(60, 100, W, H) styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
    NSOpenGLPixelFormatAttribute a[] = { NSOpenGLPFADoubleBuffer, NSOpenGLPFADepthSize, 24, NSOpenGLPFAStencilSize, 8, NSOpenGLPFAColorSize, 24, NSOpenGLPFAAlphaSize, 8, aa ? NSOpenGLPFASampleBuffers : 0, 1, NSOpenGLPFASamples, 4, 0 };
    NSOpenGLPixelFormat *f = [[NSOpenGLPixelFormat alloc] initWithAttributes:a];
    NSView *v = [w contentView]; [w setTitle:@"gltest"]; [w setLevel:NSFloatingWindowLevel]; [w orderFrontRegardless];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
    for (s = 0; s < sizeof scenes / sizeof *scenes; s++) {
        int want = argc == 2;
        for (i = 2; i < argc; i++) want |= !strcmp(argv[i], scenes[s].name);
        if (!want) continue;
        for (pass = 0; pass < 2; pass++) {       /* a new context for each, so the first pass is a second context */
            NSOpenGLContext *c = [[NSOpenGLContext alloc] initWithFormat:f shareContext:nil];
            unsigned px[W * H], hd[2] = { NSSwapHostIntToBig(W), NSSwapHostIntToBig(H) }; char p[512]; FILE *o; GLenum e;
            fprintf(stderr, "%s%s\n", scenes[s].name, pass ? "" : " (first)");
            [c setView:v]; [c makeCurrentContext]; [c update]; glViewport(0, 0, W, H);
            glClearColor(.1f, .12f, .2f, 1); glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT | GL_STENCIL_BUFFER_BIT); glColor3f(1, 1, 1);
            scenes[s].draw();
            glPixelStorei(GL_PACK_ALIGNMENT, 4); glReadPixels(0, 0, W, H, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV, px);
            if ((e = glGetError())) printf("%s: error %x\n", scenes[s].name, e);
            [c flushBuffer];
            snprintf(p, sizeof p, "%s/%s.raw", argv[1], scenes[s].name);
            if (pass && (o = fopen(p, "w"))) { fwrite(hd, 4, 2, o); for (y = H; y-- > 0; ) fwrite(px + y * W, 4, W, o); fclose(o); }
            [NSOpenGLContext clearCurrentContext]; [c clearDrawable]; [c release];
        }
    }
    [pool release];
    return 0;
}
