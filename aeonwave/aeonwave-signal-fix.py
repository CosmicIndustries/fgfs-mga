#!/usr/bin/env python3
"""Fixes the AeonWave mixer-thread stop that froze FlightGear and cut the sound
(base/xthreads.c, _aaxSignalWaitTimed), in a COPY of the tree.

When the wake-up signal arrives while the mixer thread is still busy (not yet
waiting), _aaxSignalWaitTimed takes the "already triggered" branch but returns
false. Every backend loops on `while (res == AAX_TIMEOUT || res == true)`, so the
mixer thread quits: sound stops for good, and the next batched AAX_UPDATE from
FlightGear waits forever for that thread (the freeze; gdb showed SGSoundMgr::update
-> aaxMixerSetState -> _aaxSemaphoreWaitNoTimeout with no aaxMixer thread).
Heavy load makes it likelier. Fix: a consumed trigger is a successful wait, so
return true. Shutdown is unaffected (it clears thread.started first).
First applied on the board Nov 21 (lib d0f94343); this script puts it in the repo.
Usage: aeonwave-signal-fix.py TREE"""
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
    sys.exit("usage: aeonwave-signal-fix.py TREE")
p = _inside(sys.argv[1], "base/xthreads.c")
s = open(p).read()
old = """   else if (signal->triggered > 0) {
      signal->triggered--;
   }
"""
new = """   else if (signal->triggered > 0) {
      signal->triggered--;
      rv = true;	/* the trigger arrived before we waited; was false, which stopped the mixer thread */
   }
"""
if new in s:
    print("already patched", p); sys.exit(0)
assert s.count(old) == 1, "triggered-branch anchor"
open(p, "w").write(s.replace(old, new))
print("patched", p)
