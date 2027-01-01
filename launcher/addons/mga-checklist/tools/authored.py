"""Checklists written for fleet aircraft that ship without one.

Each aircraft below has no checklist of its own in FlightGear, so its normal procedures are
written here from the type's operating handbook, in the handbook's order, and tied to the
cockpit controls the FlightGear model uses. make-checklist.py turns each entry into
checklists/<aircraft id>.xml.

Sources (named again in each generated file):
  R22        Robinson R22 Pilot's Operating Handbook, Section 4 (Normal Procedures).
  c182rg     Cessna R182 Skylane RG POH normal procedures (via the BEFA N2365C club
             checklist, POH/AFM rev B 2021); club-only items (engine monitor, GPS) left out.
  PA-18      Piper PA-18-150 Super Cub Information Manual, normal operating procedures.
  z50lx      Lycoming O-540/IO-540 Operator's Manual (engine start, ground check, limits) and
             usual aerobatic-single practice. No Zlin 50LX flight manual was available.
  Cessna337  Cessna 337 Skymaster practice (rear engine started first, rear throttle led on
             takeoff, Twin & Turbine Aug 2024) with Continental IO-360-C limits from the
             FlightGear model. No 337 owner's manual was available.
  Dromader   PZL M-18 Dromader with the PZL ASz-62IR radial: usual radial-engine practice.
             No M-18 flight manual was available; values say "green arc" instead of numbers.
  G-164      Grumman G-164 Ag-Cat with the P&W R-1340 the FlightGear model flies: usual
             radial-engine practice. No Ag-Cat flight manual was available.
Where no flight manual was available, an instructor or the aircraft's own manual decides.

Ties use the properties the FlightGear models read. A tie whose property is missing in the
installed version of an aircraft is dropped by the add-on at run time (the line then ticks
by hand) and logged, so a newer model never leaves a line stuck amber.
"""

# ---- condition helpers (same shapes as make-checklist.py's) ----
def eq(p, v):
    return f"<equals><property>{p}</property><value>{v}</value></equals>"


def on(p):
    return f"<property>{p}</property>"


def off(p):
    return f"<not><property>{p}</property></not>"


def lt(p, v):
    return f"<less-than><property>{p}</property><value>{v}</value></less-than>"


def gt(p, v):
    return f"<greater-than><property>{p}</property><value>{v}</value></greater-than>"


def between(p, lo, hi):
    return gt(p, lo) + lt(p, hi)


def all_of(*c):
    return "<and>" + "".join(c) + "</and>"


def each(fn, props, *args):
    return "".join(fn(p, *args) for p in props)


def now(p, fmt=None, scale=None, labels=None):
    return dict(props=p if isinstance(p, list) else [p], format=fmt, scale=scale, labels=labels)


def I(name, value, cond=None, nw=None):
    """One checklist line: name .... value, optionally tied (cond) and showing a control (nw)."""
    return (name, value, cond, nw)


def T(text):
    """A text line with no action (a note or a heading inside a checklist)."""
    return (text, None, None, None)


ONOFF = {0: "OFF", 1: "ON"}
PCT = "%.0f%%"
MAGL = {0: "OFF", 1: "R", 2: "L", 3: "BOTH"}
SET = {0: "OFF", 1: "SET"}
UPDN = {0: "UP", 1: "DOWN"}


def eng(n=0):
    """Core FlightGear engine controls (read by JSBSim and YASim alike)."""
    c = f"controls/engines/engine[{n}]"
    e = f"engines/engine[{n}]"
    return dict(mags=f"{c}/magnetos", thr=f"{c}/throttle", mix=f"{c}/mixture", prop=f"{c}/propeller-pitch",
                cowl=f"{c}/cowl-flaps-norm", starter=f"{c}/starter", rpm=f"{e}/rpm", oilp=f"{e}/oil-pressure-psi",
                oilt=f"{e}/oil-temperature-degf", cht=f"{e}/cht-degf", mp=f"{e}/mp-osi")


PBRAKE = "controls/gear/brake-parking"
FLAPS = "controls/flight/flaps"
GEARCMD = "controls/gear/gear-down"
GEARPOS = [f"gear/gear[{i}]/position-norm" for i in (0, 1, 2)]
IAS = "instrumentation/airspeed-indicator/indicated-speed-kt"
BATT = "controls/electric/battery-switch"


# ============================ Robinson R22 Beta II ============================
# YASim. 100% = 510 rotor RPM / 2652 engine RPM (the model's 530 rotor RPM is 104%).
R = eng(0)
R_CLUTCH = "controls/engines/engine/clutch"          # bool, the clutch switch
R_RBRAKE = "controls/rotor/brake"                    # 0 off, 1 on
R_ALT = "controls/electric/engine/generator"
R_STROBE = "controls/lighting/strobe"
R_LAND = "controls/lighting/landing-lights"
R_ROTOR = "rotors/main/rpm"
R_RPCT = now(R_ROTOR, "rotor %.0f%%", 100 / 510)
R_EPCT = now(R["rpm"], "engine %.0f%%", 100 / 2652)

