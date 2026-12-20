/* ffgl: fixed-function GL on the GPU with no window (EGL on GBM, a desktop GL
 * compatibility context, an FBO). Each case draws a full-window quad in one
 * fixed-function state and reads back the centre pixel; black means the host
 * dropped the draw (virgl on ANGLE: "Dropping rendering due to missing shaders"). */
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GL/gl.h>
#include <GL/glext.h>
#include <gbm.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

static void (*GenFB)(GLsizei, GLuint *); static void (*BindFB)(GLenum, GLuint);
static void (*FBTex)(GLenum, GLenum, GLenum, GLuint, GLint); static void (*ActTex)(GLenum);
static void (*CliTex)(GLenum); static void (*MTC2)(GLenum, GLfloat, GLfloat);

static void quad(void) {
    glBegin(GL_QUADS);
    glNormal3f(0, 0, 1);
    glTexCoord2f(0, 0); glVertex2f(-1, -1); glTexCoord2f(1, 0); glVertex2f(1, -1);
    glTexCoord2f(1, 1); glVertex2f(1, 1);   glTexCoord2f(0, 1); glVertex2f(-1, 1);
    glEnd();
}
static GLuint tex_white(void) {
    GLuint t; unsigned char px[4*4*4]; memset(px, 255, sizeof px);
    glGenTextures(1, &t); glBindTexture(GL_TEXTURE_2D, t);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 4, 4, 0, GL_RGBA, GL_UNSIGNED_BYTE, px);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    return t;
}
static void reset(void) {
    glDisable(GL_LIGHTING); glDisable(GL_LIGHT0); glDisable(GL_COLOR_MATERIAL); glDisable(GL_FOG);
    glDisable(GL_TEXTURE_GEN_S); glDisable(GL_TEXTURE_GEN_T);
    for (int u = 1; u >= 0; u--) { ActTex(GL_TEXTURE0 + u); glDisable(GL_TEXTURE_2D); }
    glDisableClientState(GL_VERTEX_ARRAY); glDisableClientState(GL_COLOR_ARRAY);
    glDisableClientState(GL_NORMAL_ARRAY); glDisableClientState(GL_TEXTURE_COORD_ARRAY);
    glColor4f(0, 1, 0, 1);
    glClearColor(0, 0, 0, 1); glClear(GL_COLOR_BUFFER_BIT);
}
static int report(const char *name) {
    unsigned char p[4] = {0}; glFinish();
    glReadPixels(32, 32, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, p);
    int ok = p[0] | p[1] | p[2];
    printf("FFGL %-14s %s %02x%02x%02x err=%x\n", name, ok ? "DRAWN" : "BLACK", p[0], p[1], p[2], glGetError());
    return ok;
}
int main(int argc, char **argv) {
    const char *dev = argc > 1 ? argv[1] : "/dev/dri/renderD128";
    int fd = open(dev, O_RDWR); if (fd < 0) { perror(dev); return 2; }
    struct gbm_device *g = gbm_create_device(fd);
    EGLDisplay d = eglGetPlatformDisplay(EGL_PLATFORM_GBM_KHR, g, NULL);
    if (!eglInitialize(d, NULL, NULL)) { puts("FFGL no egl"); return 2; }
    eglBindAPI(EGL_OPENGL_API);
    EGLint ca[] = { EGL_RENDERABLE_TYPE, EGL_OPENGL_BIT, EGL_NONE }; EGLConfig c; EGLint n;
    eglChooseConfig(d, ca, &c, 1, &n);
    EGLContext x = eglCreateContext(d, n ? c : NULL, EGL_NO_CONTEXT, NULL);
    if (!x || !eglMakeCurrent(d, EGL_NO_SURFACE, EGL_NO_SURFACE, x)) { puts("FFGL no context"); return 2; }
    printf("FFGL renderer %s | %s\n", glGetString(GL_RENDERER), glGetString(GL_VERSION));
    GenFB = (void *)eglGetProcAddress("glGenFramebuffers"); BindFB = (void *)eglGetProcAddress("glBindFramebuffer");
    FBTex = (void *)eglGetProcAddress("glFramebufferTexture2D"); ActTex = (void *)eglGetProcAddress("glActiveTexture");
    CliTex = (void *)eglGetProcAddress("glClientActiveTexture"); MTC2 = (void *)eglGetProcAddress("glMultiTexCoord2f");
    GLuint ct, fb; glGenTextures(1, &ct); glBindTexture(GL_TEXTURE_2D, ct);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 64, 64, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
    GenFB(1, &fb); BindFB(GL_FRAMEBUFFER, fb); FBTex(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, ct, 0);
    glViewport(0, 0, 64, 64);
    GLuint wt = tex_white();
    int bad = 0;
    reset(); quad(); bad += !report("plain");
    reset(); glEnable(GL_LIGHTING); glEnable(GL_LIGHT0); quad(); bad += !report("lighting");
    reset(); glEnable(GL_LIGHTING); glEnable(GL_LIGHT0); glEnable(GL_COLOR_MATERIAL); quad(); bad += !report("colormaterial");
    reset(); glEnable(GL_FOG); glFogi(GL_FOG_MODE, GL_LINEAR); glFogf(GL_FOG_END, 10); quad(); bad += !report("fog");
    reset(); ActTex(GL_TEXTURE0); glEnable(GL_TEXTURE_2D); glBindTexture(GL_TEXTURE_2D, wt); quad(); bad += !report("texture");
    reset(); ActTex(GL_TEXTURE0); glEnable(GL_TEXTURE_2D); glBindTexture(GL_TEXTURE_2D, wt);
    glEnable(GL_TEXTURE_GEN_S); glEnable(GL_TEXTURE_GEN_T);
    glTexGeni(GL_S, GL_TEXTURE_GEN_MODE, GL_SPHERE_MAP); glTexGeni(GL_T, GL_TEXTURE_GEN_MODE, GL_SPHERE_MAP); quad(); bad += !report("texgen");
    reset(); for (int u = 0; u < 2; u++) { ActTex(GL_TEXTURE0 + u); glEnable(GL_TEXTURE_2D); glBindTexture(GL_TEXTURE_2D, wt); }
    glBegin(GL_QUADS); float v[4][2] = {{-1,-1},{1,-1},{1,1},{-1,1}};
    for (int i = 0; i < 4; i++) { MTC2(GL_TEXTURE0, v[i][0], v[i][1]); MTC2(GL_TEXTURE1, v[i][1], v[i][0]); glVertex2fv(v[i]); }
    glEnd(); bad += !report("multitexture");
    reset(); { static float va[8] = {-1,-1, 1,-1, 1,1, -1,1}, cola[16] = {0,1,0,1, 0,1,0,1, 0,1,0,1, 0,1,0,1},
                 ta[8] = {0,0, 1,0, 1,1, 0,1}, na[12] = {0,0,1, 0,0,1, 0,0,1, 0,0,1};
      glEnableClientState(GL_VERTEX_ARRAY); glVertexPointer(2, GL_FLOAT, 0, va);
      glEnableClientState(GL_COLOR_ARRAY); glColorPointer(4, GL_FLOAT, 0, cola);
      glEnableClientState(GL_NORMAL_ARRAY); glNormalPointer(GL_FLOAT, 0, na);
      for (int u = 0; u < 2; u++) { CliTex(GL_TEXTURE0 + u); glEnableClientState(GL_TEXTURE_COORD_ARRAY); glTexCoordPointer(2, GL_FLOAT, 0, ta);
                                    ActTex(GL_TEXTURE0 + u); glEnable(GL_TEXTURE_2D); glBindTexture(GL_TEXTURE_2D, wt); }
      glEnable(GL_LIGHTING); glEnable(GL_LIGHT0); glEnable(GL_COLOR_MATERIAL);
      glDrawArrays(GL_QUADS, 0, 4); CliTex(GL_TEXTURE1); glDisableClientState(GL_TEXTURE_COORD_ARRAY); CliTex(GL_TEXTURE0); }
    bad += !report("arrays-all");
    reset(); glEnable(GL_LIGHTING); glEnable(GL_LIGHT0); glBegin(GL_QUADS);
    { float m[4] = {0, 1, 0, 1}; float v[4][2] = {{-1,-1},{1,-1},{1,1},{-1,1}};
      for (int i = 0; i < 4; i++) { m[0] = i * 0.1f; glMaterialfv(GL_FRONT_AND_BACK, GL_AMBIENT_AND_DIFFUSE, m); glNormal3f(0,0,1); glVertex2fv(v[i]); } }
    glEnd(); bad += !report("material-in-begin");
    reset(); glEnable(GL_LIGHTING); glEnable(GL_LIGHT0); glLightModeli(GL_LIGHT_MODEL_TWO_SIDE, 1);
    glLightModeli(GL_LIGHT_MODEL_COLOR_CONTROL, GL_SEPARATE_SPECULAR_COLOR); quad(); bad += !report("twoside-sepspec");
    glLightModeli(GL_LIGHT_MODEL_TWO_SIDE, 0); glLightModeli(GL_LIGHT_MODEL_COLOR_CONTROL, GL_SINGLE_COLOR);
    reset(); glEnable(GL_LIGHTING); for (int l = 0; l < 8; l++) { float pos[4] = {0, 0, 1, 1}; glEnable(GL_LIGHT0 + l);
      glLightfv(GL_LIGHT0 + l, GL_POSITION, pos); glLightf(GL_LIGHT0 + l, GL_SPOT_CUTOFF, 60); glLightf(GL_LIGHT0 + l, GL_LINEAR_ATTENUATION, 0.1f); }
    glEnable(GL_NORMALIZE); quad(); bad += !report("8-spotlights");
    for (int l = 1; l < 8; l++) glDisable(GL_LIGHT0 + l); glDisable(GL_NORMALIZE);
    reset(); ActTex(GL_TEXTURE0); glEnable(GL_TEXTURE_2D); glBindTexture(GL_TEXTURE_2D, wt);
    glEnable(GL_TEXTURE_GEN_S); glEnable(GL_TEXTURE_GEN_T); glTexGeni(GL_S, GL_TEXTURE_GEN_MODE, GL_EYE_LINEAR); glTexGeni(GL_T, GL_TEXTURE_GEN_MODE, GL_OBJECT_LINEAR);
    glMatrixMode(GL_TEXTURE); glLoadIdentity(); glRotatef(30, 0, 0, 1); glMatrixMode(GL_MODELVIEW); quad();
    glMatrixMode(GL_TEXTURE); glLoadIdentity(); glMatrixMode(GL_MODELVIEW); bad += !report("texgen-eye-texmat");
    reset(); { double eq[4] = {0, 0, -1, 0.5}; glClipPlane(GL_CLIP_PLANE0, eq); glEnable(GL_CLIP_PLANE0); quad(); glDisable(GL_CLIP_PLANE0); }
    bad += !report("clipplane");
    reset(); { unsigned char bm[64*8]; memset(bm, 255, sizeof bm); glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
      glRasterPos2f(-1, -1); for (int y = 0; y < 64; y++) { glRasterPos2f(-1, -1 + y / 32.0f); glBitmap(64, 1, 0, 0, 0, 0, bm); } }
    bad += !report("bitmap");
    reset(); { static unsigned char px[64*64*4]; for (int i = 0; i < 64*64; i++) { px[i*4] = 0; px[i*4+1] = 255; px[i*4+2] = 0; px[i*4+3] = 255; }
      glRasterPos2f(-1, -1); glDrawPixels(64, 64, GL_RGBA, GL_UNSIGNED_BYTE, px); } bad += !report("drawpixels");
    reset(); { GLubyte st[128]; memset(st, 0xff, sizeof st); glPolygonStipple(st); glEnable(GL_POLYGON_STIPPLE); quad(); glDisable(GL_POLYGON_STIPPLE); }
    bad += !report("polystipple");
    reset(); glEnable(GL_LINE_STIPPLE); glLineStipple(1, 0xffff); glLineWidth(3); glBegin(GL_LINES);
    for (float y = -1; y <= 1; y += 0.01f) { glVertex2f(-1, y); glVertex2f(1, y); } glEnd(); glDisable(GL_LINE_STIPPLE); glLineWidth(1);
    bad += !report("linestipple");
    reset(); glEnable(GL_POINT_SPRITE); glTexEnvi(GL_POINT_SPRITE, GL_COORD_REPLACE, 1); glPointSize(64); glEnable(GL_POINT_SMOOTH);
    glBegin(GL_POINTS); glVertex2f(0, 0); glEnd(); glDisable(GL_POINT_SPRITE); glDisable(GL_POINT_SMOOTH); glPointSize(1);
    bad += !report("pointsprite");
    reset(); { void (*SC)(float, float, float) = (void *)eglGetProcAddress("glSecondaryColor3f"); glEnable(GL_COLOR_SUM);
      glColor4f(0, 0.5f, 0, 1); glBegin(GL_QUADS); float v[4][2] = {{-1,-1},{1,-1},{1,1},{-1,1}};
      for (int i = 0; i < 4; i++) { SC(0, 0.5f, 0); glVertex2fv(v[i]); } glEnd(); glDisable(GL_COLOR_SUM); }
    bad += !report("secondarycolor");
    reset(); glPolygonMode(GL_FRONT_AND_BACK, GL_LINE); glBegin(GL_TRIANGLES);
    for (float y = -1; y < 1; y += 0.02f) { glEdgeFlag(1); glVertex2f(-1, y); glEdgeFlag(0); glVertex2f(1, y); glEdgeFlag(1); glVertex2f(0, y + 0.01f); }
    glEnd(); glPolygonMode(GL_FRONT_AND_BACK, GL_FILL); bad += !report("edgeflag-lines");
    reset(); { GLuint l = glGenLists(1); glNewList(l, GL_COMPILE); glEnable(GL_LIGHTING); glEnable(GL_LIGHT0); glEnable(GL_COLOR_MATERIAL); quad(); glEndList(); glCallList(l); }
    bad += !report("displaylist");
    reset(); { void (*VA4)(GLuint, float, float, float, float) = (void *)eglGetProcAddress("glVertexAttrib4f");
      glBegin(GL_QUADS); float v[4][2] = {{-1,-1},{1,-1},{1,1},{-1,1}};
      for (int i = 0; i < 4; i++) { VA4(3, 0, 1, 0, 1); glColor4f(0,1,0,1); glVertex2fv(v[i]); } glEnd(); }
    bad += !report("generic-attrib");
    printf("FFGL done bad=%d\n", bad);
    return bad ? 1 : 0;
}
