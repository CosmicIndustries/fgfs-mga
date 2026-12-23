#!/usr/bin/env python3
"""make_fleet_files.py [--check]: write the per-plane files from fleet-specs.json (fgfs-mga, GPL-2.0-or-later).

From one table of published numbers it writes:
  launcher/addons/mga-lessons/lessons/fleet/<key>-pattern.xml   a scored traffic-pattern lesson per airplane
  launcher/addons/mga-fdlas/config/aircraft/fleet-<key>.xml     the landing monitor's profile (wheels, gear limit)
  launcher/addons/mga-efb/data/fleet-specs.xml                  the flight bag calculator's per-plane numbers

--check writes nothing and exits 1 if any of those files is not what this script would write (CI and the
contract test use it, so the files can't drift from the table).

Landing-rate limit: 14 CFR 23.473(d) gives the descent velocity the landing gear is designed for,
V = 4.4 (W/S)^0.25 ft/s, at least 7 and at most 10, from the maximum weight W (lb) and wing area S (sq ft).
Helicopters: 14 CFR 27.725(a), 13-inch limit drop, 8.35 ft/s.
"""
import json
import math
import os
import sys
from xml.sax.saxutils import escape

HERE = os.path.dirname(os.path.abspath(__file__))
ADDONS = os.path.normpath(os.path.join(HERE, "..", "addons"))
SPECS = os.path.join(HERE, "fleet-specs.json")


def limit_fps(spec):
    """Gear design limit sink rate in ft/s, or None."""
    if spec["kind"] == "helicopter":
        return math.sqrt(2 * 32.174 * 13 / 12.0)
    w, s = spec.get("mtow_lb"), spec.get("wing_area_sqft")
    if not w or not s:
        return None
    return min(10.0, max(7.0, 4.4 * (w / s) ** 0.25))


def limit_fpm(spec):
    v = limit_fps(spec)
    return None if v is None else int(round(v * 60))


def limit_source(spec, data):
    if spec["kind"] == "helicopter":
        return "14 CFR 27.725(a): 13-inch limit drop test, 8.35 ft/s. " + data["landing_rule"]["helicopter_source"]
    w, s = spec["mtow_lb"], spec["wing_area_sqft"]
    raw = 4.4 * (w / s) ** 0.25
    note = "" if 7 <= raw <= 10 else " (the rule's %s of %d ft/s applies)" % ("floor" if raw < 7 else "cap", 7 if raw < 7 else 10)
    return ("14 CFR 23.473(d): V = 4.4 (W/S)^0.25 = 4.4 x (%g lb / %g sq ft)^0.25 = %.2f ft/s%s, %d ft/min. "
            "Weight: %s. Wing area: %s. Certification basis: %s."
            % (w, s, raw, note, limit_fpm(spec), spec["mtow_source"], spec["wing_source"], spec["basis"]))


def x(v):
    return escape(str(v), {'"': "&quot;"})


def prop(name, value, typ=None, ind="    "):
    if typ is None:
        typ = "bool" if isinstance(value, bool) else ("double" if isinstance(value, (int, float)) else "string")
    if typ == "bool":
        value = "true" if value else "false"
    return '%s<%s type="%s">%s</%s>\n' % (ind, name, typ, x(value), name)


def criterion(c):
    out = "        <criterion>\n"
    for k in ("id", "label", "kind", "phase", "metric", "unit", "target-from"):
        if k in c:
            out += prop(k, c[k], "string", "            ")
    for k in ("target", "low", "high", "pass-fraction", "min", "max", "weight"):
        if k in c and c[k] is not None:
            out += prop(k, float(c[k]), "double", "            ")
    if "graded" in c:
        out += prop("graded", bool(c["graded"]), "bool", "            ")
    out += prop("source", c["source"], "string", "            ")
    return out + "        </criterion>\n"


def speed_band(cid, label, own_label, phase, sp, note, window):
    """Band criterion for a published speed (fixed target) or, with none published, the pilot's own steady speed."""
    if sp:
        return {"id": cid, "label": label % sp["kias"], "kind": "band", "phase": phase, "metric": "ias-kt",
                "unit": "kt", "target": sp["kias"], "low": sp.get("low", -5), "high": sp.get("high", 10),
                "pass-fraction": 0.9, "source": sp["source"] + ". Window: " + window + "."}
    return {"id": cid, "label": own_label,
            "kind": "band", "phase": phase, "metric": "ias-kt", "unit": "kt", "target-from": "median",
            "low": -10, "high": 10, "pass-fraction": 0.9,
            "source": note + " FAA-S-ACS-6C asks for the appropriate airspeed +/-10 kt; the target is your own median speed in the window: " + window + "."}


