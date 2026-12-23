/*
 * glbench.m -- an application's own OpenGL and nothing else: frames/s of three scenes in one
 * window. (QEDemo's cube cannot tell: its rate is that of the demo's floating windows.)
 *   cube   a lit, textured cube that fills the view, depth test
 *   fill   20 blended, textured layers over the whole view
 *   tris   a lit torus of 5760 small triangles, depth test
 * glbench [-size WxH] [-seconds N] [-dump DIR] [SCENE...]; -dump writes one fixed frame of each scene,
 * DIR/SCENE.raw: width, height (big-endian), rows of ARGB from the top.
 * cc -O2 -o glbench glbench.m -framework Cocoa -framework OpenGL
 */
#import <Cocoa/Cocoa.h>
#include <OpenGL/gl.h>
#include <OpenGL/glu.h>
#include <sys/time.h>
#include <sys/resource.h>

static double now(void) { struct timeval t; gettimeofday(&t, 0); return t.tv_sec + t.tv_usec / 1e6; }
static double cpu(void) { struct rusage r; getrusage(RUSAGE_SELF, &r); return r.ru_utime.tv_sec + r.ru_stime.tv_sec + (r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6; }
static int W = 640, H = 480;

static void setup(void)
{
    static unsigned char img[64 * 64 * 4];
    GLuint tex; int x, y; GLfloat pos[4] = { 2, 3, 4, 0 };
    for (y = 0; y < 64; y++) for (x = 0; x < 64; x++) {
        unsigned char *p = img + (y * 64 + x) * 4; int c = ((x >> 3) ^ (y >> 3)) & 1;
        p[0] = c ? 255 : 60 + x * 2; p[1] = c ? 220 : 90; p[2] = c ? 160 : 60 + y * 2; p[3] = 255;
    }
    glGenTextures(1, &tex); glBindTexture(GL_TEXTURE_2D, tex);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 64, 64, 0, GL_RGBA, GL_UNSIGNED_BYTE, img);
    glEnable(GL_LIGHT0); glEnable(GL_COLOR_MATERIAL); glEnable(GL_NORMALIZE); glLightfv(GL_LIGHT0, GL_POSITION, pos);
    glViewport(0, 0, W, H); glMatrixMode(GL_PROJECTION); glLoadIdentity(); gluPerspective(40, (double)W / H, 1, 20); glMatrixMode(GL_MODELVIEW);
    glClearColor(0.08f, 0.1f, 0.16f, 1);
}
static void cube(float a)
{
    static const GLfloat n[6][3] = {{0,0,1},{0,0,-1},{1,0,0},{-1,0,0},{0,1,0},{0,-1,0}};
    static const GLfloat v[6][4][3] = {
        {{-1,-1, 1},{ 1,-1, 1},{ 1, 1, 1},{-1, 1, 1}}, {{ 1,-1,-1},{-1,-1,-1},{-1, 1,-1},{ 1, 1,-1}},
        {{ 1,-1, 1},{ 1,-1,-1},{ 1, 1,-1},{ 1, 1, 1}}, {{-1,-1,-1},{-1,-1, 1},{-1, 1, 1},{-1, 1,-1}},
        {{-1, 1, 1},{ 1, 1, 1},{ 1, 1,-1},{-1, 1,-1}}, {{-1,-1,-1},{ 1,-1,-1},{ 1,-1, 1},{-1,-1, 1}}};
    static const GLfloat t[4][2] = {{0,0},{1,0},{1,1},{0,1}};
    int f, i;
    glEnable(GL_DEPTH_TEST); glEnable(GL_TEXTURE_2D); glEnable(GL_LIGHTING); glDisable(GL_BLEND);
    glLoadIdentity(); glTranslatef(0, 0, -4.2f); glRotatef(a, 1, 0, 0); glRotatef(a * 0.7f, 0, 1, 0);
    glBegin(GL_QUADS);
    for (f = 0; f < 6; f++) {
        glColor3f(0.6f + 0.4f * (f & 1), 0.6f + 0.2f * ((f >> 1) & 1), 0.7f); glNormal3fv(n[f]);
        for (i = 0; i < 4; i++) { glTexCoord2fv(t[i]); glVertex3fv(v[f][i]); }
    }
    glEnd();
}
static void fill(float a)
{
    int i;
    glDisable(GL_DEPTH_TEST); glEnable(GL_TEXTURE_2D); glDisable(GL_LIGHTING); glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    glLoadIdentity();
    glBegin(GL_QUADS);
    for (i = 0; i < 20; i++) {
        float o = a * 0.01f + i * 0.13f;
        glColor4f(1, 1 - i * 0.03f, 0.5f + i * 0.02f, 0.2f);
        glTexCoord2f(o, 0); glVertex3f(-3, -2, -5); glTexCoord2f(o + 2, 0); glVertex3f(3, -2, -5);
        glTexCoord2f(o + 2, 2); glVertex3f(3, 2, -5); glTexCoord2f(o, 2); glVertex3f(-3, 2, -5);
    }
    glEnd();
}
static void tris(float a)
{
    static GLuint list;
    int i, j, k;
    glEnable(GL_DEPTH_TEST); glDisable(GL_TEXTURE_2D); glEnable(GL_LIGHTING); glDisable(GL_BLEND);
    if (!list) {
        list = glGenLists(1); glNewList(list, GL_COMPILE);
        for (i = 0; i < 72; i++) {
            glBegin(GL_TRIANGLE_STRIP);
            for (j = 0; j <= 40; j++) for (k = 0; k < 2; k++) {
                float u = (i + k) * 6.2831853f / 72, v = j * 6.2831853f / 40, r = 1 + 0.45f * cosf(v);
                glColor3f(0.5f + 0.5f * cosf(u), 0.6f, 0.5f + 0.5f * sinf(v));
                glNormal3f(cosf(u) * cosf(v), sinf(u) * cosf(v), sinf(v)); glVertex3f(cosf(u) * r, sinf(u) * r, 0.45f * sinf(v));
            }
            glEnd();
        }
        glEndList();
    }
    glLoadIdentity(); glTranslatef(0, 0, -4.5f); glRotatef(a, 1, 0, 0); glRotatef(a * 0.7f, 0, 1, 0);
    glCallList(list);
}
static struct { const char *name; void (*draw)(float); } scenes[] = { { "cube", cube }, { "fill", fill }, { "tris", tris } };

