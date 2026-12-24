#!/usr/bin/env python3
"""hover_check.py PORT GROSS_LB [cw|ccw] [light]: lift-off and hover check for a YASim helicopter in a running FlightGear (telnet PORT).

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
# "light" (2026-12-22): stop "light on the skids", just short of lift-off, instead of lifting. With the controls
# held still no helicopter hovers for long (on the board the Cabri lifted, drifted and rolled into the ground),
# while light on the skids the rotor's torque already turns the nose, as instructors show students.
light = len(sys.argv) > 4 and sys.argv[4] == "light"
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
rest_agl = get("/position/altitude-agl-ft")
def comp(): return sum(get("/gear/gear[%d]/compression-norm" % i) for i in range(4))
if light:
    # A pilot holds the heading with the pedals as the collective comes up; with the pedals left centred the
    # rotor's torque spins the helicopter on its skids once they get light, and then it tips over (bench trace
    # 2026-12-23: heading 90 -> 326 deg in 1 s at 30% collective, then a roll-over). So the helper flies the pedals.
    rest = comp(); hdg_ref = get("/orientation/heading-deg"); light_at = None; ped = 0.0; err_max = 0.0
    trim = 0.0
    def hold(dt, n):                                    # PD on heading plus a slow trim, like a pilot's feet
        global ped, err_max, trim
        prev = None; peds = []
        for _ in range(n):
            err = (get("/orientation/heading-deg") - hdg_ref + 540) % 360 - 180      # + = nose right of start
            rate = 0.0 if prev is None else (err - prev) / dt
            prev = err; err_max = max(err_max, abs(err))
            trim = max(-1.0, min(1.0, trim - 0.02 * err * dt))
            want_ped = trim - 0.03 * err - 0.003 * rate
            ped = max(-1.0, min(1.0, ped + max(-0.1, min(0.1, want_ped - ped))))   # feet move smoothly
            setp("/controls/flight/rudder", round(ped, 3)); peds.append(ped); time.sleep(dt)
        return sum(peds) / len(peds)
    override = None
    while coll < 1.0:
        coll = round(coll + 0.01, 3); setp("/controls/engines/engine/throttle", 1 - coll); hold(0.1, 6)
        thr = get("/controls/engines/engine/throttle")
        if abs(thr - (1 - coll)) > 0.05:                # a stick's throttle lever (event input) is writing the collective
            override = thr; break
        if wow() < 4 or comp() <= 0.5 * rest or get("/position/altitude-agl-ft") > rest_agl + 0.5:
            light_at = coll; break
    res = {"gross_lb": round(w, 1), "fuel_gal": round(sum(caps), 1), "rotor_rpm_ground": round(rpm_idle, 1)}
    if override is not None:
        setp("/controls/flight/rudder", 0)
        res.update(collective_overridden=True, helper_lever=round(1 - coll, 3), lever_read=round(override, 3))
        print(json.dumps(res), flush=True)
        say("Something else is moving the collective. Stopping.")
        print("PROBLEM: another control is moving the collective (a throttle lever?): the helper set the lever to %.2f "
              "and read %.2f back (on the R22 and Cabri the throttle lever is the collective, 1 = down). Fly this check "
              "with fgfs-mga's --input off, or leave the lever fully forward." % (1 - coll, override), flush=True)
        sys.exit(0)
    if light_at is None:
        res.update(light=False, rotor_rpm=round(get("/rotors/main/rpm"), 1))
    else:
        say("Light on the skids. Holding the heading with the pedals.")
        ped_avg = hold(0.1, 40)
        res.update(light=True, light_collective=light_at, rotor_rpm_light=round(get("/rotors/main/rpm"), 1),
                   pedal_to_hold_heading=round(ped_avg, 2), heading_err_max_deg=round(err_max, 1),
                   agl_ft=round(get("/position/altitude-agl-ft") - rest_agl, 1),
                   roll_deg=round(get("/orientation/roll-deg"), 1))
    while coll > 0:                                     # collective down again, pedals still flying
        coll = round(max(0.0, coll - 0.05), 3); setp("/controls/engines/engine/throttle", 1 - coll); hold(0.1, 3)
    setp("/controls/flight/rudder", 0)
    print(json.dumps(res), flush=True)
    say("Skid check done; collective is down. You can quit.")
    if turn in ("cw", "ccw"):
        if not res.get("light"):
            print("PROBLEM: it never got light on the skids at full collective (rotor %s rpm)" % res.get("rotor_rpm"), flush=True)
        elif res["rotor_rpm_light"] < 100 or abs(res["agl_ft"]) > 20 or abs(res["roll_deg"]) > 15:
            print("PROBLEM: the helicopter left the ground, tipped or came apart (rotor %d rpm, %.0f ft up, roll %.0f deg)"
                  % (res["rotor_rpm_light"], res["agl_ft"], res["roll_deg"]), flush=True)
        else:
            want = 1 if turn == "cw" else -1          # a clockwise rotor needs right pedal (+), counter-clockwise left
            pd = res["pedal_to_hold_heading"]
            # Half light, the skids' friction still carries most of the torque, so the pedal is small (bench
            # 2026-12-23: 1% right at 28% collective). It must not be the wrong way; the hover pedal itself was checked
            # on the bench with a pilot model (Cabri 18% right, R22 27% left). Light at 15-60% collective: the board's
            # 8% on 2026-12-23 came with the rotor drooping to 490 rpm, i.e. a stick lever was holding the collective up.
            ok = (pd * want > -0.02 and res["heading_err_max_deg"] < 20 and abs(res["rotor_rpm_light"] - 530) < 40
                  and 0.15 <= light_at <= 0.6)
            print("%s: light on the skids at %d%% collective, rotor %d rpm; it took %d%% %s pedal to hold the heading "
                  "(within %.0f deg); the real one needs %s pedal" % ("PASS" if ok else "PROBLEM", round(light_at * 100),
                  res["rotor_rpm_light"], round(abs(pd) * 100), "right" if pd > 0 else "left", res["heading_err_max_deg"],
                  "right" if turn == "cw" else "left"), flush=True)
    sys.exit(0)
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
