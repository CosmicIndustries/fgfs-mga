#!/usr/bin/env python3
"""Standalone JSBSim tests for the Cosmic concept aircraft (no FlightGear needed).
Usage: tests.py AIRCRAFT_ROOT name [test ...]   (AIRCRAFT_ROOT holds Cosmic-<X>/ folders)
Tests: ground trim takeoff cruise top ceiling hyper"""
import math, os, pickle, sys
import jsbsim

ROOT, NAME = os.path.abspath(sys.argv[1]), sys.argv[2]
KT = 1.68781
DIRS = dict(b21="Cosmic-B21", rq180="Cosmic-RQ180", f47="Cosmic-F47", sr72="Cosmic-SR72", fury="Cosmic-YFQ44", yfq42="Cosmic-YFQ42", faxx="Cosmic-FAXX", x59="Cosmic-X59", vectis="Cosmic-Vectis", x57="Cosmic-X57", x66="Cosmic-X66")
D = os.path.join(ROOT, DIRS[NAME])
SPEC, _ = pickle.load(open(os.path.join(D, ".mesh.pkl"), "rb"))
NENG = len(SPEC["engines"])
RESULTS = []


def new():
    f = jsbsim.FGFDMExec(D, None)
    f.set_debug_level(0)
    f.set_aircraft_path(D)
    f.set_engine_path(os.path.join(D, "Engines"))
    f.load_model(NAME, False)
    return f


def engines(f, thr=0.0):
    if NAME == "x57": f["propulsion/refuel"] = 1   # battery: the 1 lb placeholder tank never empties
    for i in range(NENG):
        f["propulsion/engine[%d]/set-running" % i] = 1
        f["fcs/throttle-cmd-norm[%d]" % i] = thr


def throttle(f, t, scram=None):
    for i in range(NENG):
        is_scram = SPEC["engines"][i][0].startswith("SR72-scram")
        f["fcs/throttle-cmd-norm[%d]" % i] = (scram if (is_scram and scram is not None) else t)


def wow(f):
    out = []
    for i in range(3 + len(SPEC["gear"]["structure"])):
        pre = "gear" if i < 3 else "contact"
        if f["%s/unit[%d]/WOW" % (pre, i)] > 0.5: out.append(i)
    return out


def report(name, ok, text):
    print("%-34s %-5s %s" % (name, "PASS" if ok else "FAIL", text)); sys.stdout.flush()
    RESULTS.append((name, ok, text))
    return ok


def ground_ic(f):
    f["ic/terrain-elevation-ft"] = 0.0; f["ic/h-agl-ft"] = -SPEC["z_ground"] * 3.28084 - 0.5
    f["ic/vc-kts"] = 0; f["ic/theta-deg"] = 0; f["ic/psi-true-deg"] = 90
    f["ic/lat-geod-deg"] = 32.2; f["ic/long-gc-deg"] = -82.8
    f["gear/gear-cmd-norm"] = 1


def ground():
    f = new(); ground_ic(f); f.run_ic(); engines(f, 0)
    f["fcs/left-brake-cmd-norm"] = 1; f["fcs/right-brake-cmd-norm"] = 1
    maxp = 0; maxv = 0
    while f.get_sim_time() < 30:
        f.run(); maxp = max(maxp, abs(f["attitude/theta-deg"])); maxv = max(maxv, f["velocities/vg-fps"] / KT)
    W = f["inertia/weight-lbs"]
    loads = [f["gear/unit[%d]/compression-ft" % i] for i in range(3)]
    # spring = share*Wmax/0.30 (fdmgen); load = spring*compression
    Wmax = SPEC["mass"]["empty_lb"] + sum(t[1] for t in SPEC["mass"]["tanks"]) + SPEC["mass"].get("payload_lb", 0)
    nl = loads[0] * SPEC["gear"]["wheels"][0][2] * Wmax / 0.30 / W
    report("parked, brakes on, idle", maxp < 3 and maxv < 2 and wow(f) == [0, 1, 2],
           "pitch %.2f deg, moved %.1f kt max, wheels on ground %s, nose wheel carries %.0f%%" % (
               f["attitude/theta-deg"], maxv, wow(f), 100 * nl))
    f["fcs/left-brake-cmd-norm"] = 0; f["fcs/right-brake-cmd-norm"] = 0
    t0 = f.get_sim_time()
    while f.get_sim_time() < t0 + 60: f.run()
    v = f["velocities/vg-fps"] / KT
    report("brakes off, idle 60 s", v < 40 and abs(f["attitude/theta-deg"]) < 3, "rolls to %.1f kt" % v)


