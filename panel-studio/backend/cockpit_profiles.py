"""Cockpit installation profiles for every aircraft variant, and display-style checks (Panel Studio 0.6.0).

A profile says, for one -set.xml: which flight model, how many engines of what kind, which display suite the
cockpit runs today (FG1000 PFD/MFD through glass.nas, the Cosmic next-gen Canvas suite, or analog gauges), and
which engine properties each engine's indications must read. check_style() tells whether a display style from
data/display_styles.json fits the aircraft, and why not when it does not (for example an AXIS-style panel asked
to show an onboard weather radar, which AXIS does not support). Read-only: nothing here writes aircraft files.
"""
from __future__ import annotations

import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

from .cockpit_3d import _set_file_chain, resolve_fg_path

STYLES_FILE = Path(__file__).resolve().parent.parent / "data" / "display_styles.json"
ENGINE_KIND_TAGS = {"piston_engine": "piston", "turbine_engine": "turbine", "turboprop_engine": "turboprop",
                    "electric_engine": "electric", "rocket_engine": "rocket"}


def load_styles(path: Path = STYLES_FILE) -> dict:
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    return {style["id"]: style for style in data["styles"]}


def _find(root, path):
    node = root.find(path)
    return None if node is None else (node.text or "").strip()


def _chain_value(chain, path):
    for _file, root in chain:
        value = _find(root, path)
        if value:
            return value
    return None


def _chain_flag(chain, path):
    value = _chain_value(chain, path)
    return None if value is None else value.lower() in {"true", "1", "yes"}


def _jsbsim_engines(fdm_file: Path, aircraft_dir: Path):
    kinds = []
    try:
        root = ET.parse(fdm_file).getroot()
    except (OSError, ET.ParseError):
        return kinds
    for engine in root.iter("engine"):
        name = engine.attrib.get("file", "")
        kind = "unknown"
        for folder in (fdm_file.parent / "Engines", aircraft_dir / "Engines"):
            candidate = folder / f"{name}.xml"
            if candidate.is_file():
                try:
                    kind = ENGINE_KIND_TAGS.get(ET.parse(candidate).getroot().tag, "unknown")
                except (OSError, ET.ParseError):
                    pass
                break
        kinds.append(kind)
    return kinds


def _yasim_engines(fdm_file: Path):
    kinds = []
    try:
        root = ET.parse(fdm_file).getroot()
    except (OSError, ET.ParseError):
        return kinds, False
    for prop in root.iter("propeller"):
        if prop.find("piston-engine") is not None:
            kinds.append("piston")
        elif prop.find("turbine-engine") is not None:
            kinds.append("turboprop")
        else:
            kinds.append("unknown")
    kinds += ["turbine"] * len(list(root.iter("jet")))
    helicopter = root.find("rotor") is not None or any(True for _ in root.iter("rotor"))
    return kinds, helicopter


def _role(kinds, helicopter, fdm="jsb"):
    if fdm not in {"jsb", "yasim"}:
        return "special"  # ufo, null, external flight models: no engines to show
    if helicopter:
        return "helicopter"
    if not kinds:
        return "glider"
    if all(k == "electric" for k in kinds):
        return "electric"
    if all(k == "piston" for k in kinds):
        return "piston-single" if len(kinds) == 1 else "piston-twin"
    if all(k == "turboprop" for k in kinds):
        return "turboprop"
    if all(k in {"turbine", "rocket"} for k in kinds):
        return "jet"
    return "mixed"


def _display_suite(chain, aircraft_dir: Path):
    nasal_files = []
    for _file, root in chain:
        for node in root.findall("./nasal/*/file"):
            nasal_files.append((node.text or "").strip())
    names = " ".join(nasal_files).lower()
    if "cosmic-g500/glass.nas" in names:
        if _chain_value(chain, "./cosmic/glass/eis") == "twin":
            return "fg1000-pfd-mfd-twin-eis"
        return "fg1000-pfd-mfd" if _chain_flag(chain, "./cosmic/glass/mfd") else "fg1000-pfd-only"
    if "cockpit-displays.nas" in names or (aircraft_dir / "Nasal" / "cockpit-displays.nas").is_file():
        return "cosmic-canvas"
    if "fg1000" in names:
        return "fg1000"
    return "analog"


