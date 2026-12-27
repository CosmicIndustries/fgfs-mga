"""Hangar Studio logic (no Qt): pick a plane, paint it, compare it with another real build, and see the numbers
before you fly.

Real parts and real numbers only. A "build" is a configuration that exists: a type in fgfs-mga's fleet
(launcher/fleet-specs/fleet-specs.json, where every published number carries its source) flown with an
aircraft package that is installed. The engine and propeller lines are read from that package's own flight
model, and say so: they are what FlightGear will fly, not a brochure. Paint is the package's own liveries.
Nothing here invents an upgrade; a part that isn't in a published configuration or an installed flight model
is not offered.
"""
from __future__ import annotations

import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

from . import store
from ..cockpit_3d import _set_file_chain, _child, _text, resolve_fg_path

FLEET_WORD_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,31}$")
LIVERY_RE = re.compile(r"^[A-Za-z0-9 _.\-]{1,64}$")


def fleet_specs(root: Path | None = None) -> list[dict]:
    root = root or store.repo_root()
    p = (root / "launcher" / "fleet-specs" / "fleet-specs.json") if root else None
    if not p or not p.is_file():
        return []
    try:
        return json.loads(p.read_text(encoding="utf-8")).get("aircraft", [])
    except ValueError:
        return []


def fleet_map(root: Path | None = None) -> dict:
    """fgfs-mga's own word -> (folder, aircraft id) table (fleet_map() in launcher/src/fgfs-mga), read, not run."""
    root = root or store.repo_root()
    p = (root / "launcher" / "src" / "fgfs-mga") if root else None
    out = {}
    if not p or not p.is_file():
        return out
    text = p.read_text(errors="replace")
    a = text.find("fleet_map() {")
    b = text.find("esac", a)
    for m in re.finditer(r"^\s*([a-z0-9|-]+)\)\s+echo \"([A-Za-z0-9_.-]+) ([A-Za-z0-9_.-]+)\"", text[a:b], re.M):
        for w in m.group(1).split("|"):
            out[w] = (m.group(2), m.group(3))
    return out


def find_set_file(ids, aircraft_roots, folder=None) -> Path | None:
    """The installed -set.xml for any of a type's ids (case-insensitive), or None."""
    want = {i.lower() + "-set.xml" for i in ids}
    if folder:                          # fgfs-mga's own folder for this word first
        for root in aircraft_roots:
            d = Path(root).expanduser() / folder
            for i in ids:
                f = d / (i + "-set.xml")
                if f.is_file():
                    return f
    for root in aircraft_roots:
        r = Path(root).expanduser()
        if not r.is_dir():
            continue
        for d in sorted(r.iterdir()):
            if not d.is_dir():
                continue
            try:
                for f in d.glob("*-set.xml"):
                    if f.name.lower() in want:
                        return f
            except OSError:
                continue
    return None


def _sim_text(chain, path):
    """First value of sim/<path> along the -set.xml include chain."""
    for _, root in chain:
        sim = _child(root, "sim")
        sim = sim if sim is not None else root
        node = sim
        for part in path.split("/"):
            node = _child(node, part) if node is not None else None
        if node is not None and (node.text or "").strip():
            return node.text.strip()
    return ""


def _float(v):
    try:
        return float(v)
    except (TypeError, ValueError):
        return None


