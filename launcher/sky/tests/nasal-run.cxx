// nasal-run: run Nasal files outside FlightGear, with SimGear's own Nasal interpreter (for unit tests).
// Usage: nasal-run NS=file.nas [NS=file.nas ...] main.nas [ARGS...]
//   NS=file: load into that namespace (like FlightGear's Nasal modules); ARGS: main.nas's arg vector
// Build: c++ -O2 -I$SG/include nasal-run.cxx $SG/lib/libSimGearCore.a -lpthread -o nasal-run
#include <simgear/nasal/nasal.h>
#include <cstdio>
#include <cstring>
#include <string>
#include <fstream>
#include <sstream>

static naRef str(naContext c, const char* s) { return naStr_fromdata(naNewString(c), s, (int)strlen(s)); }

static naRef f_print(naContext c, naRef me, int argc, naRef* args) {
  for (int i = 0; i < argc; i++) {
    naRef s = naStringValue(c, args[i]);
    if (naIsString(s)) fputs(naStr_data(s), stdout); else fputs("nil", stdout);
  }
  fputc('\n', stdout);
  return naNil();
}

// io.readfile(path): FlightGear's io.nas builds this on its own path-checked io.open, which SimGear leaves out.
static naRef f_readfile(naContext c, naRef me, int argc, naRef* args) {
  if (argc < 1 || !naIsString(args[0])) naRuntimeError(c, "readfile(path)");
  std::ifstream f(naStr_data(args[0]), std::ios::binary);
  if (!f) naRuntimeError(c, "readfile: cannot open %s", naStr_data(args[0]));
  std::stringstream ss; ss << f.rdbuf(); std::string s = ss.str();
  return naStr_fromdata(naNewString(c), s.data(), (int)s.size());
}

static bool run(naContext c, naRef globals, naRef locals, const char* path, int argc = 0, naRef* args = nullptr) {
  std::ifstream f(path, std::ios::binary);
  if (!f) { fprintf(stderr, "cannot read %s\n", path); return false; }
  std::stringstream ss; ss << f.rdbuf(); std::string src = ss.str();
  int errLine = 0;
  naRef code = naParseCode(c, str(c, path), 1, (char*)src.data(), (int)src.size(), &errLine);
  if (naIsNil(code)) { fprintf(stderr, "%s:%d: parse error: %s\n", path, errLine, naGetError(c)); return false; }
  naRef fn = naBindFunction(c, code, globals);
  naCall(c, fn, argc, args, naNil(), locals);
  if (naGetError(c)) {
    fprintf(stderr, "%s: runtime error: %s\n", path, naGetError(c));
    for (int i = 0; i < naStackDepth(c); i++)
      fprintf(stderr, "  at %s line %d\n", naStr_data(naGetSourceFile(c, i)), naGetLine(c, i));
    return false;
  }
  return true;
}

int main(int argc, char** argv) {
  naContext c = naNewContext();
  naRef g = naInit_std(c);
  naSave(c, g);
  naHash_set(g, str(c, "math"), naInit_math(c));
  naHash_set(g, str(c, "string"), naInit_string(c));
  naRef io = naInit_io(c);
  naHash_set(io, str(c, "readfile"), naNewFunc(c, naNewCCode(c, f_readfile)));
  naHash_set(g, str(c, "io"), io);
  naHash_set(g, str(c, "bits"), naInit_bits(c));
  naHash_set(g, str(c, "print"), naNewFunc(c, naNewCCode(c, f_print)));
  naHash_set(g, str(c, "globals"), g);
  for (int i = 1; i < argc; i++) {
    const char* a = argv[i];
    const char* eq = strchr(a, '=');
    if (eq) {
      std::string ns(a, eq - a);
      naRef nsh;
      if (!naHash_get(g, str(c, ns.c_str()), &nsh)) { nsh = naNewHash(c); naHash_set(g, str(c, ns.c_str()), nsh); }
      if (!run(c, g, nsh, eq + 1)) return 1;
    } else {                    // the main file; the rest of the command line is its arg vector
      naRef args[32]; int n = 0;
      for (int k = i + 1; k < argc && n < 32; k++) args[n++] = str(c, argv[k]);
      return run(c, g, naNil(), a, n, args) ? 0 : 1;
    }
  }
  naFreeContext(c);
  return 0;
}
