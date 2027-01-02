"""TAF decoding for the Weather Studio (no Qt): civilian TAFs and the US military TAF code.

The military groups follow the Air Force's own code manual, AFMAN 15-124 "Meteorological Codes", chapter 1
(TAF code): visibility in metres (Table 1.1), NSW, the icing group 6IchihihitL (Tables 1.4 to 1.6), the
turbulence group 5BhBhBhBtL (Tables 1.4, 1.6, 1.7), the lowest altimeter group QNHP1P1P1P1INS, the maximum and
minimum temperature groups TX/TN(M)TT/YYGGZ, the low-level wind shear group WShhh/dddffKT, and the
limited-duty remarks LAST NO AMDS AFT YYGG NEXT YYGG and LIMITED METWATCH YYGG TIL YYGG. Nothing is guessed: a
group the manual does not define is listed as not decoded, and a group written against the manual (a typo in a
real TAF) is read the way the manual would have it, with a note saying what was wrong.

Turbulence and icing groups are for weather not tied to thunderstorms, surface to 10,000 ft above the field
unless the forecaster goes higher; heights are above the field (AGL). The manual writes turbulence forecasts for
the Air Force's category II aircraft.
"""
from __future__ import annotations

import re
from datetime import datetime, timedelta, timezone

from . import weather as W

MANUAL = "AFMAN 15-124, Meteorological Codes, chapter 1"

# AFMAN 15-124 Table 1.5, Icing Type (Ic)
ICING = {"0": "trace icing", "1": "light icing (mixed)", "2": "light icing in cloud (rime)",
         "3": "light icing in precipitation (clear)", "4": "moderate icing (mixed)",
         "5": "moderate icing in cloud (rime)", "6": "moderate icing in precipitation (clear)",
         "7": "severe icing (mixed)", "8": "severe icing in cloud (rime)", "9": "severe icing in precipitation (clear)"}
# AFMAN 15-124 Table 1.7, Turbulence Type/Intensity (B)
TURBULENCE = {"0": "no turbulence", "1": "light turbulence",
              "2": "occasional moderate turbulence in clear air", "3": "frequent moderate turbulence in clear air",
              "4": "occasional moderate turbulence in cloud", "5": "frequent moderate turbulence in cloud",
              "6": "occasional severe turbulence in clear air", "7": "frequent severe turbulence in clear air",
              "8": "occasional severe turbulence in cloud", "9": "frequent severe turbulence in cloud",
              "X": "extreme turbulence"}
# Intensity word for each Table 1.7 code, and FlightGear's own scale for it: the weather dialog
# (gui/dialogs/weather-configuration.xml) sets turbulence/magnitude-norm to none 0, light 1/3, moderate 2/3,
# severe 1. FlightGear has no step above severe, so extreme is 1 too.
TURB_LEVEL = {"0": "none", "1": "light", "2": "moderate", "3": "moderate", "4": "moderate", "5": "moderate",
              "6": "severe", "7": "severe", "8": "severe", "9": "severe", "X": "extreme"}
FG_TURB = {"none": 0.0, "light": 1 / 3, "moderate": 2 / 3, "severe": 1.0, "extreme": 1.0}

CHANGE_RE = re.compile(r"^(FM)(\d{2})(\d{2})(\d{2})$|^(BECMG|TEMPO)$|^(PROB)(30|40)$")
PERIOD_RE = re.compile(r"^(\d{2})(\d{2})/(\d{2})(\d{2})$")
ISSUE_RE = re.compile(r"^(\d{2})(\d{2})(\d{2})Z$")
VIS_M_RE = re.compile(r"^(\d{4})$")
ICE_RE = re.compile(r"^6(\d)(\d{3})(\d)$")
TURB_RE = re.compile(r"^5([0-9X])(\d{3})(\d)$")
QNH_RE = re.compile(r"^QNH(\d{4})([A-Z]{0,3})$")
TEMP_GROUP_RE = re.compile(r"^T([XN])(M?)(\d{1,2})/(\d{2})(\d{2})(Z?)$")
WS_RE = re.compile(r"^WS(\d{3})/(\d{3})(\d{2,3})KT$")
SM_RE = re.compile(r"^(P|M)?(\d+)?(?:/(\d+))?SM$")
REMARKS = [
    ("last", re.compile(r"\bLAST NO AMDS AFT (\d{2})(\d{2})(Z?) NEXT (\d{2})(\d{2})(Z?)")),
    ("metwatch", re.compile(r"\b(LIMITED|AUTOMATED SENSOR) METWATCH (\d{2})(\d{2}) TIL (\d{2})(\d{2})")),
    ("amd", re.compile(r"\bAMD NOT SKED(?: AFT (\d{2})(\d{2})Z?)?(?: TIL (\d{2})(\d{2})Z?)?")),
    ("amd", re.compile(r"\bAMD LTD TO [A-Z ,]+?(?= (?:FM\d|BECMG|TEMPO|PROB|TX|TN|$))")),
    ("wnd", re.compile(r"\bWND (\S+) AFT (\d{2})(\d{2})")),
    ("gust", re.compile(r"\bGST DRCTN (\d{3})")),
]