def flight_model(set_file: Path, aircraft_dir: Path) -> dict:
    """Engine and propeller lines from the package's own flight model: {fdm, engines [{name, hp}], props
    [{diameter_in, blades, kind}], empty_lb, wing_sqft, source}. Only what the files say."""
    chain = _set_file_chain(set_file)
    fdm = _sim_text(chain, "flight-model").lower()
    aero = _sim_text(chain, "aero")
    out = {"fdm": fdm or "?", "engines": [], "props": [], "empty_lb": None, "wing_sqft": None, "source": ""}
    if not aero:
        return out
    if fdm == "jsb":
        f = aircraft_dir / (aero + ".xml")
        if not f.is_file():
            f = aircraft_dir / aero / (aero + ".xml")
        if not f.is_file():
            return out
        out["source"] = f.name
        try:
            root = ET.parse(f).getroot()
        except ET.ParseError:
            return out
        wa = root.find("metrics/wingarea")
        out["wing_sqft"] = _float(wa.text) if wa is not None else None
        ew = root.find("mass_balance/emptywt")
        if ew is not None:
            v = _float(ew.text)
            out["empty_lb"] = round(v * 2.20462) if v and ew.get("unit", "LBS").upper().startswith("K") else v
        for eng in root.findall("propulsion/engine"):
            ef = (eng.get("file") or "").strip()
            for base in (f.parent / "Engines", aircraft_dir / "Engines"):
                p = base / (ef + ".xml")
                if p.is_file():
                    try:
                        e = ET.parse(p).getroot()
                    except ET.ParseError:
                        break
                    hp = _float(e.findtext("maxhp"))
                    kind = e.tag.replace("_engine", "").replace("_", " ")
                    out["engines"].append({"name": e.get("name") or ef, "hp": hp, "kind": kind})
                    break
            th = eng.find("thruster")
            tf = (th.get("file") if th is not None else "") or ""
            for base in (f.parent / "Engines", aircraft_dir / "Engines"):
                p = base / (tf + ".xml")
                if tf and p.is_file():
                    try:
                        t = ET.parse(p).getroot()
                    except ET.ParseError:
                        break
                    if t.tag == "propeller":
                        d = t.find("diameter")
                        dia = _float(d.text) if d is not None else None
                        if dia is not None and d.get("unit", "IN").upper() in ("FT",):
                            dia *= 12
                        minp, maxp = _float(t.findtext("minpitch")), _float(t.findtext("maxpitch"))
                        out["props"].append({"name": t.get("name") or tf, "diameter_in": round(dia, 1) if dia else None,
                                             "blades": int(_float(t.findtext("numblades")) or 0) or None,
                                             "kind": "constant speed" if (minp is not None and maxp is not None and maxp > minp)
                                             else "fixed pitch"})
                    break
    elif fdm == "yasim":
        f = aircraft_dir / (aero + ".xml")
        if not f.is_file():
            return out
        out["source"] = f.name
        try:
            root = ET.parse(f).getroot()
        except ET.ParseError:
            return out
        w = root.find("wing")
        for pr in root.iter("propeller"):
            out["engines"].append({"name": "YASim propeller engine", "hp": _float(pr.get("eng-power")), "kind": "piston"})
            r = _float(pr.get("radius"))
            out["props"].append({"name": "", "diameter_in": round(r * 2 / 0.0254, 1) if r else None, "blades": None,
                                 "kind": "constant speed" if pr.find("control-input[@control='ADVANCE']") is not None
                                 else "fixed pitch"})
        if root.get("mass"):
            out["empty_lb"] = _float(root.get("mass"))
        if w is not None and w.get("length") and w.get("chord"):
            out["wing_sqft"] = None        # YASim's wing is defined by geometry; area not read here
    return out


def liveries(aircraft_dir: Path) -> list[dict]:
    """[{name, file}] from the package's Models/Liveries/*.xml (FlightGear's own livery files)."""
    out = []
    d = aircraft_dir / "Models" / "Liveries"
    if not d.is_dir():
        return out
    for f in sorted(d.glob("*.xml")):
        try:
            root = ET.parse(f).getroot()
        except ET.ParseError:
            continue
        name = ""
        for node in root.iter("name"):
            if (node.text or "").strip():
                name = node.text.strip()
                break
        out.append({"name": name or f.stem, "file": f.stem})
    return out


def book(spec: dict) -> dict:
    """The published numbers of a fleet type, each with its source."""
    def v(k, sub=None):
        x = spec.get(k)
        if isinstance(x, dict) and sub:
            return x.get(sub), x.get("source", "")
        return x, spec.get(k + "_source", "")
    cruise = spec.get("cruise") or {}
    return {"mtow_lb": (spec.get("mtow_lb"), spec.get("mtow_source", "")),
            "wing_sqft": (spec.get("wing_area_sqft"), spec.get("wing_source", "")),
            "vy": v("vy", "kias"), "vx": v("vx", "kias"),
            "cruise_ktas": (cruise.get("ktas"), cruise.get("source", "")), "cruise_gph": (cruise.get("gph"), cruise.get("source", "")),
            "cruise_power": cruise.get("power")}


