/* gcc -o ~/glre/hotkey hotkey.c -framework ApplicationServices
   hotkey KEYCODE [KEYCODE...] -- press and release virtual keys as the console user (F9 101, F10 109, F11 103, F12 111, space 49, esc 53) */
#include <ApplicationServices/ApplicationServices.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
int main(int c, char **v) {
    int i;
    for (i = 1; i < c; i++) {
        int k = atoi(v[i]);
        CGError a = CGPostKeyboardEvent(0, k, 1); usleep(60000);
        CGError b = CGPostKeyboardEvent(0, k, 0); usleep(60000);
        printf("key %d: %d %d\n", k, a, b);
    }
    return 0;
}
