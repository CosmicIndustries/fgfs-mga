"""Offline trainers for the avionics fgfs-mga added in avionics round 2.

Three units, each drawn here from scratch with QPainter (no Garmin software,
artwork or fonts, and no navigation database):

* G1000 NXi PFD features: Map/HSI layout softkeys, HSI map, range, runway
  distance remaining and the COM station name, as in CosmicNXi.nas.
* GTN 750 / 650-style touch nav/com, as in the mga-gtn add-on.
* Ag swath guidance lightbar, as in the mga-lightbar add-on.

The states and the rules that change them live here as plain functions so the
bridge and the tests share them. Everything is training state only: nothing
here talks to FlightGear, a radio or a GPS.
"""
from __future__ import annotations

import base64
import copy
import math
import re

# ---------------------------------------------------------------------------
# Training data. Waypoint positions are a made-up local training set
# (bearing/distance from the airplane), not an aeronautical database.
# ---------------------------------------------------------------------------

TRAINING_WAYPOINTS = {
    # ident: (bearing deg true from own ship, distance nm, kind)
    "KEZM": (90.0, 3.0, "APT"),
    "KMCN": (318.0, 42.0, "APT"),
    "KSSI": (128.0, 96.0, "APT"),
    "KJAX": (152.0, 118.0, "APT"),
    "KSAV": (88.0, 112.0, "APT"),
    "KAGS": (36.0, 104.0, "APT"),
    "KCRG": (150.0, 124.0, "APT"),
    "KGNV": (175.0, 150.0, "APT"),
}

# Stations the trainer's COM1 "knows". KEZM tower and ground are the
# frequencies fgfs-mga ships in world/airports (scenery round, 2026-12-17).
TRAINING_COM_STATIONS = {
    "124.550": "KEZM TWR",
    "121.175": "KEZM GND",
}

NXI_RANGES_NM = [0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 7.5, 10.0, 15.0, 20.0, 25.0, 30.0]
NXI_CALLOUTS_FT = [3000, 2000, 1000, 500]

NXI_SOFTKEYS = {
    "TOP": ["", "MAP/HSI", "PFD OPT", "OBS", "CDI", "DME", "XPDR", "IDENT", "TMR/REF", "NRST", "", "CAUTION"],
    "MAPHSI": ["", "LAYOUT", "DCLTR", "TRAFFIC", "TOPO", "", "", "", "", "", "BACK", ""],
    "LAYOUT": ["", "MAP OFF", "INSET MAP", "HSI MAP", "", "", "", "", "", "", "BACK", ""],
}

DEFAULT_NXI_STATE = {
    "softkey_level": "TOP",
    "layout": "OFF",            # OFF | INSET | HSI
    "range_index": 9,           # 10 nm
    "heading": 274,
    "course": 270,
    "cdi_source": "GPS",
    "declutter": 0,
    "traffic": False,
    "topo": False,
    "com_active": "124.550",
    "com_standby": "121.175",
    "on_runway": False,
    "runway": "02",
    "runway_length_ft": 6000,
    "rwy_remaining_ft": 6000,
    "callout": "",
    "callouts_given": [],
    "message": "",
}


def _com(value, fallback="124.550"):
    """Normalise a COM frequency to 118.000-136.990 in the 8.33/25 kHz text form."""
    try:
        v = float(str(value).strip())
    except (TypeError, ValueError):
        return fallback
    if not 118.0 <= v <= 136.991:
        return fallback
    return f"{v:07.3f}"


def _nav(value, fallback="110.50"):
    try:
        v = float(str(value).strip())
    except (TypeError, ValueError):
        return fallback
    if not 108.0 <= v <= 117.951:
        return fallback
    return f"{v:06.2f}"


def nxi_station(freq: str) -> str:
    return TRAINING_COM_STATIONS.get(_com(freq, ""), "")


def nxi_softkeys(state: dict) -> list:
    return list(NXI_SOFTKEYS.get(state.get("softkey_level", "TOP"), NXI_SOFTKEYS["TOP"]))


def nxi_range_nm(state: dict) -> float:
    i = max(0, min(len(NXI_RANGES_NM) - 1, int(state.get("range_index", 9))))
    return NXI_RANGES_NM[i]