R22 = dict(id="R22", name="Robinson R22 Beta II",
           source="the Robinson R22 Pilot's Operating Handbook, Section 4 (Normal Procedures)",
           lists=[
    ("Normal", "Before Starting Engine", [
        I("Seat belts", "fastened"),
        I("Fuel shut-off valve", "ON"),
        I("Cyclic and collective friction", "OFF"),
        I("Cyclic, collective, pedals, throttle", "full travel, free"),
        I("Collective", "full down, friction ON"),
        I("Cyclic and pedals", "neutral, cyclic friction ON"),
        I("Rotor brake", "disengaged", lt(R_RBRAKE, 0.05), now(R_RBRAKE, labels={0: "OFF", 1: "ON"})),
        I("Circuit breakers", "in"),
        I("Carb heat", "OFF"),
        I("Mixture", "full rich", gt(R["mix"], 0.95), now(R["mix"], PCT, 100)),
        I("Landing light", "OFF", off(R_LAND), now(R_LAND, labels=ONOFF)),
        I("Clutch switch", "disengaged", off(R_CLUTCH), now(R_CLUTCH, labels={0: "DISENGAGED", 1: "ENGAGED"})),
        I("Altimeter", "set"),
        I("Governor", "ON"),
    ]),
    ("Normal", "Starting Engine and Run-up", [
        I("Throttle", "prime as needed, then closed"),
        I("Battery and strobe", "ON", all_of(on(BATT), on(R_STROBE)), now([BATT, R_STROBE], labels=ONOFF)),
        I("Area", "clear"),
        I("Ignition", "START, then BOTH", eq(R["mags"], 3), now(R["mags"], labels=MAGL)),
        I("Starter light", "out"),
        I("Engine RPM", "50-60%", between(R["rpm"], 0.48 * 2652, 0.62 * 2652), R_EPCT),
        I("Clutch switch", "engage", on(R_CLUTCH), now(R_CLUTCH, labels={0: "DISENGAGED", 1: "ENGAGED"})),
        I("Blades", "turning within 5 seconds", gt(R_ROTOR, 5), R_RPCT),
        I("Oil pressure", "25 psi minimum within 30 seconds"),
        I("Alternator", "ON", on(R_ALT), now(R_ALT, labels=ONOFF)),
        I("Avionics and headsets", "ON"),
        I("Clutch light", "wait until out"),
        I("Warm-up RPM", "70-75%", between(R["rpm"], 0.68 * 2652, 0.77 * 2652), R_EPCT),
        I("Engine gauges", "green"),
        I("Magnetos", "check at 75%: max drop 7% in 2 seconds", None, R_EPCT),
        I("Carb heat", "check, then as required"),
        I("Sprag clutch", "check: needles split"),
        I("Doors", "closed and latched"),
        I("MAP limit chart", "check"),
        I("Cyclic and collective friction", "OFF"),
        I("Governor ON, throttle", "increase to 102-104%", between(R_ROTOR, 1.01 * 510, 1.05 * 510), R_RPCT),
        I("Warning lights", "out"),
        I("Low RPM horn and light", "check at 97% (lift collective slightly)"),
        T("Don't run long at 60-70% rotor speed: tail resonance."),
    ]),
    ("Normal", "Takeoff", [
        I("Doors", "latched"),
        I("Governor", "ON"),
        I("RPM", "stable at 102-104%", between(R_ROTOR, 1.01 * 510, 1.05 * 510), R_RPCT),
        I("Area", "clear"),
        I("Collective", "raise slowly to a hover"),
        I("Gauges", "green, carb heat as required"),
        I("Nose", "lower, accelerate to 60 KIAS climb", None, now(IAS, "%.0f KIAS")),
        T("Avoid the height-velocity diagram's shaded areas. Below 102%, lower collective."),
    ]),
    ("Normal", "Cruise", [
        I("Carb heat", "as required"),
        I("RPM", "top of the green arc", None, R_RPCT),
        I("Manifold pressure", "set with collective, within limits"),
        I("RT TRIM knob", "pull as required"),
        I("Gauges and warning lights", "green, lights out"),
        T("Turbulence: reduce power, 60-70 KIAS."),
    ]),
    ("Normal", "Approach and Landing", [
        I("Approach", "into the wind, 60 KIAS", None, now(IAS, "%.0f KIAS")),
        I("Below 30 KIAS", "descent under 300 fpm"),
        I("Collective", "lower gradually from hover to ground contact"),
        I("Collective", "full down after touchdown"),
    ]),
    ("Normal", "Shutdown", [
        I("Collective", "down, friction ON"),
        I("RPM", "70-75%", between(R["rpm"], 0.68 * 2652, 0.77 * 2652), R_EPCT),
        I("Cyclic and pedals", "neutral, cyclic friction ON"),
        I("Throttle", "close when CHT drops"),
        I("Clutch switch", "disengage", off(R_CLUTCH), now(R_CLUTCH, labels={0: "DISENGAGED", 1: "ENGAGED"})),
        I("Wait 30 seconds, mixture", "OFF", lt(R["mix"], 0.05), now(R["mix"], PCT, 100)),
        I("Wait 30 seconds, rotor brake", "apply", gt(R_RBRAKE, 0.5), now(R_RBRAKE, labels={0: "OFF", 1: "ON"})),
        I("Clutch light", "wait until out"),
        I("Avionics", "OFF"),
        I("Alternator", "OFF", off(R_ALT), now(R_ALT, labels=ONOFF)),
        I("Battery", "OFF", off(BATT), now(BATT, labels=ONOFF)),
        I("Ignition", "OFF", eq(R["mags"], 0), now(R["mags"], labels=MAGL)),
        T("Above 100 F outside: cool at 70-75% for a minute first."),
    ]),
    ("Practice", "Autorotation key values", [
        I("Airspeed", "60-70 KIAS", between(IAS, 58, 72), now(IAS, "%.0f KIAS")),
        I("Rotor RPM", "never below 80% + 1% per 1,000 ft", None, R_RPCT),
        I("Carb heat", "full ON below 18 inHg"),
        I("Above 4,000 ft", "reduce throttle slightly before lowering collective"),
        I("Flare", "cyclic flare at about 40 ft AGL"),
        I("At about 8 ft", "forward cyclic, raise collective"),
        T("The governor is inactive below 80% engine RPM."),
    ]),
])


# ============================ Cessna R182 Skylane RG ============================
C = eng(0)
C_ALT = "controls/engines/engine/master-alt"
C_AVI = "controls/switches/master-avionics"
C_BEACON = "controls/switches/beacon-lights"
C_LAND = "controls/switches/landing-lights"
C_BOOST = "controls/fuel/tank/boost-pump"
GEARDOWN = all_of(on(GEARCMD), each(gt, GEARPOS, 0.99))
GEARNOW = now(GEARPOS, "%.0f%%", 100)
C_RPM = now(C["rpm"], "%.0f RPM")

