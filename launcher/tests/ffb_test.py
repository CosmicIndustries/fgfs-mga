#!/usr/bin/env python3
"""Tests fgfs-mga-ffb without a stick or FlightGear: real UDP packets in, a fake stick out."""
import json
import os
import socket
import sys
import tempfile
from importlib.machinery import SourceFileLoader

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.environ["HOME"] = tempfile.mkdtemp()
m = SourceFileLoader("ffb", os.path.join(ROOT, "src", "fgfs-mga-ffb")).load_module()
m.CONF = os.path.join(os.environ["HOME"], ".config", "fgfs-mga", "ffb.json")
FAILS = []


def check(cond, what):
    print(("PASS  " if cond else "FAIL  ") + what)
    if not cond:
        FAILS.append(what)


def line(**kw):
    s = dict(ias=0, gs=0, alpha=0, stall=0, wow0=0, wow1=0, wow2=0, trim=0, frozen=0, bass=0)
    s.update(kw)
    return ",".join(str(s[f]) for f in m.FIELDS)


c = m.load_conf()
check(c["spring"] < 100 and c["buffet"] < 100 and c["rumble"] < 100, "effect defaults leave headroom below 100%")
check(c["master"] == 100, "stick gain defaults to full, so the sliders alone set the strength")
check(m.parse("1,2,3") is None and m.parse(line(ias=90))["ias"] == 90.0, "parses FlightGear's line, rejects junk")

t_slow = m.targets(m.parse(line(ias=20)), c)
t_fast = m.targets(m.parse(line(ias=c["vref_kt"])), c)
check(t_fast["spring"][0] > t_slow["spring"][0] > 0, "spring stiffens with airspeed")
check(abs(t_fast["spring"][0] - c["spring"] / 100) < 1e-3, "full stiffness at vref = spring slider")
check(m.targets(m.parse(line(ias=90, trim=0.4)), c)["spring"][1] < 0, "spring centre follows elevator trim")
check(m.targets(m.parse(line(ias=60, alpha=5)), c)["buffet"][0] == 0, "no buffet in normal flight")
b = m.targets(m.parse(line(ias=50, alpha=c["buffet_alpha"] + 3)), c)["buffet"][0]
check(0 < b <= c["buffet"] / 100, "buffet near the stall, capped by its slider")
check(m.targets(m.parse(line(ias=50, stall=1)), c)["buffet"][0] > 0, "stall warning alone starts the buffet")
check(m.targets(m.parse(line(ias=50, alpha=30, wow0=1)), c)["buffet"][0] == 0, "no buffet on the ground")
r0 = m.targets(m.parse(line(gs=1, wow0=1)), c)["rumble"][0]
r1 = m.targets(m.parse(line(gs=20, wow0=1, wow1=1)), c)["rumble"][0]
r2 = m.targets(m.parse(line(gs=60, wow1=1)), c)["rumble"][0]
check(r0 == 0 and 0 < r1 < r2 <= c["rumble"] / 100, "ground rumble grows with ground speed")
check(m.targets(m.parse(line(gs=60, wow1=1)), dict(c, rumble=0))["rumble"][0] == 0, "slider at 0 turns an effect off")
check(m.targets(m.parse(line(gs=30, wow0=1, frozen=1)), c)["rumble"][0] == 0, "paused sim: no shaking")

check(m.targets(m.parse(line(bass=0)), c)["bass"][0] == 0, "no bass cue with the property at 0")
bass_half = m.targets(m.parse(line(bass=0.5)), c)["bass"][0]
check(abs(bass_half - c["rumble"] / 200) < 1e-3, "bass cue scales with the rumble slider, not its own")
check(m.targets(m.parse(line(bass=1, frozen=1)), c)["bass"][0] == 0, "paused sim: no bass cue either")


class FakeStick:
    made = []

    def __init__(self):
        self.calls, self.gains, self.closed = [], [], False
        FakeStick.made.append(self)

    def gain(self, p):
        self.gains.append(p)

    def set(self, kind, value):
        self.calls.append((kind, value))

    def stop(self):
        self.calls.append(("stop", None))

    def close(self):
        self.closed = True