def nxi_press(state: dict, label: str) -> dict:
    """Apply one PFD softkey press. Returns the new state."""
    s = copy.deepcopy(state)
    key = str(label).upper().strip()
    level = s.get("softkey_level", "TOP")
    if key not in NXI_SOFTKEYS.get(level, []) or not key:
        s["message"] = ""
        return s
    if level == "TOP" and key == "MAP/HSI":
        s["softkey_level"] = "MAPHSI"
    elif level == "TOP" and key == "CDI":
        s["cdi_source"] = {"GPS": "LOC1", "LOC1": "LOC2", "LOC2": "GPS"}.get(s.get("cdi_source", "GPS"), "GPS")
    elif level == "MAPHSI":
        if key == "LAYOUT":
            s["softkey_level"] = "LAYOUT"
        elif key == "DCLTR":
            s["declutter"] = (int(s.get("declutter", 0)) + 1) % 4
        elif key == "TRAFFIC":
            s["traffic"] = not s.get("traffic", False)
        elif key == "TOPO":
            s["topo"] = not s.get("topo", False)
        elif key == "BACK":
            s["softkey_level"] = "TOP"
    elif level == "LAYOUT":
        if key == "MAP OFF":
            s["layout"] = "OFF"
        elif key == "INSET MAP":
            s["layout"] = "INSET"
        elif key == "HSI MAP":
            s["layout"] = "HSI"
        elif key == "BACK":
            s["softkey_level"] = "MAPHSI"
    return s


def nxi_turn_range(state: dict, direction: int) -> dict:
    s = copy.deepcopy(state)
    s["range_index"] = max(0, min(len(NXI_RANGES_NM) - 1, int(s.get("range_index", 9)) + (1 if direction > 0 else -1)))
    return s


def nxi_set_roll(state: dict, on_runway: bool, remaining_ft: float) -> dict:
    """Takeoff or landing roll: the call is the smallest mark at or above the distance left."""
    s = copy.deepcopy(state)
    s["on_runway"] = bool(on_runway)
    length = float(s.get("runway_length_ft", 6000))
    s["rwy_remaining_ft"] = max(0.0, min(length, float(remaining_ft)))
    if not s["on_runway"]:
        s["callout"] = ""
        s["callouts_given"] = []
        return s
    marks = [m for m in NXI_CALLOUTS_FT if m >= s["rwy_remaining_ft"] and m < length]
    call = min(marks) if marks else None
    if call is not None:
        s["callout"] = f"{call} FT REMAINING"
        given = list(s.get("callouts_given", []))
        if call not in given:
            given.append(call)
        s["callouts_given"] = given
    else:
        s["callout"] = ""
    return s


def nxi_set_com_standby(state: dict, value: str) -> dict:
    s = copy.deepcopy(state)
    v = _com(value, "")
    if v:
        s["com_standby"] = v
        s["message"] = ""
    else:
        s["message"] = "COM 118.000 TO 136.990"
    return s


def nxi_flip_com(state: dict) -> dict:
    s = copy.deepcopy(state)
    s["com_active"], s["com_standby"] = s.get("com_standby", "121.175"), s.get("com_active", "124.550")
    return s


# ---------------------------------------------------------------------------
# GTN 750 / 650-style
# ---------------------------------------------------------------------------

GTN_RANGES_NM = [1, 2, 5, 10, 20, 40, 80]
GTN_PAGES = ["HOME", "MAP", "FPL", "DIRECT", "NRST", "KEYPAD"]

DEFAULT_GTN_STATE = {
    "model": "750",
    "page": "HOME",
    "com_active": "124.550",
    "com_standby": "121.175",
    "nav_active": "110.50",
    "nav_standby": "108.00",
    "keypad_for": "COM",       # COM | NAV
    "keypad_buffer": "",
    "range_index": 3,
    "cdi_source": "GPS",
    "flight_plan": ["KEZM", "KMCN"],
    "active_leg": 1,
    "direct_to": "",
    "direct_entry": "",
    "message": "",
}


def gtn_range_nm(state: dict) -> int:
    i = max(0, min(len(GTN_RANGES_NM) - 1, int(state.get("range_index", 3))))
    return GTN_RANGES_NM[i]


def gtn_active_waypoint(state: dict) -> str:
    if state.get("direct_to"):
        return state["direct_to"]
    fpl = list(state.get("flight_plan", []))
    leg = int(state.get("active_leg", 1))
    return fpl[leg] if 0 <= leg < len(fpl) else ""


def gtn_nearest(state: dict) -> list:
    """Training airports nearest first (within 150 nm)."""
    rows = [(d, ident, b) for ident, (b, d, kind) in TRAINING_WAYPOINTS.items() if kind == "APT" and d <= 150]
    rows.sort()
    return [{"ident": i, "bearing": b, "distance": d} for d, i, b in rows]