C182RG = dict(id="c182rg", name="Cessna R182 Skylane RG",
              source="the Cessna R182 Skylane RG POH normal procedures (BEFA N2365C checklist, POH/AFM rev B 2021)",
              lists=[
    ("Normal", "Preflight (Cabin)", [
        I("Landing gear lever", "DOWN", on(GEARCMD), now(GEARCMD, labels=UPDN)),
        I("Control wheel lock", "remove"),
        I("Ignition", "OFF", eq(C["mags"], 0), now(C["mags"], labels=MAGL)),
        I("Avionics power switch", "OFF", off(C_AVI), now(C_AVI, labels=ONOFF)),
        I("Master switch", "ON", on(BATT), now(BATT, labels=ONOFF)),
        I("Fuel quantity indicators", "check"),
        I("Landing gear green light", "ON, test"),
        I("Flaps", "full down", gt(FLAPS, 0.95), now(FLAPS, "%.0f deg", 40)),
        I("Cowl flaps", "OPEN", gt(C["cowl"], 0.95), now(C["cowl"], PCT, 100)),
        I("Lights and pitot heat", "check, then OFF (beacon ON)"),
        I("Stall warning", "check"),
        I("Master switch", "OFF", off(BATT), now(BATT, labels=ONOFF)),
        I("Fuel selector", "BOTH"),
    ]),
    ("Normal", "Before Starting Engine", [
        I("Preflight inspection", "complete"),
        I("Passenger briefing", "complete"),
        I("Seats and belts", "adjust, lock"),
        I("Fuel selector", "BOTH"),
        I("Avionics and electrical equipment", "OFF", off(C_AVI), now(C_AVI, labels=ONOFF)),
        I("Brakes", "test, set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Cowl flaps", "OPEN", gt(C["cowl"], 0.95), now(C["cowl"], PCT, 100)),
        I("Landing gear lever", "DOWN", on(GEARCMD), now(GEARCMD, labels=UPDN)),
        I("Circuit breakers", "check in"),
    ]),
    ("Normal", "Starting Engine", [
        I("Beacon", "ON", on(C_BEACON), now(C_BEACON, labels=ONOFF)),
        I("Mixture", "idle cut-off", lt(C["mix"], 0.05), now(C["mix"], PCT, 100)),
        I("Propeller", "high RPM", gt(C["prop"], 0.95), now(C["prop"], PCT, 100)),
        I("Throttle", "open 1/4 inch", between(C["thr"], 0.05, 0.35), now(C["thr"], PCT, 100)),
        I("Propeller area", "clear"),
        I("Master switch", "ON", on(BATT), now(BATT, labels=ONOFF)),
        I("Cold engine: aux fuel pump", "ON, mixture rich 5 s, cut-off, pump OFF", None, now(C_BOOST, labels=ONOFF)),
        I("Ignition switch", "START, then BOTH", eq(C["mags"], 3), now(C["mags"], labels=MAGL)),
        I("Mixture", "rich when the engine fires", gt(C["mix"], 0.95), now(C["mix"], PCT, 100)),
        I("Oil pressure", "check", gt(C["oilp"], 25), now(C["oilp"], "%.0f psi")),
        I("Throttle", "1000 RPM or less", between(C["rpm"], 500, 1050), C_RPM),
        I("Nav and strobe lights", "as required"),
        I("Avionics power switch", "ON", on(C_AVI), now(C_AVI, labels=ONOFF)),
        I("Transponder", "ALT"),
        I("Flaps", "UP", lt(FLAPS, 0.05), now(FLAPS, "%.0f deg", 40)),
        I("ATIS and altimeter", "set"),
    ]),
    ("Normal", "Run-up", [
        I("Parking brake", "set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Seats and belts", "check secure"),
        I("Doors and windows", "closed and locked"),
        I("Flight controls", "free and correct"),
        I("Flight instruments", "check, set heading and altimeter"),
        I("Fuel selector", "BOTH"),
        I("Mixture", "rich", gt(C["mix"], 0.95), now(C["mix"], PCT, 100)),
        I("Throttle", "1800 RPM", between(C["rpm"], 1700, 1900), C_RPM),
        I("Magnetos", "check: max drop 150 RPM, max difference 50 RPM", None, now([C["mags"], C["rpm"]], labels=MAGL)),
        I("Alternate air", "check"),
        I("Propeller", "cycle high-low-high, 3 times", None, C_RPM),
        I("Engine instruments and ammeter", "check"),
        I("Throttle", "1000 RPM", between(C["rpm"], 900, 1100), C_RPM),
        I("Throttle friction lock", "adjust"),
        I("Radios and avionics", "set"),
        I("Autopilot", "check, disconnect"),
        I("Elevator and rudder trim", "set for takeoff"),
        I("Wing flaps", "as required", None, now(FLAPS, "%.0f deg", 40)),
        I("Cowl flaps", "OPEN", gt(C["cowl"], 0.95), now(C["cowl"], PCT, 100)),
    ]),
    ("Normal", "Normal Takeoff", [
        I("Wing flaps", "0-20 deg", lt(FLAPS, 0.55), now(FLAPS, "%.0f deg", 40)),
        I("Alternate air", "in (off)"),
        I("Throttle", "full open, 2700 RPM", gt(C["thr"], 0.95), C_RPM),
        I("Mixture", "lean for max power (rich at low elevation)", None, now(C["mix"], PCT, 100)),
        I("Rotate", "50 KIAS", None, now(IAS, "%.0f KIAS")),
        I("Climb speed", "70 KIAS flaps 20, 80 flaps up, Vy 88", None, now(IAS, "%.0f KIAS")),
        I("Brakes", "apply briefly when airborne"),
        I("Landing gear", "retract with positive climb", all_of(off(GEARCMD), each(lt, GEARPOS, 0.01)), GEARNOW),
        I("Wing flaps", "retract", lt(FLAPS, 0.05), now(FLAPS, "%.0f deg", 40)),
    ]),
    ("Normal", "Enroute Climb", [
        I("Airspeed", "90-100 KIAS", between(IAS, 88, 102), now(IAS, "%.0f KIAS")),
        I("Power", "25 inHg, 2500 RPM", between(C["rpm"], 2400, 2600), C_RPM),
        I("Fuel selector", "BOTH"),
        I("Mixture", "lean as required"),
        I("Cowl flaps", "open as required", None, now(C["cowl"], PCT, 100)),
    ]),
    ("Normal", "Cruise", [
        I("Power", "15-24.5 inHg, 2100-2500 RPM (75% max)", between(C["rpm"], 2050, 2550), C_RPM),
        I("Elevator and rudder trim", "adjust"),
        I("Cowl flaps", "closed as required", None, now(C["cowl"], PCT, 100)),
        I("Mixture", "lean"),
    ]),
    ("Normal", "Descent", [
        I("Power", "as required", None, C_RPM),
        I("Mixture", "enrich as required"),
        I("Cowl flaps", "CLOSED", lt(C["cowl"], 0.05), now(C["cowl"], PCT, 100)),
        I("ATIS and altimeter", "set"),
        I("Fuel selector", "BOTH"),
    ]),
    ("Normal", "Before Landing", [
        I("Seats and belts", "upright, adjust, lock"),
        I("Cowl flaps", "CLOSED", lt(C["cowl"], 0.05), now(C["cowl"], PCT, 100)),
        I("Fuel selector", "BOTH"),
        I("Landing gear", "DOWN and check, below 140 KIAS", GEARDOWN, GEARNOW),
        I("Mixture", "rich", gt(C["mix"], 0.95), now(C["mix"], PCT, 100)),
        I("Propeller", "high RPM", gt(C["prop"], 0.95), now(C["prop"], PCT, 100)),
        I("Landing and taxi lights", "ON", on(C_LAND), now(C_LAND, labels=ONOFF)),
        I("Autopilot", "disconnect"),
    ]),
    ("Normal", "Normal Landing", [
        I("Airspeed", "70-80 KIAS flaps up", None, now(IAS, "%.0f KIAS")),
        I("Wing flaps", "as desired (below 140 / 95 KIAS)", None, now(FLAPS, "%.0f deg", 40)),
        I("Airspeed", "65-75 KIAS flaps down", None, now(IAS, "%.0f KIAS")),
        I("Touchdown", "main wheels first"),
        I("Landing roll", "lower nose wheel"),
        I("Braking", "minimum required"),
    ]),
    ("Normal", "Balked Landing", [
        I("Throttle", "full open, 2700 RPM", gt(C["thr"], 0.95), C_RPM),
        I("Wing flaps", "retract to 20 deg", lt(FLAPS, 0.55), now(FLAPS, "%.0f deg", 40)),
        I("Climb speed", "75 KIAS", None, now(IAS, "%.0f KIAS")),
        I("Wing flaps", "retract after 75 KIAS", lt(FLAPS, 0.05), now(FLAPS, "%.0f deg", 40)),
        I("Cowl flaps", "OPEN", gt(C["cowl"], 0.95), now(C["cowl"], PCT, 100)),
        I("Landing gear", "as required, clear of obstacles", None, GEARNOW),
    ]),
    ("Normal", "After Landing", [
        I("Wing flaps", "UP", lt(FLAPS, 0.05), now(FLAPS, "%.0f deg", 40)),
        I("Cowl flaps", "OPEN", gt(C["cowl"], 0.95), now(C["cowl"], PCT, 100)),
        I("Taxi and landing lights", "as required"),
        I("Transponder", "ALT"),
    ]),
    ("Normal", "Securing Airplane", [
        I("Parking brake", "set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Throttle", "1500 RPM, lean 20 seconds", None, C_RPM),
        I("Throttle", "idle", lt(C["thr"], 0.05), now(C["thr"], PCT, 100)),
        I("Avionics and electrical equipment", "OFF", off(C_AVI), now(C_AVI, labels=ONOFF)),
        I("Lights", "OFF, beacon ON"),
        I("Magneto ground", "check"),
        I("Mixture", "idle cut-off", lt(C["mix"], 0.05), now(C["mix"], PCT, 100)),
        I("Ignition switch", "OFF", eq(C["mags"], 0), now(C["mags"], labels=MAGL)),
        I("Master switch", "OFF", off(BATT), now(BATT, labels=ONOFF)),
        I("Fuel selector", "RIGHT tank"),
        I("Control lock, pitot cover, chocks, tie-downs", "install"),
    ]),
])