def build_profile(set_file: str | Path, fg_root: str | None = None) -> dict:
    set_file = Path(set_file).resolve()
    aircraft_dir = set_file.parent
    chain = _set_file_chain(set_file)
    warnings = []
    fdm = (_chain_value(chain, "./sim/flight-model") or "").lower()
    aero = _chain_value(chain, "./sim/aero") or ""
    kinds, helicopter = [], False
    if aero:
        fdm_file = aircraft_dir / f"{aero}.xml"
        if not fdm_file.is_file() and fdm == "yasim":
            fdm_file = Path(resolve_fg_path(aero + ".xml", set_file, aircraft_dir, fg_root) or fdm_file)
        if fdm == "jsb":
            kinds = _jsbsim_engines(fdm_file, aircraft_dir)
        elif fdm == "yasim":
            kinds, helicopter = _yasim_engines(fdm_file)
        if not fdm_file.is_file():
            warnings.append(f"flight model file not found: {fdm_file.name}")
    else:
        warnings.append("no <sim><aero> in the set file chain")
    # Some packages (the stock c172p) define two alternative engines in one flight model and pick one with
    # /controls/engines/active-engine; that is one engine in the cockpit, not a twin.
    active = _chain_value(chain, "./controls/engines/active-engine")
    if active is not None and len(kinds) > 1 and active.isdigit() and int(active) < len(kinds):
        warnings.append(f"flight model defines {len(kinds)} engines; active-engine {active} is the one flown")
        index = int(active)
        kinds = [kinds[index]]
        engine_indices = [index]
    else:
        engine_indices = list(range(len(kinds)))
    suite = _display_suite(chain, aircraft_dir)
    engines = [{"index": i, "kind": k,
                "properties": {name: f"/engines/engine[{i}]/{prop}" for name, prop in (
                    ("rpm", "rpm"), ("manifold", "mp-osi"), ("fuel_flow", "fuel-flow-gph"),
                    ("oil_pressure", "oil-pressure-psi"), ("oil_temperature", "oil-temperature-degf"),
                    ("cht", "cht-degf"), ("egt", "egt-degf"), ("n1", "n1"), ("n2", "n2"), ("itt", "itt-degf"))}}
               for i, k in zip(engine_indices, kinds)]
    description = _chain_value(chain, "./sim/description") or set_file.stem
    return {
        "id": set_file.name[:-len("-set.xml")],
        "setFile": str(set_file),
        "aircraftDir": str(aircraft_dir),
        "name": description,
        "flightModel": fdm or "unknown",
        "engineCount": len(kinds),
        "engineKinds": kinds,
        "role": _role(kinds, helicopter, fdm),
        "displaySuite": suite,
        "engines": engines,
        "warnings": warnings,
    }


def check_style(profile: dict, style: dict, want_radar: bool = False) -> dict:
    """Does this display style fit this aircraft? Returns {fits, reasons}; reasons say what does not fit."""
    reasons = []
    if profile["role"] not in style["roles"]:
        reasons.append(f"{style['name']} is not made for {profile['role']} aircraft (it covers: {', '.join(style['roles'])})")
    lo, hi = style["engines"]["min"], style["engines"]["max"]
    if not lo <= profile["engineCount"] <= hi:
        reasons.append(f"{style['name']} covers {lo}-{hi} engines; this aircraft has {profile['engineCount']}")
    if want_radar and style["onboard_radar"].startswith("not supported"):
        reasons.append(f"{style['name']}: onboard weather radar {style['onboard_radar']}")
    if style["id"] == "g1000-nxi-style" and profile["engineCount"] == 2:
        if profile["displaySuite"] not in {"fg1000-pfd-mfd-twin-eis"}:
            reasons.append("a twin needs the two-engine strip (set /cosmic/glass/eis to twin); the stock FG1000 strip shows one engine")
    return {"style": style["id"], "fits": not reasons, "reasons": reasons}


def profiles_for_aircraft(aircraft_dir: str | Path, fg_root: str | None = None) -> list[dict]:
    folder = Path(aircraft_dir)
    return [build_profile(p, fg_root) for p in sorted(folder.glob("*-set.xml"), key=lambda p: p.name.lower())]


def suggested_styles(profile: dict, styles: dict, want_radar: bool = False) -> list[str]:
    return [sid for sid, style in styles.items() if check_style(profile, style, want_radar)["fits"]]



def display_profile_layout(style: dict, panel_width: int = 1120, panel_height: int = 720) -> list[dict]:
    """Return editable PSIR placeholder rectangles for a sourced OEM display profile.

    The output represents display roles only. It is not a renderer, approved panel
    geometry, OEM software or evidence that the selected system is installed.
    Profiles with no published fixed display arrangement intentionally return no
    placeholders instead of inventing a screen count.
    """
    displays = list(style.get("displays") or [])
    if not displays:
        return []
    count = len(displays)
    columns = 1 if count == 1 else (3 if count == 3 else 2)
    rows = (count + columns - 1) // columns
    margin, gap = 28.0, 22.0
    usable_width = max(160.0, float(panel_width) - 2 * margin - gap * (columns - 1))
    usable_height = max(140.0, float(panel_height) - 2 * margin - gap * (rows - 1))
    cell_width = usable_width / columns
    cell_height = usable_height / rows
    result = []
    for index, display in enumerate(displays):
        aspect = str(display.get("aspect", "wide")).lower()
        if aspect in {"portrait"}:
            ratio = 0.72
        elif aspect in {"square"}:
            ratio = 1.0
        elif aspect in {"4:3", "4/3"}:
            ratio = 4.0 / 3.0
        else:
            ratio = 1.55
        width = min(cell_width, cell_height * ratio)
        height = min(cell_height, width / ratio)
        column, row = index % columns, index // columns
        x = margin + column * (cell_width + gap) + (cell_width - width) / 2
        y = margin + row * (cell_height + gap) + (cell_height - height) / 2
        role = str(display.get("role", f"Display {index + 1}"))
        size_in = display.get("size_in")
        size_options = display.get("size_options_in", [])
        size_note = display.get("size_note", "")
        if size_in is not None:
            size_label = f"{size_in:g} in"
        elif size_options:
            size_label = " / ".join(f"{value:g} in" for value in size_options)
        elif size_note:
            size_label = str(size_note)
        else:
            size_label = "size / fit varies by installation"
        optional = bool(display.get("optional", False))
        result.append({
            "role": role,
            "name": role + (" · Optional" if optional else ""),
            "x": round(x, 1),
            "y": round(y, 1),
            "width": round(width, 1),
            "height": round(height, 1),
            "aspect": aspect,
            "size_label": size_label,
            "optional": optional,
            "physical_format_in": display.get("physical_format_in"),
            "active_area_in": display.get("active_area_in"),
            "implementation_status": style.get("implementation_status", "layout-profile-only"),
        })
    return result