def gtn_press(state: dict, key: str) -> dict:
    """One touch or key on the GTN. Keys: page names, 0-9, '.', BKSP, ENTER, CANCEL, SWAP-COM,
    SWAP-NAV, STBY-COM, STBY-NAV, CDI, RANGE+, RANGE-, ACTIVATE, LEG:<n>, NRST:<ident>, MODEL."""
    s = copy.deepcopy(state)
    k = str(key).upper().strip()
    s["message"] = ""
    if k in GTN_PAGES:
        s["page"] = k
        if k == "DIRECT":
            s["direct_entry"] = ""
    elif k == "MODEL":
        s["model"] = "650" if s.get("model") == "750" else "750"
        if s["model"] == "650" and s.get("page") == "MAP":
            s["page"] = "MAP"
    elif k == "SWAP-COM":
        s["com_active"], s["com_standby"] = s["com_standby"], s["com_active"]
    elif k == "SWAP-NAV":
        s["nav_active"], s["nav_standby"] = s["nav_standby"], s["nav_active"]
    elif k in ("STBY-COM", "STBY-NAV"):
        s["keypad_for"] = k.split("-")[1]
        s["keypad_buffer"] = ""
        s["page"] = "KEYPAD"
    elif k == "CDI":
        s["cdi_source"] = "VLOC" if s.get("cdi_source") == "GPS" else "GPS"
    elif k in ("RANGE+", "RANGE-"):
        s["range_index"] = max(0, min(len(GTN_RANGES_NM) - 1, int(s.get("range_index", 3)) + (1 if k == "RANGE+" else -1)))
    elif s.get("page") == "KEYPAD" and (re.fullmatch(r"[0-9]", k) or k == "."):
        buf = s.get("keypad_buffer", "")
        if len(buf) < 7:
            s["keypad_buffer"] = buf + k
    elif s.get("page") == "KEYPAD" and k == "BKSP":
        s["keypad_buffer"] = s.get("keypad_buffer", "")[:-1]
    elif s.get("page") == "KEYPAD" and k == "ENTER":
        buf = s.get("keypad_buffer", "")
        if s.get("keypad_for") == "NAV":
            v = _nav(buf, "")
            if v:
                s["nav_standby"] = v
                s["page"] = "HOME"
            else:
                s["message"] = "NAV 108.00 TO 117.95"
        else:
            v = _com(buf, "")
            if v:
                s["com_standby"] = v
                s["page"] = "HOME"
            else:
                s["message"] = "COM 118.000 TO 136.990"
        s["keypad_buffer"] = ""
    elif k == "CANCEL":
        s["keypad_buffer"] = ""
        s["direct_entry"] = ""
        s["page"] = "HOME"
    elif k == "ACTIVATE" and s.get("page") == "DIRECT":
        ident = s.get("direct_entry", "").upper()
        if ident in TRAINING_WAYPOINTS:
            s["direct_to"] = ident
            s["page"] = "MAP"
        else:
            s["message"] = "WAYPOINT NOT FOUND"
    elif k.startswith("LEG:"):
        try:
            n = int(k.split(":", 1)[1])
        except ValueError:
            return s
        if 1 <= n < len(s.get("flight_plan", [])):
            s["active_leg"] = n
            s["direct_to"] = ""
            s["message"] = "LEG ACTIVATED"
    elif k.startswith("NRST:"):
        ident = k.split(":", 1)[1]
        if ident in TRAINING_WAYPOINTS:
            s["direct_to"] = ident
            s["page"] = "MAP"
    return s


def gtn_set_direct_entry(state: dict, ident: str) -> dict:
    s = copy.deepcopy(state)
    s["direct_entry"] = re.sub(r"[^A-Z0-9]", "", str(ident).upper())[:5]
    return s


# ---------------------------------------------------------------------------
# Ag swath guidance lightbar (mga-lightbar: 25 lights, 1.6 ft each, + = right)
# ---------------------------------------------------------------------------

LIGHTBAR_LEDS = 25
LIGHTBAR_FT_PER_LED = 1.6

DEFAULT_LIGHTBAR_STATE = {
    "aircraft": "AT-502B",
    "swath_width_ft": 65,
    "a_marked": False,
    "b_marked": False,
    "swath": 0,
    "xtk_ft": 0.0,
    "spray": False,
    "message": "MARK A AT THE START OF THE FIRST PASS",
}