# ============================ Piper PA-18-150 Super Cub ============================
# The J3Cub package's cockpit drives the engine through its own controls: the levers are
# controls/engines/current-engine/*, the key is controls/switches/magnetos and the parking
# brake handle is /sim/model/j3cub/brake-parking (its scripts copy them to engine[0] and the
# FDM, and set engine[0]'s back from them, so engine[0] can't be tied).
P = eng(0)
P.update(thr="controls/engines/current-engine/throttle", mix="controls/engines/current-engine/mixture",
         mags="controls/switches/magnetos")
P_MASTER = "controls/switches/master-bat"
P_CARB = "controls/anti-ice/engine[0]/carb-heat"
P_PBRAKE = "sim/model/j3cub/brake-parking"
P_RPM = now(P["rpm"], "%.0f RPM")

PA18 = dict(id="PA-18", name="Piper PA-18-150 Super Cub",
            source="the Piper PA-18-150 Super Cub Information Manual (normal operating procedures)",
            lists=[
    ("Normal", "Preflight (Cockpit)", [
        I("Ignition and master", "OFF", eq(P["mags"], 0), now(P["mags"], labels=MAGL)),
        I("Mixture", "idle cut-off", lt(P["mix"], 0.05), now(P["mix"], PCT, 100)),
        I("Controls", "free and correct"),
        I("Papers", "aboard"),
        I("Fuel", "quantity checked, caps secure"),
        I("Walk-around", "surfaces, tires 18 psi, cowling, prop, oil, fuel strainer"),
    ]),
    ("Normal", "Starting (Cold Engine)", [
        I("Fuel valve", "proper tank"),
        I("Primer", "3 to 5 strokes"),
        I("Mixture", "full rich", gt(P["mix"], 0.95), now(P["mix"], PCT, 100)),
        I("Carburetor heat", "OFF", off(P_CARB), now(P_CARB, labels=ONOFF)),
        I("Throttle", "open about 1/8 inch", between(P["thr"], 0.02, 0.25), now(P["thr"], PCT, 100)),
        I("Brakes", "set", on(P_PBRAKE), now(P_PBRAKE, labels=SET)),
        I("Master switch", "ON", on(P_MASTER), now(P_MASTER, labels=ONOFF)),
        I("Ignition", "BOTH", eq(P["mags"], 3), now(P["mags"], labels=MAGL)),
        I("Starter", "engage; reduce throttle once it starts"),
        I("Oil pressure", "rising within 30 seconds", gt(P["oilp"], 20), now(P["oilp"], "%.0f psi")),
        T("Warm engine: don't prime. No start: reprime and repeat."),
    ]),
    ("Normal", "Warm-up and Ground Check", [
        I("Warm-up", "800-1000 RPM, 2 min warm / 4 min cold", between(P["rpm"], 750, 1050), P_RPM),
        I("Throttle", "1800 RPM", between(P["rpm"], 1700, 1900), P_RPM),
        I("Magnetos", "check: max drop 100 RPM", None, now([P["mags"], P["rpm"]], labels=MAGL)),
        I("Carburetor heat", "check, clear any ice"),
        I("Throttle", "opens without faltering"),
    ]),
    ("Normal", "Before Takeoff", [
        I("Stabilizer trim", "about neutral"),
        I("Fuel valve", "proper tank"),
        I("Carburetor heat", "OFF", off(P_CARB), now(P_CARB, labels=ONOFF)),
        I("Mixture", "full rich", gt(P["mix"], 0.95), now(P["mix"], PCT, 100)),
        I("Parking brake", "off", off(P_PBRAKE), now(P_PBRAKE, labels=SET)),
        T("Short run: start with flaps up, full flaps at 30-35 mph."),
    ]),
    ("Normal", "Climb and Cruise", [
        I("Flaps", "retract at climb speed", lt(FLAPS, 0.05), now(FLAPS, PCT, 100)),
        I("Best rate of climb", "75 mph, flaps up"),
        I("Cruise RPM", "2400-2450", between(P["rpm"], 2350, 2500), P_RPM),
        I("Mixture", "lean at 75% power or less"),
        T("Use carb heat in cruise only for icing; enrich before adding power."),
    ]),
    ("Normal", "Approach and Landing", [
        I("Glide trim", "no stick force at 70 mph"),
        I("Mixture", "full rich", gt(P["mix"], 0.95), now(P["mix"], PCT, 100)),
        I("Fuel valve", "proper tank"),
        I("Flaps", "lower below 85 mph; full for minimum-speed landings", None, now(FLAPS, PCT, 100)),
        I("Carburetor heat", "only if icing conditions exist"),
        T("Steer with the tail wheel; minimal braking."),
    ]),
    ("Normal", "Shutdown", [
        I("Throttle", "idle", lt(P["thr"], 0.05), now(P["thr"], PCT, 100)),
        I("Magnetos", "brief OFF to check grounding"),
        I("Mixture", "idle cut-off", lt(P["mix"], 0.05), now(P["mix"], PCT, 100)),
        I("Ignition", "OFF", eq(P["mags"], 0), now(P["mags"], labels=MAGL)),
        I("Master", "OFF", off(P_MASTER), now(P_MASTER, labels=ONOFF)),
        I("Flaps", "retract", lt(FLAPS, 0.05), now(FLAPS, PCT, 100)),
    ]),
])


# ============================ Zlin Z-50 LX (AEIO-540-L1B5) ============================
# Numbers from EASA TCDS A.108 (Z 50 LX section). The Z 50 LX flight manual wasn't available,
# so the start and ground check follow the Lycoming IO-540 operator's manual; the type
# certificate gives speeds in km/h and manifold pressure in kPa, and so does this list.
Z = eng(0)
Z_PUMP = "controls/engines/engine/fuel-pump"
Z_AVI = "controls/switches/master-avionics"
Z_STROBE = "controls/switches/strobe-lights"
Z_RPM = now(Z["rpm"], "%.0f RPM")
Z_MP = now(Z["mp"], "%.0f kPa", 3.38639)
Z_KMH = now(IAS, "%.0f km/h", 1.852)
Z_PWR = now([Z["rpm"], Z["mp"]], "%.0f")

