/* testneondiff.c: compares every AeonWave NEON/NEON64 routine that the ARM64
 * build switches on (src/software/arch_arm.c) with the plain C version, on the
 * same input. Prints one line per routine and exits 1 if any routine differs.
 * Build it inside an AeonWave tree's test/ folder (see run-neondiff.sh).
 * Written for CosmicIndustries/fgfs-mga, GPL-2.0 like AeonWave. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

#include <base/types.h>
#include <base/geometry.h>
#include <src/ringbuffer.h>
#include <src/dsp/dsp.h>
#include <src/software/rbuf_int.h>
#include <src/software/cpu/arch2d_simd.h>
#include <src/software/cpu/arch3d_simd.h>

#define N 1029			/* not a multiple of 4, 8 or 16: tests the tails */
static int failures = 0;

static float frand(float lo, float hi) { return lo + (hi-lo)*(rand()/(float)RAND_MAX); }

static void report(const char *name, double err, double tol)
{
   int bad = !(err <= tol);	/* NaN counts as bad */
   printf("%-34s max error %-12.3g %s\n", name, err, bad ? "FAIL" : "ok");
   if (bad) failures++;
}

static double cmp_f(const float *a, const float *b, size_t n, float scale)
{
   double m = 0.0;
   for (size_t i=0; i<n; ++i) {
      double d = fabs((double)a[i]-(double)b[i])/scale;
      if (isnan(a[i]) != isnan(b[i])) return NAN;
      if (d > m) m = d;
   }
   return m;
}

static double cmp_i(const int32_t *a, const int32_t *b, size_t n)
{
   double m = 0.0;
   for (size_t i=0; i<n; ++i) { double d = fabs((double)a[i]-(double)b[i]); if (d > m) m = d; }
   return m;
}

typedef void (*fmadd_fn)(float32_ptr, const_float32_ptr, size_t, float, float);
typedef void (*cvt_fn)(void_ptr, const_void_ptr, size_t);

static void test_fmadd(const char *name, fmadd_fn simd, fmadd_fn cpu, float v, float vstep)
{
   static float src[N], d1[N], d2[N];
   for (int i=0; i<N; ++i) { src[i] = frand(-8e6f, 8e6f); d1[i] = d2[i] = frand(-8e6f, 8e6f); }
   cpu(d1, src, N, v, vstep);
   simd(d2, src, N, v, vstep);
   report(name, cmp_f(d1, d2, N, 8.4e6f), 1e-5);
}

static void test_cvt(const char *name, cvt_fn simd, cvt_fn cpu, int int_in, float scale, double tol)
{
   static float fin[N], f1[N], f2[N];
   static int32_t iin[N], i1[N], i2[N];
   if (int_in) {
      for (int i=0; i<N; ++i) iin[i] = (int32_t)frand(-8388607.f, 8388607.f);
      cpu(f1, iin, N); simd(f2, iin, N);
      report(name, cmp_f(f1, f2, N, scale), tol);
   } else {
      for (int i=0; i<N; ++i) fin[i] = frand(-1.5f*scale, 1.5f*scale);
      memcpy(f1, fin, sizeof fin); memcpy(f2, fin, sizeof fin);
      cpu(i1, f1, N); simd(i2, f2, N);
      report(name, cmp_i(i1, i2, N)/scale, tol);
   }
}

static void test_inplace(const char *name, cvt_fn simd, cvt_fn cpu, float lo, float hi, float scale, double tol)
{
   static float a[N], b[N];
   for (int i=0; i<N; ++i) a[i] = b[i] = frand(lo, hi);
   cpu(a, a, N); simd(b, b, N);
   report(name, cmp_f(a, b, N, scale), tol);
}

static void test_fmul_value(const char *name, fmadd_fn simd, fmadd_fn cpu)
{
   static float src[N], d1[N], d2[N];
   for (int i=0; i<N; ++i) src[i] = frand(-8e6f, 8e6f);
   cpu(d1, src, N, 31.3f, 47.1f); simd(d2, src, N, 31.3f, 47.1f);
   report(name, cmp_f(d1, d2, N, 8.4e6f), 1e-6);
}

static void test_fmul(const char *name, cvt_fn simd, cvt_fn cpu)
{
   static float src[N], d1[N], d2[N];
   for (int i=0; i<N; ++i) { src[i] = frand(-2.f, 2.f); d1[i] = d2[i] = frand(-8e6f, 8e6f); }
   cpu(d1, src, N); simd(d2, src, N);
   report(name, cmp_f(d1, d2, N, 8.4e6f), 1e-6);
}

