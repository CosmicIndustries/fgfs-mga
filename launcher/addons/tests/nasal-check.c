/* Parse-only Nasal syntax check using SimGear's own Nasal parser (fgfs-mga, GPL-2.0-or-later).
   Build: gcc -c nasal-check.c && g++ nasal-check.o -o nasal-check -lSimGearCore -lz -lpthread
   Usage: nasal-check FILE... */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <simgear/nasal/nasal.h>
int main(int argc, char **argv) {
    int bad = 0;
    for (int i = 1; i < argc; i++) {
        FILE *f = fopen(argv[i], "rb");
        if (!f) { perror(argv[i]); bad = 1; continue; }
        fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
        char *buf = malloc(n + 1); fread(buf, 1, n, f); fclose(f);
        naContext ctx = naNewContext();
        int errLine = -1;
        naRef code = naParseCode(ctx, naStr_fromdata(naNewString(ctx), argv[i], strlen(argv[i])), 1, buf, n, &errLine);
        if (naIsNil(code)) { printf("%s:%d: %s\n", argv[i], errLine, naGetError(ctx)); bad = 1; }
        else printf("%s: ok\n", argv[i]);
        naFreeContext(ctx); free(buf);
    }
    return bad;
}
