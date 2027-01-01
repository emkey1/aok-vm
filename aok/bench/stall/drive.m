// Test only: TAPS="t:what,..." seconds after launch of the stall. what: mem = memory warning; ok = dismiss the top
// alert with its last (cancel) action; start = activate the "Start" button; see = say what is on screen.
#import <UIKit/UIKit.h>
static NSArray *wins(void) { NSMutableArray *r = [NSMutableArray array]; for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class]) for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.rootViewController && !w.hidden && ![NSStringFromClass(w.class) containsString:@"Keyboard"] && ![NSStringFromClass(w.class) containsString:@"TextEffects"]) [r addObject:w]; return r; }
static UIAlertController *alertIn(UIWindow *w) { UIViewController *v = w.rootViewController; while (v.presentedViewController) v = v.presentedViewController; return [v isKindOfClass:UIAlertController.class] ? (id)v : nil; }
static UIWindow *win(void) { for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class]) for (UIWindow *w in ((UIWindowScene *)s).windows) if (w.rootViewController && !w.hidden) return w; return nil; }
static UIAlertController *alert(void) { UIViewController *v = win().rootViewController; while (v.presentedViewController) v = v.presentedViewController; return [v isKindOfClass:UIAlertController.class] ? (id)v : nil; }
static id find(id e, NSString *l, int d) {
    if (d > 40 || !e) return nil;
    if ([[e accessibilityLabel] isEqualToString:l] && ([e accessibilityTraits] & UIAccessibilityTraitButton)) return e;
    NSMutableArray *k = [NSMutableArray array];
    if ([e accessibilityElements]) [k addObjectsFromArray:[e accessibilityElements]];
    if ([e isKindOfClass:UIView.class]) [k addObjectsFromArray:((UIView *)e).subviews];
    for (id c in k) { id r = find(c, l, d + 1); if (r) return r; }
    return nil;
}
#include <mach/mach.h>
mach_port_t qemu_main;
static void act(NSString *w) {
    UIApplication *app = UIApplication.sharedApplication; int n = 0;
    if ([w isEqual:@"mem"]) [app performSelector:NSSelectorFromString(@"_performMemoryWarning")];
    if ([w isEqual:@"window"]) [app requestSceneSessionActivation:nil userActivity:nil options:nil errorHandler:^(NSError *e) { fprintf(stderr, "DRIVE window: %s\n", e.description.UTF8String); }];
    if ([w hasPrefix:@"hold"]) { int n = [w substringFromIndex:4].intValue; kern_return_t k = thread_suspend(qemu_main); fprintf(stderr, "DRIVE: QEMU's main thread held for %d s (%d)\n", n, k);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, n * NSEC_PER_SEC), dispatch_get_global_queue(0, 0), ^{ thread_resume(qemu_main); fprintf(stderr, "DRIVE: let go\n"); }); return; }
    for (UIWindow *x in wins()) {
        UIAlertController *a = alertIn(x); NSString *t = a ? (a.title ?: a.message) : @"none"; id b = find(x, @"Start", 0); BOOL did = NO;
        if ([w isEqual:@"ok"] && a) { [a performSelector:NSSelectorFromString(@"_dismissWithAction:") withObject:a.actions.lastObject]; did = YES; }
        if ([w isEqual:@"start"] && b && !a) did = [b accessibilityActivate];
        fprintf(stderr, "DRIVE %s: window %d (scene state %ld): alert \"%.50s\", Start button %s%s\n", w.UTF8String, n++, (long)x.windowScene.activationState, t.UTF8String, b ? "there" : "not there", did ? ", TAPPED" : "");
    }
}
__attribute__((visibility("default"))) void drive(void) {
    NSString *s = NSProcessInfo.processInfo.environment[@"TAPS"];
    for (NSString *p in [s componentsSeparatedByString:@","]) { NSArray *q = [p componentsSeparatedByString:@":"]; if (q.count == 2)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)([q[0] doubleValue] * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ act(q[1]); }); }
}