def lesson_xml(spec, data):
    key, title = spec["key"], spec["title"]
    tpa = spec.get("tpa_agl_ft", 1000)
    fin = spec.get("final") or {}
    window_low = fin.get("window_low_ft", 50)
    lim = limit_fpm(spec)
    vy, final = spec.get("vy"), spec.get("final")
    gear = spec.get("gear", {})
    tailwheel = gear.get("type") == "tailwheel"
    brief = "Take off, fly one left-hand pattern at %s ft AGL and make a full-stop landing on the same runway. " % format(tpa, ",")
    brief += ("Vy %d KIAS in the climb, " % vy["kias"]) if vy else "Hold a steady best-rate climb speed, "
    brief += ("%d KIAS on final, " % final["kias"]) if final else "a steady speed on final, "
    brief += "touch down on or up to 400 ft past the aiming point markers"
    brief += (", below the gear's %d ft/min design sink rate." % lim) if lim else "."
    crit = []
    c = speed_band("climb-vy", "Climb at Vy %d KIAS", "Steady best-rate climb speed", "climb", vy, spec.get("vy_note", ""),
                   "200 ft AGL to 300 ft below pattern altitude")
    if vy:
        c["source"] += " FAA-S-ACS-6C PA.IV.A.S13: maintain Vy +10/-5 kt."
    c["weight"] = 15
    crit.append(c)
    crit.append({"id": "crosswind-turn-altitude", "label": "Crosswind turn within 300 ft of pattern altitude", "kind": "event",
                 "metric": "crosswind-turn-below-tpa-ft", "unit": "ft", "min": -300, "weight": 10,
                 "source": "AIM 4-3-3: the departure climb continues to at least 1/2 mile beyond the departure end and within 300 ft of pattern altitude."})
    crit.append({"id": "crosswind-turn-distance", "label": "Crosswind turn 1/2 mile past the runway", "kind": "event",
                 "metric": "crosswind-turn-past-end-ft", "unit": "ft", "min": 2640, "weight": 5,
                 "source": "AIM 4-3-3 (same paragraph): at least 1/2 mile (2,640 ft) beyond the departure end of the runway."})
    crit.append({"id": "downwind-altitude", "label": "Pattern altitude on downwind", "kind": "band", "phase": "downwind",
                 "metric": "alt-above-field-ft", "unit": "ft", "target-from": "tpa", "low": -100, "high": 100,
                 "pass-fraction": 0.9, "weight": 25,
                 "source": "FAA-S-ACS-6C PA.III.B.S5: maintain traffic pattern altitude +/-100 ft. Pattern altitude: "
                           + spec.get("tpa_source", "AIM 4-3-3, 1,000 ft AGL for propeller aircraft") + "."})
    crit.append({"id": "downwind-airspeed", "label": "Steady airspeed on downwind", "kind": "band", "phase": "downwind",
                 "metric": "ias-kt", "unit": "kt", "target-from": "median", "low": -10, "high": 10, "pass-fraction": 0.9,
                 "weight": 10, "source": "FAA-S-ACS-6C PA.III.B.S5: maintain the appropriate airspeed +/-10 kt. The target is your own median downwind speed."})
    c = speed_band("final-airspeed", "%d KIAS on final", "Steady approach speed on final", "final", final, spec.get("final_note", ""),
                   "500 ft to %d ft above the runway" % window_low)
    if final:
        c["source"] += " FAA-S-ACS-6C, normal approach and landing: the recommended approach speed +10/-5 kt."
    c["weight"] = 15
    crit.append(c)
    crit.append({"id": "final-path", "label": "On a 3-degree path to the aim point", "kind": "band", "phase": "final",
                 "metric": "path-dev-deg", "unit": "deg", "target": 0, "low": -0.5, "high": 0.5, "pass-fraction": 0.9,
                 "graded": False, "source": "Coaching, not graded: the ACS asks for a stabilized approach but gives no path tolerance. KEZM runways 2 and 20 have 3.00-deg PAPIs."})
    crit.append({"id": "touchdown-point", "label": "Touchdown on or past the aim point, within 400 ft", "kind": "event",
                 "metric": "touchdown-past-aim-ft", "unit": "ft", "min": 0, "max": 400, "weight": 15,
                 "source": "FAA-S-ACS-6C, normal approach and landing: touch down within 400 ft beyond or on the specified point."})
    if gear.get("type") == "tricycle" and gear.get("nose") is not None:
        crit.append({"id": "mains-first", "label": "Main wheels first", "kind": "event", "metric": "nose-wheel-first",
                     "unit": "", "max": 0, "weight": 5,
                     "source": "FAA-S-ACS-6C: touch down at a proper pitch attitude; in a tricycle-gear airplane the nose wheel touches last."})
    if lim:
        crit.append({"id": "landing-rate", "label": "Sink rate at touchdown under %d ft/min (gear design limit)" % lim,
                     "kind": "event", "metric": "touchdown-sink-fpm", "unit": "ft/min", "max": lim, "weight": 10,
                     "source": limit_source(spec, data) + " Sink rate from the FDLAS landing monitor when it is loaded."})
        crit.append({"id": "landing-rate-share", "label": "Sink rate as a share of the gear design limit", "kind": "report",
                     "metric": "touchdown-sink-pct-of-limit", "unit": "%", "source": "Shown only: touchdown sink rate / the design limit above."})
    crit.append({"id": "touchdown-drift", "label": "No side drift at touchdown", "kind": "event", "metric": "touchdown-drift-deg",
                 "unit": "deg", "max": 3, "weight": 0, "graded": False,
                 "source": "FAA-S-ACS-6C: no side drift. The ACS gives no number; shown, not graded."})
    crit.append({"id": "touchdown-centerline", "label": "Distance from the centerline at touchdown", "kind": "report",
                 "metric": "touchdown-centerline-ft", "unit": "ft", "source": "FAA-S-ACS-6C: over the runway centerline. Shown, not graded (no number in the ACS)."})
    if tailwheel:
        crit.append({"id": "tail-first", "label": "Tail wheel touched first", "kind": "report", "metric": "tail-wheel-first",
                     "unit": "", "source": "Shown only: three-point and wheel landings are both normal in a tailwheel airplane."})
    crit.append({"id": "bounces", "label": "Bounces", "kind": "report", "metric": "bounces", "unit": "",
                 "source": "Shown only. From the FDLAS landing monitor when it is loaded."})
    crit.append({"id": "peak-g", "label": "Peak normal g at touchdown", "kind": "report", "metric": "touchdown-peak-g",
                 "unit": "g", "source": "Shown only, from the FDLAS landing monitor when it is loaded."})

    out = '<?xml version="1.0" encoding="UTF-8"?>\n'
    out += ("<!-- mga-lessons: traffic pattern in the %s, written by launcher/fleet-specs/make_fleet_files.py\n"
            "     from fleet-specs.json. Do not edit by hand: change the table and run the script.\n"
            "     Every number says where it comes from. GPL-2.0-or-later. -->\n" % x(title))
    out += "<PropertyList>\n"
    out += prop("id", key + "-pattern", "string")
    out += prop("version", 1, "int")
    out += prop("title", title + ": traffic pattern", "string")
    out += prop("type", "pattern", "string")
    out += prop("brief", brief, "string")
    out += prop("airport", "KEZM", "string")
    for m in spec["match"]:
        out += prop("aircraft-match", m, "string")
    out += "    <pattern>\n"
    out += prop("direction", "left", "string", "        ")
    out += prop("tpa-agl-ft", float(tpa), "double", "        ")
    out += prop("aim-point-ft", 1000.0, "double", "        ")
    out += prop("glidepath-deg", 3.0, "double", "        ")
    if window_low != 50:
        out += prop("final-window-low-ft", float(window_low), "double", "        ")
    out += "    </pattern>\n"
    if gear.get("type") in ("tricycle", "tailwheel") and gear.get("mains"):
        out += "    <gear>\n" + prop("type", gear["type"], "string", "        ")
        if gear.get("nose") is not None:
            out += prop("nose", gear["nose"], "int", "        ")
        if gear.get("tail") is not None:
            out += prop("tail", gear["tail"], "int", "        ")
        for m in gear["mains"]:
            out += prop("main", m, "int", "        ")
        out += "    </gear>\n"
    elif gear.get("type") == "tailwheel":
        out += "    <gear>\n" + prop("type", "tailwheel", "string", "        ") + "    </gear>\n"
    out += "    <spec>\n" + prop("aircraft", title, "string", "        ")
    if lim:
        out += prop("limit-sink-fpm", float(lim), "double", "        ")
    out += "    </spec>\n"
    out += "    <criteria>\n" + "".join(criterion(c) for c in crit) + "    </criteria>\n"
    return out + "</PropertyList>\n"


