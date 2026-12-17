#!/usr/bin/env python3
"""Fixes four more ARM NEON routines (five changes) in a COPY of the AeonWave tree. Found by
tests/testneondiff.c, which compares each NEON routine with AeonWave's plain C one.
  1. batch_atanps (arch2d_neon_template.c): scaled the input by MUL*2/pi instead
     of IMUL, so every sample came out pinned at full scale (hard clipping).
  2. batch_fmul_value: the leftover samples after the last group of 8 were
     multiplied by themselves instead of by the factor (used by the bit-crusher).
  3. aax_generate_waveform: a block of 8 harmonics was skipped unless BOTH of its
     halves had a non-zero gain; square and triangle waves (odd harmonics only)
     lost every harmonic above the 8th. Must be "either half".
  4. arch3d_neon64.c: the double-precision length and dot product helpers returned
     float, losing about a metre on Earth-sized (ECEF) positions in the sound
     path test (vec3dAltitudeVector). They now return double, like the C code.
None of these is the cause of FlightGear's silence; fmadd (aeonwave-fmadd-fix.py)
was. Usage: aeonwave-neon64-fix.py TREE"""
import os, sys

def _inside(tree, rel):
    """Resolve TREE/rel and refuse anything that resolves outside TREE."""
    root = os.path.realpath(tree)
    if not os.path.isdir(root):
        sys.exit("not a directory: %s" % tree)
    p = os.path.realpath(os.path.join(root, rel))
    if os.path.commonpath([root, p]) != root or not os.path.isfile(p):
        sys.exit("expected file missing in the tree: %s" % rel)
    return p


if len(sys.argv) != 2:
    sys.exit("usage: aeonwave-neon64-fix.py TREE")
tree = sys.argv[1]

def patch(rel, pairs):
    p = _inside(tree, rel)
    s = open(p).read()
    for old, new, what in pairs:
        assert s.count(old) == 1, f"{rel}: anchor for {what} found {s.count(old)} times"
        s = s.replace(old, new)
    open(p, "w").write(s)
    print("patched", p)

patch("src/software/cpu/arch2d_neon_template.c", [
    ("            res0 = vmulq_f32(mul, vld1q_f32((const float*)xsptr++));\n",
     "            res0 = vmulq_f32(imul, vld1q_f32((const float*)xsptr++)); /* was mul */\n",
     "atanps input scale"),
    ("      do {\n         *dptr++ *= *sptr++;\n      } while(--i);\n",
     "      do {\n         *dptr++ = *sptr++ * f; /* was *dptr *= *sptr */\n      } while(--i);\n",
     "fmul_value tail"),
    ("   return (FN(vtestzq_f32,A)(x.val[0]) && FN(vtestzq_f32,A)(x.val[1]));\n",
     "   return (FN(vtestzq_f32,A)(x.val[0]) || FN(vtestzq_f32,A)(x.val[1])); /* any lane non-zero; was && */\n",
     "waveform harmonic-block test"),
])

# 1b. the vector atan helper used by batch_atanps had its range-reduction masks
#     inverted (z = ~w & x is never true) and never added y; rewrite that part to
#     match the C version.
p = _inside(tree, "src/software/cpu/arch2d_neon_template.c")
s = open(p).read()
a = s.find('   // w = a > tan(PI / 8)\n   float32x4_t tan_pi_8 = vdupq_n_f32(GMATH_TAN_PI_8);\n   uint32x4_t w = vcgtq_f32(abs_a, tan_pi_8);\n')
b = s.find('   // a = (~x & a) | w\n   float32x4_t adjusted_a = vbslq_f32(x, w_final, abs_a);\n')
assert a > 0 and b > a and s.count('   // w = a > tan(PI / 8)\n   float32x4_t tan_pi_8 = vdupq_n_f32(GMATH_TAN_PI_8);\n   uint32x4_t w = vcgtq_f32(abs_a, tan_pi_8);\n') == 1, "vatanq anchors"
s = s[:a] + '   /* Range reduction as in the C version (FN(atan) in arch2d_template.c):\n    *  a > tan(3pi/8): y = pi/2, w = -1/a;  a > tan(pi/8): y = pi/4, w = (a-1)/(a+1);\n    *  else y = 0, w = a.  The old code had these masks backwards. */\n   float32x4_t one = vdupq_n_f32(1.0f);\n   uint32x4_t big = vcgtq_f32(abs_a, vdupq_n_f32(GMATH_TAN_3PI_8));\n   uint32x4_t mid = vandq_u32(vcgtq_f32(abs_a, vdupq_n_f32(GMATH_TAN_PI_8)), vmvnq_u32(big));\n   float32x4_t y = vbslq_f32(big, vdupq_n_f32(GMATH_PI_2),\n                             vbslq_f32(mid, vdupq_n_f32(GMATH_PI_4), vdupq_n_f32(0.0f)));\n   float32x4_t w_big = vnegq_f32(vdivq_f32(one, abs_a));\n   float32x4_t w_mid = vdivq_f32(vsubq_f32(abs_a, one), vaddq_f32(abs_a, one));\n   float32x4_t adjusted_a = vbslq_f32(big, w_big, vbslq_f32(mid, w_mid, abs_a));\n' + s[b+len('   // a = (~x & a) | w\n   float32x4_t adjusted_a = vbslq_f32(x, w_final, abs_a);\n'):]
old_res = "   float32x4_t result = vmlaq_f32(poly, vmulq_f32(a2, adjusted_a), adjusted_a);\n"
assert s.count(old_res) == 1, "vatanq result anchor"
s = s.replace(old_res, "   float32x4_t result = vaddq_f32(y, vmlaq_f32(adjusted_a, poly, vmulq_f32(a2, adjusted_a)));\n")
old_sign = "   result = vreinterpretq_f32_u32(vorrq_u32(vreinterpretq_u32_f32(result), vreinterpretq_u32_f32(sign)));\n"
assert s.count(old_sign) == 1, "vatanq sign anchor"
s = s.replace(old_sign, "   result = vreinterpretq_f32_u32(veorq_u32(vreinterpretq_u32_f32(result), vreinterpretq_u32_f32(sign))); /* sign*result, as in C */\n")
open(p, "w").write(s)
print("patched", p, "(vatanq_f32)")

patch("src/software/cpu/arch3d_neon64.c", [
    ("static inline float\nhsum_float64x4_neon64(float64x2_t v[2]) {",
     "static inline double\nhsum_float64x4_neon64(float64x2_t v[2]) {", "hsum"),
    ("float\n_vec3dMagnitudeSquared_neon64(const vec3d_ptr v)",
     "double\n_vec3dMagnitudeSquared_neon64(const vec3d_ptr v)", "magnitude squared"),
    ("float\n_vec3dMagnitude_neon64(const vec3d_ptr v) {\n   return sqrtf(_vec3dMagnitudeSquared_neon64(v));",
     "double\n_vec3dMagnitude_neon64(const vec3d_ptr v) {\n   return sqrt(_vec3dMagnitudeSquared_neon64(v));", "magnitude"),
    ("float\n_vec3dDotProduct_neon64(const vec3d_ptr v1, const vec3d_ptr v2)",
     "double\n_vec3dDotProduct_neon64(const vec3d_ptr v1, const vec3d_ptr v2)", "dot product"),
])
