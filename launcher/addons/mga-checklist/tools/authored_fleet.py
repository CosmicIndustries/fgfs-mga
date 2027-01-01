"""Checklists for the rest of the fgfs-mga fleet, in each type's own words and numbers.

MGA's own aircraft (Archer, Arrow, Seminole, Citabria, Super Decathlon) follow MGA's 2025
pilot's checklists item for item (mga.edu, Knight Flight, Aircraft Information and Procedures),
because those are the lists MGA students fly with. The Cabri G2 and R44 follow their flight
manuals' normal procedures. The Air Tractors, which have no public checklist, carry the engine
and airspeed limits of their FAA type certificate data sheets and say so.

Each line is written once as "Item|VALUE" (or "Item" for a note) and tied by that aircraft's
rules: the first rule whose name and value patterns match gives the line its <condition> (when
it checks itself) and <now> (the control it shows). Lines no rule matches are ticked by hand.
A tie whose property the installed model lacks is dropped by the add-on at run time.
make-checklist.py turns each entry into checklists/<aircraft id>.xml. GPL-2.0-or-later.
"""
import re


# ---- condition helpers (same shapes as authored.py's) ----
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


ONOFF = {0: "OFF", 1: "ON"}
SET = {0: "OFF", 1: "SET"}
UPDN = {0: "UP", 1: "DOWN"}
DOORL = {0: "CLOSED", 1: "OPEN"}
PCT = "%.0f%%"
IAS = "instrumentation/airspeed-indicator/indicated-speed-kt"
KIAS = now(IAS, "%.0f KIAS")
MPH = now(IAS, "%.0f MPH", 1.15078)                  # MGA's tailwheel checklists give speeds in MPH
KMH = now(IAS, "%.0f km/h", 1.852)                   # the Zlin's flight manual and TCDS use km/h


def rpm_near(rpm_props):
    """'2000 RPM' -> within 100 RPM; '800-1200 RPM' -> that range, widened by 50 (each engine)."""
    def make(value):
        m = re.search(r"(\d{3,4})\s*(?:-|to)\s*(\d{3,4})\s*RPM", value)
        if m:
            lo, hi = int(m.group(1)) - 50, int(m.group(2)) + 50
        else:
            r = int(re.search(r"(\d{3,4})\s*RPM", value).group(1))
            lo, hi = r - 100, r + 100
        return each(between, rpm_props, lo, hi)
    return make


def lines(rules, rows):
    """Rows "Item|VALUE" (or "Item" for a note) -> (name, value, cond, now), tied by rules.
    A rule is (item pattern, value pattern, condition or None or a function of the value, now or None)."""
    out = []
    for row in rows:
        name, _, value = row.partition("|")
        name, value = name.strip(), value.strip()
        if not value:
            out.append((name, None, None, None))
            continue
        cond = nw = None
        for nrx, vrx, c, n in rules:
            if re.search(nrx, name, re.I) and re.search(vrx, value, re.I):
                cond = c(value) if callable(c) else c
                nw = n
                break
        out.append((name, value, cond, nw))
    return out


def plane(key, pid, name, source, rules, groups):
    """An authored.py-style entry: groups are (group, title, rows)."""
    return dict(id=pid, name=name, source=source,
                lists=[(g, t, lines(rules, rows)) for g, t, rows in groups])


SPEED_ITEMS = (r"^(airspeed|climb|climb speed|climb-out|rotate|lift off|normal rotation|normal climb|"
               r"best rate|best angle|en ?route climb|vr|vx|vy|obstacle|accelerate|maintain safe|"
               r"ldg field|final approach|speed|airspeed \(at)")


# ======================= PA-28 family (FGAddon PA28 package) =======================
# Same property paths as the Warrior profile in make-checklist.py (FlightGear 2024.1.7 PA28).
MAGS = "controls/engines/engine[0]/magnetos-switch"       # 0 OFF 1 R 2 L 3 BOTH 4 START
MIX = "controls/engines/engine[0]/mixture"
THR = "controls/engines/engine[0]/throttle"
PROP = "controls/engines/engine[0]/propeller-pitch"       # Arrow: 1 = full increase (high RPM)
CARB = "controls/anti-ice/engine[0]/carb-heat-cmd"
BATT = "controls/electrical/switches/battery"
ALT = "controls/electrical/switches/alternator"
AVI = "controls/electrical/switches/avionics-master"
PUMP = "controls/fuel/switches/pump"
TANK = "controls/fuel/switches/selected-tank"             # 0 OFF 1 LEFT 2 RIGHT
PBRAKE = "controls/gear/brake-parking"
FLAPS = "controls/flight/flaps"                           # 0..1 = 0..40 deg
TRIM = "controls/flight/elevator-trim"
PITOT = "controls/switches/pitot-heat"
LAND = "controls/switches/landing-light"
STROBE = "controls/switches/strobe-lights"
NAVL = "controls/switches/nav-lights-factor"
DOOR = "fdm/jsbsim/extra/door-main-norm"
BAGDOOR = "fdm/jsbsim/extra/door-baggage-norm"
RPM = "engines/engine[0]/rpm"
OILP = "engines/engine[0]/oil-pressure-psi"
OILT = "engines/engine[0]/oil-temperature-degf"
MP = "engines/engine[0]/mp-osi"
GEAR = "controls/gear/gear-down"
GEARPOS = [f"gear/gear[{i}]/position-norm" for i in (0, 1, 2)]
MAGL = {0: "OFF", 1: "R", 2: "L", 3: "BOTH", 4: "START"}
TANKL = {0: "OFF", 1: "LEFT", 2: "RIGHT"}
FLAPNOW = now(FLAPS, "%.0f deg", 40)
RPMNOW = now(RPM, "%.0f RPM")