def _day_hour(day: int, hour: int, minute: int, now: datetime) -> datetime | None:
    """A TAF's day-of-month and hour as a UTC time, in the month that puts it nearest to now."""
    best = None
    for months in (-1, 0, 1):
        y, m = now.year, now.month + months
        if m == 0:
            y, m = y - 1, 12
        elif m == 13:
            y, m = y + 1, 1
        try:
            t = datetime(y, m, day, 0, minute, tzinfo=timezone.utc) + timedelta(hours=hour)
        except ValueError:
            continue
        if best is None or abs(t - now) < abs(best - now):
            best = t
    return best


def _feet(code: str) -> int:
    return int(code) * 100          # Table 1.4: hundreds of feet above the field


def _vis_sm(tok: str):
    m = SM_RE.fullmatch(tok)
    if not m or not m.group(2):
        return None
    v = int(m.group(2)) / int(m.group(3)) if m.group(3) else float(m.group(2))
    return v


def _empty_elems() -> dict:
    return {"wind": None, "vis": None, "wx": [], "clouds": [], "qnh_inhg": None, "turbulence": [], "icing": [],
            "wind_shear": None}


def _segment_tokens(tokens: list[str], seg: dict, problems: list, unknown: list):
    e = seg["elems"]
    for tok in tokens:
        m = W.WIND_RE.fullmatch(tok)
        if m:
            kt = int(m.group(2)) * (1.94384 if m.group(4) == "MPS" else 1)
            gust = int(m.group(3)) * (1.94384 if m.group(4) == "MPS" else 1) if m.group(3) else None
            e["wind"] = {"dir": None if m.group(1) == "VRB" else int(m.group(1)), "kt": round(kt),
                         "gust_kt": round(gust) if gust else None}
            continue
        if tok == "CAVOK":
            e["vis"] = {"m": 10000, "sm": 6.0, "text": "10 km or more, no cloud below 5,000 ft, no weather"}
            e["clouds"], e["wx"] = [], []
            continue
        m = VIS_M_RE.fullmatch(tok)
        if m:
            v = int(m.group(1))
            e["vis"] = {"m": v, "sm": 7.0 if v >= 9999 else round(v / 1609.344, 2),
                        "text": "9,999 m or more (7 statute miles and above)" if v >= 9999 else "{:,} m".format(v)}
            continue
        v = _vis_sm(tok)
        if v is not None:
            more = tok.startswith("P")
            e["vis"] = {"m": round(v * 1609.344), "sm": v,
                        "text": ("more than %g" if more else "%g") % v + " statute miles"}
            continue
        if tok == "NSW":
            e["wx"] = []
            seg["nsw"] = True
            continue
        if tok in ("SKC", "NSC", "CLR"):
            e["clouds"] = []
            seg["sky_clear"] = True
            continue
        m = W.CLOUD_RE.fullmatch(tok)
        if m:
            if not seg.get("_clouds_here"):
                e["clouds"], seg["_clouds_here"] = [], True
            base = None if m.group(2) == "///" else int(m.group(2)) * 100
            e["clouds"].append({"cover": m.group(1), "base_ft": base, "type": m.group(3) or ""})
            continue
        m = ICE_RE.fullmatch(tok)
        if m:
            if not seg.get("_ice_here"):
                e["icing"], seg["_ice_here"] = [], True
            base = _feet(m.group(2))
            e["icing"].append({"group": tok, "code": m.group(1), "text": ICING[m.group(1)], "base_agl_ft": base,
                               "top_agl_ft": base + int(m.group(3)) * 1000})
            if m.group(3) == "0":
                problems.append("%s: a layer 0 ft thick; the manual's thickness table starts at 1 (1,000 ft)" % tok)
            continue
        m = TURB_RE.fullmatch(tok)
        if m:
            if not seg.get("_turb_here"):
                e["turbulence"], seg["_turb_here"] = [], True
            base = _feet(m.group(2))
            level = TURB_LEVEL[m.group(1)]
            e["turbulence"].append({"group": tok, "code": m.group(1), "text": TURBULENCE[m.group(1)],
                                    "level": level, "fg_magnitude": round(FG_TURB[level], 3),
                                    "base_agl_ft": base, "top_agl_ft": base + int(m.group(3)) * 1000})
            if m.group(3) == "0":
                problems.append("%s: a layer 0 ft thick; the manual's thickness table starts at 1 (1,000 ft)" % tok)
            continue
        m = QNH_RE.fullmatch(tok)
        if m:
            e["qnh_inhg"] = int(m.group(1)) / 100
            if m.group(2) != "INS":
                problems.append("%s: the manual writes QNH%sINS; read as %.2f inches of mercury"
                                % (tok, m.group(1), int(m.group(1)) / 100))
            if seg["kind"] in ("TEMPO", "PROB"):
                problems.append("%s in a %s group: the manual leaves QNH out of TEMPO groups" % (tok, seg["kind"]))
            continue
        m = WS_RE.fullmatch(tok)
        if m:
            e["wind_shear"] = {"height_agl_ft": int(m.group(1)) * 100, "dir": int(m.group(2)), "kt": int(m.group(3))}
            continue
        m = W.WX_RE.fullmatch(tok)
        if m and (m.group(3) or m.group(2) in ("TS", "SH")):
            if not seg.get("_wx_here"):
                e["wx"], seg["_wx_here"] = [], True
            e["wx"].append(tok)
            continue
        unknown.append(tok)


