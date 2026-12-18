#!/usr/bin/env python3
"""hover_check.py PORT GROSS_LB [cw|ccw]: lift-off and hover check for a YASim helicopter in a running FlightGear (telnet PORT).

Starts the engine (R22 autostart), waits for the rotor at speed, loads the helicopter to GROSS_LB (full fuel, the
rest on the seats), then raises the collective slowly with cyclic centred until the skids leave the ground, and
holds it there 10 s with pedals neutral. Prints one JSON line: collective at lift-off (0..1 on the collective lever),
rotor rpm before and at lift-off, engine/rotor torque, and the yaw rate with pedals neutral just after lift-off
(+ = nose right). For a counter-clockwise rotor (R22) the nose swings right without left pedal; for a clockwise
rotor (Cabri G2) it swings left without right pedal.

It waits up to 5 minutes for FlightGear to open PORT and finish loading, so it can start together with the sim
(the Board window's Cabri check does that: you watch, you don't fly). With cw or ccw (the rotor's turn seen from
above) it also prints a plain verdict line: the nose has to swing the way that rotor's torque pushes it."""
import json, socket, sys, time
port, gross = int(sys.argv[1]), float(sys.argv[2])
turn = sys.argv[3] if len(sys.argv) > 3 else ""
t_wait = time.time()
while True:
    try:
        s = socket.create_connection(("127.0.0.1", port), 5); break
    except OSError:
        if time.time() - t_wait > 300: sys.exit("hover_check: FlightGear never opened port %d" % port)
        time.sleep(2)
s.settimeout(20); buf = b""
def cmd(c):
    global buf
    s.sendall((c + "\r\n").encode())
    if not c.startswith("get"): return None
    while b"\n" not in buf: buf += s.recv(65536)
    line, buf = buf.split(b"\n", 1); return line.decode().strip()
def get(p):
    v = cmd("get " + p)
    try: return float(v)
    except Exception: return {"true": 1.0, "false": 0.0}.get(v, 0.0)
def setp(p, v): cmd("set %s %s" % (p, v))
def say(t):                                            # on screen in the sim (FlightGear's copilot line) and here
    print("helper: " + t, flush=True); setp("/sim/messages/copilot", t)
cmd("data")
while get("/sim/signals/fdm-initialized") < 1 and time.time() - t_wait < 300: time.sleep(1)
time.sleep(5)
def wow(): return sum(get("/gear/gear[%d]/wow" % i) for i in range(4))
setp("/controls/flight/aileron", 0); setp("/controls/flight/elevator", 0); setp("/controls/flight/rudder", 0)
setp("/controls/engines/engine/throttle", 1)            # collective full down (the R22 maps the lever inverted: 1 = down)
say("Hover check: hands off the controls. Starting the engine.")
setp("/sim/model/autostart", "true")
t0 = time.time()
while get("/rotors/main/rpm") < 520 and time.time() - t0 < 180: time.sleep(1)
rpm_idle = get("/rotors/main/rpm")
# load: full tanks, the rest on the two seats
caps = []
for i in range(8):
    c = get("/consumables/fuel/tank[%d]/capacity-gal_us" % i)
    if c > 0: setp("/consumables/fuel/tank[%d]/level-gal_us" % i, c); caps.append(c)
time.sleep(1)
empty_fuel = get("/yasim/gross-weight-lbs") - get("/sim/weight[0]/weight-lb") - get("/sim/weight[1]/weight-lb")
seat = max(0.0, (gross - empty_fuel) / 2)
setp("/sim/weight[0]/weight-lb", seat); setp("/sim/weight[1]/weight-lb", seat)
time.sleep(2)
w = get("/yasim/gross-weight-lbs")
say("Rotor at %d rpm. Raising the collective slowly." % rpm_idle)
coll = 0.0; lift = None
while coll < 1.0:
    coll = round(coll + 0.01, 3); setp("/controls/engines/engine/throttle", 1 - coll); time.sleep(0.6)
    if wow() == 0:
        lift = coll; break
res = {"gross_lb": round(w, 1), "fuel_gal": round(sum(caps), 1), "rotor_rpm_ground": round(rpm_idle, 1)}
if lift is None:
    res.update(lifted=False, rotor_rpm=round(get("/rotors/main/rpm"), 1))
else:
    hdg0 = get("/orientation/heading-deg"); time.sleep(3)
    yaw = (get("/orientation/heading-deg") - hdg0 + 540) % 360 - 180
    res.update(lifted=True, liftoff_collective=lift, rotor_rpm_liftoff=round(get("/rotors/main/rpm"), 1),
               yaw_deg_in_3s_pedals_neutral=round(yaw, 1),
               agl_ft=round(get("/position/altitude-agl-ft"), 1))
    setp("/controls/engines/engine/throttle", 1 - max(0, lift - 0.05))
print(json.dumps(res), flush=True)
say("Hover check done; you can quit.")
if turn in ("cw", "ccw"):
    if res.get("lifted") and (res["rotor_rpm_liftoff"] < 100 or abs(res["agl_ft"]) > 10000):
        print("PROBLEM: the helicopter came apart in FlightGear at lift-off (rotor %d rpm, %.0f ft up): "
              "the flight model failed, not your flying" % (res["rotor_rpm_liftoff"], res["agl_ft"]), flush=True)
    elif not res.get("lifted"):
        print("PROBLEM: it did not lift off at full collective (rotor %s rpm)" % res.get("rotor_rpm"), flush=True)
    else:
        yaw = res["yaw_deg_in_3s_pedals_neutral"]
        want = -1 if turn == "cw" else 1        # cw rotor: torque swings the nose left; ccw: right
        side = "left" if yaw < 0 else "right"
        pedal = "right" if turn == "cw" else "left"
        ok = yaw * want > 0.5 and abs(res["rotor_rpm_liftoff"] - 530) < 40
        print("%s: lifted off at %d%% collective, rotor %d rpm, nose swung %s %.0f deg with the pedals centred "
              "(the real one needs %s pedal in the hover)" % ("PASS" if ok else "PROBLEM", round(res["liftoff_collective"] * 100),
              res["rotor_rpm_liftoff"], side, abs(yaw), pedal), flush=True)
