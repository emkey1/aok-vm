/*
 * wintest.m -- what is on the screen when a window's picture is handed over on the GPU (Leopard).
 *
 * wintest DIR goes through the cases below with a pause after each, and copies the WindowServer's frame
 * (/tmp/aokgld-grab.raw, written while /tmp/aokgld-grab exists) to DIR/CASE.raw. Run it with
 * /tmp/aokgld-noshare and without, and compare. Reading back prints "wrong" if it is.
 * Build: cc -O2 -o wintest wintest.m -framework Cocoa -framework OpenGL
 */
#import <Cocoa/Cocoa.h>
#include <OpenGL/gl.h>
#include <stdio.h>

static const char *dir;
static NSWindow *win[2]; static NSOpenGLContext *ctx[2];

static void pump(double s)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:s]; NSEvent *e;
    while ((e = [NSApp nextEventMatchingMask:NSAnyEventMask untilDate:end inMode:NSDefaultRunLoopMode dequeue:YES])) [NSApp sendEvent:e];
}
static void shot(const char *name)
{
    char c[300];
    pump(.9);
    snprintf(c, sizeof c, "cp /tmp/aokgld-grab.raw '%s/%s.raw'", dir, name);
    if (system(c)) printf("%s: no picture\n", name);
}
static void open1(int i, float x, float y, int depth)
{
    NSOpenGLPixelFormatAttribute a[] = { NSOpenGLPFADoubleBuffer, NSOpenGLPFAColorSize, 24, NSOpenGLPFAAlphaSize, 8, depth ? NSOpenGLPFADepthSize : 0, 24, 0 };
    NSOpenGLPixelFormat *f = [[[NSOpenGLPixelFormat alloc] initWithAttributes:a] autorelease];
    win[i] = [[NSWindow alloc] initWithContentRect:NSMakeRect(x, y, 400, 300) styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
    [win[i] setTitle:[NSString stringWithFormat:@"wintest %d", i]];
    [win[i] setLevel:NSFloatingWindowLevel];        /* above other programs' windows */
    [win[i] orderFrontRegardless];
    ctx[i] = [[NSOpenGLContext alloc] initWithFormat:f shareContext:nil];
    [ctx[i] setView:[win[i] contentView]];
}
/* corners in four colours and a triangle, so that a wrong size, offset or row length shows */
static void draw(int i, float r, float g, float b)
{
    NSSize s = [[win[i] contentView] bounds].size;
    [ctx[i] makeCurrentContext];
    glViewport(0, 0, s.width, s.height); glMatrixMode(GL_PROJECTION); glLoadIdentity(); glOrtho(0, s.width, 0, s.height, -1, 1);
    glClearColor(r, g, b, 1); glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
    glColor3f(1, 0, 0); glRectf(0, 0, 40, 30); glColor3f(0, 1, 0); glRectf(s.width - 40, 0, s.width, 30);
    glColor3f(0, 0, 1); glRectf(0, s.height - 30, 40, s.height); glColor3f(1, 1, 0); glRectf(s.width - 40, s.height - 30, s.width, s.height);
    glBegin(GL_TRIANGLES); glColor3f(1, 1, 1); glVertex2f(s.width * .3f, s.height * .3f); glColor3f(0, 0, 0); glVertex2f(s.width * .7f, s.height * .3f);
    glColor3f(1, .5f, 0); glVertex2f(s.width * .5f, s.height * .8f); glEnd();
}
static void swap(int i) { [ctx[i] flushBuffer]; }
static void expect(const char *what, int x, int y, int r, int g, int b)
{
    unsigned char p[4];
    glReadPixels(x, y, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, p);
    if (p[0] != r || p[1] != g || p[2] != b) printf("%s: wrong, %d %d %d for %d %d %d\n", what, p[0], p[1], p[2], r, g, b);
}
int main(int argc, char **argv)
{
    static const unsigned char bits[8] = { 0xff, 0x81, 0x81, 0x99, 0x99, 0x81, 0x81, 0xff };
    int i;
    if (argc < 2) return 1;
    dir = argv[1];
    [[NSAutoreleasePool alloc] init]; [NSApplication sharedApplication]; [NSApp finishLaunching];
    open1(0, 200, 300, 1); draw(0, .2f, .3f, .4f); swap(0); shot("1-first");
    draw(0, .5f, .2f, .3f); swap(0); shot("2-second");
    expect("after a swap", 5, 5, 255, 0, 0); shot("3-read-back");
    draw(0, .2f, .5f, .3f); expect("before a swap", 5, 5, 255, 0, 0); swap(0); shot("4-read-first");
    [win[0] setFrameOrigin:NSMakePoint(-150, 420)]; shot("5-partly-off");       /* the corner tile is not drawn */
    draw(0, .1f, .1f, .6f); swap(0); shot("6-drawn-there");
    [win[0] setFrameOrigin:NSMakePoint(300, 250)]; shot("7-back");
    for (i = 0; i < 6; i++) { [win[0] setContentSize:NSMakeSize(400 + 47 * i, 300 + 31 * i)]; [ctx[0] update]; draw(0, .1f * i, .3f, .4f); swap(0); pump(.05); }
    shot("8-resized");
    [win[0] setContentSize:NSMakeSize(300, 200)]; [ctx[0] update]; draw(0, .4f, .4f, .1f); swap(0); shot("9-smaller");
    /* a second window, no depth: a bitmap is Apple's renderer's, on top of what the GPU drew */
    open1(1, 650, 200, 0); draw(1, .3f, .1f, .3f); glColor3f(1, 1, 1); glRasterPos2f(100, 100); glBitmap(8, 8, 0, 0, 0, 0, bits); swap(1); shot("a-mixed");
    draw(0, .1f, .4f, .4f); swap(0); draw(1, .6f, .1f, .1f); swap(1); shot("b-two");
    glRasterPos2f(100, 100); glBitmap(8, 8, 0, 0, 0, 0, bits); glColor3f(0, 1, 1); glRectf(150, 100, 200, 130); swap(1); shot("c-on-the-last");
    /* the context goes and the window stays; then covered and uncovered */
    [NSOpenGLContext clearCurrentContext]; [ctx[1] release]; shot("d-context-gone");
    [win[0] setFrameOrigin:NSMakePoint(600, 180)]; [win[0] orderFrontRegardless]; shot("e-covered");
    [win[0] setFrameOrigin:NSMakePoint(200, 300)]; shot("f-uncovered");
    [win[1] close]; shot("g-one-closed");
    [win[0] orderOut:nil]; shot("h-hidden"); [win[0] orderFrontRegardless]; shot("i-shown");
    printf("done\n");
    return 0;
}