def decode_taf(raw: str, now: datetime | None = None) -> dict:
    """Decode one TAF (any line breaks). Never raises; what it can't read is listed, not guessed.

    -> {station, raw, modifier, issued, valid_from, valid_to, hours, military, segments[...], tx, tn, remarks[...],
        next_taf, problems[...], unknown[...]}. Times are UTC ISO strings (month taken from `now`)."""
    now = now or datetime.now(timezone.utc)
    flat = " ".join((raw or "").split())
    out = {"station": "", "raw": flat, "modifier": "", "issued": None, "valid_from": None, "valid_to": None,
           "hours": None, "military": False, "segments": [], "tx": None, "tn": None, "remarks": [],
           "next_taf": None, "no_amendments_after": None, "problems": [], "unknown": []}
    if not flat:
        return out
    problems, unknown = out["problems"], out["unknown"]

    # remarks first (they span several words and can sit mid-line, before a change group)
    text = flat
    for kind, rx in REMARKS:
        for m in list(rx.finditer(text)):
            r = {"kind": kind, "text": m.group(0)}
            if kind == "last":
                after = _day_hour(int(m.group(1)), int(m.group(2)), 0, now)
                nxt = _day_hour(int(m.group(4)), int(m.group(5)), 0, now)
                if after and nxt and nxt < after:                    # NEXT on a later month's day
                    nxt = _day_hour(int(m.group(4)), int(m.group(5)), 0, after + timedelta(days=20))
                out["no_amendments_after"] = after.isoformat() if after else None
                out["next_taf"] = nxt.isoformat() if nxt else None
                r["plain"] = "limited-duty field: no amendments after %s; next TAF %s" % (
                    _when_text(after), _when_text(nxt))
                if m.group(3) or m.group(6):
                    problems.append("%s: the manual writes these times without a Z" % m.group(0))
            elif kind == "metwatch":
                a = _day_hour(int(m.group(2)), int(m.group(3)), 0, now)
                b = _day_hour(int(m.group(4)), int(m.group(5)), 0, now)
                if a and b and b < a:
                    b = _day_hour(int(m.group(4)), int(m.group(5)), 0, a + timedelta(days=15))
                r["plain"] = "%s weather watch from %s to %s (%s)" % (
                    "limited" if m.group(1) == "LIMITED" else "automated-sensor", _when_text(a), _when_text(b),
                    "no weather staff on duty and no automated sensor in use" if m.group(1) == "LIMITED"
                    else "no weather staff on duty; the automated sensor is watched")
            elif kind == "amd":
                r["plain"] = "amendments not scheduled" if "NOT SKED" in m.group(0) else "amendments limited"
            elif kind == "wnd":
                r["plain"] = "wind %s after %s" % (m.group(1), _when_text(_day_hour(int(m.group(2)), int(m.group(3)), 0, now)))
            elif kind == "gust":
                r["plain"] = "peak gusts from %s degrees" % m.group(1)
            out["remarks"].append(r)
            text = text.replace(m.group(0), " ")
    for m in list(re.finditer(r"\bT[XN]M?\d{1,2}/\d{4}Z?\b", text)):
        tm = TEMP_GROUP_RE.fullmatch(m.group(0))
        c = (-1 if tm.group(2) else 1) * int(tm.group(3))
        at = _day_hour(int(tm.group(4)), int(tm.group(5)), 0, now)
        key = "tx" if tm.group(1) == "X" else "tn"
        out[key] = {"c": c, "at": at.isoformat() if at else None, "group": m.group(0)}
        if not tm.group(6):
            problems.append("%s: the manual ends the temperature group with Z" % m.group(0))
        if len(tm.group(3)) == 1:
            problems.append("%s: the manual writes two digits (a 0 before 1 to 9)" % m.group(0))
        text = text.replace(m.group(0), " ", 1)
    toks = text.split()

    # heading: TAF [AMD|COR] CCCC [YYGGggZ] YYG1G1/YYG2G2
    i = 0
    if i < len(toks) and toks[i] == "TAF":
        i += 1
    while i < len(toks) and toks[i] in ("AMD", "COR", "RTD"):
        out["modifier"] = toks[i]
        i += 1
    if i < len(toks) and re.fullmatch(r"[A-Z][A-Z0-9]{3}", toks[i]):
        out["station"] = toks[i]
        i += 1
    if i < len(toks) and ISSUE_RE.fullmatch(toks[i]):
        m = ISSUE_RE.fullmatch(toks[i])
        t = _day_hour(int(m.group(1)), int(m.group(2)), int(m.group(3)), now)
        out["issued"] = t.isoformat() if t else None
        i += 1
    else:
        problems.append("no issue time (YYGGggZ) after the station")
    vf = vt = None
    if i < len(toks) and PERIOD_RE.fullmatch(toks[i]):
        m = PERIOD_RE.fullmatch(toks[i])
        vf = _day_hour(int(m.group(1)), int(m.group(2)), 0, now)
        vt = _day_hour(int(m.group(3)), int(m.group(4)), 0, now)
        if vf and vt and vt <= vf:
            vt = _day_hour(int(m.group(3)), int(m.group(4)), 0, vf + timedelta(days=15))
        out["valid_from"], out["valid_to"] = (vf.isoformat() if vf else None), (vt.isoformat() if vt else None)
        if vf and vt:
            out["hours"] = round((vt - vf).total_seconds() / 3600)
        i += 1
    else:
        problems.append("no valid period (YYGG/YYGG)")

    # segments
    seg = {"kind": "BASE", "group": "", "start": out["valid_from"], "end": None, "elems": _empty_elems()}
    segs, cur = [seg], []
    j = i
    while j < len(toks):
        tok = toks[j]
        m = CHANGE_RE.fullmatch(tok)
        if m:
            _segment_tokens(cur, seg, problems, unknown)
            cur = []
            if m.group(1):                                   # FMddhhmm
                start = _day_hour(int(m.group(2)), int(m.group(3)), int(m.group(4)), now)
                seg = {"kind": "FM", "group": tok, "start": start.isoformat() if start else None, "end": None,
                       "elems": _empty_elems()}
            else:
                kind = m.group(5) or "PROB"
                group = tok
                if kind == "PROB" and j + 1 < len(toks) and toks[j + 1] == "TEMPO":
                    j += 1
                    group += " TEMPO"
                start = end = None
                if j + 1 < len(toks) and PERIOD_RE.fullmatch(toks[j + 1]):
                    pm = PERIOD_RE.fullmatch(toks[j + 1])
                    start = _day_hour(int(pm.group(1)), int(pm.group(2)), 0, now)
                    end = _day_hour(int(pm.group(3)), int(pm.group(4)), 0, now)
                    if start and end and end < start:
                        end = _day_hour(int(pm.group(3)), int(pm.group(4)), 0, start + timedelta(days=15))
                    group += " " + toks[j + 1]
                    j += 1
                else:
                    problems.append("%s without a period (YYGG/YYGG)" % tok)
                seg = {"kind": kind, "group": group, "start": start.isoformat() if start else None,
                       "end": end.isoformat() if end else None, "elems": _empty_elems()}
            outside = False
            for tt, label in ((seg["start"], "starts"), (seg["end"], "ends")):
                if tt and vf and vt and not (vf <= datetime.fromisoformat(tt) <= vt):
                    outside = True
                    problems.append("%s %s on %s, outside the TAF's valid period (%s to %s)" % (
                        seg["group"], label, _iso_text(tt), _when_text(vf), _when_text(vt)))
            if seg["kind"] == "BECMG" and not outside and seg["start"] and seg["end"] and (
                    datetime.fromisoformat(seg["end"]) - datetime.fromisoformat(seg["start"])) > timedelta(hours=2):
                problems.append("%s: the manual keeps a BECMG change to two hours or less" % seg["group"])
            segs.append(seg)
        else:
            cur.append(tok)
        j += 1
    _segment_tokens(cur, seg, problems, unknown)
    for s in segs:
        for k in [k for k in s if k.startswith("_")]:
            del s[k]
    out["segments"] = segs
    for key in ("tx", "tn"):
        t = out[key]
        if t and t["at"] and vf and vt and not (vf <= datetime.fromisoformat(t["at"]) <= vt):
            problems.append("%s is outside the TAF's valid period" % t["group"])
    out["military"] = bool(
        any(s["elems"]["qnh_inhg"] is not None or s["elems"]["turbulence"] or s["elems"]["icing"] for s in segs)
        or out["tx"] or out["tn"] or any(r["kind"] in ("last", "metwatch") for r in out["remarks"]))
    return out