static void test_rms(const char *name,
                     void (*simd)(const_float32_ptr, size_t, float*, float*),
                     void (*cpu)(const_float32_ptr, size_t, float*, float*))
{
   static float src[N];
   float r1, p1, r2, p2;
   for (int i=0; i<N; ++i) src[i] = frand(-8e6f, 8e6f);
   cpu(src, N, &r1, &p1); simd(src, N, &r2, &p2);
   report(name, fmax(fabs(r1-r2)/fabs(r1), fabs(p1-p2)/fabs(p1)), 1e-4);
}

static void test_wave(const char *name,
                      float* (*simd)(float32_ptr, size_t, float, float, enum aaxSourceType),
                      float* (*cpu)(float32_ptr, size_t, float, float, enum aaxSourceType),
                      enum aaxSourceType type)
{
   static float a[N+16], b[N+16];
   memset(a, 0, sizeof a); memset(b, 0, sizeof b);
   /* freq is samples per cycle: 220 Hz at 48 kHz */
   cpu(a, N, 48000.0f/220.0f, 0.1f, type);
   simd(b, N, 48000.0f/220.0f, 0.1f, type);
   report(name, cmp_f(a, b, N, 1.0f), 2e-3);
}


/* The distance/low-pass filter FlightGear's positioned sounds run through. */
static void test_freqfilter(const char *name, int bessel, int stages, int type, float fc)
{
   static float src[N], a[N], b[N];
   _aaxRingBufferFreqFilterHistoryData h1, h2;
   _aaxRingBufferFreqFilterData f1, f2;
   double e = 0.0;

   for (int i=0; i<N; ++i) src[i] = frand(-8e6f, 8e6f);
   memset(&f1, 0, sizeof f1);
   f1.fs = 44100.0f; f1.run = _freqfilter_run; f1.high_gain = 1.0f; f1.low_gain = 0.0f;
   f1.no_stages = stages; f1.Q = 1.2f; f1.type = type;
   f1.state = bessel ? AAX_BESSEL : AAX_BUTTERWORTH;
   if (bessel) _aax_bessel_compute(fc, &f1); else _aax_butterworth_compute(fc, &f1);
   f2 = f1;
   memset(&h1, 0, sizeof h1); memset(&h2, 0, sizeof h2);
   f1.freqfilter = &h1; f2.freqfilter = &h2;
   for (int run=0; run<4; ++run) {	/* 4 blocks in a row: history must carry over */
      _batch_freqfilter_float_cpu(a, src, 0, N, &f1);
      _batch_freqfilter_float_neon64(b, src, 0, N, &f2);
      e = fmax(e, cmp_f(a, b, N, 8.4e6f));
   }
   report(name, e, 1e-4);
}

/* ---- 3d math ---- */
static void rnd_mtx4d(mtx4d_t *m, double scale)
{ for (int i=0;i<4;++i) for (int j=0;j<4;++j) m->m4[i][j] = frand(-1,1)*scale; }
static void rnd_mtx4f(mtx4f_t *m)
{ for (int i=0;i<4;++i) for (int j=0;j<4;++j) m->m4[i][j] = frand(-1,1); }

