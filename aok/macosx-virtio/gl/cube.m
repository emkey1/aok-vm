/* cube: a window, a WindowServer cube transition on it (the GL compositor path), contents swapped */
#import <Cocoa/Cocoa.h>
#include <stdio.h>
typedef int CGSConnection;
typedef struct { uint32_t unknown1; int type; int option; int wid; float *backColour; } CGSTransitionSpec;
extern CGSConnection _CGSDefaultConnection(void);
extern CGError CGSNewTransition(CGSConnection, const CGSTransitionSpec *, int *);
extern CGError CGSInvokeTransition(CGSConnection, int, float);
extern CGError CGSReleaseTransition(CGSConnection, int);
int main(int argc, char **argv) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    [NSApplication sharedApplication];
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(300, 200, 500, 360)
        styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
    [w setBackgroundColor:[NSColor redColor]];
    [w makeKeyAndOrderFront:nil];
    [w display]; [w flushWindow];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0]];
    CGSConnection c = _CGSDefaultConnection();
    CGSTransitionSpec s = { 0, argc > 1 ? atoi(argv[1]) : 9, 1, [w windowNumber], NULL };
    int h = 0;
    CGError e = CGSNewTransition(c, &s, &h);
    printf("new transition type %d on window %d: err %d handle %d\n", s.type, s.wid, e, h);
    if (!e) {
        [w setBackgroundColor:[NSColor blueColor]];
        [w display]; [w flushWindow];
        e = CGSInvokeTransition(c, h, 2.0);
        printf("invoke: err %d\n", e);
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:3.0]];
        CGSReleaseTransition(c, h);
    }
    fflush(stdout);
    [pool release];
    return 0;
}
