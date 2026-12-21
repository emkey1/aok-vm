/* gltest.c -- a window, a 64x64 RGBA rectangle texture, a blended textured quad, a few swaps */
#include <stdio.h>
#include <stdlib.h>
#include <GLUT/glut.h>
#include <OpenGL/glext.h>
static int frames;
static GLuint tex;
static void draw(void)
{
    glClearColor(0.2f, 0.3f, 0.4f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);
    glEnable(GL_BLEND); glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    glEnable(GL_TEXTURE_RECTANGLE_EXT); glBindTexture(GL_TEXTURE_RECTANGLE_EXT, tex);
    glBegin(GL_QUADS);
    glTexCoord2f(0, 0); glVertex2f(-0.5f, -0.5f); glTexCoord2f(64, 0); glVertex2f(0.5f, -0.5f);
    glTexCoord2f(64, 64); glVertex2f(0.5f, 0.5f); glTexCoord2f(0, 64); glVertex2f(-0.5f, 0.5f);
    glEnd();
    glutSwapBuffers();
    if (++frames == 3) {
        unsigned char px[4];
        glReadPixels(160, 120, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, px);
        printf("renderer %s, vendor %s, centre pixel %u %u %u %u\n", glGetString(GL_RENDERER), glGetString(GL_VENDOR), px[0], px[1], px[2], px[3]);
        exit(0);
    }
    glutPostRedisplay();
}
int main(int argc, char **argv)
{
    glutInit(&argc, argv);
    glutInitDisplayMode(GLUT_RGBA | GLUT_DOUBLE);
    glutInitWindowSize(320, 240);
    glutCreateWindow("aokgld");
    static unsigned int img[64 * 64];
    for (int i = 0; i < 64 * 64; i++) img[i] = ((i / 64 + i % 64) & 8) ? 0xff00ff80u : 0x80008040u;
    glGenTextures(1, &tex);
    glBindTexture(GL_TEXTURE_RECTANGLE_EXT, tex);
    glTexImage2D(GL_TEXTURE_RECTANGLE_EXT, 0, GL_RGBA, 64, 64, 0, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV, img);
    glutDisplayFunc(draw);
    glutMainLoop();
    return 0;
}
