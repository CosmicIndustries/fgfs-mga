/* Compile and link FGData shader programs in a headless OpenGL context (EGL surfaceless).
 * Usage: glprobe FGROOT programs.list   (list lines: "#effect|DEF1,DEF2" then "stage path" lines, blank line ends)
 * Replaces $FG_GLSL_VERSION with "#version 430 core" and adds the pass's #defines after each import_defines pragma,
 * as OpenSceneGraph does. Prints one line per program: OK / FAIL with the first error. */
#define _GNU_SOURCE
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GL/gl.h>
#include <GL/glext.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define F(t,n) static t n;
F(PFNGLCREATESHADERPROC,pCreateShader) F(PFNGLSHADERSOURCEPROC,pShaderSource) F(PFNGLCOMPILESHADERPROC,pCompileShader)
F(PFNGLGETSHADERIVPROC,pGetShaderiv) F(PFNGLGETSHADERINFOLOGPROC,pGetShaderInfoLog) F(PFNGLCREATEPROGRAMPROC,pCreateProgram)
F(PFNGLATTACHSHADERPROC,pAttachShader) F(PFNGLLINKPROGRAMPROC,pLinkProgram) F(PFNGLGETPROGRAMIVPROC,pGetProgramiv)
F(PFNGLGETPROGRAMINFOLOGPROC,pGetProgramInfoLog) F(PFNGLDELETEPROGRAMPROC,pDeleteProgram) F(PFNGLDELETESHADERPROC,pDeleteShader)
static const char *glsl_version = "#version 430 core";
static char *slurp(const char *p) {
  FILE *f = fopen(p, "rb"); if (!f) return NULL;
  fseek(f, 0, SEEK_END); long n = ftell(f); rewind(f);
  char *b = malloc(n + 1); size_t r = fread(b, 1, n, f); b[r] = 0; fclose(f); return b;
}
static char *prepare(const char *src, const char *defs) {
  size_t cap = strlen(src) * 2 + 4096; char *o = malloc(cap); o[0] = 0; const char *s = src;
  while (*s) {
    const char *e = strchr(s, '\n'); size_t len = e ? (size_t)(e - s + 1) : strlen(s);
    if (!strncmp(s, "$FG_GLSL_VERSION", 16) || !strncmp(s, "#version", 8)) {
      if (s[0] == '$') { strcat(o, glsl_version); strcat(o, "\n"); } else strncat(o, s, len);
      /* SimGear's defaults outside multiview (CompositorPass.cxx, LoadShader.cxx) */
      strcat(o, "#define FG_NUM_VIEWS 1\n#define FG_VIEW_GLOBAL\n#define FG_VIEW_ID 0\n#define FG_MVR_CELLS 1\n"
                "#define FG_MVR_LAYERS 1\n#define FG_SAMPLER_2D_MVR sampler2D\n#define FG_USAMPLER_2D_MVR usampler2D\n"
                "#define FG_IMAGE_2D_MVR image2D\n#define FG_UIMAGE_2D_MVR uimage2D\n#define FG_VEC2_MVR(V) V\n"
                "#define FG_IVEC2_MVR(V) V\n#define FG_VEC3_MVR(V) (V).xy\n#define FG_IVEC3_MVR(V) (V).xy\n");
    }
    else {
      strncat(o, s, len);
      if (!strncmp(s, "#pragma import_defines", 22) && defs && *defs) {
        char d[1024]; snprintf(d, sizeof d, "%s", defs);
        for (char *t = strtok(d, ","); t; t = strtok(NULL, ",")) {
          if (strstr(s, t) && strstr(s, t) < s + len) { strcat(o, "#define "); strcat(o, t); strcat(o, "\n"); }
        }
      }
    }
    s += len;
  }
  return o;
}
static GLenum stage_of(const char *s) {
  if (!strcmp(s,"vert")) return GL_VERTEX_SHADER; if (!strcmp(s,"frag")) return GL_FRAGMENT_SHADER;
  if (!strcmp(s,"geom")) return GL_GEOMETRY_SHADER; if (!strcmp(s,"comp")) return GL_COMPUTE_SHADER;
  if (!strcmp(s,"tesc")) return GL_TESS_CONTROL_SHADER; if (!strcmp(s,"tese")) return GL_TESS_EVALUATION_SHADER; return 0;
}
int main(int argc, char **argv) {
  setvbuf(stdout, NULL, _IOLBF, 0);  /* one line per program, so a hang or crash still shows where it stopped */
  if (argc < 3) { fprintf(stderr, "usage: %s FGROOT LIST [glsl-version-line]\n", argv[0]); return 2; }
  if (argc > 3) glsl_version = argv[3];
  EGLDisplay dpy = eglGetPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, NULL);
  if (!eglInitialize(dpy, NULL, NULL)) { puts("FATAL eglInitialize"); return 1; }
  eglBindAPI(EGL_OPENGL_API);
  EGLint ca[] = { EGL_CONTEXT_MAJOR_VERSION, 4, EGL_CONTEXT_MINOR_VERSION, 3,
                  EGL_CONTEXT_OPENGL_PROFILE_MASK, EGL_CONTEXT_OPENGL_CORE_PROFILE_BIT, EGL_NONE };
  EGLContext ctx = eglCreateContext(dpy, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, ca);
  if (ctx == EGL_NO_CONTEXT) {
    printf("FATAL no 4.3 core context (EGL error 0x%x) on %s\n", eglGetError(), eglQueryString(dpy, EGL_VENDOR));
    return 1;
  }
  eglMakeCurrent(dpy, EGL_NO_SURFACE, EGL_NO_SURFACE, ctx);