Z50 = dict(id="z50lx", name="Zlin Z-50 LX",
           source=("EASA type certificate data sheet A.108, Z 50 LX section (AEIO-540-L1B5 300 hp: 2700 RPM / "
                   "101 kPa max, 75% power 2450 RPM / 85 kPa, 60% 2350 RPM / 73 kPa; VNE 328, VNO 263, "
                   "VA 259 aerobatic, VSO 104 km/h; flick rolls 215 km/h max; +8/-6 g aerobatic), with the "
                   "Lycoming IO-540 operator's manual for the start and ground check. The Zlin Z 50 LX flight "
                   "manual (1991) wasn't available, so the order is the engine maker's and the numbers the "
                   "type certificate's"),
           lists=[
    ("Normal", "Before Starting Engine", [
        I("Preflight inspection", "complete"),
        I("Fuel", "main tank 60 L, wing tip tanks 2 x 42 L (tips empty for aerobatics)"),
        I("Oil", "10-15 L"),
        I("Loose items", "removed or stowed"),
        I("Harness and parachute", "fastened, tight"),
        I("Canopy", "closed and locked"),
        I("Parking brake", "set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Fuel valve", "ON"),
        I("Battery", "ON", on(BATT), now(BATT, labels=ONOFF)),
        I("Avionics", "OFF", off(Z_AVI), now(Z_AVI, labels=ONOFF)),
    ]),
    ("Normal", "Starting Engine (fuel injected, Lycoming)", [
        I("Propeller", "full RPM", gt(Z["prop"], 0.95), now(Z["prop"], PCT, 100)),
        I("Throttle", "open about 1/4", between(Z["thr"], 0.15, 0.35), now(Z["thr"], PCT, 100)),
        I("Fuel pump", "ON", on(Z_PUMP), now(Z_PUMP, labels=ONOFF)),
        I("Mixture", "full rich until a slight steady fuel flow, then idle cut-off", None, now(Z["mix"], PCT, 100)),
        I("Propeller area", "clear"),
        I("Magnetos and starter", "start, BOTH when it fires", eq(Z["mags"], 3), now(Z["mags"], labels=MAGL)),
        I("Mixture", "smoothly full rich", gt(Z["mix"], 0.95), now(Z["mix"], PCT, 100)),
        I("Oil pressure", "rising within 30 seconds", gt(Z["oilp"], 25), now(Z["oilp"], "%.0f psi")),
        T("Crank no more than 10-12 s; let the starter cool 5 min between tries."),
    ]),
    ("Normal", "Warm-up and Ground Check", [
        I("Warm-up", "1000-1200 RPM", between(Z["rpm"], 950, 1250), Z_RPM),
        I("Oil temperature", "rising", None, now(Z["oilt"], "%.0f F")),
        I("Propeller", "minimum pitch (full RPM)", gt(Z["prop"], 0.95), now(Z["prop"], PCT, 100)),
        I("Magnetos", "check: max drop 175 RPM, max difference 50 RPM", None, now([Z["mags"], Z["rpm"]], labels=MAGL)),
        I("Propeller", "cycle full range, back to full RPM", None, Z_RPM),
        I("Engine instruments", "green"),
        T("Never more than 2200 RPM on the ground except a short full-power check."),
    ]),
    ("Normal", "Before Takeoff", [
        I("Controls", "free and correct"),
        I("Trim", "set for takeoff"),
        I("Flaps", "as required", None, now(FLAPS, PCT, 100)),
        I("Mixture", "full rich", gt(Z["mix"], 0.95), now(Z["mix"], PCT, 100)),
        I("Propeller", "full RPM", gt(Z["prop"], 0.95), now(Z["prop"], PCT, 100)),
        I("Fuel pump", "ON", on(Z_PUMP), now(Z_PUMP, labels=ONOFF)),
        I("Canopy and harness", "locked, tight"),
        I("Strobes", "ON", on(Z_STROBE), now(Z_STROBE, labels=ONOFF)),
        I("Parking brake", "off", lt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
    ]),
    ("Normal", "Takeoff and Climb", [
        I("Power", "full throttle, 2700 RPM, 101 kPa max", None, Z_PWR),
        I("Manifold pressure", "101 kPa max", None, Z_MP),
        I("Engine instruments", "green"),
        I("Flaps", "up once clear", lt(FLAPS, 0.05), now(FLAPS, PCT, 100)),
    ]),
    ("Normal", "Cruise", [
        I("Power (75%)", "2450 RPM and 85 kPa", None, Z_PWR),
        I("Power (60%)", "2350 RPM and 73 kPa", None, Z_PWR),
        I("Airspeed", "below VNO 263 km/h in rough air, never above VNE 328 km/h", None, Z_KMH),
        I("Fuel pump", "as required"),
    ]),
    ("Normal", "Before Aerobatics", [
        I("Height", "safe recovery height"),
        I("Area", "clear, clearing turns"),
        I("Harness", "tight"),
        I("Loose items", "none"),
        I("Wing tip tanks", "empty (aerobatic category)"),
        I("Engine instruments", "green"),
        I("Mixture", "full rich", gt(Z["mix"], 0.95), now(Z["mix"], PCT, 100)),
        I("Fuel pump", "ON", on(Z_PUMP), now(Z_PUMP, labels=ONOFF)),
        I("Entry speed", "below VA 259 km/h; flick rolls 215 km/h max", None, Z_KMH),
        T("Load limits, aerobatic category: +8 g, -6 g."),
    ]),
    ("Normal", "Before Landing", [
        I("Fuel pump", "ON", on(Z_PUMP), now(Z_PUMP, labels=ONOFF)),
        I("Mixture", "full rich", gt(Z["mix"], 0.95), now(Z["mix"], PCT, 100)),
        I("Propeller", "full RPM", gt(Z["prop"], 0.95), now(Z["prop"], PCT, 100)),
        I("Flaps", "as required", None, now(FLAPS, PCT, 100)),
        I("Approach speed", "well above the 104 km/h stall (flaps down)", None, Z_KMH),
        I("Harness", "tight"),
    ]),
    ("Normal", "Shutdown", [
        I("Parking brake", "set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Propeller", "full RPM (minimum pitch)", gt(Z["prop"], 0.95), now(Z["prop"], PCT, 100)),
        I("Idle", "until CHT drops", None, now(Z["cht"], "%.0f F")),
        I("Avionics", "OFF", off(Z_AVI), now(Z_AVI, labels=ONOFF)),
        I("Fuel pump", "OFF", off(Z_PUMP), now(Z_PUMP, labels=ONOFF)),
        I("Mixture", "idle cut-off", lt(Z["mix"], 0.05), now(Z["mix"], PCT, 100)),
        I("Magnetos", "OFF", eq(Z["mags"], 0), now(Z["mags"], labels=MAGL)),
        I("Battery", "OFF", off(BATT), now(BATT, labels=ONOFF)),
        I("Fuel valve", "OFF"),
    ]),
])


# ============================ Cessna 337 Skymaster ============================
# Engine 0 front, engine 1 rear (the FlightGear model's order). Items, order and numbers from the
# 1971 Cessna Skymaster owner's manual, section I (the model's Continental IO-360).
F, B = eng(0), eng(1)
S_BATT = "controls/engines/engine[0]/master-bat"
S_ALT = ["controls/engines/engine[0]/master-alt", "controls/engines/engine[1]/master-alt"]
S_PUMP = ["controls/engines/engine[0]/fuel-pump", "controls/engines/engine[1]/fuel-pump"]
S_AVI = "controls/switches/master-avionics"
S_BEACON = "controls/lighting/beacon"
S_LAND = "controls/lighting/landing-lights"
BOTH = lambda k: [F[k], B[k]]
S_RPM = now(BOTH("rpm"), "%.0f RPM")
S_MP = now(BOTH("mp"), "%.0f in")
S_MPH = now(IAS, "%.0f MPH", 1.15078)
S_FF = now(["engines/engine[0]/fuel-flow-gph", "engines/engine[1]/fuel-flow-gph"], "%.0f lbs/hr", 6.0)
FR = {0: "OFF", 1: "R", 2: "L", 3: "BOTH"}


def c337_start(e, label, pump):
    return [
        I(f"{label} mixture", "rich", gt(e["mix"], 0.95), now(e["mix"], PCT, 100)),
        I(f"{label} propeller", "high RPM", gt(e["prop"], 0.95), now(e["prop"], PCT, 100)),
        I(f"{label} throttle", "cracked (one inch)", between(e["thr"], 0.02, 0.3), now(e["thr"], PCT, 100)),
        I(f"{label} auxiliary fuel pump", "on LOW", on(pump), now(pump, labels=ONOFF)),
        I(f"{label} ignition/starter", "START when fuel flow is steady at 10-25 lbs/hr, no longer than 30 s",
          eq(e["mags"], 3), now(e["mags"], labels=FR)),
        I(f"{label} auxiliary fuel pump", "off after the engine runs smoothly", off(pump), now(pump, labels=ONOFF)),
        I(f"{label} oil pressure", "green arc within 30 seconds", gt(e["oilp"], 10), now(e["oilp"], "%.0f psi")),
    ]


C337 = dict(id="Cessna337", name="Cessna 337 Skymaster",
            source=("the 1971 Cessna Skymaster owner's manual, section I (check lists: 1800 RPM run-up, 50 RPM "
                    "magneto differential, feather check to 1200 RPM, 5.0-5.4 in suction, flaps UP to 1/3 for "
                    "takeoff, 2800 RPM, rotate 75-80 MPH, climb 110-120 MPH, gear and 1/3 flaps below 160 MPH, "
                    "full flaps below 120 MPH, approach 90-100 MPH)"),
            lists=[
    ("Normal", "Before Starting the Engines", [
        I("Pilot's check list", "review"),
        I("Seats, seat belts and shoulder harnesses", "adjust and lock"),
        I("Brakes", "test and set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Master and alternator switches", "ON", all_of(on(S_BATT), each(on, S_ALT)), now(S_BATT, labels=ONOFF)),
        I("Voltage regulator selector", "REG 1 or REG 2"),
        I("Landing gear", "handle down neutral, green down light on", on(GEARCMD), now(GEARCMD, labels=UPDN)),
        I("Landing gear lights and horn", "push to test"),
        I("Cowl flaps", "OPEN", each(gt, BOTH("cowl"), 0.95), now(BOTH("cowl"), PCT, 100)),
        I("Fuel selectors", "front engine LEFT MAIN, rear engine RIGHT MAIN"),
        I("Radios and electrical equipment", "OFF", off(S_AVI), now(S_AVI, labels=ONOFF)),
    ]),
    ("Normal", "Starting the Engines", (
        c337_start(F, "Front", S_PUMP[0]) + c337_start(B, "Rear", S_PUMP[1]) + [
        I("Fuel flow", "10-25 lbs/hr while cranking", None, S_FF),
        T("Should start in 2-3 turns; if not, aux pump HI a moment and crank 2-4 more turns. "
          "Still nothing: pump off, mixture idle cut-off, crank about 15 s, then let the starter cool."),
    ])),
    ("Normal", "Before Take-off", [
        I("Parking brake", "set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Cowl flaps", "OPEN", each(gt, BOTH("cowl"), 0.95), now(BOTH("cowl"), PCT, 100)),
        I("Flight controls", "free and correct"),
        I("Elevator and rudder trim", "take-off settings"),
        I("Throttle settings", "1800 RPM", each(between, BOTH("rpm"), 1700, 1900), S_RPM),
        I("Magnetos", "check: 50 RPM maximum differential between magnetos", None, S_RPM),
        I("Propellers", "check feathering to 1200 RPM; return to high RPM (full forward)", None, S_RPM),
        I("Alternators", "check"),
        I("Engine instruments", "check"),
        I("Suction gage", "check sources, 5.0-5.4 inches of mercury"),
        I("Throttles", "closed (check idle)", each(lt, BOTH("thr"), 0.05), now(BOTH("thr"), PCT, 100)),
        I("Flight instruments and radios", "set", on(S_AVI), now(S_AVI, labels=ONOFF)),
        I("Autopilot (if installed)", "OFF"),
        I("Cabin door and windows", "closed and locked"),
        I("Parking brake", "release", lt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
    ]),
    ("Normal", "Normal Take-off", [
        I("Wing flaps", "UP to 1/3 down", lt(FLAPS, 0.37), now(FLAPS, PCT, 100)),
        I("Power", "full throttle and 2800 RPM", each(gt, BOTH("thr"), 0.95), S_RPM),
        I("Mixtures", "lean for field elevation per the fuel flow placard", None, S_FF),
        I("Elevator control", "lift the nose wheel at 75-80 MPH", None, S_MPH),
        I("Brakes", "apply momentarily when airborne"),
        I("Landing gear", "retract in climb out", None, now(GEARPOS, "%.0f%%", 100)),
        I("Climb speed", "110-120 MPH", None, S_MPH),
        I("Wing flaps", "retract after obstacles are cleared", lt(FLAPS, 0.05), now(FLAPS, PCT, 100)),
    ]),
    ("Normal", "Maximum Performance Take-off", [
        I("Wing flaps", "1/3 down", between(FLAPS, 0.3, 0.37), now(FLAPS, PCT, 100)),
        I("Brakes", "apply"),
        I("Power", "full throttle and 2800 RPM", each(gt, BOTH("thr"), 0.95), S_RPM),
        I("Mixtures", "lean for field elevation per the fuel flow placard", None, S_FF),
        I("Brakes", "release"),
        I("Elevator control", "slightly tail-low attitude"),
        I("Climb speed", "88 MPH with obstacles ahead", None, S_MPH),
        I("Landing gear and wing flaps", "retract after obstacles are cleared"),
    ]),
    ("Normal", "Climb", [
        I("Normal climb airspeed", "120-140 MPH", None, S_MPH),
        I("Normal climb power", "24 inches and 2600 RPM", None, S_MP),
        I("Mixtures", "lean to 78 lbs/hr fuel flow", None, S_FF),
        I("Cowl flaps", "open as required", None, now(BOTH("cowl"), PCT, 100)),
        T("Maximum performance climb: full throttle, 2800 RPM, 114 MPH at sea level to 108 MPH at 10,000 ft."),
    ]),
    ("Normal", "Cruising", [
        I("Power", "15-25 inches and 2200-2600 RPM, no more than 75% power", None, S_MP),
        I("Engine speed", "2200-2600 RPM", each(between, BOTH("rpm"), 2150, 2650), S_RPM),
        I("Cowl flaps", "closed", each(lt, BOTH("cowl"), 0.05), now(BOTH("cowl"), PCT, 100)),
        I("Elevator and rudder trim", "adjust"),
        I("Mixtures", "lean for cruise fuel flow (power computer or section VI)", None, S_FF),
    ]),
    ("Normal", "Let-down", [
        I("Mixtures", "enrichen as required"),
        I("Power", "as desired", None, S_MP),
        I("Cowl flaps", "closed", each(lt, BOTH("cowl"), 0.05), now(BOTH("cowl"), PCT, 100)),
        I("Wing flaps", "as desired (UP to 1/3 below 160 MPH)", None, now(FLAPS, PCT, 100)),
    ]),
    ("Normal", "Before Landing", [
        I("Fuel selectors", "front engine LEFT MAIN, rear engine RIGHT MAIN"),
        I("Landing gear", "DOWN below 160 MPH", all_of(on(GEARCMD), each(gt, GEARPOS, 0.99)), now(GEARPOS, "%.0f%%", 100)),
        I("Landing gear light", "green"),
        I("Landing gear handle", "check returned to neutral"),
        I("Mixtures", "rich", each(gt, BOTH("mix"), 0.95), now(BOTH("mix"), PCT, 100)),
        I("Propellers", "high RPM", each(gt, BOTH("prop"), 0.95), now(BOTH("prop"), PCT, 100)),
        I("Wing flaps", "1/3 below 160 MPH, 1/3 to FULL below 120 MPH", None, now(FLAPS, PCT, 100)),
        I("Airspeed", "90-100 MPH (flaps extended)", None, S_MPH),
        I("Elevator trim", "adjust"),
        I("Landing light", "ON", on(S_LAND), now(S_LAND, labels=ONOFF)),
    ]),
    ("Normal", "Balked Landing (Go-around)", [
        I("Power", "full throttle and 2800 RPM", each(gt, BOTH("thr"), 0.95), S_RPM),
        I("Wing flaps", "retract to 1/3 down", lt(FLAPS, 0.37), now(FLAPS, PCT, 100)),
        I("Trim", "adjust"),
        I("Cowl flaps", "open", each(gt, BOTH("cowl"), 0.95), now(BOTH("cowl"), PCT, 100)),
        I("Wing flaps", "retract after obstacles are cleared at a safe height and speed"),
        T("Leave the gear down if another approach follows."),
    ]),
    ("Normal", "Landing and After Landing", [
        I("Touchdown", "main wheels first"),
        I("Landing roll", "lower the nose wheel gently"),
        I("Braking", "minimum required"),
        I("Wing flaps", "retract", lt(FLAPS, 0.05), now(FLAPS, PCT, 100)),
        I("Cowl flaps", "OPEN", each(gt, BOTH("cowl"), 0.95), now(BOTH("cowl"), PCT, 100)),
        I("Elevator and rudder trim", "reset to take-off"),
    ]),
    ("Normal", "Securing Aircraft", [
        I("Parking brake", "set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Radios and electrical equipment", "OFF", off(S_AVI), now(S_AVI, labels=ONOFF)),
        I("Mixtures", "idle cut-off", each(lt, BOTH("mix"), 0.05), now(BOTH("mix"), PCT, 100)),
        I("Ignition switches", "OFF", each(eq, BOTH("mags"), 0), now(BOTH("mags"), labels=FR)),
        I("Master and alternator switches", "OFF", all_of(off(S_BATT), each(off, S_ALT)), now(S_BATT, labels=ONOFF)),
        I("Control lock", "install"),
    ]),
])


# ============================ PZL M-18 Dromader (ASz-62IR radial) ============================
# Engine numbers from FAA TCDS E10NE (ASz-62IR-16/-M18). The M-18 flight manual wasn't available,
# so the order is the usual radial-engine one and there are no airframe speeds.
D = eng(0)
D_GEN = "controls/electric/engine/generator"
D_AVI = "controls/switches/master-avionics"
D_RPM = now(D["rpm"], "%.0f RPM")
D_MP = now(D["mp"], "%.1f inHg")
D_CHT = now(D["cht"], "%.0f F")
D_OILT = now(D["oilt"], "%.0f F")

DROMADER = dict(id="Dromader", name="PZL M-18 Dromader",
                source=("FAA type certificate data sheet E10NE for the PZL ASz-62IR-16/-M18 engine (takeoff 2200 RPM "
                        "and 41.3 inHg, max continuous 2100 RPM and 35.4 inHg, cylinder head 410 F continuous / 475 F "
                        "for 15 min, oil inlet 167 F continuous / 185 F for 3 min, oil pressure 56.9-71.7 psi at rated "
                        "RPM and 21.3 psi minimum at idle, fuel pressure 3.55-4.97 psi). The M-18 flight manual wasn't "
                        "available, so the order is usual radial practice and no airframe speeds are given"),
                lists=[
    ("Normal", "Before Starting Engine", [
        I("Preflight inspection", "complete, hopper and gate checked"),
        I("Propeller", "pull through by hand (check for hydraulic lock)"),
        I("Harness", "fastened"),
        I("Parking brake", "set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Fuel valve", "ON"),
        I("Hopper gate", "closed"),
        I("Battery", "ON", on(BATT), now(BATT, labels=ONOFF)),
        I("Avionics", "OFF", off(D_AVI), now(D_AVI, labels=ONOFF)),
    ]),
    ("Normal", "Starting Engine", [
        I("Mixture", "rich", gt(D["mix"], 0.95), now(D["mix"], PCT, 100)),
        I("Propeller", "fine pitch (high RPM)", gt(D["prop"], 0.95), now(D["prop"], PCT, 100)),
        I("Throttle", "cracked open", between(D["thr"], 0.02, 0.3), now(D["thr"], PCT, 100)),
        I("Primer", "as required (cold engine)"),
        I("Propeller area", "clear"),
        I("Starter", "engage, magnetos BOTH as it fires", eq(D["mags"], 3), now(D["mags"], labels=MAGL)),
        I("Oil pressure", "rising, 21.3 psi minimum at idle", gt(D["oilp"], 21), now(D["oilp"], "%.0f psi")),
        I("Fuel pressure", "2.13 psi minimum at idle"),
        I("Generator", "ON", on(D_GEN), now(D_GEN, labels=ONOFF)),
        I("Warm-up", "low RPM until oil and cylinder temps come up", None, D_RPM),
        I("Avionics", "ON", on(D_AVI), now(D_AVI, labels=ONOFF)),
    ]),
    ("Normal", "Run-up", [
        I("Oil inlet temperature", "rising, 167 F max continuous", None, D_OILT),
        I("Cylinder head temperature", "410 F max continuous", None, D_CHT),
        I("Magnetos", "check each: engine smooth, drop even", None, now([D["mags"], D["rpm"]], labels=MAGL)),
        I("Propeller", "cycle, back to fine pitch", None, D_RPM),
        I("Oil pressure", "56.9-71.7 psi at rated RPM", None, now(D["oilp"], "%.0f psi")),
        I("Fuel pressure", "3.55-4.97 psi"),
        I("Flaps", "as required", None, now(FLAPS, PCT, 100)),
        I("Trim", "set for the load"),
    ]),
    ("Normal", "Before Takeoff", [
        I("Hopper load and gate", "checked, dump handle free"),
        I("Mixture", "rich", gt(D["mix"], 0.95), now(D["mix"], PCT, 100)),
        I("Propeller", "fine pitch", gt(D["prop"], 0.95), now(D["prop"], PCT, 100)),
        I("Harness", "tight"),
        I("Parking brake", "off", lt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        T("Know your dump point: if the run is too long, dump the load."),
    ]),
    ("Normal", "Takeoff and Climb", [
        I("Takeoff power", "2200 RPM and 41.3 inHg max", None, D_RPM),
        I("Manifold pressure", "41.3 inHg max at takeoff", None, D_MP),
        I("Cylinder head temperature", "475 F max for 15 minutes", None, D_CHT),
        I("Flaps", "retract once clear", lt(FLAPS, 0.05), now(FLAPS, PCT, 100)),
        I("Climb power", "2100 RPM and 35.4 inHg max continuous", between(D["rpm"], 1900, 2150), D_RPM),
        I("Oil inlet temperature", "185 F max for 3 minutes", None, D_OILT),
    ]),
    ("Normal", "Before Landing", [
        I("Hopper", "empty or as planned"),
        I("Mixture", "rich", gt(D["mix"], 0.95), now(D["mix"], PCT, 100)),
        I("Propeller", "fine pitch", gt(D["prop"], 0.95), now(D["prop"], PCT, 100)),
        I("Flaps", "as required", None, now(FLAPS, PCT, 100)),
        I("Harness", "tight"),
    ]),
    ("Normal", "Shutdown", [
        I("Parking brake", "set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Cool down", "idle until cylinder temps drop", None, D_CHT),
        I("Avionics", "OFF", off(D_AVI), now(D_AVI, labels=ONOFF)),
        I("Mixture", "idle cut-off", lt(D["mix"], 0.05), now(D["mix"], PCT, 100)),
        I("Magnetos", "OFF", eq(D["mags"], 0), now(D["mags"], labels=MAGL)),
        I("Generator and battery", "OFF", all_of(off(D_GEN), off(BATT)), now(BATT, labels=ONOFF)),
        I("Fuel valve", "OFF"),
    ]),
])


# ============================ Grumman G-164A Ag-Cat (R-1340) ============================
# Numbers from FAA TCDS 1A16 (G-164A with the P&W R-1340 600 hp). No Ag-Cat flight manual was
# available, so the order is the usual radial one.
G = eng(0)
G_RPM = now(G["rpm"], "%.0f RPM")
G_MP = now(G["mp"], "%.1f inHg")
G_MPH = now(IAS, "%.0f MPH", 1.15078)

AGCAT = dict(id="G-164", name="Grumman G-164 Ag-Cat",
             source=("FAA type certificate data sheet 1A16 for the G-164A with the P&W R-1340 (takeoff 2250 RPM and "
                     "36.0 inHg for 5 minutes, max continuous 2200 RPM and 34.0 inHg at sea level, 32.5 at 5000 ft; "
                     "VNE 147 MPH, VA 117 MPH; hopper 2000 lb max). No Ag-Cat flight manual was available, so the "
                     "order is usual radial practice"),
             lists=[
    ("Normal", "Before Starting Engine", [
        I("Preflight inspection", "complete, hopper and gate checked"),
        I("Hopper load", "2000 lb max"),
        I("Propeller", "pull through by hand (check for hydraulic lock)"),
        I("Harness", "fastened"),
        I("Brakes", "set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Fuel valve", "ON"),
        I("Hopper gate", "closed"),
        I("Battery", "ON", on(BATT), now(BATT, labels=ONOFF)),
    ]),
    ("Normal", "Starting Engine", [
        I("Mixture", "rich", gt(G["mix"], 0.95), now(G["mix"], PCT, 100)),
        I("Propeller", "high RPM", gt(G["prop"], 0.95), now(G["prop"], PCT, 100)),
        I("Throttle", "cracked open", between(G["thr"], 0.02, 0.3), now(G["thr"], PCT, 100)),
        I("Primer", "as required (cold engine)"),
        I("Propeller area", "clear"),
        I("Starter", "engage, magnetos BOTH as it fires", eq(G["mags"], 3), now(G["mags"], labels=MAGL)),
        I("Oil pressure", "rising", gt(G["oilp"], 10), now(G["oilp"], "%.0f psi")),
        I("Warm-up", "low RPM until oil and cylinder temps come up", None, G_RPM),
    ]),
    ("Normal", "Run-up", [
        I("Oil and cylinder temps", "in the green", None, now([G["oilt"], G["cht"]], "%.0f F")),
        I("Magnetos", "check each: engine smooth, drop even", None, now([G["mags"], G["rpm"]], labels=MAGL)),
        I("Propeller", "cycle, back to high RPM", None, G_RPM),
        I("Engine instruments", "green"),
        I("Trim", "set for the load"),
    ]),
    ("Normal", "Before Takeoff", [
        I("Hopper load and gate", "checked, dump handle free"),
        I("Mixture", "rich", gt(G["mix"], 0.95), now(G["mix"], PCT, 100)),
        I("Propeller", "high RPM", gt(G["prop"], 0.95), now(G["prop"], PCT, 100)),
        I("Harness", "tight"),
        I("Parking brake", "off", lt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        T("Know your dump point: if the run is too long, dump the load."),
    ]),
    ("Normal", "Takeoff and Climb", [
        I("Takeoff power", "2250 RPM and 36.0 inHg, 5 minutes max", None, G_RPM),
        I("Manifold pressure", "36.0 inHg max at takeoff", None, G_MP),
        I("Climb power", "2200 RPM and 34.0 inHg max continuous (32.5 at 5000 ft)", between(G["rpm"], 2000, 2250), G_RPM),
        I("Engine instruments", "green"),
    ]),
    ("Normal", "Working Speeds", [
        I("Airspeed", "below VA 117 MPH in rough air and hard turns; never above VNE 147 MPH", None, G_MPH),
    ]),
    ("Normal", "Before Landing", [
        I("Hopper", "empty or as planned"),
        I("Mixture", "rich", gt(G["mix"], 0.95), now(G["mix"], PCT, 100)),
        I("Propeller", "high RPM", gt(G["prop"], 0.95), now(G["prop"], PCT, 100)),
        I("Harness", "tight"),
    ]),
    ("Normal", "Shutdown", [
        I("Brakes", "set", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
        I("Cool down", "idle until cylinder temps drop", None, now(G["cht"], "%.0f F")),
        I("Mixture", "idle cut-off", lt(G["mix"], 0.05), now(G["mix"], PCT, 100)),
        I("Magnetos", "OFF", eq(G["mags"], 0), now(G["mags"], labels=MAGL)),
        I("Battery", "OFF", off(BATT), now(BATT, labels=ONOFF)),
        I("Fuel valve", "OFF"),
    ]),
])


AIRCRAFT = {"r22": R22, "c182rg": C182RG, "pa18": PA18, "z50lx": Z50, "c337": C337,
            "dromader": DROMADER, "agcat": AGCAT}

# The rest of the fleet (MGA's own checklists, Cabri G2, R44, Air Tractors): tools/authored_fleet.py.
from authored_fleet import AIRCRAFT as _FLEET  # noqa: E402

AIRCRAFT.update(_FLEET)