def _when_text(t: datetime | None) -> str:
    return "%s %d at %sZ" % (t.strftime("%b"), t.day, t.strftime("%H%M")) if t else "(unreadable time)"


def prevailing(d: dict, at: datetime) -> dict:
    """The conditions in force at `at`: the base forecast with every FM and finished BECMG applied (a BECMG
    changes only the elements it repeats; an FM replaces everything), plus the TEMPO/PROB groups in their
    window. -> {elems, qnh_from (when that lowest-altimeter value took over), tempo: [segments], note}."""
    elems, qnh_from = None, d["valid_from"]
    tempo = []
    for s in d["segments"]:
        st = datetime.fromisoformat(s["start"]) if s["start"] else None
        en = datetime.fromisoformat(s["end"]) if s["end"] else None
        if s["kind"] == "BASE":
            elems = {k: (list(v) if isinstance(v, list) else v) for k, v in s["elems"].items()}
        elif s["kind"] == "FM" and st and st <= at:
            elems = {k: (list(v) if isinstance(v, list) else v) for k, v in s["elems"].items()}
            qnh_from = s["start"]
        elif s["kind"] == "BECMG" and en and en <= at:
            for k, v in s["elems"].items():
                if (isinstance(v, list) and v) or (not isinstance(v, list) and v is not None):
                    elems[k] = list(v) if isinstance(v, list) else v
            if s.get("nsw"):
                elems["wx"] = []
            if s.get("sky_clear"):
                elems["clouds"] = []
            if s["elems"]["qnh_inhg"] is not None:
                qnh_from = s["start"]
        elif s["kind"] in ("TEMPO", "PROB") and st and en and st <= at < en:
            tempo.append(s)
    vf = datetime.fromisoformat(d["valid_from"]) if d["valid_from"] else None
    vt = datetime.fromisoformat(d["valid_to"]) if d["valid_to"] else None
    note = ""
    if vf and at < vf:
        note = "the TAF isn't valid yet"
    elif vt and at >= vt:
        note = "the TAF has run out"
    return {"elems": elems or _empty_elems(), "qnh_from": qnh_from, "tempo": tempo, "note": note}