#define L(n,s) n = (void*)eglGetProcAddress(s)
  L(pCreateShader,"glCreateShader"); L(pShaderSource,"glShaderSource"); L(pCompileShader,"glCompileShader");
  L(pGetShaderiv,"glGetShaderiv"); L(pGetShaderInfoLog,"glGetShaderInfoLog"); L(pCreateProgram,"glCreateProgram");
  L(pAttachShader,"glAttachShader"); L(pLinkProgram,"glLinkProgram"); L(pGetProgramiv,"glGetProgramiv");
  L(pGetProgramInfoLog,"glGetProgramInfoLog"); L(pDeleteProgram,"glDeleteProgram"); L(pDeleteShader,"glDeleteShader");
  const GLubyte *(*gs)(GLenum) = (void*)eglGetProcAddress("glGetString");
  printf("# %s | %s | GLSL %s\n", gs(GL_RENDERER), gs(GL_VERSION), gs(GL_SHADING_LANGUAGE_VERSION));
  FILE *lf = fopen(argv[2], "r"); char line[2048], name[1024] = "", defs[1024] = "";
  GLuint prog = 0, shaders[64]; int ns = 0, bad = 0, nok = 0, nfail = 0; char err[600] = "";
  while (1) {
    char *got = fgets(line, sizeof line, lf);
    if (got) line[strcspn(line, "\n")] = 0;
    if (!got || !line[0]) {
      if (prog) {
        if (!bad) {
          pLinkProgram(prog); GLint ok; pGetProgramiv(prog, GL_LINK_STATUS, &ok);
          if (!ok) { char log[4096]; pGetProgramInfoLog(prog, sizeof log, NULL, log); bad = 1; snprintf(err, sizeof err, "link: %s", log); }
        }
        for (char *c = err; *c; c++) if (*c == '\n') *c = ' ';
        if (bad) { nfail++; printf("FAIL %s [%s] %.300s\n", name, defs, err); } else { nok++; printf("OK   %s [%s]\n", name, defs); }
        for (int i = 0; i < ns; i++) pDeleteShader(shaders[i]); pDeleteProgram(prog); prog = 0; ns = 0; bad = 0; err[0] = 0;
      }
      if (!got) break; continue;
    }
    if (line[0] == '#') { printf("...  %s\n", line + 1); char *bar = strchr(line, '|'); *bar = 0; snprintf(name, sizeof name, "%s", line + 1); snprintf(defs, sizeof defs, "%s", bar + 1); prog = pCreateProgram(); continue; }
    char st[16], path[1500]; sscanf(line, "%15s %1499s", st, path);
    if (bad) continue;
    char full[2048]; snprintf(full, sizeof full, "%s/%s", argv[1], path);
    char *src = slurp(full); if (!src) { bad = 1; snprintf(err, sizeof err, "missing %s", path); continue; }
    char *p = prepare(src, defs); GLuint sh = pCreateShader(stage_of(st)); const char *pp = p;
    pShaderSource(sh, 1, &pp, NULL); pCompileShader(sh); GLint ok; pGetShaderiv(sh, GL_COMPILE_STATUS, &ok);
    if (!ok) { char log[4096]; pGetShaderInfoLog(sh, sizeof log, NULL, log); bad = 1; snprintf(err, sizeof err, "%s: %s", path, log); }
    pAttachShader(prog, sh); shaders[ns++] = sh; free(src); free(p);
  }
  printf("# %d OK, %d FAIL\n", nok, nfail);
  return nfail ? 3 : 0;
}