def fdlas_xml(spec, data):
    gear = spec.get("gear", {})
    lim = limit_fpm(spec)
    out = '<?xml version="1.0" encoding="UTF-8"?>\n'
    out += ("<!-- FDLAS aircraft profile: %s. Written by launcher/fleet-specs/make_fleet_files.py from\n"
            "     fleet-specs.json; do not edit by hand. The detection settings only decide where an event starts\n"
            "     and ends. The reference limit is the type's landing-gear design sink rate (14 CFR 23.473(d)\n"
            "     or 27.725), shown beside your landing. GPL-2.0-or-later. -->\n" % x(spec["title"]))
    out += "<PropertyList>\n" + prop("name", spec["title"], "string")
    for m in spec["match"]:
        out += prop("match", m, "string")
    roles = []
    if gear.get("type") == "tricycle" and gear.get("nose") is not None and gear.get("mains"):
        roles = [(gear["nose"], "nose")] + [(m, "main") for m in gear["mains"]]
    elif gear.get("type") == "tailwheel" and gear.get("mains"):
        roles = [(m, "main") for m in gear["mains"]] + ([(gear["tail"], "tail")] if gear.get("tail") is not None else [])
    else:
        roles = [(0, "main"), (1, "main"), (2, "main")]     # not checked in the model: every wheel counts as a main
    for idx, role in sorted(roles):
        out += "    <gear>%s%s%s</gear>\n" % (prop("index", idx, "int", "").rstrip("\n"), prop("role", role, "string", "").rstrip("\n"),
                                              prop("column", "wow_%d" % idx, "string", "").rstrip("\n"))
    out += "    <detect>\n"
    for k, v in (("min-airborne-s", 5.0), ("bounce-window-s", 6.0), ("roll-start-gs-kt", 3.0), ("takeoff-throttle", 0.6),
                 ("rollout-end-gs-kt", 10.0), ("taxi-min-gs-kt", 2.0), ("taxi-max-gs-kt", 30.0),
                 ("oscillation-q-dps", 3.0), ("oscillation-p-dps", 5.0)):
        out += prop(k, v, "double", "        ")
    out += "    </detect>\n    <reference>\n"
    if lim:
        out += prop("limit-sink-fpm", float(lim), "double", "        ")
        out += prop("limit-sink-source", limit_source(spec, data), "string", "        ")
    out += "    </reference>\n</PropertyList>\n"
    return out