def layer_text(layer: dict) -> str:
    base = "the surface" if layer["base_agl_ft"] < 100 else "{:,} ft".format(layer["base_agl_ft"])
    return "%s from %s to {:,} ft above the field".format(layer["top_agl_ft"]) % (layer["text"].capitalize(), base)


def segment_lines(d: dict) -> list[dict]:
    """One reading line per segment for the Weather Studio: {group, when, text, extras[...]}."""
    lines = []
    for s in d["segments"]:
        e = s["elems"]
        extras = []
        if e["qnh_inhg"] is not None:
            extras.append("Lowest altimeter %.2f inHg" % e["qnh_inhg"])
        for L in e["turbulence"]:
            extras.append(layer_text(L))
        for L in e["icing"]:
            extras.append(layer_text(L))
        if e["wind_shear"]:
            ws = e["wind_shear"]
            extras.append("Low-level wind shear at {:,} ft: wind above it {:03d}° at {} kt".format(
                ws["height_agl_ft"], ws["dir"], ws["kt"]))
        if s.get("nsw"):
            extras.append("No significant weather (what was forecast before ends)")
        lines.append({"group": s["group"] or "From the start", "kind": s["kind"], "extras": extras})
    return lines


def military_summary(d: dict, at: datetime | None = None) -> list[str]:
    """Plain lines on what the military groups add, for the card: altimeter trend, temperature extremes and
    what they mean for the plane, hazards in force now, limited-duty remarks, problems in the TAF itself."""
    at = at or datetime.now(timezone.utc)
    out = []
    qnhs = [(s["start"], s["elems"]["qnh_inhg"]) for s in d["segments"]
            if s["kind"] in ("BASE", "FM", "BECMG") and s["elems"]["qnh_inhg"] is not None]
    if len(qnhs) >= 2:
        lo, hi = min(q for _, q in qnhs), max(q for _, q in qnhs)
        first, last = qnhs[0][1], qnhs[-1][1]
        trend = "falling" if last < first - 0.005 else "rising" if last > first + 0.005 else "steady"
        out.append("Pressure %s: lowest altimeter %.2f inHg at the start, %.2f at the end (%.2f to %.2f on the way)"
                   % (trend, first, last, lo, hi))
    elif qnhs:
        out.append("Lowest altimeter %.2f inHg for the whole forecast" % qnhs[0][1])
    if d["tx"]:
        out.append("Warmest %d°C at %s" % (d["tx"]["c"], _iso_text(d["tx"]["at"])))
    if d["tn"]:
        c = d["tn"]["c"]
        line = "Coldest %d°C at %s" % (c, _iso_text(d["tn"]["at"]))
        if c <= 0:
            line += ": at or below freezing, so frost on the plane is possible; it must come off before flight"
        out.append(line)
    now = prevailing(d, at)
    e = now["elems"]
    for L in e["turbulence"] + e["icing"]:
        out.append("Now: " + layer_text(L))
    for s in now["tempo"]:
        for L in s["elems"]["turbulence"] + s["elems"]["icing"]:
            out.append("At times now (%s): %s" % (s["group"], layer_text(L)))
    for r in d["remarks"]:
        if r.get("plain"):
            out.append(r["plain"][0].upper() + r["plain"][1:])
    return out


def _iso_text(iso: str | None) -> str:
    return _when_text(datetime.fromisoformat(iso)) if iso else "(unreadable time)"


def sim_turbulence(d: dict, at: datetime) -> list[dict]:
    """The TAF's turbulence layers in force at `at` (prevailing only, TEMPO left out because it is
    intermittent), with FlightGear's magnitude for each: [{base_agl_ft, top_agl_ft, magnitude, text}]."""
    p = prevailing(d, at)
    if p["note"]:
        return []
    return [{"base_agl_ft": L["base_agl_ft"], "top_agl_ft": L["top_agl_ft"], "magnitude": L["fg_magnitude"],
             "text": L["text"]} for L in p["elems"]["turbulence"] if L["fg_magnitude"] > 0]


def split_reports(body: str) -> list[str]:
    """Every TAF in a text (aviationweather.gov's raw list, one TAF per block)."""
    flat = " ".join((body or "").split())
    parts = re.split(r"(?=\bTAF (?:AMD |COR )?[A-Z][A-Z0-9]{3} )|(?=\bTAF [A-Z][A-Z0-9]{3}\b)", flat)
    out = []
    for p in parts:
        p = p.strip()
        if p.startswith("TAF "):
            out.append(p)
    return out