PA28 = [
    (r"^(brakes?/)?parking brake$|^brakes$", r"^(set|hold and set)$", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
    (r"^parking brake$", r"^(release|off)$", lt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
    (r"^mixture", r"idle cut-?off", lt(MIX, 0.05), now(MIX, PCT, 100)),
    (r"^mixture", r"^(full rich|rich|check rich|verify full rich)", gt(MIX, 0.95), now(MIX, PCT, 100)),
    (r"^mixture", r".", None, now(MIX, PCT, 100)),
    (r"magneto|^ignition", r"^off", eq(MAGS, 0), now(MAGS, labels=MAGL)),
    (r"magneto", r"^on$", eq(MAGS, 3), now(MAGS, labels=MAGL)),
    (r"magneto|ignition", r".", None, now([MAGS, RPM], labels=MAGL)),
    (r"batt mast|master switch|batt master", r"^on$", on(BATT), now(BATT, labels=ONOFF)),
    (r"batt mast|master switch|batt master", r"^off$", off(BATT), now(BATT, labels=ONOFF)),
    (r"alternator switch|altr switch", r"^on$", on(ALT), now(ALT, labels=ONOFF)),
    (r"alternator switch|altr switch", r"^off$", off(ALT), now(ALT, labels=ONOFF)),
    (r"avionics master|radio master", r"^on$", on(AVI), now(AVI, labels=ONOFF)),
    (r"avionics master|radio master", r"^off$", off(AVI), now(AVI, labels=ONOFF)),
    (r"fuel pump", r"^(on|check on)$", on(PUMP), now(PUMP, labels=ONOFF)),
    (r"fuel pump", r"^(off|check off)$", off(PUMP), now(PUMP, labels=ONOFF)),
    (r"^fuel selector", r"^off$", eq(TANK, 0), now(TANK, labels=TANKL)),
    (r"^fuel selector", r"desired|fullest|containing fuel|proper", gt(TANK, 0.5), now(TANK, labels=TANKL)),
    (r"^fuel selector", r".", None, now(TANK, labels=TANKL)),
    (r"^flaps", r"^(retract|up|0°)$", lt(FLAPS, 0.05), FLAPNOW),
    (r"^flaps", r"^extend$", gt(FLAPS, 0.95), FLAPNOW),
    (r"^flaps", r"^25°$|retract to 25", between(FLAPS, 0.55, 0.7), FLAPNOW),
    (r"^flaps", r".", None, FLAPNOW),
    (r"^throttle", r"1/4.{0,3} open", between(THR, 0.05, 0.35), now(THR, PCT, 100)),
    (r"^throttle", r"1/2.{0,3} open", between(THR, 0.15, 0.5), now(THR, PCT, 100)),
    (r"^throttle", r"^(open full|open|full|full open|full power|full increase)$", gt(THR, 0.95), now(THR, PCT, 100)),
    (r"^throttle", r"^(close|closed|idle)$", lt(THR, 0.05), now(THR, PCT, 100)),
    (r"^throttle", r"^(?!.*(max|below)).*\d{3,4}\s*RPM", rpm_near([RPM]), RPMNOW),
    (r"^throttle", r"RPM", None, RPMNOW),
    (r"^throttle", r"\d\d\s*[\"″]", None, now(MP, '%.1f"')),
    (r"^throttle", r".", None, now(THR, PCT, 100)),
    (r"^propeller$", r"full (forward|increase)", gt(PROP, 0.95), now(PROP, PCT, 100)),
    (r"^propeller", r"\d{4}\s*RPM", None, RPMNOW),
    (r"^propeller( control)?$", r".", None, RPMNOW),
    (r"^(carburetor heat|alternate air)", r"^off$", off(CARB), now(CARB, labels=ONOFF)),
    (r"^(carburetor heat|alternate air)", r"^(on|open|on/open)$", on(CARB), now(CARB, labels=ONOFF)),
    (r"^(carburetor heat|alternate air)", r".", None, now(CARB, labels=ONOFF)),
    (r"^pitot heat", r"^on", on(PITOT), now(PITOT, labels=ONOFF)),
    (r"^pitot heat", r"^off", off(PITOT), now(PITOT, labels=ONOFF)),
    (r"^landing light", r"^on$", on(LAND), now(LAND, labels=ONOFF)),
    (r"^landing light", r"^off", off(LAND), now(LAND, labels=ONOFF)),
    (r"^strobe", r"^on$", on(STROBE), now(STROBE, labels=ONOFF)),
    (r"^strobe", r".", None, now(STROBE, labels=ONOFF)),
    (r"^nav lights", r".", None, now(NAVL, PCT, 100)),
    (r"^(gear|landing gear)( selector)?( switch)?$|^gear handle$", r"^down", on(GEAR), now(GEAR, labels=UPDN)),
    (r"^(gear|landing gear)( selector)?( switch)?$|^after a positive|^after positive", r"gear up|^up$",
     all_of(off(GEAR), each(lt, GEARPOS, 0.01)), now(GEARPOS, "%.0f%%", 100)),
    (r"^oil pressure$", r".", gt(OILP, 25), now(OILP, "%.0f psi")),
    (r"^oil temperature$", r".", None, now(OILT, "%.0f F")),
    (r"^(cabin door|doors and windows)$", r".", lt(DOOR, 0.02), now(DOOR, labels=DOORL)),
    (r"^baggage door$", r".", lt(BAGDOOR, 0.02), now(BAGDOOR, labels=DOORL)),
    (r"^trim$", r".", None, now(TRIM, "%+.2f")),
    (SPEED_ITEMS, r".", None, KIAS),
]

MGA_SRC = "MGA's {} Pilot's Checklist, 2025 (09012025.final), Middle Georgia State University School of Aviation"


ARCHER_GROUPS = [
    ("Normal", "Speeds (PA-28-181, max weight)", [
        "Normal rotation: 60 KIAS. Normal climb-out: 76 KIAS",
        "Vy 76 KIAS. Vx 64 KIAS. En route climb 87 KIAS",
        "Balked landing (max power, flaps 25°): 64 KIAS",
        "Maneuvering: 113 KIAS at 2550 lb, 89 KIAS at 1917 lb",
        "Max demonstrated crosswind 17 KTS. Vfe 102 KIAS",
    ]),
    ("Normal", "Preflight Interior", [
        "Aircraft Documents|ON BOARD & VISIBLE", "Control Wheel|FREE", "Parking Brake|SET",
        "All Instrument Panel and Overhead switches|OFF", "Mixture|IDLE CUT-OFF",
        "LEFT/RIGHT Magneto Switches|OFF", "Batt Master Switch|ON", "Interior Lighting (Night)|CHECK",
        "Pitot Heat|ON", "FUEL QTY Indications|CHECK", "Exterior Lighting Switches|ON/CHECKED",
        "Pitot/Static Head|CHECK – WARM", "Stall Warning Horn|CHECK", "Exterior Lighting Switches|OFF",
        "PITOT HEAT Switch|OFF", "PITOT HEAT OFF Message|CHECK", "BATT Master Switch|OFF",
        "Flaps|EXTEND", "Primary Flight Controls|FREE AND CORRECT", "Trim|SET NEUTRAL",
        "Pitot and Static Drains|DRAIN, CLOSE", "Window|CHECK, CLEAN", "Baggage Door|CLOSE & SECURE",
    ]),
    ("Normal", "Preflight Exterior", [
        "Right wing: surface condition|FREE OF ICE, FROST, SNOW", "Flaps, Ailerons|CHECK MOVEMENT, SECURITY",
        "Hinges|CHECK FOR INTERFERENCE", "Static Wicks|CHECK (3)", "Wing Tip and Lights|CHECK",
        "Fuel Tank|CHECK SUPPLY VISUALLY, SECURE CAP",
        "Fuel Tank sump|DRAIN (water, sediment, proper fuel type)", "Fuel Vent|CLEAR",
        "Wing Tie Down and/or Chocks|REMOVE", "Main Gear Strut|CHECK (4.5 in)", "Tire|CHECK",
        "Brake Block and Discs|CHECK", "Fresh Air Inlet|CLEAR",
        "Nose: general condition|CHECK", "Engine Cowling|SECURE", "Windshield|CLEAN",
        "Engine Oil|CHECK LEVEL (MIN 6 QTS)", "Dipstick|PROPERLY SEATED", "Oil Filler Inspection Door|SECURE",
        "Propeller and Spinner|CHECK", "Air Inlets|CLEAR", "Chock|REMOVE", "Nose Gear Strut|CHECK (3.25 in.)",
        "Nose Wheel Tire|CHECK", "Fuel Strainer|DRAIN (water, sediment, proper fuel type)",
        "Left wing: surface conditions|FREE OF ICE, FROST, SNOW", "Fresh Air Inlet|CLEAR",
        "Main Gear Strut|CHECK (4.5 in.)", "Tire|CHECK", "Brake Block and Discs|CHECK",
        "Fuel Tank Sump|DRAIN", "Fuel Vent|CLEAR", "Tie Down and Chock|REMOVE",
        "Fuel Tank|CHECK VISUALLY, SECURE CAP", "Pitot Mast|REMOVE COVER, HOLES CLEAR",
        "Wingtip and Light|CHECK", "Flaps, Ailerons|CHECK MOVEMENT, SECURITY",
        "Hinges|CHECK FOR INTERFERENCE", "Static Wicks|CHECK (3)",
        "Fuselage: antennas|CHECK", "Empennage|FREE OF ICE, FROST, SNOW",
        "Stabilator and Trim Tab|CHECK FOR INTERFERENCE", "Rudder|NO DAMAGE or INTERFERENCE",
        "Static Wicks|CHECK (3)", "Tail Tie Down|REMOVE", "Final Walk Around|COMPLETE",
    ]),
    ("Normal", "Before Start", [
        "Preflight Inspection|COMPLETE", "Flaps|RETRACT", "Cabin Door|CLOSE AND SECURE", "Seats|ADJUST",
        "Seat Belts and Harnesses|FASTEN, CHECK", "Brakes|SET", "Circuit Breakers|IN",
        "Carburetor Heat/Alternate Air|OFF", "Alternate Static Source|OFF", "All Electrical Switches|OFF",
        "BATT MASTER|OFF", "AVIONICS MASTER|OFF", "Fuel Selector|DESIRED TANK",
        "Passenger Briefing (SAFETY)|COMPLETE", "EMERG BATT Switch|ARM",
        "Standby Instruments and PFD operate|VERIFY", "E VOLTS Indication|23.3 VOLTS (Min)",
        "BATT MASTR Switch|ON",
    ]),
    ("Normal", "Starting Engine (Carbureted)", [
        "Alternator Switch|ON", "Electric Fuel Pump|ON", "Magneto Switches|ON", "Strobe Lights|ON",
        "Throttle|1/4\" OPEN", "Mixture|FULL RICH", "Primer|AS REQUIRED", "Propeller Area|CLEAR",
        "Starter|ENGAGE", "Throttle|ADJUST TO 1000 RPM", "Oil Pressure|CHECK",
    ]),
    ("Normal", "Starting Engine When Flooded", [
        "Throttle|OPEN FULL", "Alternator switch|ON", "Electric Fuel Pump|OFF", "Magneto switches|ON",
        "Strobe Lights|ON", "Mixture|IDLE CUT-OFF", "Propeller Area|CLEAR", "Starter|ENGAGE",
        "Mixture (when engine starts)|ADVANCE", "Throttle|ADJUST TO 1000 RPM", "Oil Pressure|CHECK",
        "Ammeter|CHECK",
    ]),
    ("Normal", "After Starting Engine", [
        "Throttle|800-1200 RPM", "Avionics Master Switch|ON", "Strobe Lights|FIN", "NAV Lights|ON (night)",
        "Fuel Pump|OFF", "Mixture|FULL RICH BELOW 5000FT.", "Flaps|UP", "Radios|SET AND TEST",
        "Flight Instruments|CHECK/SET (MFD fuel, engine page, annunciator test, database, altitude and heading)",
        "Transponder|GROUND", "Fuel Selector|SWITCH TANKS; Fuel Pump OFF", "Dispatch|RAMP OUT",
    ]),
    ("Normal", "Taxi", [
        "Taxi Area|CLEAR", "Parking Brake|RELEASE", "Throttle|APPLY SLOWLY", "Brakes|CHECK",
        "Steering|CHECK", "Flight Instruments|CHECK", "Ailerons|SET TO WIND CONDITIONS",
    ]),
    ("Normal", "Runup", [
        "Brakes/Parking Brake|HOLD AND SET", "Mixture|FULL RICH", "Throttle|2000 RPM",
        "Magnetos|CHECK (max drop 175 rpm, max difference 50 rpm)",
        "Out of limits: lean at 2000 RPM for 20-30 sec, enrich, recheck; still out: squawk",
        "Ammeter|CHECK", "Oil Temperature|CHECK", "Oil Pressure|CHECK", "Fuel Pressure/Flow|CHECK",
        "Annunciator Panel|PRESS TO TEST", "Carburetor Heat/Alternate Air|CHECK (CH-75 RPM/AA-40 RPM drop)",
        "Throttle|IDLE CHECK THEN 1000 RPM",
        "Auto-Pilot|CHECK (heading, altitude, auto trim off, AP disconnect)", "Controls|FREE",
        "Trim|NEUTRAL", "Crew Takeoff Briefing|COMPLETE",
    ]),
    ("Normal", "Before Takeoff", [
        "Flight Instruments (standby)|CHECK/SET", "Radios and Avionics|SET", "Transponder|SET",
        "Engine Gauges|CHECK", "Fuel Quantity|SUFFICIENT", "Fuel Selector|FULLEST TANK",
        "BATT MASTR / ALTR Switch|ON", "FUEL PUMP|ON", "LEFT/RIGHT Magnetos|ON", "Landing Light|ON",
        "Strobe Light|ON", "Carburetor Heat/Alternate Air|OFF", "Friction Handle|SET", "Mixture|SET",
        "Flaps|SET", "Trim|NEUTRAL", "Warning Lights|CHECK", "Seat|ADJUST/SECURE",
        "Belts/Harnesses|FASTENED", "Crew Takeoff Briefing|AS REQUIRED",
        "Air Conditioner (if installed)|OFF", "Doors and Windows|CLOSED & LATCHED", "Parking Brake|RELEASE",
    ]),
    ("Normal", "Normal Takeoff", [
        "Flaps|0°", "Throttle|FULL", "Rotate|60 KIAS", "Climb Speed|76 KIAS",
    ]),
    ("Normal", "Short Field Takeoff (25° flaps)", [
        "Flaps|25°", "Brakes|APPLY & HOLD", "Throttle|FULL POWER", "Engine Gauges|CHECK", "Brakes|RELEASE",
        "Rotate|55 KIAS", "Climb Speed over Obstacle|64 KIAS", "Climb Speed|76 KIAS",
        "Flaps|SLOWLY RETRACT", "Climb Speed|76 KIAS",
    ]),
    ("Normal", "Soft Field Takeoff (25° flaps)", [
        "Flaps|25°", "Elevator Control|TAIL LOW", "Throttle|ADVANCE SLOWLY", "Engine Gauges|CHECK",
        "Accelerate|IN GROUND EFFECT TO CLIMB SPEED", "Climb Speed with Obstacle|64 KIAS",
        "Climb Speed without Obstacle|76 KIAS", "Flaps|SLOWLY RETRACT",
    ]),
    ("Normal", "Enroute Climb (at 1000 AGL)", [
        "Airspeed|87 KIAS", "Throttle|FULL OPEN", "Mixture|LEAN AS REQUIRED", "Landing Light|OFF", "Flaps|UP",
    ]),
    ("Normal", "Cruise", [
        "Power|SET", "Trim|SET", "Mixture|LEAN AS REQUIRED", "Electric Fuel Pump|OFF",
        "Fuel Pressure|CHECK", "Engine Gauges|CHECK",
    ]),
    ("Normal", "Approach", [
        "ATIS/AWOS|CHECK", "Altimeter|SET", "Nav Instruments|SET", "Stations|IDENTIFY", "HSI|SET",
        "Mode|VLOC or GPS", "Comm Radios|SET", "Approach Briefing|COMPLETE",
        "Before Landing Checklist|COMPLETE", "Backup Nav & Radios|AS DESIRED",
    ]),
    ("Normal", "Descent", [
        "Mixture|ENRICH GRADUALLY", "Throttle|AS REQUIRED (2500 RPM MAX)", "Airspeed|AS REQUIRED (122 KIAS MAX)",
        "Carburetor Heat|AS REQUIRED",
        "Power-off descent: throttle CLOSE, verify power with the throttle every 30 seconds",
    ]),
    ("Normal", "Before Landing", [
        "Seat|ADJUST/SECURE", "Belts/Harnesses|FASTEN/CHECK", "Electric Fuel Pump|ON",
        "Fuel Selector|FULLEST TANK", "Mixture|FULL RICH", "Landing Light|ON",
        "Carburetor Heat/Alternate Air|AS REQUIRED", "Air Conditioning (if installed)|OFF",
    ]),
    ("Normal", "Landing", [
        "Power|AS REQUIRED", "Flaps|BELOW 102 KIAS", "Airspeed|70 KIAS ON FINAL (65 for Short/Soft Field)",
        "Braking|AS REQUIRED",
    ]),
    ("Normal", "Balked Landing, Go-Around", [
        "Mixture|VERIFY FULL RICH", "Throttle|FULL POWER", "Flaps|RETRACT TO 25°", "Airspeed|64 KIAS",
        "Climb Speed|76 KIAS AFTER OBSTACLE CLEARED", "Flaps|SLOWLY RETRACT",
    ]),
    ("Normal", "After Landing", [
        "Flaps|UP", "Transponder|GROUND", "Fuel Pump|OFF", "Landing Lights|OFF (Except at Night)",
        "Strobe Lights|FIN", "Mixture|RICH BELOW 5000ft.", "Ailerons|SET TO WIND CONDITIONS",
    ]),
    ("Normal", "Securing Aircraft", [
        "Strobe and Nav Lights|OFF", "Electrical Equipment (Fans, AC, Pitot Heat, etc.)|OFF",
        "Avionics Master Switch|OFF", "Throttle|1000 RPM", "Mixture|IDLE CUT-OFF",
        "Wait for the prop to stop completely", "Magnetos|OFF", "Alternator Switch|OFF", "Master Switch|OFF",
        "EMERG BATT|OFF", "Parking Brake|OFF", "Tiedowns or Chocks|SECURE", "Trash|REMOVE",
    ]),
    ("Emergency", "Engine Fire During Start", [
        "Starter|CONTINUE TO CRANK ENGINE", "Mixture|IDLE CUT-OFF", "Throttle|OPEN",
        "Electric Fuel Pump|OFF", "Fuel Selector|OFF", "Abandon if fire continues",
    ]),
    ("Emergency", "Engine Failure During Takeoff", [
        "Runway left to stop: maintain safe airspeed, land and stop straight ahead, brakes as required",
        "Not enough runway: maintain safe airspeed, flaps as required, shallow turns only",
        "Airspeed|76 KIAS", "Fuel Selector|SWITCH to FULLEST TANK", "Electric Fuel Pump|CHECK ON",
        "Mixture|CHECK RICH", "Carburetor Heat/Alternate Air|ON/OPEN",
        "Power not regained: power off landing",
    ]),
    ("Emergency", "Engine Failure During Flight (Restart)", [
        "Airspeed|76 KIAS", "Fuel Selector|SWITCH TANKS", "Electric Fuel Pump|ON", "Mixture|RICH",
        "Carburetor Heat/Alternate Air|ON", "LEFT/RIGHT MAG Switches one at a time|OFF then ON",
        "Power not restored: prepare for power off landing",
    ]),
    ("Emergency", "Power Off Landing", [
        "Airspeed|MAINTAIN 76 KIAS", "Air Conditioning (if installed)|OFF", "Landing Pattern|ESTABLISH",
        "When committed to landing:", "Airspeed|66 KIAS", "Flaps|AS DESIRED", "Throttle|CLOSE",
        "Mixture|IDLE CUT-OFF", "LEFT/RIGHT MAG Switches|OFF", "BATT MASTR Switch|OFF", "ALTR Switch|OFF",
        "FUEL Selector|OFF",
    ]),
    ("Emergency", "Fire in Flight", [
        "Electrical fire (smoke in cabin):", "EMERG BATT Switch|VERIFY ARM", "Master Switch|OFF",
        "Alternator Switch|OFF", "Vents|OPEN", "Cabin Heat|OFF", "Fire|EXTINGUISH",
        "Land as soon as practical", "Engine fire:", "Fuel Selector|OFF", "Throttle|CLOSED",
        "Mixture|IDLE CUT-OFF", "Electric Fuel Pump|CHECK OFF", "Heater|OFF", "Defroster|OFF",
        "Fire persists: use airspeed to put it out; power off landing",
    ]),
    ("Emergency", "Electrical Failures", [
        "ALT annunciator on:", "Ammeter|CHECK TO VERIFY INOP. ALTERNATOR", "Ammeter shows zero:",
        "Alternator Switch|OFF", "Electrical Load|REDUCE TO MINIMUM",
        "Alternator Circuit Breaker|CHECK AND RESET AS REQUIRED", "Alternator Switch|ON",
        "Power not restored: alternator OFF, reduce load, land as soon as practical",
        "Overload (alternator 20 amps above the known load): ALT ON, master OFF; see the POH",
    ]),
    ("Emergency", "Emergency Descent", [
        "Mixture|FULL RICH", "Throttle|IDLE", "Flaps|UP", "Airspeed|120 KIAS", "Bank|30-45°",
    ]),
    ("Emergency", "Engine Roughness", [
        "Carburetor Heat/Alternate Air|ON", "Roughness continues more than 1 min:",
        "Carburetor Heat/Alternate Air|OFF", "Mixture|ADJUST MAX SMOOTHNESS", "Electric Fuel Pump|ON",
        "Fuel Selector|SWITCH TANKS", "Engine Gauges|CHECK", "Magneto Switch|L THEN R THEN BOTH",
        "Smooth on one magneto: stay on it, reduced power, full rich, first airport",
    ]),
    ("Emergency", "Loss of Oil or Fuel Pressure, High Oil Temperature", [
        "Loss of oil pressure: land as soon as practical, prepare for power off landing",
        "Loss of fuel pressure:", "Electric Fuel Pump|ON", "Fuel Selector|SWITCH",
        "High oil temperature: land at the nearest airport, prepare for power off landing",
    ]),
    ("Emergency", "Open Door", [
        "Airspeed|87 KIAS", "Cabin Vents|CLOSE", "Storm Window|OPEN", "If Top Latch is open|LATCH",
        "If Side Latches Are Open|PULL ON ARM REST WHILE MOVING LATCH HANDLE TO LATCHED",
        "If Both Latches Are Open|LATCH SIDE LATCH THEN TOP",
    ]),
    ("Emergency", "Spin Recovery", [
        "Throttle|IDLE", "Control Wheel|FULL FORWARD", "Ailerons|NEUTRAL",
        "Rudder|FULL OPPOSITE TO DIRECTION OF ROTATION", "Rudder|NEUTRAL WHEN ROTATION STOPS",
        "Control Wheel|SMOOTHLY REGAIN LEVEL FLIGHT ATTITUDE",
    ]),
]

ARCHER = plane("archer", "PA28-181-MGA", "Piper PA-28-181 Archer III (MGA)", MGA_SRC.format("Archer III PA-28-181"),
               PA28, ARCHER_GROUPS)
ARCHER_T = dict(ARCHER, id="PA28-181-MGA-trainer", name="Piper PA-28-181 Archer III (MGA, trainer panel)")


ARROW_GROUPS = [
    ("Normal", "Speeds for Operation (PA-28R-201, max weight)", [
        "Normal rotation: 65-75 KIAS. Normal climb out: 90 KIAS (gear up)",
        "Vy 90 KIAS gear up, 78 gear down. Vx 78 KIAS gear up, 72 gear down",
        "En route climb 104 KIAS",
        "Gear: max operating 129 KIAS, max retraction 107 KIAS",
        "Maneuvering: 118 KIAS at 2750 lb, 96 KIAS at 1865 lb. Max demonstrated crosswind 17 KTS",
    ]),
    ("Normal", "Preparation", [
        "Weather|SUITABLE", "Weight/C.G.|WITHIN LIMITS", "Navigation|PLANNED",
        "Charts and Navigation Equipment|ON BOARD", "Performance and Range|COMPUTED AND SAFE",
        "Baggage|WEIGHED, STOWED & TIED",
    ]),
    ("Normal", "Preflight Cockpit", [
        "Aircraft Documents|ON BOARD & VISIBLE", "Control Wheel|RELEASE BELTS",
        "Landing Gear Emergency Release|UP", "Gear Handle|DOWN", "Parking Brake|SET",
        "Radio Master Switch|OFF", "Electrical Switches (Fans, Pitot Heat, AP/FD, AC, etc.)|OFF",
        "Ignition Switch|OFF", "Magnetos|OFF", "Mixture|IDLE CUT-OFF", "Master Switch|ON",
        "Fuel Quantity Gauges|CHECK", "Annunciator Panel|CHECK", "Interior and Exterior Lights|CHECK",
        "Stall Warning|CHECK", "Pitot Heat|CHECK", "Master Switch|OFF", "Flight Controls|FREE & CORRECT",
        "Flaps|EXTEND", "Trim|CHECK, SET NEUTRAL", "Pitot & Static Drain|DRAIN, CLOSE",
        "Windows|CHECK, CLEAN", "Baggage, Empty Seats|SECURE", "Baggage Door|CLOSE, SECURE",
    ]),
    ("Normal", "Preflight Exterior", [
        "Right wing surface|FREE OF ICE, SNOW, FROST", "Flaps and Ailerons|CHECK MOVEMENT, SECURITY",
        "Static Wicks|CHECK", "Wing Tip and Lights|CHECK", "Fuel Tank|CHECK SUPPLY & SECURE CAP",
        "Fuel Tank Vent|CLEAR", "Fuel Tank Sump|DRAIN", "Wing Tie Down and/or Chocks|REMOVE",
        "Main Gear Strut|CHECK (approx. 2 in.)", "Tire|CHECK", "Brake Block and Discs|CHECK",
        "Switches and Gear Well|CHECK", "Fresh Air Inlet|CLEAR",
        "Nose: fuel and oil|CHECK FOR LEAKS", "General Condition|CHECK", "Cowling|SECURE",
        "Oil|CHECK QUANTITY (6 to 8 qts)", "Dipstick|PROPERLY SEATED", "Oil Filler Inspection Door|SECURE",
        "Air Inlets|CLEAR, REMOVE COVER", "Engine Baffle Seals|CHECK", "Alternator Belt|CHECK TENSION",
        "Windshield|CLEAN", "Propeller and Spinner|CHECK", "Landing Light|CHECK", "Chock|REMOVE",
        "Nose Gear Strut|CHECK (approx. 2.75 in)", "Nose Wheel Tire|CHECK", "Switches and Gear Well|CHECK",
        "Fuel Strainer|DRAIN",
        "Left wing|FREE OF ICE, SNOW, FROST", "Fresh Air Inlet|CLEAR", "Main Gear Strut|CHECK (approx. 2 in.)",
        "Tire|CHECK", "Brake Block and Discs|CHECK", "Switches and Gear Well|CHECK",
        "Fuel Tank|CHECK SUPPLY & SECURE CAP", "Fuel Tank Sump|DRAIN", "Fuel Vent|CLEAR",
        "Wing Tie Down and/or Chocks|REMOVE", "Pitot Mast|REMOVE COVER, HOLES CLEAR",
        "Stall Warning Vane|CHECK", "Wing Tip and Lights|CHECK", "Aileron and Flaps|CHECK MOVEMENT, SECURITY",
        "Static Wicks|CHECK",
        "Fuselage: antenna|CHECK", "Left Static Vent|CLEAR", "Fresh Air Inlet|CLEAR",
        "Empennage|FREE OF ICE, FROST", "Stabilator|CHECK FOR INTERFERENCE", "Tail Tie Down|DISCONNECT",
        "Right Static Vent|CLEAR", "Final Walk Around|COMPLETE", "Baggage Door|SECURE",
    ]),
    ("Normal", "Before Starting Engine", [
        "Preflight Inspection|COMPLETE", "Seat Belts and Harnesses|FASTEN, CHECK", "Brakes|SET",
        "Circuit Breakers|IN", "Alternate Air|OFF", "Propeller|FULL FORWARD", "Radio Master Switch|OFF",
        "Fuel Selector|DESIRED TANK", "Passenger Briefing (SAFETY)|COMPLETE",
    ]),
    ("Normal", "Normal Start – Cold Engine", [
        "Throttle|1/2\" OPEN", "ALTR Switch|ON", "BATT MASTER Switch|ON", "Electric Fuel Pump|ON",
        "Strobes (Fin Strobes if equipped)|ON", "Mixture|RICH, THEN IDLE CUTOFF", "Propeller Area|CLEAR",
        "Starter|ENGAGE", "Mixture|ADVANCE", "Throttle|ADJUST TO 1000 RPM", "Oil Pressure|CHECK",
        "Ammeter|CHECK",
    ]),
    ("Normal", "Normal Start – Hot Engine", [
        "Throttle|1/2\" OPEN", "ALTR Switch|ON", "BATT MASTER Switch|ON", "Electric Fuel Pump|ON",
        "Strobes (Fin Strobes if equipped)|ON", "Mixture|IDLE CUT-OFF", "Propeller Area|CLEAR",
        "Starter|ENGAGE", "Mixture|ADVANCE", "Throttle|ADJUST TO 1000 RPM", "Oil Pressure|CHECK",
        "Ammeter|CHECK",
    ]),
    ("Normal", "Starting Engine When Flooded", [
        "Throttle|OPEN FULL", "ALTR Switch|ON", "BATT MASTER Switch|ON", "Electric Fuel Pump|OFF",
        "Strobes (Fin Strobes if equipped)|ON", "Mixture|IDLE CUT-OFF", "Propeller Area|CLEAR",
        "Starter|ENGAGE", "Mixture|ADVANCE", "Throttle|ADJUST TO 1000 RPM", "Oil Pressure|CHECK",
        "Ammeter|CHECK",
    ]),
    ("Normal", "After Starting Engine", [
        "Throttle|800 to 1200 RPM", "Avionics Master Switch|ON", "Strobes (FIN if equipped)|OFF",
        "NAV LIGHTS|ON (night)", "Electric Fuel Pump|OFF", "Mixture|FULL RICH BELOW 5000ft", "Flaps|UP",
        "Radios|SET AND TEST",
        "Flight Instruments|CHECK/SET (MFD fuel, engine page, annunciator test, database, altitude and heading)",
        "Transponder|GROUND", "Fuel Selector|SWITCH TANKS; Fuel Pump OFF", "Dispatch|RAMP OUT",
    ]),
    ("Normal", "Taxi", [
        "Taxi Area|CLEAR", "Parking Brake|RELEASE", "Propeller|FULL FORWARD", "Throttle|APPLY SLOWLY",
        "Brakes|CHECK", "Steering|CHECK", "Flight Instruments|CHECK", "Ailerons|SET TO WIND CONDITIONS",
    ]),
    ("Normal", "Run Up", [
        "Brakes/Parking Brake|HOLD AND SET", "Mixture|FULL RICH", "Propeller|FULL INCREASE",
        "Throttle|2000 RPM", "Magnetos|CHECK (max drop 175 rpm, max difference 50 rpm)",
        "Out of limits: lean at 2000 RPM for 20-30 sec, enrich, recheck; still out: squawk",
        "Ammeter|CHECK", "Oil Temperature|CHECK", "Oil Pressure|CHECK", "Fuel Pressure/Flow|CHECK",
        "Annunciator Panel|PRESS TO TEST", "Propeller|EXERCISE, THEN FULL FORWARD",
        "Propeller|GOVERNOR CHECK", "Alternate Air|CHECK", "Throttle|IDLE CHECK (500-600 RPM)",
        "Throttle|1000 RPM", "Auto-Pilot|CHECK (heading, altitude, auto trim off, AP disconnect)",
        "Controls|FREE", "Trim|NEUTRAL", "Annunciator Panel Lights|OUT", "Crew Takeoff Briefing|COMPLETE",
    ]),
    ("Normal", "Before Takeoff", [
        "Flight Instruments (standby)|CHECK/SET", "Radios and Avionics|SET", "Transponder|SET",
        "Engine Gauges|CHECK", "Fuel Quantity|SUFFICIENT", "Fuel Selector|FULLEST TANK",
        "BATT MASTR / ALTR Switch|ON", "FUEL PUMP|ON", "Landing Light|ON", "Strobe Light (Wing tip)|ON",
        "Alternate Air|OFF", "Friction Handle|SET", "Mixture|SET", "Propeller|FULL INCREASE", "Flaps|SET",
        "Trim|SET", "Emergency Gear Extension lever|UP", "Warning Lights|CHECK", "Seat|ADJUST/SECURE",
        "Belts/Harnesses|FASTENED", "Crew Takeoff Briefing|AS REQUIRED", "Doors and Windows|CLOSED & LATCHED",
        "Parking Brake|RELEASE",
    ]),
    ("Normal", "Normal Takeoff", [
        "Flaps|UP", "Throttle|FULL", "Rotate|65-75 KIAS",
        "After positive rate of climb and no runway left to land on|GEAR UP", "Climb Speed|90 KIAS",
    ]),
    ("Normal", "Short Field Takeoff (25° flaps)", [
        "Flaps|25°", "Brakes|HOLD", "Throttle|FULL INCREASE", "Engine Gauges|CHECK", "Brakes|RELEASE",
        "Rotate|60 KIAS", "After breaking ground: 72 KIAS (gear down Vx) past the obstacle",
        "After positive rate of Climb|GEAR UP", "Accelerate to Gear up Vx|78 KIAS", "Flaps|SLOWLY RETRACT",
        "Accelerate to Gear up Vy|90 KIAS",
    ]),
    ("Normal", "Soft Field Takeoff (25° flaps)", [
        "Flaps|25°", "Control Wheel|TAIL LOW ATTITUDE",
        "After breaking ground: accelerate in ground effect to 72 KIAS (gear down Vx), clear obstacles",
        "After positive rate of Climb|GEAR UP", "Accelerate to Gear up Vx|78 KIAS", "Flaps|SLOWLY RETRACT",
        "Accelerate to Gear up Vy|90 KIAS",
    ]),
    ("Normal", "Enroute Climb (at 1000 AGL)", [
        "Airspeed|104 KIAS", "Throttle|25″", "Propeller|2500 RPM", "Landing Light|OFF", "Flaps|0°",
        "Mixture|LEAN AS REQUIRED",
    ]),
    ("Normal", "Cruise", [
        "Power|SET", "Mixture|LEAN AS REQUIRED", "Trim|SET", "Electric Fuel Pump|OFF", "Engine Gauges|CHECK",
    ]),
    ("Normal", "Approach", [
        "ATIS/AWOS|CHECK", "Altimeter|SET", "Nav Instruments|SET", "Stations|IDENTIFY", "HSI|SET",
        "Mode|VLOC or GPS", "Comm Radios|SET", "Approach Briefing|COMPLETE",
        "Before Landing Checklist|COMPLETE", "Backup Nav & Radios|AS DESIRED",
    ]),
    ("Normal", "Before Landing", [
        "Fuel Selector|PROPER TANK", "Seat Backs|ERECT", "Belts/Harnesses|FASTEN/CHECK",
        "Electric Fuel Pump|ON", "Mixture|FULL RICH", "Propeller|FULL INCREASE",
        "Gear|DOWN - 129 KIAS MAX", "Flaps|SET - 103 KIAS MAX", "Landing Light|ON", "Trim|75 KIAS ON FINAL",
    ]),
    ("Normal", "Descent", [
        "Mixture|ENRICH GRADUALLY", "Propeller|AS REQUIRED", "Throttle|AS REQUIRED", "Airspeed|AS REQUIRED",
    ]),
    ("Normal", "Landing", [
        "Power|AS REQUIRED", "Flaps|BELOW 102 KIAS", "Airspeed|70 KIAS ON FINAL (65 for Short/Soft Field)",
        "Braking|AS REQUIRED",
    ]),
    ("Normal", "Balked Landing, Go-Around", [
        "Mixture|VERIFY FULL RICH", "Propeller|FULL FORWARD", "Throttle|FULL POWER", "Flaps|RETRACT TO 25°",
        "Airspeed|78 KIAS", "After Positive Rate of Climb|GEAR UP", "Flaps|SLOWLY RETRACT",
    ]),
    ("Normal", "After Landing", [
        "Flaps|0°", "Strobe lights|FIN STROBES", "Landing/Recog lights|OFF (Except at Night)",
        "Electric Fuel Pump|OFF", "Transponder|GROUND", "Mixture|FULL RICH BELOW 5000ft.",
        "Elevator Trim|NEUTRAL", "Ailerons|SET TO WIND CONDITIONS",
    ]),
    ("Normal", "Securing Aircraft", [
        "Radio Master Switch|OFF", "Electrical Equipment (Fans, Pitot heat, AC, etc.)|OFF", "Strobes|OFF",
        "Navigation lights|OFF", "Propeller|FULL INCREASE", "Throttle|1000 RPM", "Mixture|IDLE CUT-OFF",
        "Wait for the prop to stop completely", "Ignition Switch|OFF AND REMOVE KEY", "Alternator Switch|OFF",
        "BATT MASTER Switch|OFF", "Parking Brake|OFF", "Tiedowns or chocks|SECURE", "Trash|REMOVE",
    ]),
    ("Emergency", "Engine Fire During Start", [
        "Starter|CRANK ENGINE", "Mixture|IDLE CUT-OFF", "Throttle|OPEN", "Electric Fuel Pump|OFF",
        "Fuel Selector|OFF", "Abandon if fire continues",
    ]),
    ("Emergency", "Engine Power Loss During Takeoff", [
        "Runway left for a normal landing: leave the gear down, land straight ahead",
        "Rough area or obstructions: Gear Selector Switch UP",
        "Maintain safe airspeed|79 KIAS", "Fuel Selector|SWITCH", "Electric Fuel Pump|CHECK ON",
        "Mixture|CHECK RICH", "Alternate Air|OPEN", "Power not regained: power off landing",
    ]),
    ("Emergency", "Engine Power Loss During Flight", [
        "Airspeed|MAINTAIN 79 KIAS min.", "Fuel Selector|SWITCH to tank containing fuel",
        "Electric Fuel Pump|ON", "Mixture|RICH", "Alternate Air|OPEN",
        "Engine Gauges|CHECK for cause of power loss", "No fuel flow: check the selector is on a tank with fuel",
        "Power not restored: power off landing, trim for 79 KIAS",
    ]),
    ("Emergency", "Power Off Landing", [
        "Airspeed|MAINTAIN 79 KIAS", "Landing Pattern|ESTABLISH", "Seatbelts|TIGHT",
        "When committed to landing:", "Landing Gear Selector|AS REQUIRED", "Flaps|AS DESIRED",
        "Throttle|CLOSE", "Mixture|IDLE CUT-OFF", "Ignition|OFF", "BATT MASTER Switch|OFF",
        "ALTR Switch|OFF", "Fuel Selector|OFF", "Passenger Door|PROP OPEN",
        "Touch down at the lowest possible airspeed",
    ]),
    ("Emergency", "Fire in Flight", [
        "Smoke mask|DON", "Source of Fire|CHECK", "Electrical fire:", "Master Switch|OFF",
        "Alternator Switch|OFF", "Vents|OPEN", "Cabin Heat|OFF", "Land as soon as practical",
        "Engine fire:", "Fuel Selector|OFF", "Throttle|CLOSED", "Mixture|IDLE CUT-OFF",
        "Electric Fuel Pump|CHECK OFF", "Heater|OFF", "Defroster|OFF", "Power off landing",
    ]),
    ("Emergency", "Propeller Overspeed", [
        "Throttle|RETARD", "Oil Pressure|CHECK", "Propeller Control|FULL DECREASE", "Airspeed|REDUCE",
        "Throttle|BELOW 2700 RPM",
    ]),
    ("Emergency", "Emergency Landing Gear Extension", [
        "BATT MASTER Switch|CHECK ON", "ALTR Switch|CHECK ON", "Circuit Breakers|CHECK",
        "NAV LIGHT Switch|OFF (In Daytime)", "Gear Indicator Bulbs|CHECK", "Not down and locked:",
        "Airspeed|REDUCE BELOW 87 KIAS", "Landing Gear Selector Switch|DOWN POSITION",
        "Still not locked: hold the emergency lever in the Emergency Down position",
        "Still not locked: yaw the airplane abruptly side to side with rudder",
        "Nose gear won't lock: slow to the lowest safe airspeed and power, recycle the gear up then down",
    ]),
    ("Emergency", "Emergency Descent", [
        "Mixture|FULL RICH", "Propeller|FORWARD", "Throttle|IDLE", "Gear|DOWN - 129 KIAS MAX", "Flaps|UP",
        "Airspeed|120 KIAS", "Bank|30-45°",
    ]),
    ("Emergency", "Engine Roughness", [
        "Mixture|ADJUST for smooth operation", "Alternate Air|OPEN", "Electric Fuel Pump|ON",
        "Fuel Selector|SWITCH TANKS", "Engine Gauges|CHECK", "Magneto Switch|L then R then BOTH",
        "Smooth on one magneto: stay on it, reduced power, full rich, first available airport",
        "Roughness persists: prepare for a power off landing",
    ]),
    ("Emergency", "Open Door in Flight", [
        "Airspeed|87 KIAS", "Cabin Vents|CLOSE", "Storm Window|OPEN", "If upper Latch is Open|LATCH",
        "If Side Latch is Open|PULL on ARMREST while moving Latch Handle to LATCH",
        "If both latches are open|LATCH SIDE LATCH THEN TOP LATCH",
    ]),
    ("Emergency", "Spin Recovery", [
        "Throttle|IDLE", "Control Wheel|FULL FORWARD", "Ailerons|NEUTRAL",
        "Rudder|FULL OPPOSITE TO DIRECTION OF ROTATION", "Rudder|NEUTRAL WHEN ROTATION STOPS",
        "Control Wheel|SMOOTHLY REGAIN LEVEL FLIGHT ATTITUDE",
    ]),
    ("Emergency", "TAWS Warning", [
        "Autopilot|DISCONNECT", "Maximum performance climb, airspeed|78 KIAS",
        "After warning ceases, power|MAX CONTINUOUS", "Airspeed|90 KIAS",
        "Climb to a safe altitude, report to ATC if applicable",
    ]),
]

ARROW = plane("arrow", "PA28R-201", "Piper PA-28R-201 Arrow III (MGA)", MGA_SRC.format("Arrow PA-28R-201"),
              PA28, ARROW_GROUPS)


# ======================= PA-44-180 Seminole (on the FGAddon SenecaII package) =======================
# Same property paths as the Seneca II profile in make-checklist.py. Both engines must match for a
# line to go green; the live state shows left / right.
SE = ["controls/engines/engine[0]", "controls/engines/engine[1]"]
SM_MAGS = [f"{e}/magneto[{m}]" for e in SE for m in (0, 1)]
SM_MIX = [f"{e}/mixture" for e in SE]
SM_THR = [f"{e}/throttle" for e in SE]
SM_PROP = [f"{e}/propeller-pitch" for e in SE]
SM_COWL = [f"{e}/cowl-flaps-norm" for e in SE]
SM_RPM = ["engines/engine[0]/rpm", "engines/engine[1]/rpm"]
SM_OILP = ["engines/engine[0]/oil-pressure-psi", "engines/engine[1]/oil-pressure-psi"]
SM_GEN = ["controls/electric/engine[0]/generator", "controls/electric/engine[1]/generator"]
SM_SEL = ["controls/fuel/tank[0]/fuel_selector-position", "controls/fuel/tank[1]/fuel_selector-position"]
SM_BATT = "controls/electric/battery-switch"
SM_AVI = "controls/electric/avionic-switch"
SM_PITOT = "controls/anti-ice/pitot-heat"
SM_LAND = "controls/lighting/landing-lights"
SM_STROBE = "controls/lighting/strobe"
SM_NAV = "controls/lighting/nav-lights"
SM_DOORS = ["sim/model/door-positions/right-door/position-norm", "sim/model/door-positions/pax-door/position-norm"]
SELL = {1: "ON", 0: "OFF", -1: "X-FEED"}
SM_RPMNOW = now(SM_RPM, "%.0f RPM")
SM_GEARNOW = now(GEARPOS, "%.0f%%", 100)

SEMINOLE_RULES = [
    (r"^(brakes?/)?parking brake$", r"^(set|hold and set)$", on(PBRAKE), now(PBRAKE, labels=SET)),
    (r"^parking brake$", r"^(release|off)$", off(PBRAKE), now(PBRAKE, labels=SET)),
    (r"^mixture", r"idle cut-?off", each(lt, SM_MIX, 0.05), now(SM_MIX, PCT, 100)),
    (r"^mixture", r"^(full rich|rich|full forward|verify full rich|forward)", each(gt, SM_MIX, 0.95), now(SM_MIX, PCT, 100)),
    (r"^mixture", r".", None, now(SM_MIX, PCT, 100)),
    (r"^propeller", r"full forward|verify full forward", each(gt, SM_PROP, 0.95), now(SM_PROP, PCT, 100)),
    (r"^propeller", r".", None, SM_RPMNOW),
    (r"^throttles?$", r"^(idle|immediately close|\(1000 rpm\) idle)$", each(lt, SM_THR, 0.05), now(SM_THR, PCT, 100)),
    (r"^throttles?$", r"^(full forward|full power)$", each(gt, SM_THR, 0.95), now(SM_THR, PCT, 100)),
    (r"^throttles?$", r"^(?!.*(max|below|idle check)).*\d{3,4}\s*RPM", rpm_near(SM_RPM), SM_RPMNOW),
    (r"^throttles?$", r".", None, now(SM_THR, PCT, 100)),
    (r"^magneto", r"^off$", each(off, SM_MAGS), now(SM_MAGS, labels=ONOFF)),
    (r"^magneto", r"^on$", each(on, SM_MAGS), now(SM_MAGS, labels=ONOFF)),
    (r"^magneto", r".", None, SM_RPMNOW),
    (r"^battery master", r"^on$", on(SM_BATT), now(SM_BATT, labels=ONOFF)),
    (r"^battery master", r"^off$", off(SM_BATT), now(SM_BATT, labels=ONOFF)),
    (r"^alternators?( switches)?$", r"^on$", each(on, SM_GEN), now(SM_GEN, labels=ONOFF)),
    (r"^alternators?( switches)?$", r"^off$", each(off, SM_GEN), now(SM_GEN, labels=ONOFF)),
    (r"^(radio|avionics) master", r"^on$", on(SM_AVI), now(SM_AVI, labels=ONOFF)),
    (r"^(radio|avionics) master", r"^off$", off(SM_AVI), now(SM_AVI, labels=ONOFF)),
    (r"^fuel selectors?$", r"^on$", each(eq, SM_SEL, 1), now(SM_SEL, labels=SELL)),
    (r"^fuel selectors?$", r"^off$", each(eq, SM_SEL, 0), now(SM_SEL, labels=SELL)),
    (r"^fuel selectors?$", r".", None, now(SM_SEL, labels=SELL)),
    (r"^cowl flaps?$", r"^open$", each(gt, SM_COWL, 0.95), now(SM_COWL, PCT, 100)),
    (r"^cowl flaps?", r".", None, now(SM_COWL, PCT, 100)),
    (r"^(wing )?flaps$", r"^(0°|retract|up|check up)$", lt(FLAPS, 0.05), FLAPNOW),
    (r"^(wing )?flaps$", r"^extend$", gt(FLAPS, 0.95), FLAPNOW),
    (r"^(wing )?flaps$", r"^25 ?°$", between(FLAPS, 0.55, 0.7), FLAPNOW),
    (r"^(wing )?flaps$", r".", None, FLAPNOW),
    (r"^(gear|landing gear)( selector)?$", r"^down", on(GEAR), now(GEAR, labels=UPDN)),
    (r"^(gear|landing gear)( selector)?$|^after positive", r"^(up|retract|check up|gear up)",
     all_of(off(GEAR), each(lt, GEARPOS, 0.01)), SM_GEARNOW),
    (r"^(landing )?gear lights$", r"3 green", each(gt, GEARPOS, 0.99), SM_GEARNOW),
    (r"^pitot heat", r"^off$", off(SM_PITOT), now(SM_PITOT, labels=ONOFF)),
    (r"^pitot heat", r"^on$", on(SM_PITOT), now(SM_PITOT, labels=ONOFF)),
    (r"^landing light", r"^on$", on(SM_LAND), now(SM_LAND, labels=ONOFF)),
    (r"^landing light", r"^off", off(SM_LAND), now(SM_LAND, labels=ONOFF)),
    (r"^strobe", r"^on$", on(SM_STROBE), now(SM_STROBE, labels=ONOFF)),
    (r"^strobe", r".", None, now(SM_STROBE, labels=ONOFF)),
    (r"^nav lights", r".", None, now(SM_NAV, labels=ONOFF)),
    (r"^oil pressure", r".", each(gt, SM_OILP, 25), now(SM_OILP, "%.0f psi")),
    (r"^doors and windows$", r".", each(lt, SM_DOORS, 0.02), now(SM_DOORS, labels=DOORL)),
    (SPEED_ITEMS, r".", None, KIAS),
]

SEMINOLE_START = [
    "Emergency Battery (if equipped)|ON", "E-Volts|at least 23.3", "Battery Master Switch|ON",
    "Strobe Lights (Fin Strobes if equipped)|ON", "Gear Lights|3 GREEN",
    "Each engine in turn (*):", "Alternator|ON", "Propeller Control|FULL FORWARD", "Electric Fuel Pump|ON",
    "Magneto Switches|ON", "Throttle|1/4\" OPEN", "Mixture|FULL RICH", "Primer|AS REQUIRED",
    "Propeller Area|CLEAR (BEFORE STARTER ENGAGE)", "Starter|ENGAGE", "Throttle|ADJUST TO 1000 RPM",
    "Oil Pressure|CHECK", "Electric Fuel Pump|OFF AND CHECK", "Ammeter|CHECK",
    "Repeat the (*) steps for the second engine",
    "20 F and below: run the first engine 5 min at no more than 1500 RPM, alternator ON, before the second",
]

SEMINOLE_GROUPS = [
    ("Normal", "Speeds (PA-44-180, gross weight, sea level)", [
        "Gear up 109 KIAS, down below 140 KIAS",
        "Vr 75 KIAS. Vy 88 KIAS. Short field rotation 70, 82 KIAS at 50 ft",
        "Vx 82 KIAS. En route climb 105 KIAS. Balked landing (flaps 25°) 88 KIAS",
        "Maneuvering: 135 KIAS at 3800 lb, 112 KIAS at 2700 lb. Max demonstrated crosswind 17 KTS",
        "Intentional one engine inoperative 88 KTS (Vsse 82). Vyse 88 (blue line). Vxse 82. Vmc 56 KTS",
    ]),
    ("Normal", "Preparation", [
        "Weather|SUITABLE", "Weight and C.G.|WITHIN LIMITS", "Navigation|PLANNED",
        "Charts and Nav Equipment|ON BOARD", "Performance|COMPUTED AND SAFE", "Baggage|WEIGHED, STOWED, TIED",
    ]),
    ("Normal", "Preflight Interior", [
        "Control Wheel|RELEASE RESTRAINTS", "Static System|DRAIN", "Alternate Static Source|CLOSED",
        "Magneto Switches|OFF", "Parking Brake|SET", "Fuel Pump Switches|OFF", "Gear Selector|DOWN",
        "Throttles|IDLE", "Mixtures|IDLE CUT-OFF", "Cowl Flaps|OPEN", "Flight Controls|FREE AND CORRECT",
        "Stabilator & Rudder Trim|NEUTRAL", "Fuel Selectors|ON", "Radio Master Switch|OFF",
        "Electrical Switches (Fans, Pitot Heat, etc.)|OFF", "Battery Master Switch|ON",
        "Fuel Gauges|CHECK QUANTITY", "Annunciator Panel|PRESS TO TEST", "Landing Gear Lights|3 GREEN",
        "Battery Master Switch|OFF", "Emergency Exit|CHECK", "Flaps|EXTEND", "Windows|CHECK CLEAN",
        "Baggage|STOWED/ PROPERLY SECURED",
    ]),
    ("Normal", "Preflight Exterior", [
        "Right wing: fuel sump drains|DRAIN", "Surface Condition|CLEAR OF ICE, FROST, SNOW",
        "Flap and Hinges|CHECK", "Aileron, Hinges and Freedom of Movement|CHECK", "Static Wicks|CHECK",
        "Wing Tip and Lights|CHECK", "Scupper Drain|CLEAR", "Fuel Tank Vent|CLEAR", "Wing Tie Down|REMOVE",
        "Fuel Quantity|CHECK with dipstick", "Nacelle Fuel Filler Cap and Door|CHECK & SECURE",
        "Engine Oil|CHECK (6 TO 8 QUARTS)", "Engine Oil Inspection Door|SECURE", "Propeller and Spinner|CHECK",
        "Engine Cooling Air Inlets|CLEAR", "Cowl Flap Area|CHECK", "Main Gear Strut|PROPER INFLATION (2.6 in)",
        "Main Wheel Tire|CHECK", "Brake, Block and Disc|CHECK",
        "Nose: general condition|CHECK", "Windshield|CLEAN", "Heater Intake and Exhaust|CLEAR",
        "Battery Vents|CLEAR", "Landing Lights|CHECK", "Nose Gear Strut|PROPER INFLATION (2.7 in)",
        "Nose Wheel Tire|CHECK",
        "Left wing: surface condition|CLEAR OF ICE, FROST, SNOW", "Main Gear Strut|PROPER INFLATION (2.5 in)",
        "Main Wheel Tire|CHECK", "Brake, Block and Disc|CHECK", "Cowl Flap Area|CHECK",
        "Fuel Quantity|CHECK VISUALLY with dipstick", "Nacelle Fuel Filler Cap and Door|CHECK & SECURE",
        "Engine Oil|CHECK (6 TO 8 QUARTS)", "Engine Oil Inspection Door|SECURE", "Propeller and Spinner|CHECK",
        "Engine Cooling Air Inlets|CLEAR", "Scupper Drain|CLEAR", "Fuel Tank Vent|CLEAR",
        "Wing Tie Down and/or Chocks|REMOVE", "Stall Warning Vanes|CHECK", "Pitot/Static Head|CLEAR",
        "Wing Tip and Lights|CHECK", "Aileron, Hinges and Freedom of Movement|CHECK", "Flap and Hinges|CHECK",
        "Static Wicks|CHECK",
        "Fuselage left: general condition|CHECK", "Emergency Exit|CHECK", "Antennas|CHECK",
        "Fresh Air Inlet|CLEAR",
        "Empennage: surface condition|CLEAR OF ICE, FROST, SNOW",
        "Stabilator, Trim Tab & Freedom of Movement|CHECK", "Rudder, Trim Tab|CHECK", "Static Wicks|CHECK",
        "Tail Tie Down|REMOVE",
        "Fuselage right: general condition|CHECK", "Baggage Door|SECURE AND LOCKED", "Cabin Door|CHECK",
        "Final Walk Around|COMPLETE & VERIFY PITOT/STATIC AND ENGINE AIR INLET COVERS ARE REMOVED",
    ]),
    ("Normal", "Miscellaneous", [
        "Flaps|RETRACT", "Battery Master Switch|ON", "Interior lighting|ON & CHECK", "Pitot Heat Switch|ON",
        "Exterior Lighting Switches|ON & CHECK", "Pitot/Static Head|CHECK – WARM", "All Lighting Switches|OFF",
        "Pitot Heat Switch|OFF", "Battery Master Switch|OFF", "Passengers|BOARD",
    ]),
    ("Normal", "Before Starting Engine", [
        "Preflight Inspection|COMPLETED", "Passenger Briefing (SAFETY)|COMPLETED", "Seats|ADJUSTED & LOCKED",
        "Seatbelts/Harness|FASTEN / ADJUST", "Parking Brake|SET", "Gear Selector|DOWN", "Throttles|IDLE",
        "Propeller Controls|FULL FORWARD", "Mixtures|IDLE CUT-OFF", "Friction Handle|AS DESIRED",
        "Carburetor Heat/Alternate Air|OFF", "Cowl Flaps|OPEN", "Trim|SET", "Fuel Selectors|ON",
        "Radio Master Switch|OFF", "Electrical Switches (Fans, Pitot Heat, etc.)|OFF", "Heater Switch|OFF",
        "Circuit Breakers|CHECK/IN",
    ]),
    ("Normal", "Starting Engine (Carbureted)", SEMINOLE_START),
    ("Normal", "Starting Engine When Flooded", [
        "Battery Master Switch|ON", "Mixture|IDLE CUT-OFF", "Propeller Control|FULL FORWARD",
        "Throttle|OPEN FULL", "Electric Fuel Pump|OFF", "Strobe Lights (Fin Strobes if equipped)|ON",
        "Propeller Area|CLEAR", "Magneto Switches|ON", "Starter|ENGAGE", "Mixture|ADVANCE",
        "Throttle|ADJUST TO 1000 RPM", "Oil Pressure|CHECK", "Ammeter|CHECK",
    ]),
    ("Normal", "After Start", [
        "Avionics Master Switch|ON", "Strobe Lights|FIN", "NAV LIGHTS|ON (night)",
        "Mixtures|FULL RICH BELOW 5000FT", "Radios|SET AND TEST",
        "Flight Instruments|CHECK/SET (MFD fuel, engine page, annunciator test, database, altitude and heading)",
        "Transponder|GROUND", "Fuel Selectors|MOVE TO CROSSFEED", "Dispatch|RAMP OUT",
    ]),
    ("Normal", "Taxiing", [
        "Taxi Area|CLEAR", "Parking brake|RELEASE", "Throttles|APPLY SLOWLY", "Brakes|CHECK", "Steering|CHECK",
        "Instruments|CHECK",
    ]),
    ("Normal", "Run Up", [
        "Brakes/Parking Brake|HOLD AND SET", "Fuel Selectors|ON", "Mixtures|RICH",
        "Propeller Controls|FULL FORWARD", "Engine Instruments|CHECK", "Throttles|1500 RPM",
        "Propeller Controls|FEATHER CHECK (500 RPM MAX. DROP)", "Throttles|2000 RPM",
        "Magnetos|CHECK (max drop 175 rpm, max difference 50 rpm)",
        "Out of limits: lean at 2000 RPM for 20-30 sec, enrich, recheck; still out: squawk",
        "Alternator Output|CHECK", "Propeller Controls|EXERCISE (MAX. DROP 300 RPM)",
        "Propeller Controls|GOVERNORS CHECK", "Carburetor Heat/ Alternate Air|CHECK",
        "Engine Gauges|IN THE GREEN", "Throttles|IDLE CHECK (500-600 RPM)", "Throttles|1000 RPM",
        "Auto-Pilot|CHECK (heading, altitude, auto trim off, AP disconnect)", "Controls|FREE", "Trim|NEUTRAL",
        "Annunciator Panel Lights|OUT", "Crew Takeoff Briefing|COMPLETE",
    ]),
    ("Normal", "Before Takeoff", [
        "Flight Instruments (standby)|CHECK", "Radios and Avionics|SET", "Transponder|SET",
        "Engine Gauges|CHECK", "Fuel Quantity|SUFFICIENT", "Fuel Selectors|ON",
        "Stabilator And Rudder Trims|SET", "Wing Flaps|SET", "Cowl Flaps|OPEN", "Strobe Lights (Wing tip)|ON",
        "Landing Light & Recognition Lights|ON", "Carburetor Heat/Alternate Air|OFF", "Friction Handle|SET",
        "Mixtures|RICH", "Propeller Controls|FULL FORWARD", "Electric Fuel Pumps|ON", "Warning Lights|CHECK",
        "Seat|ADJUST/SECURE", "Seat Belts/Shoulder Harness|FASTENED", "Crew Takeoff Briefing|AS REQUIRED",
        "Air Conditioner (if installed)|OFF", "Doors and Windows|LATCHED", "Parking Brake|RELEASE",
    ]),
    ("Normal", "Normal Takeoff", [
        "Flaps|0°", "Stabilator And Rudder Trims|CHECK SET", "Power|2700 RPM, FULL THROTTLE", "Mixtures|SET",
        "Engine Instruments|CHECK IN THE GREEN", "Rotate Speed|75 KIAS", "Climb Speed|88 KIAS",
    ]),
    ("Normal", "Short Field Performance Takeoff", [
        "Flaps|0°", "Stabilator And Rudder Trims|CHECK SET", "Brakes|HOLD", "Power|2700 RPM, FULL THROTTLE",
        "Mixtures|SET", "Engine Instruments|CHECK IN THE GREEN", "Brakes|RELEASE", "Rotate Speed|70 KIAS",
        "Obstacle Clearance Speed|82 KIAS", "Gear|UP", "Climb Speed (past obstacles)|88 KIAS",
    ]),
    ("Normal", "Enroute Climb (at 1000 AGL)", [
        "Gear|UP", "Flaps|0°", "Mixtures|LEAN AS REQUIRED", "Power|25\" Hg", "Propellers|2500 RPMS",
        "Climb Speed|105 KIAS", "Cowl Flaps|AS REQUIRED", "Landing Light|OFF",
    ]),
    ("Normal", "Cruise", [
        "Cruise Power|SET (PER POWER SETTING CHART)", "Mixtures|LEAN AS REQUIRED", "Cowl Flaps|AS REQUIRED",
        "Electric Fuel Pumps|OFF", "Fuel Pressure|CHECK",
    ]),
    ("Normal", "Descent", [
        "Mixtures|ENRICH GRADUALLY", "Propeller|AS REQUIRED", "Throttle|AS REQUIRED", "Airspeed|AS REQUIRED",
        "Cowl Flaps|AS REQUIRED",
    ]),
    ("Normal", "Approach", [
        "ATIS/AWOS|CHECK", "Altimeter|SET", "Nav Instruments|SET", "Stations|IDENTIFY", "HSI|SET",
        "Mode|VLOC or GPS", "Comm Radios|SET", "Approach Briefing|COMPLETE",
        "Before Landing Checklist|COMPLETE", "Backup Nav & Radios|AS DESIRED",
    ]),
    ("Normal", "Before Landing", [
        "Seat Belts/Seat|ADJUST/SECURE", "Heater (If operating)|OFF (Fan for 15 sec)", "Electric Fuel Pumps|ON",
        "Fuel Selectors|ON", "Landing Gear|DOWN (BELOW 140 KIAS)", "Landing Gear Lights|3 GREEN",
        "Mixtures|FULL RICH", "Propeller Controls|FULL FORWARD", "Carburetor Heat/Alternate Air|AS REQUIRED",
        "Landing Light and Recog Light|ON",
    ]),
    ("Normal", "Normal Landing", [
        "GUMPS Check|COMPLETED", "Flaps|0° TO 40° (BELOW 111 KIAS)",
        "Airspeed|ABOVE 88 KIAS UNTIL LANDING ASSURED", "Trim|AS REQUIRED", "Throttles|AS REQUIRED",
        "Touchdown|MAIN WHEELS FIRST", "Braking|MINIMUM REQUIRED",
    ]),
    ("Normal", "Short Field Performance Landing", [
        "GUMPS Check|COMPLETED", "Flaps|40° (BELOW 111 KIAS)", "Airspeed (at Max. Weight)|88 KIAS",
        "Once landing is assured|75 KIAS", "Trim|AS REQUIRED", "Throttles|IDLE", "Touchdown|MAIN WHEELS FIRST",
        "Braking|MAX WITHOUT SKIDDING", "Elevator Control|FULL AFT", "Flaps|RETRACT AFTER TOUCHDOWN",
    ]),
    ("Normal", "Balked Landing, Go-Around", [
        "Throttles|FULL POWER", "Control Wheel|BACK PRESSURE TO OBTAIN POSITIVE CLIMB ATTITUDE",
        "Propeller Controls|VERIFY FULL FORWARD", "Mixtures|VERIFY FULL RICH", "Flaps|25°",
        "After Positive Climb Rate|GEAR UP", "Flaps|RETRACT SLOWLY", "Cowl Flaps|AS REQUIRED",
    ]),
    ("Normal", "After Landing", [
        "Flaps|RETRACT", "Cowl Flaps|OPEN", "Carburetor Heat/Alternate Air|OFF", "Electric Fuel Pumps|OFF",
        "Landing Light and Recog Lights|OFF", "Strobe Lights|FIN", "Pitot Heat|OFF", "Transponder|GROUND",
        "Mixture|FULL RICH BELOW 5000ft.", "Heater (If On)|OFF - Then FAN for 2 MIN.", "Elevator Trim|NEUTRAL",
        "Ailerons|SET TO WIND CONDITIONS",
    ]),
    ("Normal", "Securing Aircraft", [
        "Avionics Master Switch|OFF", "Electrical Equipment (Fans, AC, Pitot Heat, etc.)|OFF",
        "Emergency Battery|OFF", "Throttles|(1000 RPM) IDLE", "Mixtures|IDLE CUT-OFF",
        "Wait for the props to stop completely", "Magneto Switches|OFF", "Alternator Switches|OFF",
        "Battery Master Switch|OFF", "Parking Brake|OFF", "Tiedowns or Chocks|SECURE", "Trash|REMOVE",
    ]),
    ("Emergency", "Engine Failure Procedure (above 56 KIAS)", [
        "Mixtures|FULL RICH", "Propellers|FULL FORWARD", "Throttles|FULL FORWARD", "Gear|RETRACT", "Flaps|UP",
        "Inoperative Engine|IDENTIFY: Dead Foot / Dead Engine", "Throttle Inop. Engine|VERIFY/CLOSE",
        "If airspeed and altitude permit:", "Fuel Selectors|ON or CROSSFEED", "Cowl Flap on Inop. Engine|CLOSE",
        "Carburetor Heat/Alternate Air|ON", "Electric Fuel Pump|ON", "Fuel Quantity|CHECK",
        "Oil Pressure|CHECK", "Oil Temperature|CHECK", "Magneto Switches|CHECK",
        "Time critical, or engine stays inoperative:", "Throttle|VERIFY CLOSED", "Propeller|FEATHER",
        "Mixture|IDLE CUT-OFF", "Fuel Selector|OFF", "Operating Engine|COWL FLAP OPEN",
        "Carburetor Heat/Alternate Air|OFF", "Alternator|OFF", "Electric Fuel Pump|OFF", "Magneto Switches|OFF",
        "Electrical Load|REDUCE", "Cross feed|IF REQUIRED", "Identify, troubleshoot, secure",
    ]),
    ("Emergency", "Engine Failure During Takeoff", [
        "Before rotation:", "Throttles|IMMEDIATELY CLOSE", "Brakes|AS REQUIRED", "Elevator Control|FULL AFT",
        "After rotation, gear down:", "Directional Control|MAINTAIN", "Throttles|IMMEDIATELY CLOSE",
        "Aircraft|LAND STRAIGHT AHEAD", "Brakes|AS REQUIRED",
        "Gear in transit or up:", "Mixture Controls|FULL FORWARD", "Propeller Controls|FULL FORWARD",
        "Throttles|FULL FORWARD", "Flaps|CHECK UP", "Gear|CHECK UP", "Inoperative Engine|IDENTIFY",
        "Throttle (inop. engine)|VERIFY BY CLOSING", "Propeller (inop. engine)|FEATHER",
        "Mixture (inop. engine)|IDLE CUT-OFF", "Establish Zero Side Slip|2 TO 3 DEGREES INTO OPERATIVE ENGINE",
        "Climb Speed|88 KIAS",
    ]),
    ("Emergency", "Engine Failure During Climb", [
        "Airspeed|MAINTAIN 88 KIAS", "Directional Control|MAINTAIN", "Mixture Controls|FULL FORWARD",
        "Propeller Controls|FULL FORWARD", "Throttles|FULL FORWARD", "Inoperative Engine|IDENTIFY & VERIFY",
        "Inoperative Engine|SECURE", "Trim|ADJUST TO 2 TO 3° BANK TOWARD OPERATIVE ENGINE, 1/2 BALL SLIP",
        "Cowl Flap|AS REQUIRED", "Land as soon as practical at the nearest suitable airport",
    ]),
    ("Emergency", "Engine Failure in Flight (Vmc Recovery, below Vmca)", [
        "Rudder|APPLY AGAINST YAW", "Throttles|REDUCE TO STOP", "Pitch Attitude|LOWER NOSE TO ACCELERATE",
        "Once above Vmca (56 KIAS): add power on the operative engine as airspeed increases",
        "Altitude permitting, a restart may be attempted; otherwise secure the inoperative engine",
        "Trim|ADJUST TO 2 to 3° BANK TOWARD OPERATIVE ENG., 1/2 BALL SLIP", "Cowl Flap (operative engine)|AS REQUIRED",
    ]),
    ("Emergency", "Restart (Airstart), Unfeathering Accumulator", [
        "On the inoperative engine:", "Fuel Selector|ON", "Electric Fuel Pump|ON", "Magneto Switches|ON",
        "Mixture|RICH", "Throttle|1/4 INCH OPEN", "Propeller Control|FULL FORWARD",
        "Throttle|REDUCE POWER (UNTIL ENGINE WARM)", "Alternator|ON", "Cowl Flap on Inop. Engine|OPEN",
        "Not windmilling within 5-7 seconds of moving the propeller forward: starter assist",
    ]),
    ("Emergency", "One Engine Inoperative Landing", [
        "Inoperative Engine|SECURED", "Seat Belts & Harnesses|SECURE", "On the operative engine:",
        "Fuel Selector|ON", "Mixture|FULL RICH", "Propeller Control|FULL FORWARD", "Electric Fuel Pump|ON",
        "Cowl Flap|AS REQUIRED", "Altitude & Airspeed|NORMAL APPROACH", "When landing is assured:",
        "Gear|DOWN", "Flaps|25°", "Final Approach Speed|90 KIAS", "Power|REDUCE SLOWLY & FLARE",
        "Trim|AS POWER IS REDUCED (yaws toward the operative engine)",
        "A one-engine go-around may be impossible: avoid it if at all possible",
    ]),
    ("Emergency", "One Engine Inoperative Go-Around", [
        "Throttle|OPEN SMOOTHLY", "Propeller|FORWARD", "Mixture|FORWARD", "Flaps|RETRACT SLOWLY",
        "Gear|RETRACT AFTER POSITIVE CLIMB", "Airspeed|88 KIAS",
        "Trim|ADJUST TO 2° to 3° BANK TOWARD OPERATIVE ENGINE, 1/2 BALL SLIP",
        "Cowl Flap (operative engine)|AS REQUIRED",
    ]),
    ("Emergency", "Engine Fire During Start", [
        "Engine not started:", "Mixture|IDLE CUT-OFF", "Throttle|FULL OPEN", "Starter|CONTINUE TO CRANK ENGINE",
        "If fire continues:", "Fuel Selectors|OFF", "Electric Fuel Pumps|OFF", "Mixtures|IDLE CUT-OFF",
        "Throttles|FULL OPEN", "External Fire Extinguisher|USE", "Airplane|EVACUATE",
    ]),
    ("Emergency", "Emergency Descent", [
        "Mixtures|FULL RICH", "Propellers|FORWARD", "Throttles|IDLE", "Gear|DOWN - 139 KIAS MAX", "Flaps|UP",
        "Airspeed|130 KIAS", "Bank|30-45°",
    ]),
]

SEMINOLE = plane("seminole", "PA44-180", "Piper PA-44-180 Seminole (MGA)", MGA_SRC.format("Seminole PA-44-180"),
                 SEMINOLE_RULES, SEMINOLE_GROUPS)
SEMINOLE_NXI = dict(SEMINOLE, id="PA44-180-nxi", name="Piper PA-44-180 Seminole (MGA, G1000 NXi panel)")


# ======================= American Champion tailwheels (fgfs-mga Cosmic-Citabria, Cosmic-Decathlon) ==========
# YASim with the standard engine controls; these simple cockpits have no electrical system, so
# switch lines tick by hand. MGA's tailwheel checklists give speeds in MPH.
TW = dict(mags="controls/engines/engine[0]/magnetos", thr="controls/engines/engine[0]/throttle",
          mix="controls/engines/engine[0]/mixture", prop="controls/engines/engine[0]/propeller-pitch",
          rpm="engines/engine[0]/rpm", oilp="engines/engine[0]/oil-pressure-psi", mp="engines/engine[0]/mp-osi")
TWMAGL = {0: "OFF", 1: "R", 2: "L", 3: "BOTH"}
TW_RPM = now(TW["rpm"], "%.0f RPM")
TAILWHEEL = [
    (r"^brakes?$", r"^set$", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
    (r"^brakes?$", r"^release$", lt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
    (r"^mixture", r"cut ?-?off", lt(TW["mix"], 0.05), now(TW["mix"], PCT, 100)),
    (r"^mixture", r"^(full )?rich", gt(TW["mix"], 0.95), now(TW["mix"], PCT, 100)),
    (r"^mixture", r".", None, now(TW["mix"], PCT, 100)),
    (r"^magneto", r"^off$", eq(TW["mags"], 0), now(TW["mags"], labels=TWMAGL)),
    (r"^magneto", r"^on$", eq(TW["mags"], 3), now(TW["mags"], labels=TWMAGL)),
    (r"^magneto", r".", None, now([TW["mags"], TW["rpm"]], labels=TWMAGL)),
    (r"^throttle", r"^1/2", between(TW["thr"], 0.1, 0.5), now(TW["thr"], PCT, 100)),
    (r"^throttle", r"^(full|open full)$", gt(TW["thr"], 0.95), now(TW["thr"], PCT, 100)),
    (r"^throttle", r"^closed$", lt(TW["thr"], 0.05), now(TW["thr"], PCT, 100)),
    (r"^throttle", r"^\d{3,4}\s*(-\s*\d{3,4}\s*)?RPM$", rpm_near([TW["rpm"]]), TW_RPM),
    (r"^throttle", r"\d\d in", None, now(TW["mp"], '%.1f in.')),
    (r"^throttle", r".", None, now(TW["thr"], PCT, 100)),
    (r"^prop$", r"full increase", gt(TW["prop"], 0.95), now(TW["prop"], PCT, 100)),
    (r"^prop$", r".", None, TW_RPM),
    (r"^oil pressure$", r".", gt(TW["oilp"], 20), now(TW["oilp"], "%.0f psi")),
    (r"^(airspeed|lift off|climb-out|ldg field|vr|vx|vy|vs|va|vno|vne)", r"^\d", None, MPH),
]
MGA_TW_SRC = ("MGA's {} Pilot's Checklist, 2025, Middle Georgia State University School of Aviation "
              "(speeds in MPH, as printed)")


def tw_groups(decathlon):
    """MGA's Citabria and Super Decathlon checklists share their layout; the differences are passed in."""
    d = decathlon
    speeds = (["Vr|60", "Vx|58", "Vy|80", "Vs|54", "Va (Norm)|121", "Va (Aero)|132", "Vno|160", "Vne|200"] if d else
              ["Vr|60", "Vx|60", "Vy|80", "Vs|52", "Va (Norm)|120", "Va (Aero)|130", "Vno|120", "Vne|162"])
    before_start = (["Seat Belts, Seats|CHECK", "Fuel Shut off|ON", "Brakes|SET"] + (["AVIONICS|OFF"] if d else []) +
                    ["Circuit Breakers|IN", "Alternate Air|OFF" if d else "Carb Heat|OFF", "ELT|ARMED",
                     "Passenger Brief|COMPLETE"])
    start = (["Door|SECURE", "Prop|FULL INCREASE", "Master|ON", "Fuel level in EFIS|ADJUST", "Prime engine:",
              "Mixture|RICH", "Throttle|1/2\"", "Electric Fuel Pump|ON until fuel pressure, then OFF",
              "Mixture|IDLE CUTOFF", "Throttle|1/2\" to 1\" OPEN", "Magnetos|ON", "Prop Area|CLEAR",
              "Starter|ENGAGE", "Mixture|RICH AS IT FIRES", "Throttle|1000-1200 RPM", "Oil Pressure|CHECK"] if d else
             ["Door|SECURE", "Master|ON", "Primer|3 PUMPS/LOCK", "Mixture|RICH", "Throttle|1/2\"", "Magnetos|ON",
              "Prop Area|CLEAR", "Starter|ENGAGE", "Throttle|1000-1200 RPM", "Oil Pressure|CHECK"])
    flooded = ((["Electric Fuel Pump|OFF"] if d else []) +
               ["Mixture|IDLE CUTOFF", "Throttle|OPEN FULL", "Magnetos|OFF", "Prop Area|CLEAR",
                "Starter|ENGAGE for several rotations, then repeat the normal start with no prime"])
    after_start = (["Strobes|OFF", "Nav Lights|ON (Night Only)", "Mixture|FULL RICH for taxi"] +
                   (["Electric Fuel Pump|OFF", "Avionics Master|ON"] if d else []) +
                   ["Radio|ON AND SET", "Flight Instruments|SET", "Dispatch|RAMP OUT"])
    runup = (["Brakes|SET", "Trim|SET FOR TAKEOFF", "Master|ON", "Fuel Shut off|ON", "Mixture|RICH",
              "Engine Gauges|CHECK", "Stick|FULL AFT", "Throttle|1800 RPM", "Magnetos|CHECK"] +
             (["Prop|EXERCISE", "Alternate Air|CHECK"] if d else ["Carb Heat|CHECK"]) +
             ["Throttle|IDLE CHECK, THEN 1000 RPM"])
    before_to = (["Belts/Seats|CHECK", "Instruments|SET", "Mixture|SET", "Controls|FREE", "Engine Gauges|CHECK",
                  "Crew Takeoff Brief|CHECK"] + (["Electric Fuel Pump|ON"] if d else ["Primer|LOCKED"]) +
                 ["Landing Light|ON", "Strobes|ON", "Door & Window|CHECK", "Brake|RELEASE"])
    climb = (["Airspeed|90", "Throttle|25 in.", "Prop|2500 RPM", "Landing Light|OFF", "Elec Fuel Pump|OFF",
              "Mixture|AS REQUIRED"] if d else
             ["Airspeed|80", "Throttle|FULL", "Landing Light|OFF", "Mixture|AS REQUIRED"])
    before_ldg = (["Landing Light|ON", "Elec Fuel Pump|STAYS OFF", "Prop|2500 - 2600 RPM", "Mixture|RICH",
                   "Seats & Belts|CHECK", "Brakes|CHECK FIRM"] if d else
                  ["Landing Light|ON", "Primer|LOCKED", "Mixture|RICH", "Seats & Belts|CHECK", "Brakes|CHECK FIRM"])
    secure = (["Strobes|OFF", "Nav Lights|OFF", "Landing Light|OFF"] + (["Avionics Master|OFF"] if d else []) +
              ["Throttle|1000 RPM", "Mixture|CUT OFF", "After the prop stops:", "Magnetos|OFF",
               "Master Switch|OFF", "Brake|RELEASE", "Tie downs & Chocks|COMPLETE", "Trash|REMOVE",
               "Conduct the post-flight inspection"])
    fail_flight = (["Airspeed|80", "Elec Fuel Pump|ON", "Alt Air|OPEN", "Mixture|RICH", "Fuel Valve|ON",
                    "Magneto Switches|ON", "Prop|FULL INCREASE"] if d else
                   ["Airspeed|70", "Carb Heat|OPEN", "Mixture|RICH", "Fuel Valve|ON", "Magneto Switches|ON"])
    glide = "75" if d else "70"
    return [
        ("Normal", "Speeds (MPH)", speeds),
        ("Normal", "Initial", [
            "Airworthy, Doc|CHECK", "Weather|CHECK", "Weight & Balance|CHECK", "Charts and Plates|CHECK",
            "Perf & D. Alt|CHECK", "Baggage|SECURE",
        ]),
        ("Normal", "Pre-Flight Interior", [
            "Brake|SET", "Fuel Gauges|CHECK", "Elec Switches|OFF", "Mixture|CUT OFF", "Magneto|OFF", "Master|ON",
            "Lights Int. & Ext.|ON", "Stall Horn|ON", "Master|OFF", "Fuel Shut off|ON", "Flt Controls|TRIM",
            "Inspect for Loose Items|CHECK",
        ]),
        ("Normal", "Pre-Flight Exterior", [
            "Wing Root|CHECK", "Ailerons|CHECK", "Wing Tips/Lights|CHECK", "Wings/ Struts/ Fuel Cap|CHECK",
            "Tires/Brakes|CHECK", "Oil Quantity/Leaks|CHECK", "Cowl secure/ Air filter|CHECK",
            "Prop & Spinner|CHECK", "Intakes/Nose Light|CHECK", "Pitot Head/Static Port|CHECK", "Antennas|CHECK",
            "Tiedowns/chock|CHECK", "Empennage/Cables|CHECK", "Braces|CHECK", "Tailwheel/tire/springs|CHECK",
            "Fuel Sump (4 Places)|CHECK",
        ]),
        ("Normal", "Before Start", before_start),
        ("Normal", "Start", start),
        ("Normal", "Flooded Start", flooded),
        ("Normal", "After Start", after_start),
        ("Normal", "Taxi", ["Transponder|ALT", "Brakes|RELEASE", "Check Instruments|CHECK", "Wind Conditions|CHECK"]),
        ("Normal", "Run Up", runup),
        ("Normal", "Before Takeoff", before_to),
        ("Normal", "Normal Take Off", ["Throttle|FULL", "Engine Instruments|CHECK", "Tail up to level attitude",
                                       "Lift Off|60", "Climb-out|90" if d else "Climb-out|80"]),
        ("Normal", "Short Field Take Off", ["Throttle|FULL", "Tail up to level attitude", "Lift Off|60",
                                            "Climb-out|80" if d else "Climb-out|70"]),
        ("Normal", "Soft Field Take Off", ["Elevator|TAIL LOW", "Lift Off|ASSIST WITH ELEV.",
                                           "Accelerate in ground effect", "Climb-out|80" if d else "Climb-out|70"]),
        ("Normal", "Climb", climb),
        ("Normal", "Cruise", ["Power|SET", "Trim|SET", "Mixture|LEAN only when power below 75% and above 5,000'",
                              "Engine Gauges|CHECK"]),
        ("Normal", "Entry Speeds (MPH)", ["Inside Loop|140", "Immelmann|145", "Hammerhead|140",
                                          "Barrel/ Slow Roll|120-130", "Spin|SLOW DECELERATION"]),
        ("Normal", "Descent", ["Throttle|REDUCE AS DESIRED", "Mixture|RICH", "Airspeed|AS DESIRED"]),
        ("Normal", "Before Landing", before_ldg + [
            "3-point full stall landing for short, soft or rough fields",
            "Wheel landing for crosswind or gusty conditions"]),
        ("Normal", "After Landing", ["Strobes|OFF", "Landing Light|OFF (Day)", "Ailerons|SET for wind"]),
        ("Normal", "Secure Aircraft", secure),
        ("Emergency", "Engine Fire During Start", ["Starter|CRANK", "Mixture|CUT-OFF", "Throttle|OPEN",
                                                   "Fuel Valve|OFF", "Abandon if fire continues"]),
        ("Emergency", "Fire in Flight", [
            "Source|CHECK", "Smoke in cabin:", "Master switch|OFF", "Lights|OFF", "Radio/Transponder|OFF",
            "Vents/Window|OPEN", "Land as soon as possible", "Engine fire in flight:", "Mixture|CUT OFF",
            "Fuel Valve|OFF", "Cabin Heat|OFF", "Magnetos|OFF", "Electrical|OFF", "Proceed with forced landing",
        ]),
        ("Emergency", "Engine Failure During / After Takeoff", [
            "During takeoff: throttle CLOSED, brakes MAXIMUM", "Airspeed|65", "Mixture|RICH", "Fuel Valve|ON",
            "Magnetos|ON", "No restart: forced landing procedure, shallow turns to avoid obstacles",
        ]),
        ("Emergency", "Engine Failure During Flight", fail_flight + [
            "Power not restored: prepare for a power off landing"]),
        ("Emergency", "Forced Landing", [
            f"Ldg Field/Best Glide|{glide}", "Belts/Seats|CHECK", "Mixture|CUT OFF", "Fuel Valve|OFF",
            "Master Switch|ON", "Radio|MAYDAY 121.5 MHz", "Radio|OFF", "Transponder|OFF", "Lights|OFF",
            "Magnetos|OFF", "Master Switch|OFF",
        ]),
        ("Emergency", "Oil Pressure Loss, High Oil Temperature", [
            "Land as soon as practical, prepare for a power off landing"]),
        ("Emergency", "Electrical Failure", [
            "Master Switch|CYCLE TO RESET OVER VOLTAGE RELAY", "Power not restored: reduce electrical load",
            "Land as soon as practical, prepare for total electrical failure"]),
        ("Emergency", "Ditching", ["Cabin Door|JETTISON", "Land into the wind, nose high; do not stall before touchdown",
                                   "Exit immediately"]),
        ("Emergency", "Spin Recovery", [
            "Throttle|IDLE", "Rudder|FULL OPPOSITE", "Elevator|SLIGHTLY FORWARD", "Ailerons|NEUTRAL",
            "Rudder|NEUTRALIZE after rotation stops, then recover smoothly from the dive"]),
    ]


CITABRIA = plane("citabria", "citabria", "American Champion 7ECA Citabria (MGA)",
                 MGA_TW_SRC.format("Citabria 7ECA"), TAILWHEEL, tw_groups(False))
DECATHLON = plane("decathlon", "decathlon", "American Champion 8KCAB Super Decathlon (MGA)",
                  MGA_TW_SRC.format("Super Decathlon 8KCAB"), TAILWHEEL, tw_groups(True))


# ======================= Guimbal Cabri G2 (fgfs-mga cabri-g2 flight model on the FGAddon R22) ==========
# Cockpit and switches are the R22's (same properties as authored.py's R22 entry). The Cabri
# model turns its rotor at 530 rpm, the real Cabri's nominal NR, so rotor lines use real NR values.
CB_MAGS = "controls/engines/engine[0]/magnetos"
CB_MIX = "controls/engines/engine[0]/mixture"
CB_CLUTCH = "controls/engines/engine/clutch"
CB_RBRAKE = "controls/rotor/brake"
CB_ALT = "controls/electric/engine/generator"
CB_BATT = "controls/electric/battery-switch"
CB_STROBE = "controls/lighting/strobe"
CB_LAND = "controls/lighting/landing-lights"
NR = "rotors/main/rpm"
NRNOW = now(NR, "NR %.0f rpm")
ENGNOW = now("engines/engine[0]/rpm", "engine %.0f RPM")
CABRI_RULES = [
    (r"^master switch$", r"^on$", on(CB_BATT), now(CB_BATT, labels=ONOFF)),
    (r"^master$", r"^off$", off(CB_BATT), now(CB_BATT, labels=ONOFF)),
    (r"^strobe$", r"^on$", on(CB_STROBE), now(CB_STROBE, labels=ONOFF)),
    (r"^strobe$", r"^off$", off(CB_STROBE), now(CB_STROBE, labels=ONOFF)),
    (r"^rotor brake$", r"^apply", gt(CB_RBRAKE, 0.5), now(CB_RBRAKE, labels=ONOFF)),
    (r"^mixture$", r"full rich", gt(CB_MIX, 0.95), now(CB_MIX, PCT, 100)),
    (r"^mixture$", r"pull off", lt(CB_MIX, 0.05), now(CB_MIX, PCT, 100)),
    (r"^ignition", r"^on", eq(CB_MAGS, 3), now(CB_MAGS, labels={0: "OFF", 1: "R", 2: "L", 3: "BOTH"})),
    (r"^ignition", r"^off$", eq(CB_MAGS, 0), now(CB_MAGS, labels={0: "OFF", 1: "R", 2: "L", 3: "BOTH"})),
    (r"^alternator$", r"^on", on(CB_ALT), now(CB_ALT, labels=ONOFF)),
    (r"^alternator$", r"^off$", off(CB_ALT), now(CB_ALT, labels=ONOFF)),
    (r"^clutch$", r"^engage", on(CB_CLUTCH), now(CB_CLUTCH, labels={0: "DISENGAGED", 1: "ENGAGED"})),
    (r"^clutch$", r"disengage", off(CB_CLUTCH), now(CB_CLUTCH, labels={0: "DISENGAGED", 1: "ENGAGED"})),
    (r"^landing light and nav\. light$", r"^off$", off(CB_LAND), now(CB_LAND, labels=ONOFF)),
    (r"^set rotor speed to$", r"530", between(NR, 520, 540), NRNOW),
    (r"rotor speed|^engine cooling|^rotor$", r".", None, NRNOW),
    (r"^(set engine speed to|plasma off|magneto off|after engine starts|idle)", r".", None, ENGNOW),
    (r"^(take-off and climb|approach|autorotation|best range|vne)", r".", None, KIAS),
]
CABRI = plane("cabri", "Cabri-G2", "Guimbal Cabri G2",
              "the Hélicoptères Guimbal Cabri G2 Flight Manual (J40-001), Section 4 Normal Procedures and Section 2 limits",
              CABRI_RULES, [
    ("Normal", "Airspeeds and Rotor Limits", [
        "Take-off and climbs|50 kt IAS", "Best range|80 kt IAS", "Autorotation|50 kt IAS",
        "VNE power on|130 kt IAS (-2 kt per 1000 ft Zp)", "VNE power off|110 kt IAS (-2 kt per 1000 ft Zp)",
        "NR power on: green arc 515 to 540 rpm",
        "NR power off: normal 515-540, caution 450-515 and 540-610, minimum 450, transient 410 rpm",
        "Low NR horn below 466 rpm, high NR horn above 594 rpm. Rotor brake under 150 rpm",
        "Engine: normal 2585-2700 RPM. CHT max 260°C (180°C for shutdown). Oil T max 118°C",
        "Oil pressure: 3.6 bar (52 psi) minimum for take-off, 1.6 bar (25 psi) minimum at idle",
    ]),
    ("Normal", "Before Starting Engine", [
        "Harnesses|BOTH FASTENED", "Cockpit|ALL OBJECTS CORRECTLY SECURED", "Pedals|FULL TRAVEL FREE",
        "Collective|FRICTION RELEASED, FULL TRAVEL FREE, THEN MOVE BACK DOWN", "Cyclic|FULL TRAVEL FREE",
        "Breakers|IN", "Hourmeter|CHECKED", "Fuel shut-off valve|CHECKED ON", "Altimeter|SET",
        "All switches|OFF", "Carburetor heating switch|AUTO", "MASTER switch|ON", "NR switch|BACKUP",
        "NR green light|CHECKED ON", "Lights and NR horn automatic check|MONITORED, ALL WORKING EXCEPT STARTER",
        "EPM: watch the flight log, self-test (no-go parameters, Section 2) and flight screen",
        "No alarm except OIL P, FUEL P, OIL T, CARB T (with a cold engine: cross-check OAT, CHT, OIL T, CARB T)",
        "Fuel quantity|CHECK", "Governor|OFF, CHECK GOV OFF LIGHT ON", "Mixture|FORWARD, FULL RICH",
    ]),
    ("Normal", "Starting the Engine", [
        "Keep everyone 6 m (20 ft) clear: the rotor may turn at starter engagement",
        "Headset, Radio|ON IF NEEDED", "Altimeter setting|CORRELATED WITH ATC INFORMATION",
        "Compass heading indication|VERIFIED", "Strobe|ON", "Fuel pump|ON, CHECK FUEL PRESSURE INCREASE",
        "Manual fuel injections|AS NEEDED", "Throttle|START, 0% TO 15% ON MLI",
        "Rotor brake|APPLY, CHECK THE LIGHT, LOCK FORWARD", "Mixture|FULL RICH FORWARD",
        "Ignitions, Magneto and Plasma|ON, CHECK BEEPER", "Area|CLEAR", "Starter|ACTIVATE",
        "STARTER light|ON, OFF WHEN THE SWITCH IS RELEASED", "After engine starts, engine speed|WARM: IDLE, COLD: 1000 RPM",
        "Oil pressure light|OFF WITHIN 30 SECONDS (if not: mixture off, shut down)", "Collective|DOWN, FRICTION ON",
        "Alternator|ON, CHECK ALT GOES OFF", "CLUTCH|ENGAGE AND LOCK SWITCH, CHECK LIGHT IS ON",
        "Throttle|ADJUST TO AVOID ENGINE STALL", "Rotor and engine indicators|SYNCHRONIZED", "CLUTCH light|WAIT FOR OFF",
    ]),
    ("Normal", "Ignition Test and Warm-up", [
        "Set engine speed to|2000 RPM (upper purple radial mark)", "Plasma OFF 5 sec., maximum drop|300 RPM",
        "Magneto OFF 5 sec., maximum drop|100 RPM", "Set rotor speed|NR < 450 RPM",
        "Oil temperature|WAIT FOR INCREASE AS NEEDED", "Set rotor speed to|530 RPM",
        "BARC backup green light|CHECK ON", "CARB. HEAT|HOT (extra carb brick, NR drops)",
        "CARB. HEAT|COLD (brick goes, NR rises)", "CARB. HEAT|AUTO",
        "Roll-off throttle to idle|CHECK NEEDLES DESYNCHRONIZE",
        "Lower BARC light blinks in the yellow arc; warning horn near the lower red limit",
        "BARC|MUTE WARNING HORN (switches to normal mode)", "Idle|CHECK STABILIZATION",
        "Governor ON, roll-in throttle|GOVERNOR ENGAGES FROM NR = 400 RPM", "Rotor speed|CHECK IN GREEN ARC",
    ]),
    ("Normal", "Before Take-off", [
        "Oil temperature|30°C (86°F) MINIMUM RECOMMENDED, 60°C (140°F) FOR MAX POWER",
        "Doors|CLOSED OR SECURED WITH STRAP", "Harnesses|BOTH FASTENED", "Pressures and temperatures|GREEN ARCS",
        "Warning and caution lights|OFF", "Performance calculation|FIRST LIMIT CHECKED ON MLI",
        "Landing light and NAV. light|AS NEEDED", "Radio|AS NEEDED", "Collective friction|RELEASED",
    ]),
    ("Normal", "Take-off, Climb and Cruise", [
        "Hover|2 FT SKID HEIGHT", "Cyclic trim|ADJUST", "Engine parameters|GREEN, LIGHTS OFF",
        "Accelerate at constant height; at 45 kt IAS rotate to 50 kt IAS",
        "Below 100 ft: rate of climb no more than 500 ft/min. Follow the height-velocity profile",
        "Take-off and climb|50 kt IAS", "Maximum power|100% ON MLI (full throttle: lower collective if NR drops)",
        "All parameters|GREEN ARCS", "Warning and caution lights|OFF", "Fuel remaining|CHECK",
        "Economy cruise|90% ON MLI", "Fast cruise|100% ON MLI", "Best range|80 kt IAS",
    ]),
    ("Normal", "Approach and Landing", [
        "Approach|50 kt IAS AND -500 FT/MIN", "Target|50 KT IAS / 50 FT AGL / -500 FT/MIN",
        "Flare gently with cyclic; raise collective to stop in a 2 ft hover",
    ]),
    ("Normal", "Engine / Rotor Shutdown", [
        "Collective|DOWN, FRICTION ON", "Governor|OFF", "Engine cooling|420 < NR < 450 RPM UNTIL CHT ≤ 180°C",
        "Idle|STABLE", "CLUTCH|SWITCH TO DISENGAGE (wait 10 s, light ON)", "Mixture|PULL OFF TO SHUT DOWN",
        "Ignition switches|OFF", "Landing light and NAV. light|OFF", "Alternator|OFF", "Fuel pump|OFF",
        "Rotor brake|ON REQUEST UNDER 150 RPM (WHITE MARK)", "Rotor|STOPPED", "Strobe|OFF",
        "Radio|CLEARED AND OFF", "Hourmeter and EPM flight time|NOTED", "MASTER|OFF",
    ]),
])


# ======================= Robinson R44 Raven I (FGAddon R44, raven) =======================
# Properties from the FGAddon R44 r21935. The model turns its rotor faster than the real 400 rpm
# (DECISIONS.md, 2026-12-17), so rotor percent lines are ticked by hand, not tied.
R4_BATT = "controls/electric/battery-switch"
R4_AVI = "controls/electric/avionics-switch"
R4_ALT = "controls/electric/engine/generator"
R4_MAGS = "controls/engines/engine[0]/magnetos"
R4_STROBE = "controls/lighting/strobe"
R4_LAND = "controls/lighting/landing-lights"
R4_RBRAKE = "controls/rotor/brake"
R44_RULES = [
    (r"^rotor brake$", r"^disengaged$", lt(R4_RBRAKE, 0.05), now(R4_RBRAKE, labels=ONOFF)),
    (r"^apply rotor brake", r".", gt(R4_RBRAKE, 0.5), now(R4_RBRAKE, labels=ONOFF)),
    (r"^landing light switch$", r"^off$", off(R4_LAND), now(R4_LAND, labels=ONOFF)),
    (r"^avionics switch", r"^off$", off(R4_AVI), now(R4_AVI, labels=ONOFF)),
    (r"^battery, strobe switches$", r"^on$", all_of(on(R4_BATT), on(R4_STROBE)), now([R4_BATT, R4_STROBE], labels=ONOFF)),
    (r"^ignition switch$", r"both", eq(R4_MAGS, 3), now(R4_MAGS, labels={0: "OFF", 1: "R", 2: "L", 3: "BOTH"})),
    (r"^alternator switch$", r"^on$", on(R4_ALT), now(R4_ALT, labels=ONOFF)),
    (r"^avionics, headsets$", r"^on$", on(R4_AVI), now(R4_AVI, labels=ONOFF)),
    (r"^avionics, alt, battery", r"^off$", all_of(off(R4_AVI), off(R4_ALT), off(R4_BATT), eq(R4_MAGS, 0)),
     now([R4_BATT, R4_MAGS], labels=ONOFF)),
    (r"^(takeoff and climb|maximum rate|maximum range|maximum cruise|significant turbulence|landing approach|"
     r"autorotation)", r".", None, KIAS),
]
R44 = plane("r44", "raven", "Robinson R44 Raven I",
            "the Robinson R44 Pilot's Operating Handbook (RTR 461), Section 2 limits and Section 4 Normal Procedures",
            R44_RULES, [
    ("Normal", "Recommended Airspeeds", [
        "Takeoff and climb|60 KIAS", "Maximum rate of climb (VY)|55 KIAS", "Maximum range|100 KIAS",
        "Maximum cruise|110 KIAS (smooth air only)", "Significant turbulence|60 to 70 KIAS",
        "Landing approach|60 KIAS", "Autorotation|60 to 70 KIAS",
        "Rotor: power on 101-102% (404-408 rpm); power off 90-108% (360-432 rpm). 100% = 400 rotor rpm, 2718 engine rpm",
        "Doors off: 100 KIAS max",
    ]),
    ("Normal", "Before Starting Engine", [
        "Seat belts|FASTENED", "Fuel shut-off valve|ON", "Cyclic/collective friction|OFF",
        "Cyclic, collective, pedals|FULL TRAVEL FREE", "Throttle|FULL TRAVEL FREE", "Collective|FULL DOWN, FRICTION ON",
        "Cyclic|NEUTRAL, FRICTION ON", "Pedals|NEUTRAL", "Rotor brake|DISENGAGED", "Circuit breakers|IN",
        "Carb heat|OFF", "Mixture|FULL RICH", "Mixture guard|INSTALLED", "Landing light switch|OFF",
        "Avionics switch (if installed)|OFF", "Clutch|DISENGAGED", "Altimeter|SET", "HYD and governor switches|ON",
    ]),
    ("Normal", "Starting Engine and Run-up", [
        "Throttle twists for priming|AS REQUIRED", "Throttle|CLOSED", "Battery, strobe switches|ON", "Area|CLEAR",
        "Ignition switch|START, THEN BOTH", "Starter-on light|OUT", "Set engine RPM|50 TO 60%",
        "Clutch switch|ENGAGED", "Blades turning|LESS THAN 5 SECONDS", "Alternator switch|ON",
        "Oil pressure within 30 seconds|25 PSI MINIMUM", "Avionics, headsets|ON",
        "Annunciator panel test (if equipped)|ALL LIGHTS ON", "Audio alert (if equipped)|TEST",
        "Wait for clutch light out|CIRCUIT BREAKERS IN", "Warm-up RPM|60 TO 70%", "Engine gages|GREEN",
        "Mag drop at 75% RPM|7% MAX IN 2 SECONDS", "Carb heat|CAT RISE/DROP, SET AS REQUIRED",
        "Sprag clutch check|NEEDLES SPLIT", "Doors (if installed)|CLOSED AND LATCHED", "Limit MAP chart|CHECK",
        "Cyclic/collective friction|OFF", "Hydraulic system|CHECK",
        "Governor on, increase throttle|RPM 101-102%", "Warning lights|OUT",
        "Lift collective slightly, reduce RPM|HORN/LIGHT AT 97%",
    ]),
    ("Normal", "Takeoff", [
        "Doors latched, governor and hydraulics|ON, RPM STABILIZED AT 101 TO 102%",
        "Area|CLEAR", "Collective|RAISE SLOWLY UNTIL LIGHT ON SKIDS, THEN HOVER",
        "Gages|GREEN, CARB HEAT AS REQUIRED",
        "Lower the nose, accelerate to climb speed following the height-velocity diagram; below 101%, lower collective",
    ]),
    ("Normal", "Cruise", [
        "Carb heat|AS REQUIRED (CAT out of the yellow arc)", "RPM|IN GREEN ARC",
        "Manifold pressure|SET WITH COLLECTIVE, OBSERVE MAP AND AIRSPEED LIMITS", "Maximum cruise|110 KIAS",
        "Gages|GREEN, WARNING LIGHTS OUT", "Mixture must be full rich in flight: no in-flight leaning",
    ]),
    ("Normal", "Descent, Approach and Landing", [
        "Power|REDUCE WITH COLLECTIVE (never start a descent with forward cyclic)", "Carb heat|AS REQUIRED",
        "Final approach|INTO WIND, 60 KNOTS", "Below 30 KIAS|RATE OF DESCENT UNDER 300 FPM",
        "Collective|LOWER GRADUALLY FROM HOVER TO GROUND CONTACT", "After ground contact, collective|FULL DOWN",
    ]),
    ("Normal", "Shutdown", [
        "Collective down, RPM 60-70%|FRICTION ON", "Cyclic and pedals neutral|FRICTION ON", "CHT drop|THROTTLE CLOSED",
        "Clutch switch|DISENGAGE", "Wait 30 seconds, mixture|OFF", "Mixture guard|BACK ON MIXTURE",
        "Apply rotor brake (after 30 seconds)|ON", "Clutch light|EXTINGUISHES",
        "Avionics, alt, battery, and ignition switches|OFF",
        "Above 100°F (38°C): cool at 60-70% for at least a minute first",
    ]),
    ("Practice", "Practice Autorotation (Power Recovery)", [
        "Carb heat|AS REQUIRED", "Collective|DOWN STOP, THROTTLE FOR NEEDLE SPLIT (roll off smoothly)",
        "Above 4000 ft: reduce throttle slightly before lowering collective",
        "Rotor RPM|WITHIN LIMITS WITH COLLECTIVE", "Autorotation|60 TO 70 KIAS",
        "At about 40 ft AGL|CYCLIC FLARE", "At about 8 ft AGL|FORWARD CYCLIC, RAISE COLLECTIVE",
        "Governor is inactive below 80% engine RPM. Never below 80% rotor RPM + 1% per 1000 ft",
    ]),
])


# ======================= Air Tractor AT-502B / AT-802 (fgfs-mga Cosmic-AT502B, Cosmic-AT802) ==========
# No Air Tractor flight manual is public. These lists keep the usual PT6A ag-turbine flow and carry
# the numbers of the FAA type certificate data sheets (A17SW rev 15 for the AT-502B with the
# PT6A-34AG, A19SW rev 12 for the AT-802 with the PT6A-67AG). YASim turbine: condition lever, N2.
AT_COND = "controls/engines/engine[0]/condition"
AT_THR = "controls/engines/engine[0]/throttle"
AT_PROP = "controls/engines/engine[0]/propeller-pitch"
AT_N2 = "engines/engine[0]/n2"
AT_RULES = [
    (r"^brakes$", r"^set$", gt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
    (r"^brakes$", r"^release$", lt(PBRAKE, 0.5), now(PBRAKE, labels=SET)),
    (r"^power lever$", r"^idle$", lt(AT_THR, 0.05), now(AT_THR, PCT, 100)),
    (r"^power lever", r".", None, now(AT_THR, PCT, 100)),
    (r"^propeller lever$", r"full forward", gt(AT_PROP, 0.95), now(AT_PROP, PCT, 100)),
    (r"^propeller lever$", r".", None, now(AT_PROP, PCT, 100)),
    (r"^condition lever$", r"cut-?off", lt(AT_COND, 0.05), now(AT_COND, PCT, 100)),
    (r"^condition lever$", r"low idle|run", gt(AT_COND, 0.05), now(AT_COND, PCT, 100)),
    (r"^(ng|gas generator)", r".", None, now(AT_N2, "Ng %.1f%%")),
    (r"^(hopper dump|dump handle)", r".", None, now("controls/ag/dump", labels={0: "CLOSED", 1: "DUMP"})),
]


def at_plane(key, pid, name, tcds, tq, itt, start_itt, ng, np_, oil, idle_oil, vne, va, vfe, flaps):
    return plane(key, pid, name,
                 f"FAA TCDS {tcds} (engine and airspeed limits) and usual PT6A ag-turbine practice; "
                 "no Air Tractor flight manual is public, so the flow is generic and the numbers are the TCDS's",
                 AT_RULES, [
        ("Normal", "Limits (FAA TCDS)", [
            f"Torque|{tq} FT-LB MAX", f"ITT|{itt}°C MAX OBSERVED; STARTING {start_itt}",
            f"Ng|{ng}% MAX", f"Np|{np_} RPM", f"Oil pressure|{oil} PSIG ({idle_oil} PSIG MIN AT IDLE)",
            "Oil temperature|10 TO 99°C", f"VNE|{vne}", f"VA / VNO|{va}", f"VFE (flaps {flaps}°)|{vfe}",
        ]),
        ("Normal", "Before Starting Engine", [
            "Preflight inspection|COMPLETE (hopper, gate, spray system)", "Harness|FASTENED", "Brakes|SET",
            "Fuel shutoff|ON", "Hopper dump handle|CLOSED", "Power lever|IDLE", "Propeller lever|FULL FORWARD",
            "Condition lever|CUT-OFF", "Battery|ON", "Fuel boost pump|ON",
        ]),
        ("Normal", "Starting Engine", [
            "Propeller area|CLEAR", "Starter|ENGAGE, NOTE Ng RISING",
            "Condition lever|LOW IDLE once Ng is steady on the starter (the flight manual gives the Ng)", f"ITT|MONITOR, {start_itt}",
            "Ng|STABLE AT IDLE, STARTER OFF", f"Oil pressure|{idle_oil} PSIG MINIMUM AT IDLE",
            "Generator|ON", "Avionics|ON",
        ]),
        ("Normal", "Before Takeoff", [
            "Engine instruments|IN LIMITS", "Flaps|AS REQUIRED", "Trim|SET FOR THE LOAD",
            "Propeller lever|FULL FORWARD", "Condition lever|HIGH IDLE / RUN", "Hopper dump handle|FREE, GATE CLOSED",
            "Harness|TIGHT", "Brakes|RELEASE", "Know your dump point: if the run is too long, dump the load",
        ]),
        ("Normal", "Takeoff and Climb", [
            f"Power lever|ADVANCE, NOT OVER {tq} FT-LB OR {itt}°C ITT", f"Np|{np_} RPM",
            "Engine instruments|IN LIMITS", "Flaps|RETRACT WHEN CLEAR", "Power lever|CLIMB SETTING",
        ]),
        ("Normal", "Before Landing", [
            "Hopper|EMPTY OR AS PLANNED", "Propeller lever|FULL FORWARD", "Flaps|AS REQUIRED", "Harness|TIGHT",
        ]),
        ("Normal", "Shutdown", [
            "Brakes|SET", "Power lever|IDLE", "ITT|STABILIZE AT IDLE (about a minute)", "Avionics|OFF",
            "Condition lever|CUT-OFF", "Generator|OFF", "Fuel boost pump|OFF", "Battery|OFF", "Fuel shutoff|OFF",
        ]),
    ])


AT502B = at_plane("at502b", "at502b", "Air Tractor AT-502B (PT6A-34AG)", "A17SW rev 15",
                  1795, 790, "1090°C FOR 2 SECONDS", 101.5, 2200, "85 TO 105", 40,
                  "155 MPH (135 KT) CAS", "140 MPH (122 KT) CAS", "115 MPH (100 KT) CAS", 26)
AT802 = at_plane("at802", "at802", "Air Tractor AT-802 (PT6A-67AG)", "A19SW rev 12",
                 4170, 800, "1000°C FOR 5 SECONDS", 104.0, 1700, "90 TO 135", 60,
                 "227 MPH (197 KT) CAS BELOW 12,500 LB, 169 MPH (147 KT) ABOVE", "169 MPH (147 KT) CAS",
                 "142 MPH (123 KT) CAS", 30)


AIRCRAFT = {"archer": ARCHER, "archer-trainer": ARCHER_T, "arrow": ARROW, "seminole": SEMINOLE,
            "seminole-nxi": SEMINOLE_NXI, "citabria": CITABRIA, "decathlon": DECATHLON, "cabri": CABRI,
            "r44": R44, "at502b": AT502B, "at802": AT802}