def efb_xml(data):
    out = '<?xml version="1.0" encoding="UTF-8"?>\n'
    out += ("<!-- Flight bag calculator data, written by launcher/fleet-specs/make_fleet_files.py from\n"
            "     fleet-specs.json (checked %s). Do not edit by hand. GPL-2.0-or-later. -->\n<PropertyList>\n" % data["checked"])
    for i, s in enumerate(data["aircraft"]):
        out += "    <aircraft>\n" + prop("key", s["key"], "string", "        ") + prop("title", s["title"], "string", "        ")
        for m in s["match"]:
            out += prop("match", m, "string", "        ")
        out += prop("kind", s["kind"], "string", "        ")
        for k in ("mtow_lb", "wing_area_sqft"):
            if s.get(k):
                out += prop(k.replace("_", "-"), float(s[k]), "double", "        ")
        if s.get("mtow_source"):
            out += prop("mtow-source", s["mtow_source"], "string", "        ")
        for k in ("vy", "vx", "vmc", "final"):
            if s.get(k):
                out += prop(k + "-kias", float(s[k]["kias"]), "double", "        ")
        lim = limit_fpm(s)
        if lim:
            out += prop("limit-sink-fpm", float(lim), "double", "        ")
        cr = s.get("cruise")
        if cr and cr.get("ktas"):
            out += prop("cruise-ktas", float(cr["ktas"]), "double", "        ")
            if cr.get("gph"):
                out += prop("cruise-gph", float(cr["gph"]), "double", "        ")
            out += prop("cruise-power", cr.get("power", ""), "string", "        ")
            out += prop("cruise-source", cr["source"], "string", "        ")
        out += "    </aircraft>\n"
    return out + "</PropertyList>\n"


def outputs():
    data = json.load(open(SPECS))
    files = {}
    for s in data["aircraft"]:
        files[os.path.join(ADDONS, "mga-fdlas", "config", "aircraft", "fleet-%s.xml" % s["key"])] = fdlas_xml(s, data)
        if s["kind"] == "airplane" and s.get("lesson") != "warrior-pattern":
            files[os.path.join(ADDONS, "mga-lessons", "lessons", "fleet", "%s-pattern.xml" % s["key"])] = lesson_xml(s, data)
    files[os.path.join(ADDONS, "mga-efb", "data", "fleet-specs.xml")] = efb_xml(data)
    return data, files


def main():
    check = "--check" in sys.argv
    data, files = outputs()
    bad = 0
    for path, text in sorted(files.items()):
        old = open(path).read() if os.path.exists(path) else None
        if old == text:
            continue
        if check:
            print("out of date: " + os.path.relpath(path, HERE))
            bad += 1
        else:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            open(path, "w").write(text)
            print("wrote " + os.path.relpath(path, HERE))
    if not check:
        print("%d planes; landing-rate limits (ft/min): %s" % (len(data["aircraft"]), ", ".join(
            "%s %s" % (s["key"], limit_fpm(s)) for s in data["aircraft"])))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