def air(alt, kt=None, mach=None, gear=0, thr=0.8):
    f = new()
    f["ic/h-sl-ft"] = alt
    if mach: f["ic/mach"] = mach
    else: f["ic/vc-kts"] = kt
    f["ic/gamma-deg"] = 0; f["ic/psi-true-deg"] = 90; f["gear/gear-cmd-norm"] = gear
    f.run_ic(); engines(f, thr)
    return f


class AP:
    """Altitude / vertical-speed / pitch hold on the stick, as a pilot would fly it. Elevator cmd + = nose down."""
    def __init__(self): self.i = 0.0

    def __call__(self, f, alt=None, vs=None, theta=None):
        dt = f.get_delta_t(); q = f["velocities/q-aero-rad_sec"]
        if theta is not None:
            e = theta - f["attitude/theta-deg"]; kp, ki = 0.04, 0.02
        else:
            tv = vs if vs is not None else max(-60, min(60, 0.1 * (alt - f["position/h-sl-ft"])))
            e = tv - f["velocities/h-dot-fps"]; kp, ki = 0.004, 0.0015
        self.i = max(-1, min(1, self.i - ki * e * dt))
        f["fcs/elevator-cmd-norm"] = max(-1, min(1, self.i - kp * e + 0.8 * q))
        f.run()


def trim(f):
    try:
        f["simulation/do_simple_trim"] = 1
        return True
    except Exception:
        return False


def trim_hands_off():
    vr = SPEC["vr_kt"]; ca, cm = SPEC["cruise"]
    cases = [(3000, vr * 1.35, None, 1), (3000, vr * 1.9, None, 0), (ca, None, cm, 0)]
    if NAME == "x57": cases = [(3000, 115, None, 1), (8000, 149, None, 0), (12000, 130, None, 0)]
    if NAME == "sr72": cases = [(3000, vr * 1.35, None, 1), (30000, None, 0.9, 0), (65000, None, 3.0, 0), (80000, None, 5.0, 0)]
    for alt, kt, mach, gear in cases:
        f = air(alt, kt, mach, gear, thr=0.8 if NAME != "sr72" else (0.95 if (mach or 0) < 2 else (1.0 if (mach or 0) < 3 else 0.0)))
        if NAME == "sr72" and mach and mach >= 3: throttle(f, 0.0, scram=0.55)
        ok_trim = trim(f)
        h0 = f["position/h-sl-ft"]; t0 = f.get_sim_time()
        while f.get_sim_time() < t0 + 30: f.run()
        dh = f["position/h-sl-ft"] - h0; g = -f["accelerations/n-pilot-z-norm"]
        # then a kick: 1 s of aileron and rudder, let go, watch 30 s
        t1 = f.get_sim_time(); worst = 0; late_b = 0
        while f.get_sim_time() < t1 + 31:
            k = f.get_sim_time() - t1
            f["fcs/aileron-cmd-norm"] = 0.3 if k < 1 else 0.0
            f["fcs/rudder-cmd-norm"] = 0.3 if k < 1 else 0.0
            f.run(); worst = max(worst, abs(f["attitude/phi-deg"]))
            if k > 21: late_b = max(late_b, abs(f["aero/beta-deg"]))
        endbank = f["attitude/phi-deg"]
        label = "hands-off %d ft %s%s" % (alt, ("%d kt" % kt) if kt else ("M%.1f" % mach), " gear down" if gear else "")
        report(label, worst < 45 and late_b < 2 and abs(dh) < 1500 and 0.85 < g < 1.15,
               ("trimmed" if ok_trim else "TRIM FAILED") + ", 30 s hands-off: altitude %+.0f ft, %.2f g. After a 1 s aileron+rudder kick: max bank %.0f deg, bank %.0f deg 30 s later, sideslip settles under %.1f deg" % (
                   dh, g, worst, endbank, late_b))