rx = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
rx.bind(("127.0.0.1", 0))
tx = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
port = rx.getsockname()[1]
for ln in [line(ias=90), line(ias=90), line(ias=40, alpha=c["buffet_alpha"] + 5, stall=1), "garbage"]:
    tx.sendto((ln + "\n").encode(), ("127.0.0.1", port))
m.save_conf(dict(c, master=55))
m.run([], stick_factory=FakeStick, sock=rx, max_loops=6)
st = FakeStick.made[-1]
check(st.gains == [55], "master strength from the settings file sets the stick gain once")
kinds = [k for k, _v in st.calls]
check(kinds[:3] == ["spring", "buffet", "rumble"], "all three effects set on the first packet")
check(any(k == "buffet" and v[0] > 0 for k, v in st.calls), "buffet turned on by the stall packet")
check(st.closed, "effects erased when the bridge stops")

# lost data -> stop; disabled -> stop
clock = iter([0, 0.1, 0.2, 5.0, 5.1, 5.2, 5.3]).__next__
tx.sendto((line(ias=90) + "\n").encode(), ("127.0.0.1", port))
m.run([], stick_factory=FakeStick, sock=rx, clock=clock, max_loops=6)
check(("stop", None) in FakeStick.made[-1].calls, "effects stop when FlightGear stops sending")
m.save_conf(dict(c, enabled=False))
tx.sendto((line(ias=90) + "\n").encode(), ("127.0.0.1", port))
m.run([], stick_factory=FakeStick, sock=rx, max_loops=3)
check(FakeStick.made[-1].calls[:1] == [("stop", None)], "switched off in settings: nothing plays")


def no_stick():
    raise OSError("no such device")


check(m.run([], stick_factory=no_stick, sock=rx, max_loops=2) == 0, "keeps running (waiting) without the stick")
saved = json.load(open(m.CONF))
check(set(saved) == set(m.DEFAULTS), "settings file holds every setting")

# ---- Dec 25: stronger defaults; a file saved untouched with the first defaults moves to the new ones ----
first = dict(m.DEFAULTS, master=70, spring=45, buffet=50, rumble=35)
json.dump(first, open(m.CONF, "w"))
c2 = m.load_conf()
check(c2["master"] == 100 and c2["spring"] == m.DEFAULTS["spring"], "untouched first-default file gets the new strengths")
json.dump(dict(first, spring=55), open(m.CONF, "w"))
c3 = m.load_conf()
check(c3["spring"] == 55 and c3["master"] == 70, "a file someone tuned keeps every value")
json.dump(["not", "a", "dict"], open(m.CONF, "w"))
check(m.load_conf()["spring"] == m.DEFAULTS["spring"], "a broken settings file falls back to the defaults")
os.remove(m.CONF)
cd = m.load_conf()
t0 = m.targets(m.parse(line(ias=0, wow0=1)), cd)["spring"][0]
check(abs(t0 - cd["spring"] / 100 * m.SPRING_FLOOR) < 1e-3 and t0 >= 0.17, "parked: bungee/friction floor, about a quarter of the slider")
t60 = m.targets(m.parse(line(ias=60)), cd)["spring"][0]
check(t60 > 0.45 * 0.40, "60 kt approach spring is stronger than the old defaults gave (0.18)")
check(m.cmd_set(["spring=80", "master=120"]) == 0, "set command saves")
c4 = m.load_conf()
check(c4["spring"] == 80 and c4["master"] == 100, "set clamps to the slider range")
check(m.cmd_set(["nope=1"]) == 2 and m.cmd_set(["spring=abc"]) == 2, "set refuses unknown keys and non-numbers")
check(m.cmd_show([]) == 0, "show runs without a stick")
print("\n%d failed" % len(FAILS))
sys.exit(1 if FAILS else 0)