int main(int argc, const char **argv)
{
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    double seconds = 4; const char *dir = 0, *only[8]; int i, s, nonly = 0;
    for (i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "-size") && i + 1 < argc) sscanf(argv[++i], "%dx%d", &W, &H);
        else if (!strcmp(argv[i], "-seconds") && i + 1 < argc) seconds = atof(argv[++i]);
        else if (!strcmp(argv[i], "-dump") && i + 1 < argc) dir = argv[++i];
        else if (nonly < 8) only[nonly++] = argv[i];
    }
    [NSApplication sharedApplication];
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(60, 100, W, H) styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
    NSOpenGLPixelFormatAttribute a[] = { NSOpenGLPFADoubleBuffer, NSOpenGLPFADepthSize, 24, NSOpenGLPFAColorSize, 24, 0 };
    NSOpenGLView *v = [[NSOpenGLView alloc] initWithFrame:NSMakeRect(0, 0, W, H) pixelFormat:[[NSOpenGLPixelFormat alloc] initWithAttributes:a]];
    [w setTitle:@"glbench"]; [w setContentView:v]; [w setLevel:NSFloatingWindowLevel]; [w orderFrontRegardless];     /* seen, though started from a shell: showing it costs time too */
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    [[v openGLContext] makeCurrentContext]; [[v openGLContext] update];
    setup();
    printf("%s, %dx%d\n", glGetString(GL_RENDERER), W, H);
    for (s = 0; s < 3; s++) {
        int n = 0, want = !nonly; double t0, t, c0;
        for (i = 0; i < nonly; i++) want |= !strcmp(only[i], scenes[s].name);
        if (!want) continue;
        if (dir) {
            unsigned *px = malloc(W * H * 4), hd[2]; char p[512]; FILE *f; int y;
            glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT); scenes[s].draw(33);
            glPixelStorei(GL_PACK_ALIGNMENT, 4); glReadPixels(0, 0, W, H, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV, px);
            [[v openGLContext] flushBuffer];
            hd[0] = NSSwapHostIntToBig(W); hd[1] = NSSwapHostIntToBig(H);
            snprintf(p, sizeof p, "%s/%s.raw", dir, scenes[s].name);
            if ((f = fopen(p, "w"))) { fwrite(hd, 4, 2, f); for (y = H; y-- > 0; ) fwrite(px + y * W, 4, W, f); fclose(f); }
            free(px);
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
            continue;
        }
        t0 = now(); c0 = cpu();
        while ((t = now()) - t0 < seconds) {
            glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT); scenes[s].draw(n * 1.5f);
            [[v openGLContext] flushBuffer]; n++;
        }
        printf("%s: %.1f frames/s, %.1f ms of CPU a frame\n", scenes[s].name, n / (t - t0), (cpu() - c0) * 1000 / n);
        fflush(stdout);
    }
    [pool release];
    return 0;
}
