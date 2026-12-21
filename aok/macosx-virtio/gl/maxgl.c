/* maxgl: ask WindowServer for each display's max OpenGL surface size (starts its GL compositor) */
#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>
#ifdef NO_MAXSURF   /* 10.4 has no such call: report only */
#define CGSGetDisplayMaxOpenGLSurfaceSize(d, w, h) (-1)
#else
extern CGError CGSGetDisplayMaxOpenGLSurfaceSize(CGDirectDisplayID, int *, int *);
#endif
int main(void) {
    CGDirectDisplayID d[8]; CGDisplayCount n = 0;
    CGGetActiveDisplayList(8, d, &n);
    for (CGDisplayCount i = 0; i < n; i++) {
        int w = -1, h = -1;
        CGError e = CGSGetDisplayMaxOpenGLSurfaceSize(d[i], &w, &h);
        printf("display %x: err %d max GL surface %dx%d gl-accel %d\n", d[i], e, w, h, CGDisplayUsesOpenGLAcceleration(d[i]));
    }
    return 0;
}
