#!/usr/bin/env python3
"""Fixes slow (and fast) in-memory sounds in AeonWave (src/aax_buffer.c, AAX_FREQUENCY), in a COPY of the tree.

FlightGear makes Red Griffin / Flite ATC voices (48 kHz), Morse idents (22050 Hz) and marker beacons in memory:
aaxBufferCreate, then AAX_FREQUENCY, then the data. aaxBufferCreate already tags the buffer's ring buffer with
20000 Hz (MAXIMUM_CUTOFF), and AAX_FREQUENCY only retagged it while info.rate was 0, which it never is. When the
buffer is converted to the mixer format (AeonWave does this only while more than 500 MB of memory is free) the
rate comes out right; when it isn't (the board while flying), a 48 kHz voice plays at 20 kHz: 2.4x slow and
low. Fix: the ring buffer takes the new rate as long as it holds no data yet. Once data is in, AAX_FREQUENCY
keeps its old meaning. Only this test changes; the C++ header is untouched (the withdrawn Nov 21 attempt also
changed the header's buffer ownership, and left FlightGear silent).
Usage: aeonwave-rate-fix.py TREE"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fixlib import inside as _inside  # noqa: E402

if len(sys.argv) != 2:
    sys.exit("usage: aeonwave-rate-fix.py TREE")
p = _inside(sys.argv[1], "src/aax_buffer.c")
s = open(p).read()
old = """            if (rb && !handle->info.rate) {
               rb->set_paramf(rb, RB_FREQUENCY, (float)setup);
            }"""
new = """            /* was: only while info.rate == 0, but create sets it to MAXIMUM_CUTOFF, so a 48 kHz
             * in-memory buffer played at 20 kHz unless converted to the mixer format */
            if (rb && (!handle->info.rate || !rb->get_state(rb, RB_IS_VALID))) {
               rb->set_paramf(rb, RB_FREQUENCY, (float)setup);
            }"""
if new in s:
    print("already patched", p); sys.exit(0)
assert s.count(old) == 1, "AAX_FREQUENCY anchor"
open(p, "w").write(s.replace(old, new))
print("patched", p)
