/* QEDemo: a demo and test for the VirtioGPU accelerator, for Mac OS X 10.4 and 10.5 (PowerPC).
 *
 * Two things draw at once, and a status window shows each one's rate:
 * - Windows: translucent, shadowed windows that drift, fade and grow. Every frame changes only
 *   where windows are and how see-through they are, which is the WindowServer's compositing work:
 *   with Quartz Extreme on (10.4 with our plugin) the host's GPU does it.
 * - Cube: a spinning, lit, textured cube in an NSOpenGLView, drawn by the application's own
 *   OpenGL context. Today our plugin passes an application's OpenGL to Apple's CPU renderer;
 *   this cube shows when that changes (stage 5).
 * The status window also says whether Quartz Extreme is on and which renderer the cube got.
 *
 * Keys: space pauses, + and - add and remove windows, q quits. Started with -seconds N it quits
 * after N seconds and prints the average rates, for scripted runs:
 *   QEDemo.app/Contents/MacOS/QEDemo -seconds 30 -windows 12
 * -grow NO keeps the windows' size (only moving and fading: compositing alone, no redraw or upload);
 * -cube NO leaves the cube out. A frame changes all windows in one display update; with -batch NO
 * each window is its own update, and 10.4 does at most 60 of those a second (the refresh rate).
 *
 * Build (in the guest, Xcode 2.5 or later): demo/build.sh, or
 *   cc -O2 -o QEDemo QEDemo.m -framework Cocoa -framework OpenGL -framework ApplicationServices
 */
#import <Cocoa/Cocoa.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl.h>
#import <OpenGL/glu.h>
#import <ApplicationServices/ApplicationServices.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

#include <dlfcn.h>

/* On 10.5, asking for a display's largest OpenGL surface starts the WindowServer's GL compositor
   (gl/maxgl.c); 10.4 has no such call and starts Quartz Extreme by itself. Looked up at run time. */
typedef CGError (*MaxSurfFn)(CGDirectDisplayID, int *, int *);

static double now(void) { return [NSDate timeIntervalSinceReferenceDate]; }

/* ---- the cube ---- */
@interface CubeView : NSOpenGLView {
    float angle; GLuint tex; BOOL ready;
@public
    int frames;
}
@end

@implementation CubeView
+ (NSOpenGLPixelFormat *)defaultPixelFormat {
    NSOpenGLPixelFormatAttribute a[] = { NSOpenGLPFADoubleBuffer, NSOpenGLPFADepthSize, 16,
                                         NSOpenGLPFAColorSize, 24, 0 };
    return [[[NSOpenGLPixelFormat alloc] initWithAttributes:a] autorelease];
}
- (void)setup {
    GLubyte img[64][64][4];
    int x, y;
    for (y = 0; y < 64; y++) for (x = 0; x < 64; x++) {
        BOOL c = ((x / 8) + (y / 8)) & 1;
        img[y][x][0] = c ? 250 : 40; img[y][x][1] = c ? 180 : 90; img[y][x][2] = c ? 40 : 200; img[y][x][3] = 255;
    }
    glGenTextures(1, &tex);
    glBindTexture(GL_TEXTURE_2D, tex);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 64, 64, 0, GL_RGBA, GL_UNSIGNED_BYTE, img);
    glEnable(GL_DEPTH_TEST); glEnable(GL_TEXTURE_2D); glEnable(GL_LIGHTING); glEnable(GL_LIGHT0);
    glEnable(GL_COLOR_MATERIAL);
    GLfloat pos[] = { 2, 3, 4, 0 };
    glLightfv(GL_LIGHT0, GL_POSITION, pos);
    GLint one = 1;
    [[self openGLContext] setValues:&one forParameter:NSOpenGLCPSwapInterval];
    ready = YES;
}
- (void)reshape {
    NSRect b = [self bounds];
    [[self openGLContext] makeCurrentContext];
    glViewport(0, 0, (GLsizei)b.size.width, (GLsizei)b.size.height);
    glMatrixMode(GL_PROJECTION); glLoadIdentity();
    gluPerspective(40, b.size.width / (b.size.height > 0 ? b.size.height : 1), 0.5, 20);
    glMatrixMode(GL_MODELVIEW);
}
- (void)step { angle += 1.5f; [self setNeedsDisplay:YES]; }
- (void)drawRect:(NSRect)r {
    static const GLfloat n[6][3] = {{0,0,1},{0,0,-1},{1,0,0},{-1,0,0},{0,1,0},{0,-1,0}};
    static const GLfloat v[6][4][3] = {
        {{-1,-1, 1},{ 1,-1, 1},{ 1, 1, 1},{-1, 1, 1}}, {{ 1,-1,-1},{-1,-1,-1},{-1, 1,-1},{ 1, 1,-1}},
        {{ 1,-1, 1},{ 1,-1,-1},{ 1, 1,-1},{ 1, 1, 1}}, {{-1,-1,-1},{-1,-1, 1},{-1, 1, 1},{-1, 1,-1}},
        {{-1, 1, 1},{ 1, 1, 1},{ 1, 1,-1},{-1, 1,-1}}, {{-1,-1,-1},{ 1,-1,-1},{ 1,-1, 1},{-1,-1, 1}}};
    static const GLfloat t[4][2] = {{0,0},{1,0},{1,1},{0,1}};
    int f, i;
    [[self openGLContext] makeCurrentContext];
    if (!ready) { [self setup]; [self reshape]; }
    glClearColor(0.08f, 0.1f, 0.16f, 1);
    glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
    glLoadIdentity();
    glTranslatef(0, 0, -6);
    glRotatef(angle, 1, 0, 0); glRotatef(angle * 0.7f, 0, 1, 0);
    glBegin(GL_QUADS);
    for (f = 0; f < 6; f++) {
        glColor3f(0.6f + 0.4f * (f & 1), 0.6f + 0.2f * ((f >> 1) & 1), 0.7f);
        glNormal3fv(n[f]);
        for (i = 0; i < 4; i++) { glTexCoord2fv(t[i]); glVertex3fv(v[f][i]); }
    }
    glEnd();
    [[self openGLContext] flushBuffer];
    frames++;
}
- (NSString *)rendererName {
    [[self openGLContext] makeCurrentContext];
    if (!ready) { [self setup]; [self reshape]; }
    const char *s = (const char *)glGetString(GL_RENDERER);
    GLint id = 0, acc = 0;
    NSOpenGLPixelFormat *pf = [self pixelFormat];
    [pf getValues:&id forAttribute:NSOpenGLPFARendererID forVirtualScreen:0];
    [pf getValues:&acc forAttribute:NSOpenGLPFAAccelerated forVirtualScreen:0];
    return [NSString stringWithFormat:@"%s (0x%x%s)", s ? s : "?", (unsigned)id, acc ? ", accelerated" : ""];
}
@end