def build_sheet(spec: dict, aircraft_roots) -> dict:
    """Everything the Hangar shows for one fleet type."""
    word = (spec.get("fleet") or [spec.get("key", "")])[0]
    fm = fleet_map().get(word)
    ids = ([fm[1]] if fm else []) + list(spec.get("match") or [])
    setf = find_set_file(ids, aircraft_roots, fm[0] if fm else None)
    sheet = {"key": spec.get("key"), "title": spec.get("title"), "word": word if FLEET_WORD_RE.fullmatch(word or "") else "",
             "kind": spec.get("kind"), "engines": spec.get("engines"), "installed": bool(setf),
             "set_file": str(setf) if setf else "", "book": book(spec), "fdm": {}, "liveries": []}
    if setf:
        sheet["fdm"] = flight_model(setf, setf.parent)
        sheet["liveries"] = liveries(setf.parent)
    b = sheet["book"]
    mtow, wing = b["mtow_lb"][0], b["wing_sqft"][0]
    hp = sum(e["hp"] or 0 for e in sheet["fdm"].get("engines", [])) or None
    sheet["wing_loading"] = round(mtow / wing, 1) if mtow and wing else None
    sheet["power_loading"] = round(mtow / hp, 1) if mtow and hp else None
    sheet["hp"] = hp
    return sheet


def compare(a: dict, b: dict) -> list[dict]:
    """Rows of (label, a, b, delta, source) for two build sheets; a delta only where both numbers exist."""
    rows = []
    def add(label, va, vb, unit, src_a="", src_b="", better="higher"):
        d = (vb - va) if (va is not None and vb is not None) else None
        rows.append({"label": label, "a": va, "b": vb, "unit": unit, "delta": None if d is None else round(d, 1),
                     "better": better, "source_a": src_a, "source_b": src_b})
    ba, bb = a["book"], b["book"]
    add("Engine power (flight model)", a["hp"], b["hp"], "hp", a["fdm"].get("source", ""), b["fdm"].get("source", ""))
    add("Max takeoff weight", ba["mtow_lb"][0], bb["mtow_lb"][0], "lb", ba["mtow_lb"][1], bb["mtow_lb"][1])
    add("Vy, best rate of climb", ba["vy"][0], bb["vy"][0], "KIAS", ba["vy"][1], bb["vy"][1], better="none")
    add("Vx, best angle of climb", ba["vx"][0], bb["vx"][0], "KIAS", ba["vx"][1], bb["vx"][1], better="none")
    add("Cruise true airspeed", ba["cruise_ktas"][0], bb["cruise_ktas"][0], "kt", ba["cruise_ktas"][1], bb["cruise_ktas"][1])
    add("Cruise fuel flow", ba["cruise_gph"][0], bb["cruise_gph"][0], "gph", ba["cruise_gph"][1], bb["cruise_gph"][1], better="lower")
    add("Power loading at max weight", a["power_loading"], b["power_loading"], "lb/hp", better="lower")
    add("Wing loading at max weight", a["wing_loading"], b["wing_loading"], "lb/sq ft", better="none")
    return rows


def fly_args(sheet: dict, livery: str) -> list[str]:
    """fgfs-mga words to fly a build: the fleet word and, if picked, one of the package's own liveries."""
    if not sheet.get("word"):
        raise ValueError("this type has no fgfs-mga word")
    args = [sheet["word"]]
    if livery:
        names = {l["file"] for l in sheet.get("liveries", [])}
        if livery not in names or not LIVERY_RE.fullmatch(livery):
            raise ValueError("that livery is not one of this package's")
        args.append("--livery=" + livery)
    return args
