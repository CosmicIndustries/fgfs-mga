/* Run Nasal files outside FlightGear with SimGear's own interpreter (fgfs-mga, GPL-2.0-or-later).
   For unit tests of add-on code that doesn't touch the property tree (mga-lessons/Nasal/score.nas).
   Build: gcc -c nasal-run.c && g++ nasal-run.o -o nasal-run -lSimGearCore -lz -lpthread
   Usage: nasal-run FILE...   All files share one namespace, like io.load_nasal into one module,
   with the std library, math and print(). Exit status 1 on any parse or run-time error (die()).
   nasal-run --check FILE...  only parses each file (syntax check, any FlightGear Nasal). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <simgear/nasal/nasal.h>

static naRef f_print(naContext c, naRef me, int argc, naRef *args) {
    for (int i = 0; i < argc; i++) {
        naRef s = naStringValue(c, args[i]);
        if (naIsString(s)) fwrite(naStr_data(s), 1, naStr_len(s), stdout);
        else fputs(naIsNil(args[i]) ? "nil" : "<object>", stdout);
    }
    fputc('\n', stdout);
    return naNil();
}

static void put(naContext c, naRef h, const char *k, naRef v) {
    naHash_set(h, naStr_fromdata(naNewString(c), (char *)k, strlen(k)), v);
}

int main(int argc, char **argv) {
    naContext ctx = naNewContext();
    naRef ns = naInit_std(ctx);
    naSave(ctx, ns);
    put(ctx, ns, "math", naInit_math(ctx));
    put(ctx, ns, "print", naNewFunc(ctx, naNewCCode(ctx, f_print)));
    int bad = 0, check = argc > 1 && strcmp(argv[1], "--check") == 0;
    for (int i = check ? 2 : 1; i < argc && (check || !bad); i++) {
        FILE *f = fopen(argv[i], "rb");
        if (!f) { perror(argv[i]); return 1; }
        fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
        char *buf = malloc(n + 1);
        if (fread(buf, 1, n, f) != (size_t)n) { perror(argv[i]); return 1; }
        fclose(f);
        int errLine = -1;
        naRef code = naParseCode(ctx, naStr_fromdata(naNewString(ctx), argv[i], strlen(argv[i])), 1, buf, n, &errLine);
        if (naIsNil(code)) { printf("%s:%d: parse error: %s\n", argv[i], errLine, naGetError(ctx)); bad = 1; free(buf); continue; }
        if (check) { printf("%s: ok\n", argv[i]); free(buf); continue; }
        naRef fn = naBindFunction(ctx, code, ns);
        naCall(ctx, fn, 0, NULL, naNil(), ns);
        if (naGetError(ctx)) {
            printf("%s: run-time error: %s\n", argv[i], naGetError(ctx));
            for (int j = 0; j < naStackDepth(ctx); j++)
                printf("  at %s:%d\n", naStr_data(naGetSourceFile(ctx, j)), naGetLine(ctx, j));
            bad = 1;
        }
        free(buf);
    }
    naFreeContext(ctx);
    return bad;
}