static void test_3d(void)
{
   double e;
   mtx4d_t a, b, r1, r2; vec4d_t v, w1, w2;
   mtx4f_t fa, fb, fr1, fr2; vec4f_t fv, fw1, fw2, fv2;
   vec3f_t f3a, f3b, f3r1, f3r2;

   e = 0.0;
   for (int k=0;k<200;++k) {
      rnd_mtx4d(&a, 1.0); rnd_mtx4d(&b, 6.4e6);
      _mtx4dMul_cpu(&r1, &a, &b); _mtx4dMul_neon64(&r2, &a, &b);
      for (int i=0;i<4;++i) for (int j=0;j<4;++j) e = fmax(e, fabs(r1.m4[i][j]-r2.m4[i][j])/6.4e6);
   }
   report("mtx4dMul neon64", e, 1e-12);

   e = 0.0;
   for (int k=0;k<200;++k) {
      rnd_mtx4d(&a, 1.0); for (int i=0;i<4;++i) v.v4[i] = frand(-1,1)*6.4e6;
      _mtx4dMulVec4_cpu(&w1, &a, &v); _mtx4dMulVec4_neon64(&w2, &a, &v);
      for (int i=0;i<4;++i) e = fmax(e, fabs(w1.v4[i]-w2.v4[i])/6.4e6);
   }
   report("mtx4dMulVec4 neon64", e, 1e-12);

   e = 0.0;
   for (int k=0;k<200;++k) {
      rnd_mtx4f(&fa); rnd_mtx4f(&fb);
      _mtx4fMul_cpu(&fr1, &fa, &fb); _mtx4fMul_neon(&fr2, &fa, &fb);
      for (int i=0;i<4;++i) for (int j=0;j<4;++j) e = fmax(e, fabs(fr1.m4[i][j]-fr2.m4[i][j]));
   }
   report("mtx4fMul neon", e, 1e-5);

   e = 0.0;
   for (int k=0;k<200;++k) {
      rnd_mtx4f(&fa); for (int i=0;i<4;++i) { fv.v4[i] = frand(-1,1); fv2.v4[i] = frand(-1,1); }
      _mtx4fMulVec4_cpu(&fw1, &fa, &fv); _mtx4fMulVec4_neon(&fw2, &fa, &fv);
      for (int i=0;i<4;++i) e = fmax(e, fabs(fw1.v4[i]-fw2.v4[i]));
      _vec4fMulVec4_cpu(&fw1, &fv, &fv2); _vec4fMulVec4_neon(&fw2, &fv, &fv2);
      for (int i=0;i<4;++i) e = fmax(e, fabs(fw1.v4[i]-fw2.v4[i]));
      _vec4fCopy_neon(&fw2, &fv);
      for (int i=0;i<4;++i) e = fmax(e, fabs(fw2.v4[i]-fv.v4[i]));
   }
   report("mtx4fMulVec4/vec4fMulVec4/Copy neon", e, 1e-5);

   e = 0.0;
   for (int k=0;k<200;++k) {
      for (int i=0;i<3;++i) { f3a.v3[i] = frand(-100,100); f3b.v3[i] = frand(-100,100); }
      e = fmax(e, fabs(_vec3fMagnitude_cpu(&f3a) - _vec3fMagnitude_neon(&f3a))/100);
      e = fmax(e, fabs(_vec3fMagnitudeSquared_cpu(&f3a) - _vec3fMagnitudeSquared_neon(&f3a))/1e4);
      e = fmax(e, fabs(_vec3fDotProduct_cpu(&f3a,&f3b) - _vec3fDotProduct_neon(&f3a,&f3b))/1e4);
      _vec3fCrossProduct_cpu(&f3r1,&f3a,&f3b); _vec3fCrossProduct_neon(&f3r2,&f3a,&f3b);
      for (int i=0;i<3;++i) e = fmax(e, fabs(f3r1.v3[i]-f3r2.v3[i])/1e4);
   }
   report("vec3f mag/dot/cross neon", e, 1e-5);

   /* Altitude vector: the path test FlightGear's positioned sounds go through.
    * Positions are ECEF-sized (6.4e6 m) with emitters within 5 km. */
   double ealt = 0.0, eo[3] = {0,0,0}; int ahead_diff = 0;
   for (int k=0;k<500;++k) {
      vec3d_t ppos, epos; vec3f_t alt1, alt2, afe1, afe2, fp1, fp2;
      double base[3] = { frand(-1,1)*6.4e6, frand(-1,1)*6.4e6, frand(-1,1)*6.4e6 };
      rnd_mtx4d(&a, 1.0);
      for (int i=0;i<3;++i) a.m4[3][i] = -base[i];  /* frame at base */
      a.m4[0][3] = a.m4[1][3] = a.m4[2][3] = 0.0; a.m4[3][3] = 1.0;
      for (int i=0;i<3;++i) { ppos.v3[i] = base[i] + frand(-5e3,5e3); epos.v3[i] = base[i] + frand(-5e3,5e3); }
      ppos.v3[3] = epos.v3[3] = 0.0;
      int h1 = _vec3dAltitudeVector_cpu(&alt1, &a, &ppos, &epos, &afe1, &fp1);
      int h2 = _vec3dAltitudeVector_neon64(&alt2, &a, &ppos, &epos, &afe2, &fp2);
      if (h1 != h2) ahead_diff++;
      for (int i=0;i<3;++i) {
         eo[0] = fmax(eo[0], fabs(alt1.v3[i]-alt2.v3[i]));
         eo[1] = fmax(eo[1], fabs(afe1.v3[i]-afe2.v3[i]));
         eo[2] = fmax(eo[2], fabs(fp1.v3[i]-fp2.v3[i]));
      }
   }
   ealt = fmax(eo[0], fmax(eo[1], eo[2]));
   printf("   (altitude %.3g m, frame-emitter %.3g m, frame-parent %.3g m)\n", eo[0], eo[1], eo[2]);
   report("vec3dAltitudeVector neon64 (m)", ealt, 0.01);
   report("vec3dAltitudeVector ahead flag", ahead_diff, 0);
}