def takeoff():
    f = new(); ground_ic(f); f.run_ic(); engines(f, 0)
    if NAME in ("x57", "x66"): f["fcs/flap-cmd-norm"] = 1.0
    for _ in range(240): f.run()
    full = 1.0 if NAME in ("f47", "sr72", "faxx", "x59") else 0.98
    throttle(f, full, scram=0.0)
    vr = SPEC["vr_kt"]; th = dict(b21=11, rq180=11, f47=12, sr72=10, fury=10, yfq42=10, faxx=12, x59=9, vectis=10, x57=8, x66=8)[NAME]
    t0 = f.get_sim_time(); lift = None; maxth = 0; strike = False; ap = AP()
    while f.get_sim_time() < t0 + 90:
        v = f["velocities/vc-kts"]
        if v < vr: f["fcs/elevator-cmd-norm"] = 0; f.run(); tgt = f["attitude/theta-deg"]
        else: tgt = min(th, tgt + 3.0 * f.get_delta_t()); ap(f, theta=tgt)
        maxth = max(maxth, f["attitude/theta-deg"])
        w = wow(f)
        if any(u >= 3 for u in w): strike = True
        if lift is None and not w and f["position/h-agl-ft"] > 1:
            lift = (v, f["position/distance-from-start-mag-mt"], f.get_sim_time() - t0, f["attitude/theta-deg"], maxth)
        if lift and f.get_sim_time() > lift[2] + t0 + 15: break
    if lift:
        return report("takeoff (%s), rotate %d kt" % ("full burner" if full == 1.0 else "full dry power", vr), not strike,
                      "airborne at %.0f kt after %.0f ft of runway at %.1f deg pitch (max %.1f on the runway); anything but wheels touched: %s; 15 s later %.0f ft" % (
                          lift[0], lift[1] * 3.281, lift[3], lift[4], "yes" if strike else "no", f["position/h-agl-ft"]))
    return report("takeoff", False, "no liftoff in 90 s; speed %.0f kt" % f["velocities/vc-kts"])


def cruise():
    """Holds the cruise altitude and Mach with an autothrottle; reports fuel burn and range/endurance."""
    alt, M = SPEC["cruise"]
    f = air(alt, mach=M, thr=0.7); trim(f); ap = AP()
    if NAME == "sr72": throttle(f, 0.0, scram=0.6)
    t0 = f.get_sim_time(); thr = 0.7 if NAME != "sr72" else 0.6; ff = []
    while f.get_sim_time() < t0 + 240:
        err = M - f["velocities/mach"]
        thr = max(0.0, min(0.98, thr + 0.02 * err * 10 * (1 / 120)))
        if NAME == "sr72": throttle(f, 0.0, scram=thr)
        else: throttle(f, thr)
        ap(f, alt=alt)
        if f.get_sim_time() > t0 + 120:
            ff.append(sum(f["propulsion/engine[%d]/fuel-flow-rate-pps" % i] for i in range(NENG)))
    if NAME == "x57":
        kw = sum(f["propulsion/engine[%d]/thrust-lbs" % i] for i in range(NENG)) * f["velocities/vtrue-fps"] / 0.82 / 737.6
        hours = 47.0 / (kw / 0.90)
        ok = abs(f["velocities/mach"] - M) < 0.01 and abs(f["position/h-sl-ft"] - alt) < 300 and thr < 0.97
        return report("cruise %d ft %.0f kt" % (alt, f["velocities/vtrue-kts"]), ok,
                      "holds it at %.0f%% power, %.0f kW at the shafts; the 47 kWh usable battery lasts about %.0f min (no climb or reserve)" % (
                          100 * thr, kw, hours * 60))
    pph = 3600 * sum(ff) / len(ff)
    fuel = sum(t[1] for t in SPEC["mass"]["tanks"])
    tas_kt = f["velocities/vtrue-kts"]
    hours = 0.85 * fuel / max(pph, 1)
    ok = abs(f["velocities/mach"] - M) < 0.03 and abs(f["position/h-sl-ft"] - alt) < 500 and thr < 0.97
    return report("cruise %d ft Mach %.2f" % (alt, M), ok,
                  "holds it at %.0f%% throttle, %.0f lb/h; with 85%% of %.0f lb fuel: about %.1f h, %.0f nm (no climb or reserve)" % (
                      100 * thr, pph, fuel, hours, hours * tas_kt))


def top():
    alt, mach_ref, mode = SPEC["top"]
    full = 1.0 if mode == "burner" else 0.98
    f = air(alt, mach=SPEC.get("top_start", 0.85 if NAME != "sr72" else 2.0) if NAME != "x57" else 0.18, thr=full)
    if NAME == "sr72": throttle(f, full, scram=0.0)
    trim(f); throttle(f, full, scram=0.0 if NAME == "sr72" else None); ap = AP()
    best = 0; t0 = f.get_sim_time()
    while f.get_sim_time() < t0 + 900:
        ap(f, alt=alt); best = max(best, f["velocities/mach"])
    return best


