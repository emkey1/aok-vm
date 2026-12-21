/* offtest.c -- a CGL offscreen context (CGLSetOffScreen) that clears to a colour and reads one
 * pixel back: shows the gldAttachDrawable form GLEngine uses for a memory drawable.
 * cc -std=gnu99 -o offtest offtest.c -framework OpenGL */
#include <stdio.h>
#include <stdlib.h>
#include <OpenGL/OpenGL.h>
#include <OpenGL/gl.h>
int main(void)
{
    CGLPixelFormatAttribute at[] = { kCGLPFAOffScreen, kCGLPFAColorSize, 32, 0 };
    CGLPixelFormatObj pf; long n; CGLContextObj ctx;
    CGLError e = CGLChoosePixelFormat(at, &pf, &n);
    if (e || !pf) { printf("choose: %d\n", e); return 1; }
    e = CGLCreateContext(pf, 0, &ctx);
    if (e) { printf("create: %d\n", e); return 1; }
    int w = 64, h = 48;
    unsigned *buf = calloc(w * h, 4);
    e = CGLSetOffScreen(ctx, w, h, w * 4, buf);
    printf("setoffscreen %d buf %p\n", e, buf);
    CGLSetCurrentContext(ctx);
    glClearColor(1, 0.5, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    glFinish();
    printf("renderer %s pixel %08x\n", glGetString(GL_RENDERER), buf[w * h / 2 + w / 2]);
    return 0;
}