def lightbar_lit_led(state: dict) -> int:
    """Index 0..24 of the end light; 12 is centre. Positive cross-track (steer right) lights toward the right."""
    off = round(float(state.get("xtk_ft", 0.0)) / LIGHTBAR_FT_PER_LED)
    return max(0, min(LIGHTBAR_LEDS - 1, LIGHTBAR_LEDS // 2 + int(off)))


def lightbar_xtk_text(state: dict) -> str:
    """As the add-on writes it: ON LINE, or the side to steer toward and the feet."""
    xtk = float(state.get("xtk_ft", 0.0))
    if abs(xtk) < 1:
        return "ON LINE"
    return f"{'R' if xtk > 0 else 'L'} {int(abs(xtk) + 0.5):3d} FT"


def lightbar_action(state: dict, action: str) -> dict:
    s = copy.deepcopy(state)
    a = str(action).upper()
    if a == "AB":
        if not s.get("a_marked"):
            s.update(a_marked=True, b_marked=False, swath=0, message="A MARKED · FLY THE FIRST PASS, MARK B AT THE END")
        elif not s.get("b_marked"):
            s.update(b_marked=True, swath=1, xtk_ft=0.0, message="B MARKED · SWATH 1 SET, TURN AROUND")
        else:
            s["message"] = "A/B ALREADY SET · CLEAR TO START OVER"
    elif a == "NEXT":
        if s.get("b_marked"):
            s["swath"] = int(s.get("swath", 1)) + 1
            s["xtk_ft"] = float(s.get("swath_width_ft", 65))
            s["message"] = f"SWATH {s['swath']} · FLY TOWARD THE LIGHTS"
        else:
            s["message"] = "MARK A AND B FIRST"
    elif a == "PREV":
        if s.get("b_marked") and int(s.get("swath", 1)) > 1:
            s["swath"] = int(s["swath"]) - 1
            s["xtk_ft"] = -float(s.get("swath_width_ft", 65))
            s["message"] = f"SWATH {s['swath']}"
    elif a in ("W+", "W-"):
        w = int(s.get("swath_width_ft", 65)) + (5 if a == "W+" else -5)
        s["swath_width_ft"] = max(10, min(200, w))
    elif a == "SPRAY":
        s["spray"] = not s.get("spray", False)
    elif a == "CLEAR":
        width = s.get("swath_width_ft", 65)
        s = copy.deepcopy(DEFAULT_LIGHTBAR_STATE)
        s["swath_width_ft"] = width
    return s


def lightbar_set_xtk(state: dict, xtk_ft: float) -> dict:
    s = copy.deepcopy(state)
    s["xtk_ft"] = max(-200.0, min(200.0, float(xtk_ft)))
    return s


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

def _qt():
    try:
        from PySide6.QtCore import QBuffer, QIODevice, QPointF, QRectF, Qt
        from PySide6.QtGui import QBrush, QColor, QFont, QImage, QPainter, QPainterPath, QPen, QPolygonF
    except Exception:
        return None
    return locals()


def _to_data_url(image, qt) -> str:
    buffer = qt["QBuffer"]()
    buffer.open(qt["QIODevice"].WriteOnly)
    image.save(buffer, "PNG")
    return "data:image/png;base64," + base64.b64encode(bytes(buffer.data())).decode("ascii")


class _Pen:
    def __init__(self, painter, qt):
        self.p, self.q = painter, qt

    def font(self, size, bold=False):
        f = self.q["QFont"]("DejaVu Sans")
        f.setPixelSize(int(size))
        f.setBold(bold)
        return f

    def text(self, x, y, value, color, size=11, bold=False, align="left"):
        self.p.setPen(self.q["QColor"](color))
        self.p.setFont(self.font(size, bold))
        s = str(value)
        if align != "left":
            w = self.p.fontMetrics().horizontalAdvance(s)
            x = x - (w / 2 if align == "center" else w)
        self.p.drawText(int(x), int(y), s)

    def line(self, x1, y1, x2, y2, color, width=1.0):
        self.p.setPen(self.q["QPen"](self.q["QColor"](color), width))
        self.p.drawLine(self.q["QPointF"](x1, y1), self.q["QPointF"](x2, y2))

    def rect(self, x, y, w, h, color=None, fill=None, width=1.0, radius=0):
        Qt = self.q["Qt"]
        self.p.setPen(self.q["QPen"](self.q["QColor"](color), width) if color else Qt.NoPen)
        self.p.setBrush(self.q["QBrush"](self.q["QColor"](fill)) if fill else Qt.NoBrush)
        if radius:
            self.p.drawRoundedRect(self.q["QRectF"](x, y, w, h), radius, radius)
        else:
            self.p.drawRect(self.q["QRectF"](x, y, w, h))
        self.p.setBrush(Qt.NoBrush)

    def circle(self, cx, cy, r, color=None, fill=None, width=1.0):
        Qt = self.q["Qt"]
        self.p.setPen(self.q["QPen"](self.q["QColor"](color), width) if color else Qt.NoPen)
        self.p.setBrush(self.q["QBrush"](self.q["QColor"](fill)) if fill else Qt.NoBrush)
        self.p.drawEllipse(self.q["QPointF"](cx, cy), r, r)
        self.p.setBrush(Qt.NoBrush)


def _start(w, h, bg):
    qt = _qt()
    if qt is None:
        return None, None, None
    image = qt["QImage"](w, h, qt["QImage"].Format_ARGB32_Premultiplied)
    image.fill(qt["QColor"](bg))
    painter = qt["QPainter"](image)
    painter.setRenderHint(qt["QPainter"].Antialiasing, True)
    painter.setRenderHint(qt["QPainter"].TextAntialiasing, True)
    return qt, image, painter


def _map_points(pen, cx, cy, radius_px, range_nm, heading, active, color_wpt="#7fd7ff", route=True):
    """Draw training waypoints heading-up around (cx, cy) inside radius_px."""
    for ident, (brg, dist, kind) in TRAINING_WAYPOINTS.items():
        if dist > range_nm:
            continue
        rel = math.radians(brg - heading)
        r = dist / range_nm * radius_px
        x, y = cx + r * math.sin(rel), cy - r * math.cos(rel)
        if route and ident == active:
            pen.line(cx, cy, x, y, "#e66ee0", 2.4)
        pen.circle(x, y, 4, "#d9e6ea", "#2a4b5a", 1.2)
        pen.text(x + 6, y - 4, ident, "#e66ee0" if ident == active else color_wpt, 10, True)
    if route and active in TRAINING_WAYPOINTS and TRAINING_WAYPOINTS[active][1] > range_nm:
        rel = math.radians(TRAINING_WAYPOINTS[active][0] - heading)
        ex, ey = cx + radius_px * math.sin(rel), cy - radius_px * math.cos(rel)
        pen.line(cx, cy, ex, ey, "#e66ee0", 2.4)
        pen.text(ex + 6, ey + (12 if ey < cy else -4), active + " ›", "#e66ee0", 10, True)


def _own_ship(pen, cx, cy, size=9):
    pen.line(cx, cy - size, cx, cy + size, "#ffffff", 2.2)
    pen.line(cx - size * 0.9, cy - 1, cx + size * 0.9, cy - 1, "#ffffff", 2.2)
    pen.line(cx - size * 0.4, cy + size, cx + size * 0.4, cy + size, "#ffffff", 2.0)


def render_nxi_data_url(state: dict) -> str:
    """G1000 NXi-style PFD lower half: COM bar, HSI (with map), softkeys. 640 x 400."""
    values = copy.deepcopy(DEFAULT_NXI_STATE)
    values.update(state or {})
    qt, image, painter = _start(640, 400, "#05080c")
    if qt is None:
        return ""
    pen = _Pen(painter, qt)
    try:
        # Top bar: NAV left, COM right with the station name under COM1 (NXi).
        pen.rect(0, 0, 640, 42, None, "#0d1720")
        pen.text(8, 16, "NAV1 110.50 ↔ 108.00", "#9fb3bd", 11)
        pen.text(370, 16, "COM1", "#9fb3bd", 10, True)
        pen.text(412, 16, _com(values["com_active"]), "#5ef07a", 13, True)
        pen.text(486, 16, "↔", "#9fb3bd", 12)
        pen.text(504, 16, _com(values["com_standby"]), "#7fe8ff", 13, True)
        station = nxi_station(values["com_active"])
        if station:
            pen.text(412, 34, station, "#e9eef0", 11, True)
        pen.line(0, 42, 640, 42, "#2c3b45")

        cx, cy, rose = 320, 232, 122
        heading = float(values["heading"]) % 360
        layout = values.get("layout", "OFF")
        rng = nxi_range_nm(values)
        active = "KEZM"

        # Inset map window, bottom left (never together with the HSI map).
        if layout == "INSET":
            pen.rect(8, 220, 150, 140, "#55707c", "#081218", 1.2)
            painter.save()
            painter.setClipRect(qt["QRectF"](9, 221, 148, 138))
            _map_points(pen, 83, 300, 66, rng, heading, active)
            _own_ship(pen, 83, 300, 6)
            painter.restore()
            pen.text(12, 356, f"{rng:g} NM", "#7fe8ff", 10, True)
            pen.text(12, 234, "INSET", "#9fb3bd", 9)

        # HSI rose (with the HSI map inside when chosen).
        if layout == "HSI":
            pen.circle(cx, cy, rose - 2, None, "#08131a")
            painter.save()
            path = qt["QPainterPath"]()
            path.addEllipse(qt["QPointF"](cx, cy), rose - 3, rose - 3)
            painter.setClipPath(path)
            if values.get("topo"):
                pen.circle(cx + 40, cy + 30, 60, None, "#1d2b17")
                pen.circle(cx - 60, cy - 50, 45, None, "#24301a")
            for ring in (0.5,):
                pen.circle(cx, cy, (rose - 3) * ring, "#2e4652", None, 1)
            _map_points(pen, cx, cy, rose - 3, rng, heading, active)
            if values.get("traffic"):
                pen.rect(cx + 30, cy - 52, 9, 9, None, "#e9eef0")
                pen.text(cx + 42, cy - 44, "+05", "#e9eef0", 9)
            painter.restore()
            pen.text(cx + rose * 0.55, cy + rose * 0.9, f"{rng:g} NM", "#7fe8ff", 11, True)
        else:
            pen.circle(cx, cy, rose - 2, None, "#11161b")
        pen.circle(cx, cy, rose, "#d9e6ea", None, 1.6)
        for deg in range(0, 360, 5):
            rel = math.radians(deg - heading)
            inner = rose - (14 if deg % 10 == 0 else 8)
            pen.line(cx + inner * math.sin(rel), cy - inner * math.cos(rel),
                     cx + rose * math.sin(rel), cy - rose * math.cos(rel), "#d9e6ea", 1.2)
            if deg % 30 == 0:
                label = {0: "N", 90: "E", 180: "S", 270: "W"}.get(deg, str(deg // 10))
                r = rose - 26
                pen.text(cx + r * math.sin(rel), cy - r * math.cos(rel) + 5, label, "#e9eef0", 13, True, "center")
        # Course needle (stays in the scan with the map on).
        crs = math.radians(float(values["course"]) - heading)
        col = "#e66ee0" if values.get("cdi_source") == "GPS" else "#5ef07a"
        for a, b in ((-rose + 18, -32), (32, rose - 18)):
            pen.line(cx + a * math.sin(crs), cy - a * math.cos(crs), cx + b * math.sin(crs), cy - b * math.cos(crs), col, 3.2)
        pen.text(cx - rose - 4, cy - rose + 6, values.get("cdi_source", "GPS"), col, 12, True)
        if layout != "HSI":
            _own_ship(pen, cx, cy, 14)
        else:
            _own_ship(pen, cx, cy, 8)
        pen.rect(cx - 26, cy - rose - 26, 52, 22, "#d9e6ea", "#000000", 1.2)
        pen.text(cx, cy - rose - 9, f"{int(round(heading)) % 360:03d}°", "#e9eef0", 14, True, "center")

        # Runway distance remaining, above the HSI.
        if values.get("on_runway"):
            pen.text(480, 104, f"RWY {values.get('runway', '02')}", "#9fb3bd", 10, True)
            pen.text(480, 120, f"{int(values.get('rwy_remaining_ft', 0)):,} FT LEFT", "#e9eef0", 11)
        if values.get("callout"):
            pen.rect(cx - 95, 48, 190, 22, "#e9eef0", "#1a2a33", 1.2, 3)
            pen.text(cx, 64, values["callout"], "#ffffff", 13, True, "center")

        # Softkeys.
        keys = nxi_softkeys(values)
        y0 = 372
        pen.rect(0, y0, 640, 28, None, "#0d1720")
        w = 640 / 12
        lit = {"INSET MAP": layout == "INSET", "HSI MAP": layout == "HSI", "MAP OFF": layout == "OFF",
               "TRAFFIC": values.get("traffic"), "TOPO": values.get("topo")}
        for i, k in enumerate(keys):
            x = i * w
            pen.line(x, y0 + 2, x, y0 + 26, "#2c3b45")
            if k:
                bg = "#d9e6ea" if lit.get(k) else None
                if bg:
                    pen.rect(x + 3, y0 + 4, w - 6, 20, None, bg, 1, 2)
                pen.text(x + w / 2, y0 + 18, k, "#05080c" if bg else "#e9eef0", 8, True, "center")
        if values.get("message"):
            pen.text(8, 368, values["message"], "#f4c84f", 10, True)
        pen.text(632, 366, "TRAINING · NOT GARMIN SOFTWARE", "#5c6a72", 8, False, "right")
    finally:
        painter.end()
    return _to_data_url(image, qt)


def render_gtn_data_url(state: dict) -> str:
    """GTN 750 (600 x 500) or GTN 650 (600 x 250) style touch screen."""
    values = copy.deepcopy(DEFAULT_GTN_STATE)
    values.update(state or {})
    big = values.get("model") != "650"
    W, H = 600, (500 if big else 250)
    qt, image, painter = _start(W, H, "#06090d")
    if qt is None:
        return ""
    pen = _Pen(painter, qt)
    try:
        # Radio strip.
        pen.rect(0, 0, W, 46, None, "#101a22")
        pen.rect(6, 5, 280, 36, "#3a4a54", "#0a1218", 1, 4)
        pen.text(14, 20, "COM", "#9fb3bd", 10, True)
        pen.text(14, 36, _com(values["com_active"]), "#5ef07a", 17, True)
        pen.text(116, 20, "STBY", "#9fb3bd", 9)
        pen.text(116, 36, _com(values["com_standby"]), "#7fe8ff", 15, True)
        pen.rect(206, 9, 74, 28, "#7fe8ff", "#13252f", 1, 4)
        pen.text(243, 28, "⇄ SWAP", "#e9eef0", 10, True, "center")
        pen.rect(294, 5, 300, 36, "#3a4a54", "#0a1218", 1, 4)
        pen.text(302, 20, "NAV", "#9fb3bd", 10, True)
        pen.text(302, 36, _nav(values["nav_active"]), "#5ef07a", 17, True)
        pen.text(392, 20, "STBY", "#9fb3bd", 9)
        pen.text(392, 36, _nav(values["nav_standby"]), "#7fe8ff", 15, True)
        pen.text(588, 36, f"CDI {values['cdi_source']}", "#e66ee0" if values["cdi_source"] == "GPS" else "#5ef07a", 11, True, "right")

        page = values.get("page", "HOME")
        top, bottom = 52, H - 30
        active = gtn_active_waypoint(values)
        if page == "HOME":
            tiles = [("MAP", "Map"), ("FPL", "Flight Plan"), ("DIRECT", "Direct-To"), ("NRST", "Nearest"),
                     ("STBY-COM", "COM keypad"), ("STBY-NAV", "NAV keypad"), ("CDI", "CDI GPS/VLOC"), ("", "Traffic"),
                     ("", "Terrain"), ("", "Weather"), ("", "Charts"), ("", "Utilities")]
            cols = 4
            rows = 3 if big else 1
            tw, th = (W - 20) / cols, ((bottom - top - 10) / rows)
            for i, (key, label) in enumerate(tiles[: cols * rows]):
                r, c = divmod(i, cols)
                x, y = 10 + c * tw, top + 5 + r * th
                pen.rect(x + 4, y + 4, tw - 8, th - 8, "#3a5868" if key else "#232c32", "#142530" if key else "#0c1216", 1.2, 6)
                pen.text(x + tw / 2, y + th / 2 + 5, label, "#e9eef0" if key else "#5c6a72", 13, True, "center")
        elif page == "MAP":
            rng = gtn_range_nm(values)
            cx, cy = W / 2, top + (bottom - top) / 2 + 4
            radius = min((bottom - top) / 2 - 26, W / 2 - 30)
            painter.save()
            painter.setClipRect(qt["QRectF"](0, top, W, bottom - top))
            pen.circle(cx, cy, radius, "#2e4652", None, 1)
            pen.circle(cx, cy, radius / 2, "#22343d", None, 1)
            _map_points(pen, cx, cy, radius, rng, 0.0, active)
            _own_ship(pen, cx, cy, 9)
            painter.restore()
            pen.text(10, top + 16, "NORTH UP", "#9fb3bd", 10, True)
            pen.text(W - 10, top + 16, f"{rng} NM", "#7fe8ff", 12, True, "right")
            if active in TRAINING_WAYPOINTS:
                b, d, _ = TRAINING_WAYPOINTS[active]
                pen.text(10, bottom - 8, f"{'DIRECT-TO' if values.get('direct_to') else 'ACTIVE'} {active}  BRG {int(b):03d}°  DIS {d:.1f} NM",
                         "#e66ee0", 12, True)
        elif page == "FPL":
            pen.text(10, top + 18, "ACTIVE FLIGHT PLAN", "#9fb3bd", 11, True)
            fpl = list(values.get("flight_plan", []))
            for i, ident in enumerate(fpl[: (8 if big else 3)]):
                y = top + 30 + i * 34
                is_active = (i == int(values.get("active_leg", 1)) and not values.get("direct_to"))
                pen.rect(10, y, W - 20, 30, "#3a5868", "#26162a" if is_active else "#101a22", 1, 4)
                pen.text(20, y + 21, ("→ " if is_active else "   ") + ident, "#e66ee0" if is_active else "#e9eef0", 14, True)
                if ident in TRAINING_WAYPOINTS:
                    b, d, _ = TRAINING_WAYPOINTS[ident]
                    pen.text(W - 20, y + 21, f"DTK {int(b):03d}°   {d:.0f} NM", "#9fb3bd", 12, False, "right")
        elif page == "DIRECT":
            pen.text(10, top + 22, "DIRECT-TO", "#9fb3bd", 12, True)
            pen.rect(10, top + 32, 260, 46, "#7fe8ff", "#0d1b22", 1.4, 5)
            pen.text(24, top + 66, values.get("direct_entry", "") or "_____", "#e9eef0", 24, True)
            ident = values.get("direct_entry", "")
            if ident in TRAINING_WAYPOINTS:
                b, d, _ = TRAINING_WAYPOINTS[ident]
                pen.text(290, top + 52, f"BRG {int(b):03d}°", "#e9eef0", 14, True)
                pen.text(290, top + 72, f"DIS {d:.1f} NM", "#e9eef0", 14, True)
            pen.rect(W - 170, top + 32, 160, 46, "#5ef07a", "#11301a", 1.4, 5)
            pen.text(W - 90, top + 61, "ACTIVATE", "#e9eef0", 14, True, "center")
        elif page == "NRST":
            pen.text(10, top + 18, "NEAREST AIRPORT (TRAINING SET)", "#9fb3bd", 11, True)
            for i, row in enumerate(gtn_nearest(values)[: (8 if big else 3)]):
                y = top + 28 + i * 32
                pen.rect(10, y, W - 20, 28, "#3a5868", "#101a22", 1, 4)
                pen.text(20, y + 20, row["ident"], "#7fe8ff", 14, True)
                pen.text(W - 20, y + 20, f"{int(row['bearing']):03d}°   {row['distance']:.0f} NM", "#e9eef0", 12, False, "right")
        elif page == "KEYPAD":
            pen.text(10, top + 20, f"{values.get('keypad_for', 'COM')} STANDBY", "#9fb3bd", 12, True)
            pen.rect(10, top + 28, 220, 44, "#7fe8ff", "#0d1b22", 1.4, 5)
            pen.text(22, top + 60, values.get("keypad_buffer", "") or "___.___", "#e9eef0", 22, True)
            if big:
                keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "BKSP"]
                for i, k in enumerate(keys):
                    r, c = divmod(i, 3)
                    x, y = 260 + c * 104, top + 10 + r * 64
                    pen.rect(x, y, 96, 56, "#3a5868", "#142530", 1.2, 6)
                    pen.text(x + 48, y + 35, k, "#e9eef0", 18, True, "center")
            pen.rect(10, bottom - 56, 105, 46, "#5ef07a", "#11301a", 1.2, 5)
            pen.text(62, bottom - 27, "ENTER", "#e9eef0", 13, True, "center")
            pen.rect(125, bottom - 56, 105, 46, "#c86a5c", "#301611", 1.2, 5)
            pen.text(177, bottom - 27, "CANCEL", "#e9eef0", 13, True, "center")

        # Bottom bar.
        pen.rect(0, H - 26, W, 26, None, "#101a22")
        pen.text(10, H - 8, f"GTN {values.get('model', '750')}-STYLE · {page}", "#9fb3bd", 10, True)
        if values.get("message"):
            pen.text(W / 2, H - 8, values["message"], "#f4c84f", 11, True, "center")
        pen.text(W - 10, H - 8, "TRAINING · NOT GARMIN SOFTWARE", "#5c6a72", 8, False, "right")
    finally:
        painter.end()
    return _to_data_url(image, qt)


def render_lightbar_data_url(state: dict) -> str:
    """The mga-lightbar strip: 25 lights, swath number, cross-track, width, spray. 640 x 120."""
    values = copy.deepcopy(DEFAULT_LIGHTBAR_STATE)
    values.update(state or {})
    qt, image, painter = _start(640, 120, "#0a0c0e")
    if qt is None:
        return ""
    pen = _Pen(painter, qt)
    try:
        lit = lightbar_lit_led(values)
        guiding = values.get("b_marked")
        x0, step = 40, 22.4
        mid = LIGHTBAR_LEDS // 2
        for i in range(LIGHTBAR_LEDS):
            x = x0 + i * step
            on = guiding and ((lit < mid and lit <= i <= mid) or (lit > mid and mid <= i <= lit)
                              or (lit == mid and abs(i - mid) <= 1))
            off = abs(i - mid)
            colour = ("#33ff4d" if off <= 1 else "#ffbf26" if off <= 7 else "#ff3326") if on else "#1f1f1f"
            pen.rect(x, 14, 16, 30, "#33403a", colour, 1, 3)
        pen.line(x0 + 12 * step + 8, 8, x0 + 12 * step + 8, 50, "#9fb3bd", 1)
        xtk = float(values.get("xtk_ft", 0.0))
        pen.text(20, 76, f"SW {values.get('swath', 0)}" if guiding else "SW -", "#e9eef0", 16, True)
        pen.text(120, 76, lightbar_xtk_text(values) if guiding else "--", "#e9eef0", 16, True)
        pen.text(300, 76, f"WIDTH {int(values.get('swath_width_ft', 65))} FT", "#9fb3bd", 14, True)
        pen.rect(470, 58, 150, 26, "#3a5868", "#11301a" if values.get("spray") else "#1a1a1a", 1, 4)
        pen.text(545, 76, "SPRAY ON" if values.get("spray") else "SPRAY OFF", "#5ef07a" if values.get("spray") else "#9fb3bd", 13, True, "center")
        pen.text(20, 104, values.get("message", ""), "#f4c84f", 11, True)
        pen.text(630, 112, f"{values.get('aircraft', 'AT-502B')} · TRAINING", "#5c6a72", 8, False, "right")
    finally:
        painter.end()
    return _to_data_url(image, qt)