def ceiling():
    alt, M = SPEC["cruise"]
    SUP = dict(f47=1.3, faxx=1.3, x59=1.4)
    if NAME in SUP: f = air(40000, mach=SUP[NAME], thr=1.0)
    elif NAME == "x57": f = air(5000, mach=0.19, thr=0.98)
    else: f = air(alt - 10000 if alt > 30000 else 30000, mach=min(M, 0.85), thr=0.98)
    for i, (_, cap) in enumerate(SPEC["mass"]["tanks"]):
        f["propulsion/tank[%d]/contents-lbs" % i] = 0.5 * cap
    trim(f); throttle(f, 1.0 if NAME in SUP else 0.98); ap = AP()
    m_hold = SUP.get(NAME, 0.19 if NAME == "x57" else min(M, 0.85))
    t0 = f.get_sim_time(); log = []; n = 0
    while f.get_sim_time() < t0 + 3600 and (NAME == "x57" or f["propulsion/total-fuel-lbs"] > 0.1 * sum(t[1] for t in SPEC["mass"]["tanks"])):
        m = f["velocities/mach"]
        ap(f, vs=max(-20, min(400 if NAME in SUP else (15 if NAME == "x57" else 120), 1500 * (m - m_hold))))   # speed on the pitch: climb at the climb Mach
        n += 1
        if n % 120 == 0: log.append((f.get_sim_time(), f["position/h-sl-ft"], m))
    # service ceiling: highest altitude where the 60 s average climb was still 100 ft/min or more at the climb Mach
    hi = 0
    for i in range(60, len(log)):
        (t_a, h_a, _), (t_b, h_b, _) = log[i - 60], log[i]
        if (h_b - h_a) / (t_b - t_a) * 60 >= 100 and min(x[2] for x in log[i - 60:i + 1]) >= m_hold - 0.04 \
                and max(x[2] for x in log[i - 60:i + 1]) <= m_hold + 0.04:
            hi = max(hi, h_b)
    return hi


def hyper():
    """SR-72: from Mach 3.2 at 75,000 ft, scramjet full, climb to 80,000 ft and accelerate."""
    f = air(75000, mach=3.2, thr=0.0)
    throttle(f, 0.0, scram=0.6); trim(f); throttle(f, 0.0, scram=1.0); ap = AP()
    best = 0; t0 = f.get_sim_time(); t6 = None
    while f.get_sim_time() < t0 + 900 and f["propulsion/total-fuel-lbs"] > 5000:
        ap(f, alt=80000); m = f["velocities/mach"]; best = max(best, m)
        if t6 is None and m >= 6.0: t6 = f.get_sim_time() - t0
    return best, t6, f["position/h-sl-ft"], f["propulsion/total-fuel-lbs"]


if __name__ == "__main__":
    which = sys.argv[3:] or ["ground", "trim", "takeoff", "cruise", "top"] + (["hyper"] if NAME == "sr72" else ["ceiling"])
    print("== %s ==" % SPEC["title"])
    if "ground" in which: ground()
    if "trim" in which: trim_hands_off()
    if "takeoff" in which: takeoff()
    if "cruise" in which: cruise()
    if "top" in which:
        alt, ref, mode = SPEC["top"]
        b = top()
        report("top speed at %d ft (%s)" % (alt, mode), b >= ref - 0.05, "reaches Mach %.2f; target about %.2f" % (b, ref))
    if "ceiling" in which:
        tgt = dict(b21=50000, rq180=60000, f47=55000, sr72=60000, fury=45000, yfq42=45000, faxx=50000, x59=55000, vectis=45000, x57=14000, x66=37000)[NAME]
        h = ceiling()
        report("service ceiling (half fuel)", h >= tgt, "still climbing 100 ft/min at %.0f ft; target %d ft or more" % (h, tgt))
    if NAME == "x59" and ("top" in which):
        f = air(55000, mach=1.42, thr=1.0); trim(f); throttle(f, 1.0); ap = AP(); t0 = f.get_sim_time()
        while f.get_sim_time() < t0 + 180: ap(f, alt=55000)
        m = f["velocities/mach"]
        report("design cruise, Mach 1.42 at 55,000 ft", m >= 1.40, "after 3 min on full burner holding 55,000 ft: Mach %.2f, %.0f lb/h" % (
            m, 3600 * f["propulsion/engine[0]/fuel-flow-rate-pps"]))
    if "hyper" in which:
        b, t6, h, fu = hyper()
        report("scramjet run to Mach 6 at 80,000 ft", b >= 5.9, "reaches Mach %.2f%s; altitude %.0f ft; %.0f lb fuel left" % (
            b, (" (Mach 6 after %.0f s)" % t6) if t6 else "", h, fu))
    print("ALL PASS" if all(r[1] for r in RESULTS) else "SOME FAILED")
