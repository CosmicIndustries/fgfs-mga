#!/usr/bin/env python3
"""release_check.py PORT FG_HOME [seconds_to_hover]: centred-stick check for a YASim helicopter on the cloud bench.

FlightGear must be running with the bench pilot add-on (tests/bench/heli/pilot-addon) and telnet on PORT. This
starts the engine (R22 autostart), lets the add-on's pilot model lift off and hover for a while (it flies the
cyclic, pedals and collective every frame), then centres the stick and lets go of the cyclic for 10 s while the
pilot model keeps flying the pedals and collective. That is what a joystick does when the pilot relaxes: it springs
back to its centre. The log is FG_HOME/Export/release.csv (one row per frame).

Prints the hover cyclic the pilot model needed, and how far roll and pitch moved in the 3 s after the release.
PASS: under 15 deg both ways (a real helicopter wanders off slowly with the cyclic left alone; before the hover trim
the R22 rolled 61 deg in 1 s and crashed). Run it on a bench that makes 25+ frames per second: at 4 fps nothing flies.
"""
import csv, os, socket, sys, time
port, home = int(sys.argv[1]), sys.argv[2]
hover_s = float(sys.argv[3]) if len(sys.argv) > 3 else 40
s = socket.create_connection(("127.0.0.1", port), 10); s.settimeout(20); buf = b""
def cmd(c):
    global buf
    s.sendall((c + "\r\n").encode())
    if not c.startswith("get"): return None
    while b"\n" not in buf: buf += s.recv(65536)
    line, buf = buf.split(b"\n", 1); return line.decode().strip()
def get(p):
    try: return float(cmd("get " + p))
    except ValueError: return 0.0
cmd("data")
cmd("set /controls/engines/engine/throttle 1")          # R22 collective lever: 1 = down
cmd("set /sim/model/autostart true")
t0 = time.time()
while get("/rotors/main/rpm") < 520:
    if time.time() - t0 > 120: sys.exit("release_check: rotor never reached 520 rpm")
    time.sleep(1)
log = os.path.join(home, "Export", "release.csv")
for c in ("set /bench/file " + log, "set /bench/kp 0.03", "set /bench/kd 0.02", "set /bench/ki 0.01",
          "set /bench/kv 0.5", "set /bench/mode 0", "set /bench/on 1"):
    cmd(c)
time.sleep(hover_s)
cmd("set /bench/mode 1"); cmd("set /controls/flight/aileron 0"); cmd("set /controls/flight/elevator 0")
t_rel = get("/sim/time/elapsed-sec")
time.sleep(10)
cmd("set /bench/on 0"); time.sleep(1)
rows = list(csv.DictReader(open(log)))
t_start = float(rows[0]["t"]); rel = t_rel - get("/sim/time/elapsed-sec") + float(rows[-1]["t"])   # release in log time
hov = [r for r in rows if rel - 15 < float(r["t"]) < rel]
after = [r for r in rows if rel <= float(r["t"]) < rel + 3]
if not hov or not after: sys.exit("release_check: no hover in the log (did it lift off?)")
avg = lambda k, rs: sum(float(r[k]) for r in rs) / len(rs)
r0, p0 = avg("roll", hov[-5:]), avg("pitch", hov[-5:])
droll = max(abs(float(r["roll"]) - r0) for r in after); dpitch = max(abs(float(r["pitch"]) - p0) for r in after)
print("hover cyclic (stick, -1..1): lateral %+.2f, fore-aft %+.2f; pedal %+.2f; trim on: aileron %s, elevator %s"
      % (avg("ail", hov), avg("ele", hov), avg("rud", hov), cmd("get /controls/flight/aileron-trim"),
         cmd("get /controls/flight/elevator-trim")))
ok = droll < 15 and dpitch < 15
print("%s: in the 3 s after the stick was centred, roll moved %.0f deg and pitch %.0f deg"
      % ("PASS" if ok else "PROBLEM", droll, dpitch))
sys.exit(0 if ok else 1)
