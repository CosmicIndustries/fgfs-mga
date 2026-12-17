/* testsignal.c: checks that AeonWave's _aaxSignalWaitTimed reports success when
 * the trigger came in before the wait (the case that stopped the mixer thread and
 * froze FlightGear). Exit 0 = fixed, 1 = the bug is still there.
 * Build/run: run-test.sh testsignal AEONWAVE_TREE BUILD_DIR */
#include <stdio.h>
#include <base/types.h>
#include <base/xthreads.h>
#include <aax/aax.h>

int main(void)
{
   _aaxSignal sig;
   int bad = 0, r;

   if (_aaxSignalInit(&sig) != 0 && _aaxSignalInit(&sig) != thrd_success) { puts("init failed"); }

   /* 1. trigger first, wait after: the mixer thread's usual case under load */
   _aaxSignalTrigger(&sig);
   _aaxMutexLock(sig.mutex);
   r = _aaxSignalWaitTimed(&sig, 0.05f);
   _aaxMutexUnLock(sig.mutex);
   printf("trigger before wait: returns %d (want %d = true)  %s\n", r, true, r == true ? "ok" : "FAIL: mixer thread would stop");
   if (r != true) bad = 1;

   /* 2. no trigger: must time out, so the mixer loop keeps going */
   _aaxMutexLock(sig.mutex);
   r = _aaxSignalWaitTimed(&sig, 0.02f);
   _aaxMutexUnLock(sig.mutex);
   printf("no trigger:          returns %d (want %d = AAX_TIMEOUT)  %s\n", r, AAX_TIMEOUT, r == AAX_TIMEOUT ? "ok" : "FAIL");
   if (r != AAX_TIMEOUT) bad = 1;

   _aaxSignalFree(&sig);
   puts(bad ? "FAILED" : "PASSED");
   return bad;
}