/* ---- the windows ---- */
@interface Sprite : NSObject {
@public
    NSWindow *w; double x, y, dx, dy, phase, size;
}
@end
@implementation Sprite
@end

@interface Swatch : NSView { NSColor *c; }
- (id)initWithFrame:(NSRect)f color:(NSColor *)col;
@end
@implementation Swatch
- (id)initWithFrame:(NSRect)f color:(NSColor *)col { if ((self = [super initWithFrame:f])) c = [col retain]; return self; }
- (void)dealloc { [c release]; [super dealloc]; }
- (void)drawRect:(NSRect)r {
    NSRect b = [self bounds];
    [[NSColor clearColor] set]; NSRectFill(b);
    NSBezierPath *p = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect(b, 6, 6)];
    [c set]; [p fill];
    [[NSColor whiteColor] set]; [p setLineWidth:3]; [p stroke];
}
@end

@interface Demo : NSObject {
    NSMutableArray *sprites; NSWindow *status, *cubeWin; NSTextField *label; CubeView *cube;
    NSTimer *timer; NSRect screen; BOOL paused; double t0, lastReport, seconds;
    int winFrames, winFramesTotal, cubeFramesTotal, reports; NSString *renderer, *qe;
    BOOL grow, showCube, batch;
}
@end

@implementation Demo
- (void)addSprite {
    static int n = 0;
    Sprite *s = [[Sprite new] autorelease];
    s->size = 90 + (n * 37) % 110;
    s->x = screen.origin.x + fmod(n * 173.0, screen.size.width - s->size);
    s->y = screen.origin.y + fmod(n * 97.0, screen.size.height - s->size);
    s->dx = 2 + (n % 5); s->dy = 1.5 + ((n * 3) % 4); if (n & 1) s->dx = -s->dx; if (n & 2) s->dy = -s->dy;
    s->phase = n * 0.7;
    NSColor *col = [NSColor colorWithCalibratedHue:fmod(n * 0.13, 1.0) saturation:0.8 brightness:0.95 alpha:1];
    s->w = [[NSWindow alloc] initWithContentRect:NSMakeRect(s->x, s->y, s->size, s->size)
        styleMask:NSBorderlessWindowMask backing:NSBackingStoreBuffered defer:NO];
    [s->w setOpaque:NO]; [s->w setHasShadow:YES]; [s->w setBackgroundColor:[NSColor clearColor]];
    [s->w setIgnoresMouseEvents:YES]; [s->w setLevel:NSFloatingWindowLevel];
    [s->w setContentView:[[[Swatch alloc] initWithFrame:NSMakeRect(0, 0, s->size, s->size) color:col] autorelease]];
    [s->w orderFront:nil];
    [sprites addObject:s];
    n++;
}
- (void)removeSprite {
    if (![sprites count]) return;
    Sprite *s = [sprites lastObject];
    [s->w orderOut:nil]; [s->w release];
    [sprites removeLastObject];
}
- (void)startCompositor {
    int w = 0, h = 0;
    MaxSurfFn f = (MaxSurfFn)dlsym(RTLD_DEFAULT, "CGSGetDisplayMaxOpenGLSurfaceSize");
    if (f) f(CGMainDisplayID(), &w, &h);
    qe = [[NSString stringWithFormat:@"Quartz Extreme: %@", CGDisplayUsesOpenGLAcceleration(CGMainDisplayID()) ? @"on" : @"off"] retain];
}
- (void)tick:(NSTimer *)t {
    double tm = now();
    if (!paused) {
        NSEnumerator *en = [sprites objectEnumerator]; Sprite *s;
        if (batch) NSDisableScreenUpdates();
        while ((s = [en nextObject])) {
            s->x += s->dx; s->y += s->dy;
            if (s->x < screen.origin.x || s->x + s->size > NSMaxX(screen)) s->dx = -s->dx;
            if (s->y < screen.origin.y || s->y + s->size > NSMaxY(screen)) s->dy = -s->dy;
            double k = grow ? 1 + 0.15 * sin(tm * 2 + s->phase) : 1;
            double sz = s->size * k;
            if (grow) [s->w setFrame:NSMakeRect(s->x, s->y, sz, sz) display:YES];
            else [s->w setFrameOrigin:NSMakePoint(s->x, s->y)];
            [s->w setAlphaValue:0.55 + 0.4 * sin(tm * 1.3 + s->phase)];
        }
        if (batch) NSEnableScreenUpdates();
        winFrames++; winFramesTotal++;
        if (showCube) [cube step];
    }
    if (tm - lastReport >= 1.0) {
        double dt = tm - lastReport;
        [label setStringValue:[NSString stringWithFormat:
            @"%@\nCube renderer: %@\nWindows: %d, %.1f frames/s\nCube: %.1f frames/s\n(space pauses, + and - change windows, q quits)",
            qe, renderer, (int)[sprites count], winFrames / dt, cube->frames / dt]];
        cubeFramesTotal += cube->frames; reports++;
        winFrames = 0; cube->frames = 0; lastReport = tm;
    }
    if (seconds > 0 && tm - t0 >= seconds) {
        printf("%s\ncube renderer: %s\nwindows: %d%s, %.1f frames/s\ncube: %.1f frames/s\n", [qe UTF8String],
               [renderer UTF8String], (int)[sprites count], grow ? " growing" : "", winFramesTotal / (tm - t0), cubeFramesTotal / (tm - t0));
        fflush(stdout);
        [NSApp terminate:nil];
    }
}
- (void)keyDown:(NSEvent *)e {
    NSString *c = [e charactersIgnoringModifiers];
    if ([c isEqualToString:@" "]) paused = !paused;
    else if ([c isEqualToString:@"+"] || [c isEqualToString:@"="]) [self addSprite];
    else if ([c isEqualToString:@"-"]) [self removeSprite];
    else if ([c isEqualToString:@"q"]) [NSApp terminate:nil];
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    int count = [d integerForKey:@"windows"] > 0 ? [d integerForKey:@"windows"] : 8, i;
    seconds = [d floatForKey:@"seconds"];
    grow = [d objectForKey:@"grow"] ? [d boolForKey:@"grow"] : YES;
    batch = [d objectForKey:@"batch"] ? [d boolForKey:@"batch"] : YES;
    showCube = [d objectForKey:@"cube"] ? [d boolForKey:@"cube"] : YES;
    screen = NSInsetRect([[NSScreen mainScreen] visibleFrame], 10, 10);
    sprites = [NSMutableArray new];
    [self startCompositor];

    cubeWin = [[NSWindow alloc] initWithContentRect:NSMakeRect(NSMidX(screen) - 200, NSMidY(screen) - 150, 400, 300)
        styleMask:NSTitledWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask backing:NSBackingStoreBuffered defer:NO];
    [cubeWin setTitle:@"OpenGL cube"];
    cube = [[CubeView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300) pixelFormat:[CubeView defaultPixelFormat]];
    [cubeWin setContentView:cube];
    if (showCube) [cubeWin makeKeyAndOrderFront:nil];
    renderer = [[cube rendererName] retain];

    status = [[NSWindow alloc] initWithContentRect:NSMakeRect(screen.origin.x + 10, NSMaxY(screen) - 130, 520, 110)
        styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
    [status setTitle:@"QEDemo"];
    label = [[NSTextField alloc] initWithFrame:NSMakeRect(10, 5, 500, 100)];
    [label setEditable:NO]; [label setBordered:NO]; [label setDrawsBackground:NO];
    [label setFont:[NSFont userFixedPitchFontOfSize:11]];
    [[status contentView] addSubview:label];
    [status setLevel:NSModalPanelWindowLevel];   /* above the floating circles and every other window */
    [status orderFront:nil];

    for (i = 0; i < count; i++) [self addSprite];
    [NSApp activateIgnoringOtherApps:YES];
    t0 = lastReport = now();
    timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 60 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSEventTrackingRunLoopMode];
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)a { return YES; }
@end

/* Keys reach the demo from any of its windows. */
@interface DemoApp : NSApplication
@end
@implementation DemoApp
- (void)sendEvent:(NSEvent *)e {
    if ([e type] == NSKeyDown) { [(Demo *)[self delegate] keyDown:e]; return; }
    [super sendEvent:e];
}
@end

int main(int argc, const char **argv) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [DemoApp sharedApplication];
    Demo *d = [Demo new];
    [NSApp setDelegate:d];
    [NSApp run];
    [pool release];
    return 0;
}
