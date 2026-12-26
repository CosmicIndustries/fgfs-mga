#!/usr/bin/env python3
"""How FlightGear 2024.1.7 turns a sound file's <volume> and <pitch> entries into a gain and a pitch.

A small copy of SimGear's own rules (simgear/sound/xmlsound.cxx at c903a7b, the board's build:
SGXmlSound::init, ::volume, ::pitch; simgear/math/interpolater.cxx for <table>), for tests that check
what a generated sound file really does in the sim. The rules that matter:
  - each entry's value is factor * property, then clamped to [min, max] (max 0 means no max);
  - the offsets are ADDED to the product of the entries' values, they are not part of each entry;
  - a negative factor does not make a fade-out: the sign is dropped and the offset is added
    ("Hack!" in xmlsound.cxx), so the value goes UP with the property;
  - an <expression> entry multiplies in its own value, and later property entries are skipped;
  - a <table> interpolates between its entries and holds the end values outside them;
  - the volume is clipped to 1.0; pitch defaults to offset 1.0, volume to offset 0.0.
Only what fgfs-mga's generators write is covered: property, factor, offset, min, max, and <table>
expressions over one property.
"""


def _num(el, tag, default):
    t = el.findtext(tag)
    return float(t) if t is not None and t.strip() else default


def table_value(tab, props):
    prop = tab.findtext("property").strip()
    pts = sorted((float(e.findtext("ind")), float(e.findtext("dep"))) for e in tab.findall("entry"))
    x = props.get(prop, 0.0)
    if x <= pts[0][0]:
        return pts[0][1]
    if x >= pts[-1][0]:
        return pts[-1][1]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x0 <= x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return pts[-1][1]


def _entries(fx, kind):
    out = []
    for el in fx.findall(kind):
        ex = el.find("expression")
        if ex is not None:
            tab = ex.find("table")
            if tab is None:
                raise ValueError("only <table> expressions are modelled here")
            out.append(("expr", tab))
            continue
        factor = _num(el, "factor", 1.0)
        subtract = factor < 0
        out.append(("scaled", {
            "prop": (el.findtext("property") or "").strip(),
            "factor": abs(factor), "subtract": subtract,
            "offset": _num(el, "offset", 0.0 if kind == "volume" else 1.0),
            "min": max(0.0, _num(el, "min", 0.0)), "max": _num(el, "max", 0.0)}))
    return out


def _clamp(v, s):
    if s["max"] and v > s["max"]:
        return s["max"]
    if v < s["min"]:
        return s["min"]
    return v


def volume(fx, props):
    """SGXmlSound::volume() for one sound entry (an ElementTree element) and a {property: value} dict."""
    vol, off, expr = 1.0, 0.0, False
    for kind, s in _entries(fx, "volume"):
        if kind == "expr":
            ev = table_value(s, props)
            if ev >= 0:
                vol *= ev
            expr = True
            continue
        if s["prop"]:
            if expr:
                continue
            v = props.get(s["prop"], 0.0)
        else:
            v = 1.0
        v = _clamp(v * s["factor"], s)
        if s["subtract"]:
            v = v + s["offset"]
            if v >= 0:
                vol *= v
        elif v >= 0:
            off += s["offset"]
            vol *= v
    return min(off + vol, 1.0)


def pitch(fx, props):
    """SGXmlSound::pitch() (no <random>)."""
    p, off, expr = 1.0, 0.0, False
    for kind, s in _entries(fx, "pitch"):
        if kind == "expr":
            p *= table_value(s, props)
            expr = True
            continue
        if s["prop"]:
            if expr:
                continue
            q = props.get(s["prop"], 0.0)
        else:
            q = 1.0
        q = _clamp(q * s["factor"], s)
        if s["subtract"]:
            p = s["offset"] - q
        else:
            off += s["offset"]
            p *= q
    return off + p
