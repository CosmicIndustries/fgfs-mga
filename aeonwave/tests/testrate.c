/* testrate.c: checks that an in-memory AeonWave buffer keeps the rate it was given (FlightGear's Flite ATC
 * voices: aaxBufferCreate, AAX_FREQUENCY 48000, then the data). Unfixed, the buffer stays tagged 20000 Hz
 * whenever AeonWave keeps it in its own format (under 500 MB free memory, forced here with
 * AAX_USE_MIXER_FMT=false), and a 48 kHz voice plays 2.4x slow: AAX_NO_SAMPLES reads 2.4x the samples.
 * Exit 0 = fixed, 1 = the bug is still there.  Build/run: run-test.sh testrate AEONWAVE_TREE BUILD_DIR */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <aax/aax.h>

static int check(aaxConfig cfg, unsigned rate)
{
   unsigned n = rate, i;   /* one second */
   short *pcm = malloc(n*sizeof(short));
   aaxBuffer buf = aaxBufferCreate(cfg, n, 1, AAX_PCM16S);
   long long got_rate, got_n;
   int ok;
   for (i = 0; i < n; i++) pcm[i] = (short)((i*997) % 20000 - 10000);
   aaxBufferSetSetup(buf, AAX_FREQUENCY, rate);
   aaxBufferSetData(buf, pcm);
   got_rate = aaxBufferGetSetup(buf, AAX_SAMPLE_RATE);
   got_n = aaxBufferGetSetup(buf, AAX_NO_SAMPLES);
   ok = (got_rate == rate && got_n == n);
   printf("%5u Hz voice: rate %lld, %lld samples (want %u)  %s\n", rate, got_rate, got_n, n,
          ok ? "ok" : "FAIL: plays at the wrong speed");
   aaxBufferDestroy(buf);
   free(pcm);
   return ok;
}

int main(void)
{
   char dev[256];
   const char *tmp = getenv("TMPDIR");
   aaxConfig cfg;
   int bad = 0;
   setenv("AAX_USE_MIXER_FMT", "false", 1);   /* as on the board while flying */
   snprintf(dev, sizeof dev, "AeonWave on Audio Files: %s/testrate.wav", tmp ? tmp : "/tmp");
   cfg = aaxDriverOpenByName(dev, AAX_MODE_WRITE_STEREO);
   if (!cfg) { puts("no AeonWave file device"); puts("FAILED"); return 1; }
   aaxMixerSetState(cfg, AAX_INITIALIZED);
   if (!check(cfg, 48000)) bad = 1;
   if (!check(cfg, 22050)) bad = 1;
   if (!check(cfg, 16000)) bad = 1;
   aaxMixerSetState(cfg, AAX_STOPPED);
   aaxDriverClose(cfg);
   aaxDriverDestroy(cfg);
   puts(bad ? "FAILED" : "PASSED");
   return bad;
}
