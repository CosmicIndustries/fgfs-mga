"""Demo Studio logic (no Qt): your own demos next to fgfs-mga's built-in ones.

A demo is a saved start: an aircraft, where it starts (an airport and runway or parking spot, or in the air
at a height and speed), the time of day, the wind and, if you like, a weather from the Weather Studio. It is
kept in ~/.config/fgfs-mga/studio/demos/NAME.json and runs with `fgfs-mga demo NAME`, from a terminal or the
studio's Fly button. Only the fields below are kept and each is checked, so a demo file can only ever give
fgfs-mga these FlightGear options.
"""
from __future__ import annotations

import re
from pathlib import Path

from . import store
from . import weather

BUILTIN = [
    {"name": "catapult", "title": "Catapult shot", "about": "On the Nimitz's catapult 1: launch bar, run-up on the "
     "holdback, shot, climb-out to 1,500 ft", "builtin": True},
    {"name": "trap", "title": "Carrier trap", "about": "1.5 nm behind the Nimitz: automatic carrier landing onto "
     "the wires (30% fuel)", "builtin": True},
    {"name": "walker", "title": "Pilot walk-around", "about": "At KEZM: the pilot climbs out in the Aquila jet "
     "helmet, orbit view", "builtin": True},
]
RESERVED = {"catapult", "cat", "launch", "trap", "landing", "recovery", "walker", "helmet", "list", "help", ""}
ICAO_RE = re.compile(r"^[A-Z0-9]{3,4}$")
RUNWAY_RE = re.compile(r"^(0?[1-9]|[1-2][0-9]|3[0-6])[LCR]?$")
PARK_RE = re.compile(r"^[A-Za-z0-9 _\-]{1,24}$")
WORD_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,31}$")
TIMES = ("dawn", "morning", "noon", "afternoon", "dusk", "evening", "midnight", "real")
VIEWS = ("cockpit", "helicopter", "chase", "tower", "fly-by")
VIEW_NUM = {"cockpit": 0, "helicopter": 1, "chase": 2, "tower": 3, "fly-by": 6}


def demos_dir() -> Path:
    return store.config_dir() / "demos"


def check(d: dict) -> dict:
    """Checked copy of a demo; raises ValueError with a plain reason."""
    if not isinstance(d, dict):
        raise ValueError("not a demo")
    name = str(d.get("name") or "").strip().lower()
    if not store.NAME_RE.fullmatch(name) or name in RESERVED:
        raise ValueError("name: 1-32 lower-case letters, digits or dashes, not a built-in demo's name")
    out = {"version": 1, "name": name, "title": str(d.get("title") or name)[:60].strip(),
           "notes": str(d.get("notes") or "")[:400]}
    ac = str(d.get("aircraft") or "").strip().lower()
    if not WORD_RE.fullmatch(ac):
        raise ValueError("aircraft: an fgfs-mga aircraft word, like warrior or archer")
    out["aircraft"] = ac
    apt = str(d.get("airport") or "KEZM").strip().upper()
    if not ICAO_RE.fullmatch(apt):
        raise ValueError("airport: an ICAO code, like KEZM")
    out["airport"] = apt
    start = d.get("start") or "runway"
    if start not in ("runway", "parking", "air"):
        raise ValueError("start: runway, parking or air")
    out["start"] = start
    if start == "runway":
        rw = str(d.get("runway") or "").strip().upper()
        if rw and not RUNWAY_RE.fullmatch(rw):
            raise ValueError("runway: like 02 or 20L")
        out["runway"] = rw
    if start == "parking":
        pk = str(d.get("parking") or "").strip()
        if not PARK_RE.fullmatch(pk):
            raise ValueError("parking: the parking spot's name as FlightGear lists it")
        out["parking"] = pk
    if start == "air":
        alt, kt, dist = int(d.get("altitude_ft", 3000)), int(d.get("airspeed_kt", 100)), float(d.get("offset_nm", 0))
        hdg = d.get("heading_deg")
        if not (200 <= alt <= 45000 and 40 <= kt <= 600 and 0 <= dist <= 30):
            raise ValueError("in the air: 200-45,000 ft, 40-600 kt, 0-30 nm out")
        out.update(altitude_ft=alt, airspeed_kt=kt, offset_nm=round(dist, 1))
        if hdg not in (None, ""):
            h = int(hdg)
            if not 0 <= h <= 360:
                raise ValueError("heading 0-360")
            out["heading_deg"] = h % 360
    tod = d.get("time") or "noon"
    if tod not in TIMES:
        raise ValueError("time of day: " + ", ".join(TIMES))
    out["time"] = tod
    view = d.get("view") or "cockpit"
    if view not in VIEWS:
        raise ValueError("view: " + ", ".join(VIEWS))
    out["view"] = view
    wx = d.get("weather") or "live"
    if wx == "live":
        out["weather"] = "live"
    else:
        raw = str(d.get("metar") or "")
        dm = weather.decode_metar(raw)
        if not dm["station"] or dm["unknown"] or not re.fullmatch(r"[A-Z0-9 /+\-]{10,200}", raw):
            raise ValueError("weather: live, or a METAR the Weather Studio built")
        out["weather"] = "metar"
        out["metar"] = raw
    return out


def save(d: dict) -> dict:
    c = check(d)
    store.write_json(demos_dir() / (c["name"] + ".json"), c)
    return c


def load(name: str) -> dict:
    if not store.NAME_RE.fullmatch(name or ""):
        raise ValueError("no such demo")
    data = store.read_json(demos_dir() / (name + ".json"), None)
    if data is None:
        raise ValueError("no demo called %r" % name)
    return check(data)


def delete(name: str) -> bool:
    if not store.NAME_RE.fullmatch(name or "") or name in RESERVED:
        return False
    p = demos_dir() / (name + ".json")
    if p.is_file():
        p.unlink()
        return True
    return False


def own_demos() -> list[dict]:
    out = []
    d = demos_dir()
    if d.is_dir():
        for f in sorted(d.glob("*.json")):
            try:
                out.append(load(f.stem))
            except ValueError as e:
                out.append({"name": f.stem, "title": f.stem, "broken": str(e)})
    return out


def demo_args(d: dict) -> list[str]:
    """fgfs-mga words for a checked demo: the aircraft word first, then FlightGear options."""
    d = check(d)
    args = [d["aircraft"], "--airport=" + d["airport"]]
    if d["start"] == "runway" and d.get("runway"):
        args.append("--runway=" + d["runway"])
    elif d["start"] == "parking":
        args.append("--parkpos=" + d["parking"])
    elif d["start"] == "air":
        args += ["--in-air", "--altitude=%d" % d["altitude_ft"], "--vc=%d" % d["airspeed_kt"]]
        if d.get("offset_nm"):
            args.append("--offset-distance=%g" % d["offset_nm"])
        if "heading_deg" in d:
            args.append("--heading=%d" % d["heading_deg"])
    if d["time"] != "real":
        args.append("--timeofday=" + d["time"])
    if d["weather"] == "metar":
        args += ["--disable-real-weather-fetch", "--metar=" + d["metar"]]
    if d["view"] != "cockpit":
        args.append("--prop:int:/sim/current-view/view-number=%d" % VIEW_NUM[d["view"]])
    args.append("--prop:string:/sim/cosmic/demo=" + d["name"])
    return args