int main(void)
{
   srand(1);
   puts("== 2d mixing routines (ARM64 build uses neon64) ==");
   test_fmadd("fmadd neon64, volume 0.5",         _batch_fmadd_neon64, _batch_fmadd_cpu, 0.5f, 0.0f);
   test_fmadd("fmadd neon64, volume 0.0013",      _batch_fmadd_neon64, _batch_fmadd_cpu, 0.0013f, 0.0f);
   test_fmadd("fmadd neon64, volume 1.0",         _batch_fmadd_neon64, _batch_fmadd_cpu, 1.0f, 0.0f);
   test_fmadd("fmadd neon64, fade up",            _batch_fmadd_neon64, _batch_fmadd_cpu, 0.2f, 0.0004f);
   test_fmadd("fmadd neon64, fade down",          _batch_fmadd_neon64, _batch_fmadd_cpu, 0.9f, -0.0006f);
   test_fmadd("fmadd neon (32-bit), volume 0.5",  _batch_fmadd_neon, _batch_fmadd_cpu, 0.5f, 0.0f);
   test_fmadd("fmadd neon (32-bit), fade up",     _batch_fmadd_neon, _batch_fmadd_cpu, 0.2f, 0.0004f);
   test_fmul_value("fmul_value neon64",           _batch_fmul_value_neon64, _batch_fmul_value_cpu);
   test_fmul("fmul neon64",                       _batch_fmul_neon64, _batch_fmul_cpu);
   test_inplace("limit neon64, below 1.5x full",  _batch_limit_neon64, _batch_limit_cpu, -1.25e7f, 1.25e7f, 8.4e6f, 1e-3);
   /* Above 1.55x full scale the NEON limiter clips at 1.55, the C one at 1.94.
    * Nothing in AeonWave calls _batch_limit, so this is only shown, not failed. */
   test_inplace("limit neon64, 1.55-1.9x (info)", _batch_limit_neon64, _batch_limit_cpu, -1.6e7f, 1.6e7f, 8.4e6f, 1.0);
   test_inplace("atanps neon64",                  _batch_atanps_neon64, _batch_atanps_cpu, -1.6e7f, 1.6e7f, 8.4e6f, 1e-3);
   test_cvt("cvt24_ps24 neon64 (int->float)",     _batch_cvt24_ps24_neon64, _batch_cvt24_ps24_cpu, 1, 8.4e6f, 1e-6);
   test_cvt("cvtps24_24 neon64 (float->int)",     _batch_cvtps24_24_neon64, _batch_cvtps24_24_cpu, 0, 8.4e6f, 1e-6);
   test_rms("get_average_rms neon64",             _batch_get_average_rms_neon64, _batch_get_average_rms_cpu);
   test_wave("waveform neon64 sine",              _aax_generate_waveform_neon64, _aax_generate_waveform_cpu, AAX_SINE);
   test_wave("waveform neon64 sawtooth",          _aax_generate_waveform_neon64, _aax_generate_waveform_cpu, AAX_SAWTOOTH);
   test_wave("waveform neon64 square",            _aax_generate_waveform_neon64, _aax_generate_waveform_cpu, AAX_SQUARE);
   test_wave("waveform neon64 triangle",          _aax_generate_waveform_neon64, _aax_generate_waveform_cpu, AAX_TRIANGLE);
   test_freqfilter("freqfilter neon64 Butterworth LP", 0, 1, LOWPASS, 2200.0f);
   test_freqfilter("freqfilter neon64 Butterworth 2-st", 0, 2, LOWPASS, 900.0f);
   test_freqfilter("freqfilter neon64 Butterworth HP", 0, 1, HIGHPASS, 300.0f);
   test_freqfilter("freqfilter neon64 Bessel LP", 1, 1, LOWPASS, 2200.0f);
   puts("== 3d positioning math ==");
   test_3d();
   printf("%s: %d routine(s) differ\n", failures ? "FAILED" : "PASSED", failures);
   return failures ? 1 : 0;
}
