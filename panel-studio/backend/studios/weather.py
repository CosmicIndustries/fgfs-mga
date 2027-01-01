"""Weather Studio logic (no Qt): live METAR and TAF, NOAA winds aloft, a METAR builder, and the weather fgfs-mga
flies next.

Live data comes from the same National Weather Service sources fgfs-mga uses at each start
(launcher/sky/live-metar.py: the Aviation Weather Center's data API, then NWS tgftp) and the same winds aloft
bulletins and cache (launcher/sky/winds-aloft.py, ~/.cache/fgfs-mga/windtemp-*.txt). Every answer is kept, so
the studio still shows the last report, with its age, when the network is gone.

What "fly it" means: the studio saves ~/.config/fgfs-mga/studio/weather.json. fgfs-mga reads it at launch
(launcher/studio/studio-args.py weather) and adds FlightGear's own options: --metar with real-weather fetch
off for a built METAR, and /environment/config/aloft/entry[0..4] with metar-updates-winds-aloft false for
your own winds aloft. "Live" leaves fgfs-mga's live weather and NOAA winds as they are.
"""
from __future__ import annotations

import gzip
import importlib.util
import json
import math
import re
import time
import urllib.error
import urllib.request
from fractions import Fraction
from pathlib import Path

from . import store

AGENT = "fgfs-mga Weather Studio (FlightGear)"
METAR_SOURCES = [
    ("aviationweather.gov", "https://aviationweather.gov/api/data/metar?ids={id}"),
    ("aviationweather.gov", "https://aviationweather.gov/api/site/metar?ids={id}"),
    ("NWS tgftp", "https://tgftp.nws.noaa.gov/data/observations/metar/stations/{id}.TXT"),
]
TAF_JSON_URL = "https://aviationweather.gov/api/data/taf?ids={id}&format=json"
TAF_NEAR_URL = "https://aviationweather.gov/api/data/taf?bbox={s:.2f},{w:.2f},{n:.2f},{e:.2f}&format=json"
TAF_SOURCES = [
    ("aviationweather.gov", "https://aviationweather.gov/api/data/taf?ids={id}"),
    ("aviationweather.gov", "https://aviationweather.gov/api/site/taf?ids={id}"),
    ("NWS tgftp", "https://tgftp.nws.noaa.gov/data/forecasts/taf/stations/{id}.TXT"),
]
# The JSON answer of the data API carries the station's position and name (used for the nearest winds aloft
# stations and the satellite sector). Its field names are read defensively; the raw report is decoded here.
INFO_URL = "https://aviationweather.gov/api/data/metar?ids={id}&format=json"
STATION_RE = re.compile(r"^[A-Z0-9]{3,4}$")
REPORT_RE = re.compile(r"\b([A-Z][A-Z0-9]{3}) (\d{6})Z\b")

# --------------------------------------------------------------------------------------------------- METAR

COVER = {"FEW": "few", "SCT": "scattered", "BKN": "broken", "OVC": "overcast", "VV": "sky hidden"}
WX_INTENSITY = {"-": "light", "+": "heavy", "VC": "nearby"}
WX_DESCRIPTOR = {"MI": "shallow", "PR": "partial", "BC": "patches of", "DR": "low drifting", "BL": "blowing",
                 "SH": "showers of", "TS": "thunderstorm", "FZ": "freezing"}
WX_PHENOMENA = {"DZ": "drizzle", "RA": "rain", "SN": "snow", "SG": "snow grains", "IC": "ice crystals",
                "PL": "ice pellets", "GR": "hail", "GS": "small hail", "UP": "unknown precipitation",
                "BR": "mist", "FG": "fog", "FU": "smoke", "VA": "volcanic ash", "DU": "dust", "SA": "sand",
                "HZ": "haze", "PY": "spray", "PO": "dust whirls", "SQ": "squalls", "FC": "funnel cloud",
                "SS": "sandstorm", "DS": "duststorm"}
WX_RE = re.compile(r"^(-|\+|VC)?(MI|PR|BC|DR|BL|SH|TS|FZ)?((?:DZ|RA|SN|SG|IC|PL|GR|GS|UP|BR|FG|FU|VA|DU|SA|HZ|PY|PO|SQ|FC|SS|DS)*)$")
WIND_RE = re.compile(r"^(\d{3}|VRB)(\d{2,3})(?:G(\d{2,3}))?(KT|MPS)$")
VARWIND_RE = re.compile(r"^(\d{3})V(\d{3})$")
CLOUD_RE = re.compile(r"^(FEW|SCT|BKN|OVC|VV)(\d{3}|///)(CB|TCU)?$")
TEMP_RE = re.compile(r"^(M?\d{2})/(M?\d{2})?$")


def _temp(s):
    return -int(s[1:]) if s.startswith("M") else int(s)


def _vis(tok):
    """'10SM', '1/2SM', 'M1/4SM', '3SM' -> statute miles (float), or None."""
    m = re.fullmatch(r"(M|P)?(\d+)?(?:/(\d+))?SM", tok)
    if not m or not m.group(2):
        return None
    if m.group(3):
        v = float(Fraction(int(m.group(2)), int(m.group(3))))
    else:
        v = float(m.group(2))
    return v


def flight_category(ceiling_ft, vis_sm):
    """FAA flight category: LIFR, IFR, MVFR or VFR (ceiling = lowest broken, overcast or sky-hidden layer)."""
    c = math.inf if ceiling_ft is None else ceiling_ft
    v = math.inf if vis_sm is None else vis_sm
    if c < 500 or v < 1:
        return "LIFR"
    if c < 1000 or v < 3:
        return "IFR"
    if c <= 3000 or v <= 5:
        return "MVFR"
    return "VFR"


def decode_metar(raw: str) -> dict:
    """Decode one METAR into plain fields. Unknown groups are listed, never guessed."""
    out = {"raw": raw.strip(), "station": "", "time": "", "wind_dir": None, "wind_kt": None, "gust_kt": None,
           "variable": False, "var_from": None, "var_to": None, "vis_sm": None, "vis_m": None, "cavok": False,
           "weather": [], "weather_text": [], "clouds": [], "temp_c": None, "dew_c": None, "altim_inhg": None,
           "altim_hpa": None, "ceiling_ft": None, "unknown": [], "auto": False}
    toks = raw.strip().replace("=", "").split()
    i = 0
    if i < len(toks) and toks[i] in ("METAR", "SPECI"):
        i += 1
    if i < len(toks) and re.fullmatch(r"[A-Z][A-Z0-9]{3}", toks[i]):
        out["station"] = toks[i]; i += 1
    if i < len(toks) and re.fullmatch(r"\d{6}Z", toks[i]):
        out["time"] = toks[i]; i += 1
    while i < len(toks):
        t = toks[i]
        if t == "RMK":
            out["remarks"] = " ".join(toks[i + 1:])
            break
        if t in ("AUTO", "COR"):
            out["auto"] = out["auto"] or t == "AUTO"
        elif WIND_RE.match(t):
            m = WIND_RE.match(t)
            k = 1.943844 if m.group(4) == "MPS" else 1.0
            out["variable"] = m.group(1) == "VRB"
            out["wind_dir"] = None if out["variable"] else int(m.group(1))
            out["wind_kt"] = round(int(m.group(2)) * k)
            out["gust_kt"] = round(int(m.group(3)) * k) if m.group(3) else None
        elif VARWIND_RE.match(t):
            m = VARWIND_RE.match(t)
            out["var_from"], out["var_to"] = int(m.group(1)), int(m.group(2))
        elif t == "CAVOK":
            out["cavok"] = True; out["vis_sm"] = 10.0; out["vis_m"] = 10000
        elif re.fullmatch(r"\d", t) and i + 1 < len(toks) and re.fullmatch(r"\d/\dSM", toks[i + 1]):
            out["vis_sm"] = int(t) + _vis(toks[i + 1]); i += 1
        elif t.endswith("SM") and _vis(t) is not None:
            out["vis_sm"] = _vis(t)
        elif re.fullmatch(r"\d{4}", t) and out["vis_sm"] is None and out["temp_c"] is None:
            out["vis_m"] = int(t)
            out["vis_sm"] = 10.0 if t == "9999" else round(int(t) / 1609.344, 2)
        elif re.fullmatch(r"R\d{2}[LCR]?/.+", t):
            pass                                   # runway visual range: shown in the raw report
        elif t in ("CLR", "SKC", "NSC", "NCD"):
            out["clouds"] = []
        elif CLOUD_RE.match(t):
            m = CLOUD_RE.match(t)
            ft = None if m.group(2) == "///" else int(m.group(2)) * 100
            out["clouds"].append({"cover": m.group(1), "ft": ft, "type": m.group(3) or ""})
            if m.group(1) in ("BKN", "OVC", "VV") and ft is not None and out["ceiling_ft"] is None:
                out["ceiling_ft"] = ft
        elif TEMP_RE.match(t):
            m = TEMP_RE.match(t)
            out["temp_c"] = _temp(m.group(1))
            out["dew_c"] = _temp(m.group(2)) if m.group(2) else None
        elif re.fullmatch(r"A\d{4}", t):
            out["altim_inhg"] = int(t[1:]) / 100.0
            out["altim_hpa"] = round(out["altim_inhg"] * 33.8639)
        elif re.fullmatch(r"Q\d{4}", t):
            out["altim_hpa"] = int(t[1:])
            out["altim_inhg"] = round(out["altim_hpa"] / 33.8639, 2)
        elif t and WX_RE.match(t) and (WX_RE.match(t).group(3) or WX_RE.match(t).group(2) == "TS"):
            m = WX_RE.match(t)
            words = []
            if m.group(1):
                words.append(WX_INTENSITY[m.group(1)])
            if m.group(2):
                words.append(WX_DESCRIPTOR[m.group(2)])
            ph = m.group(3)
            words += [WX_PHENOMENA[ph[k:k + 2]] for k in range(0, len(ph), 2)]
            out["weather"].append(t)
            out["weather_text"].append(" ".join(words))
        else:
            out["unknown"].append(t)
        i += 1
    out["category"] = flight_category(out["ceiling_ft"], out["vis_sm"])
    out["summary"] = summary(out)
    return out


def summary(d: dict) -> str:
    """One plain line: wind, visibility, sky, temperature, altimeter."""
    parts = []
    if d.get("wind_kt") is not None:
        if d["wind_kt"] == 0:
            parts.append("wind calm")
        else:
            w = "variable" if d.get("variable") else "%03d°" % d["wind_dir"]
            parts.append("wind %s at %d kt" % (w, d["wind_kt"]) + (", gusts %d" % d["gust_kt"] if d.get("gust_kt") else ""))
    if d.get("vis_sm") is not None:
        v = d["vis_sm"]
        parts.append("visibility %s SM" % (("%g" % v) if v >= 1 else str(Fraction(v).limit_denominator(8))))
    if d.get("weather_text"):
        parts.append(", ".join(d["weather_text"]))
    if d.get("clouds"):
        parts.append(", ".join("%s %s ft%s" % (COVER[c["cover"]], "?" if c["ft"] is None else format(c["ft"], ","),
                                               " " + c["type"] if c["type"] else "") for c in d["clouds"]))
    elif d.get("raw"):
        parts.append("sky clear")
    if d.get("temp_c") is not None:
        parts.append("%d°C" % d["temp_c"] + (" dew point %d°C" % d["dew_c"] if d.get("dew_c") is not None else ""))
    if d.get("altim_inhg") is not None:
        parts.append("altimeter %.2f" % d["altim_inhg"])
    return "; ".join(parts)


VIS_STEPS = [0.25, 0.5, 0.75, 1, 1.5, 2, 2.5, 3, 4, 5, 6, 7, 8, 9, 10]


def _vis_token(v: float) -> str:
    v = min(VIS_STEPS, key=lambda s: abs(s - v))
    whole, frac = int(v), Fraction(v - int(v)).limit_denominator(4)
    if v < 1:
        return "%sSM" % frac
    if frac:
        return "%d %sSM" % (whole, frac)
    return "%dSM" % whole


def _t(c: int) -> str:
    return ("M%02d" % -c) if c < 0 else "%02d" % c


def build_metar(f: dict) -> str:
    """A METAR from builder fields: station, wind_dir (or 'VRB'), wind_kt, gust_kt, vis_sm, weather (list of
    codes like '-RA'), clouds ([{cover, ft, type}]), temp_c, dew_c, altim_inhg. The time is now (UTC)."""
    st = str(f.get("station") or "KEZM").upper()
    if not STATION_RE.fullmatch(st) or len(st) != 4:
        raise ValueError("station must be a 4-letter ICAO code")
    tm = time.gmtime(f["epoch"]) if f.get("epoch") else time.gmtime()
    out = ["METAR", st, "%02d%02d%02dZ" % (tm.tm_mday, tm.tm_hour, tm.tm_min)]
    kt = int(round(float(f.get("wind_kt") or 0)))
    gust = int(round(float(f.get("gust_kt") or 0)))
    if not 0 <= kt <= 150 or (gust and not kt < gust <= 199):
        raise ValueError("wind must be 0-150 kt and gusts above the wind")
    if kt == 0:
        out.append("00000KT")
    else:
        d = f.get("wind_dir")
        dd = "VRB" if str(d).upper() == "VRB" else "%03d" % (((int(round(float(d))) - 1) % 360) + 1)
        out.append("%s%02d%sKT" % (dd, kt, "G%02d" % gust if gust else ""))
    out.append(_vis_token(float(f.get("vis_sm", 10))))
    for w in f.get("weather") or []:
        w = str(w).upper()
        m = WX_RE.match(w)
        if not w or not m or not (m.group(3) or m.group(2) == "TS"):
            raise ValueError("weather code %r is not a METAR weather group" % w)
        out.append(w)
    clouds = sorted(f.get("clouds") or [], key=lambda c: c["ft"])
    if not clouds:
        out.append("CLR")
    for c in clouds[:4]:
        cov = str(c["cover"]).upper()
        if cov not in COVER:
            raise ValueError("cloud cover %r" % cov)
        ft = int(round(float(c["ft"]) / 100.0))
        if not 0 <= ft <= 999:
            raise ValueError("cloud base out of range")
        typ = str(c.get("type") or "").upper()
        if typ not in ("", "CB", "TCU"):
            raise ValueError("cloud type %r" % typ)
        out.append("%s%03d%s" % (cov, ft, typ))
    t, dw = int(round(float(f.get("temp_c", 15)))), int(round(float(f.get("dew_c", 5))))
    if dw > t or not -60 <= t <= 60:
        raise ValueError("dew point must be at or below the temperature (-60 to 60 °C)")
    out.append("%s/%s" % (_t(t), _t(dw)))
    a = float(f.get("altim_inhg", 29.92))
    if not 27.5 <= a <= 31.5:
        raise ValueError("altimeter 27.50-31.50 inHg")
    out.append("A%04d" % round(a * 100))
    return " ".join(out)


# A few practice weathers to start from. Each is built at the chosen station when used.
PRESETS = [
    {"id": "calm-vfr", "title": "Calm, clear", "wind_dir": 0, "wind_kt": 0, "vis_sm": 10, "clouds": [],
     "temp_c": 15, "dew_c": 5, "altim_inhg": 29.92, "weather": []},
    {"id": "crosswind", "title": "Gusty crosswind, 15 G25 kt", "wind_dir": 290, "wind_kt": 15, "gust_kt": 25,
     "vis_sm": 10, "clouds": [{"cover": "SCT", "ft": 4500}], "temp_c": 18, "dew_c": 6, "altim_inhg": 30.02, "weather": []},
    {"id": "mvfr", "title": "Marginal VFR, low broken deck", "wind_dir": 180, "wind_kt": 8, "vis_sm": 5,
     "clouds": [{"cover": "BKN", "ft": 2500}, {"cover": "OVC", "ft": 6000}], "temp_c": 16, "dew_c": 13,
     "altim_inhg": 29.86, "weather": ["BR"]},
    {"id": "ifr-fog", "title": "IFR, fog at 1/2 mile", "wind_dir": 0, "wind_kt": 0, "vis_sm": 0.5,
     "clouds": [{"cover": "VV", "ft": 200}], "temp_c": 9, "dew_c": 9, "altim_inhg": 30.12, "weather": ["FG"]},
    {"id": "rain", "title": "Rain under an overcast", "wind_dir": 140, "wind_kt": 12, "vis_sm": 3,
     "clouds": [{"cover": "BKN", "ft": 1500}, {"cover": "OVC", "ft": 3000}], "temp_c": 14, "dew_c": 12,
     "altim_inhg": 29.74, "weather": ["RA"]},
    {"id": "thunderstorm", "title": "Thunderstorm nearby", "wind_dir": 230, "wind_kt": 18, "gust_kt": 32,
     "vis_sm": 4, "clouds": [{"cover": "SCT", "ft": 3000}, {"cover": "BKN", "ft": 5000, "type": "CB"}],
     "temp_c": 29, "dew_c": 22, "altim_inhg": 29.80, "weather": ["+TSRA"]},
]


# --------------------------------------------------------------------------------------------------- network

def _ask(url: str, timeout: float = 6.0):
    """(status, text). status 0 = not reached; never raises."""
    req = urllib.request.Request(url, headers={"User-Agent": AGENT})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read(262144).decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, "HTTP %d" % e.code
    except urllib.error.URLError as e:
        return 0, ("not reached: " + str(e.reason))[:100]
    except Exception as e:                      # timeout and the rest
        return 0, "not reached: " + e.__class__.__name__


def check_station(station: str) -> str:
    s = (station or "").strip().upper()
    if not STATION_RE.fullmatch(s):
        raise ValueError("a station is 3 or 4 letters or digits, like KEZM")
    return s


def fetch_metar(station: str, fetch=_ask, offline=False) -> dict:
    """Latest METAR for a station from the first source that answers (the order fgfs-mga's launch uses).
    -> {raw, source, age, live, note}. Offline, or when nothing answers, the last saved report."""
    st = check_station(station)
    why = []
    if not offline:
        for name, tpl in METAR_SOURCES:
            status, body = fetch(tpl.format(id=st))
            if status == 200:
                lines = [ln.strip() for ln in body.splitlines() if REPORT_RE.search(ln) and REPORT_RE.search(ln).group(1) == st]
                if lines:
                    store.cache_put("metar-%s.txt" % st, lines[0] + "\n# " + name + "\n")
                    return {"raw": lines[0], "source": name, "age": 0.0, "live": True,
                            "note": "live from %s" % name}
                why.append("%s: no report for %s" % (name, st))
            else:
                why.append("%s: %s" % (name, body if status == 0 else "HTTP %d" % status))
    text, age = store.cache_get("metar-%s.txt" % st)
    note = "offline" if offline else ("; ".join(dict.fromkeys(why)) or "no answer")
    if text:
        raw, _, src = text.partition("\n# ")
        return {"raw": raw.strip(), "source": src.strip(), "age": age, "live": False,
                "note": "saved report from %s (%s), %s" % (src.strip() or "earlier", store.age_text(age), note)}
    return {"raw": "", "source": "", "age": None, "live": False, "note": "no report yet; " + note}


def fetch_taf(station: str, fetch=_ask, offline=False) -> dict:
    """The station's TAF -> {lines, raw, source, age, live}: live from the first source that answers, else the
    saved copy. `raw` is the whole TAF on one line, for taf.decode_taf()."""
    d = _fetch_taf(station, fetch, offline)
    d["raw"] = " ".join(d["lines"])
    return d


def _fetch_taf(station: str, fetch=_ask, offline=False) -> dict:
    st = check_station(station)
    if not offline:
        for name, tpl in TAF_SOURCES:
            status, body = fetch(tpl.format(id=st))
            if status == 200 and ("TAF" in body or re.search(r"\b%s\b" % st, body)):
                text = taf_lines(body, st)
                if text:
                    store.cache_put("taf-%s.txt" % st, "\n".join(text) + "\n# " + name + "\n")
                    return {"lines": text, "source": name, "age": 0.0, "live": True}
    cached, age = store.cache_get("taf-%s.txt" % st)
    if cached:
        body, _, src = cached.partition("\n# ")
        return {"lines": body.splitlines(), "source": src.strip(), "age": age, "live": False}
    return {"lines": [], "source": "", "age": None, "live": False}


def taf_lines(body: str, station: str) -> list[str]:
    """The station's TAF, one line per change group (FM, TEMPO, BECMG, PROB) for reading."""
    flat = " ".join(body.split())
    m = re.search(r"(?:TAF (?:AMD |COR )?)?%s (?:\d{6}Z )?\d{4}/\d{4}.*?(?=(?: TAF )|$)" % re.escape(station), flat)
    if not m:
        return []
    text = m.group(0).strip()
    return [p.strip() for p in re.split(r"(?<!PROB\d\d) (?=FM\d{6}|TEMPO |BECMG |PROB\d{2} )", text) if p.strip()]


def fetch_tafs_near(lat: float, lon: float, radius_nm: float = 150.0, fetch=_ask, offline=False, now=None) -> dict:
    """Every current TAF within radius_nm, from aviationweather.gov's data API (a lat/lon box, then the
    distance), decoded; military ones (written in the military code: QNH ... INS, TX/TN, 5 and 6 groups)
    first, nearest first. Live, else the last saved list. -> {tafs: [...], source, age, live, note}."""
    from . import taf as T
    if lat is None or lon is None:
        return {"tafs": [], "source": "", "age": None, "live": False, "note": "no position for the station yet"}
    key = "tafs-near-%+.0f%+.0f.json" % (lat, lon)
    rows, live, note, age = None, False, "", 0.0
    if not offline:
        dlat = radius_nm / 60.0
        dlon = radius_nm / (60.0 * max(0.2, math.cos(math.radians(lat))))
        status, body = fetch(TAF_NEAR_URL.format(s=lat - dlat, w=lon - dlon, n=lat + dlat, e=lon + dlon))
        if status == 200:
            try:
                data = json.loads(body)
                rows = [r for r in data if isinstance(r, dict) and r.get("rawTAF")] if isinstance(data, list) else None
            except ValueError:
                rows = None
            if rows is not None:
                live = True
                store.cache_put(key, json.dumps(rows))
        note = "" if live else ("aviationweather.gov: %s" % (body if status == 0 else "HTTP %d" % status))
    if rows is None:
        text, age = store.cache_get(key)
        try:
            rows = json.loads(text) if text else []
        except ValueError:
            rows = []
        note = ("saved list (%s)" % store.age_text(age) if text else "no list yet") + ("; offline" if offline else
                                                                                       "; " + note if note else "")
    out = []
    for r in rows:
        try:
            rlat, rlon = float(r["lat"]), float(r["lon"])
        except (KeyError, TypeError, ValueError):
            continue
        nm = gc_nm(lat, lon, rlat, rlon)
        if nm > radius_nm:
            continue
        d = T.decode_taf(str(r["rawTAF"]), now)
        out.append({"id": str(r.get("icaoId") or d["station"]), "name": str(r.get("name") or ""),
                    "nm": round(nm), "lat": rlat, "lon": rlon,
                    "elev_ft": round(float(r["elev"]) * 3.28084) if r.get("elev") is not None else None,
                    "military": d["military"], "raw": d["raw"], "lines": taf_lines(d["raw"], d["station"]) or [d["raw"]],
                    "summary": T.military_summary(d, now) if d["military"] else [],
                    "problems": d["problems"], "unknown": d["unknown"]})
    out.sort(key=lambda t: (not t["military"], t["nm"]))
    return {"tafs": out, "source": "aviationweather.gov", "age": 0.0 if live else age, "live": live,
            "note": "live from aviationweather.gov" if live else note}


def station_info(station: str, fetch=_ask, offline=False, fg_root: str | None = None) -> dict:
    """{id, lat, lon, name, elev_m, source}. From the data API's JSON (kept), else FlightGear's own airport
    files under fg_root, else unknown (lat/lon None)."""
    st = check_station(station)
    known = store.read_json(store.cache_dir() / "stations.json", {}) or {}
    if st in known:
        return known[st]
    info = None
    if not offline:
        status, body = fetch(INFO_URL.format(id=st))
        if status == 200:
            try:
                data = json.loads(body)
                row = data[0] if isinstance(data, list) and data else (data if isinstance(data, dict) else None)
                if row and row.get("lat") is not None and row.get("lon") is not None:
                    info = {"id": st, "lat": float(row["lat"]), "lon": float(row["lon"]),
                            "name": str(row.get("name") or ""), "elev_m": row.get("elev"), "source": "aviationweather.gov"}
            except (ValueError, TypeError, KeyError):
                info = None
    if info is None and fg_root:
        pos = airport_position(st, fg_root)
        if pos:
            info = {"id": st, "lat": pos[0], "lon": pos[1], "name": "", "elev_m": None, "source": "FlightGear airport data"}
    if info is None:
        return {"id": st, "lat": None, "lon": None, "name": "", "elev_m": None, "source": ""}
    known[st] = info
    store.write_json(store.cache_dir() / "stations.json", known)
    return info


def airport_position(icao: str, fg_root: str):
    """(lat, lon) of an airport from FlightGear's own Airports/I/C/A/ICAO.threshold.xml (mean of the runway
    ends), or None. FlightGear and TerraSync keep these files; nothing is downloaded."""
    if len(icao) < 3:
        return None
    rel = Path("Airports", icao[0], icao[1], icao[2], icao + ".threshold.xml")
    for base in (Path(fg_root), Path.home() / ".fgfs" / "TerraSync"):
        p = base / rel
        if p.is_file():
            lats = [float(x) for x in re.findall(r"<lat>([-\d.]+)</lat>", p.read_text(errors="replace"))]
            lons = [float(x) for x in re.findall(r"<lon>([-\d.]+)</lon>", p.read_text(errors="replace"))]
            if lats and lons:
                return sum(lats) / len(lats), sum(lons) / len(lons)
    return None


# --------------------------------------------------------------------------------------------------- winds

def _winds_module():
    """launcher/sky/winds-aloft.py from this checkout: the studio reads bulletins exactly as fgfs-mga does."""
    root = store.repo_root()
    if not root:
        return None
    path = root / "launcher" / "sky" / "winds-aloft.py"
    if not path.is_file():
        return None
    spec = importlib.util.spec_from_file_location("mga_winds_aloft", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def regions_for(lat, lon) -> list[str]:
    if lat is not None and lon is not None:
        if lat > 50 and lon < -129:
            return ["alaska"]
        if 15 < lat < 25 and -165 < lon < -150:
            return ["hawaii"]
    return ["all"]


def load_bulletins(regions, offline=False, now=None):
    """-> (bulletins [(valid, from, to, stations)], note). Same cache files and parser as the launcher's."""
    mod = _winds_module()
    if mod is None:
        return [], "winds-aloft.py not found next to this Panel Studio (needs the fgfs-mga checkout)"
    cache = store.launcher_cache_dir()
    cache.mkdir(parents=True, exist_ok=True)
    merged, ages = {}, []
    for fc in mod.FORECASTS:
        for r in regions:
            if not mod.region_ok(r):
                continue
            p = cache / ("windtemp-%s-%s.txt" % (r, fc))
            if offline:
                text, mtime = (p.read_text(errors="replace"), p.stat().st_mtime) if p.is_file() else ("", 0)
            else:
                text, mtime = mod.fetch(cache, r, fc)
            if mtime:
                ages.append(time.time() - mtime)
            for v, a, b, st in mod.parse(text, mtime or time.time()):
                m = merged.setdefault((v, a, b), {})
                for k, lv in st.items():
                    m.setdefault(k, lv)
    out = [(k[0], k[1], k[2], st) for k, st in sorted(merged.items())]
    if not out:
        return [], "no winds aloft bulletin saved yet" + ("" if offline else " and aviationweather.gov did not answer")
    return out, "bulletins fetched %s" % store.age_text(min(ages) if ages else None)


def pick_bulletin(bulletins, t):
    """The forecast for use at t; the shortest lead time if windows overlap (as mga-winds.nas picks)."""
    best = None
    for b in bulletins:
        if b[1] <= t < b[2] and b[3] and (best is None or b[0] < best[0]):
            best = b
    return best


def gc_nm(lat1, lon1, lat2, lon2):
    r = math.radians
    a = math.sin(r(lat2 - lat1) / 2)
    b = math.sin(r(lon2 - lon1) / 2)
    h = a * a + math.cos(r(lat1)) * math.cos(r(lat2)) * b * b
    return 2 * 6371000 * math.asin(min(1.0, math.sqrt(h))) / 1852.0


def blend(near, ft):
    """mga-winds.nas's blend: up to 3 nearest stations with that level, inverse distance squared on the wind
    vector. near = [(levels, distance_nm, id)], nearest first. -> (dir, kt) or None."""
    u = v = w = 0.0
    n = 0
    for levels, dist, _ in near:
        if n >= 3:
            break
        if ft not in levels:
            continue
        d, kt = levels[ft][0], levels[ft][1]
        if dist < 5:
            if n == 0:
                return float(d), float(kt)
            break
        wt = 1.0 / (dist * dist)
        u += wt * kt * math.sin(math.radians(d))
        v += wt * kt * math.cos(math.radians(d))
        w += wt
        n += 1
    if w == 0:
        return None
    u, v = u / w, v / w
    kt = math.hypot(u, v)
    return (0.0 if kt < 0.5 else (math.degrees(math.atan2(u, v)) + 360) % 360), kt


def window(levels, alt_ft, size=5):
    """The five forecast levels FlightGear gets around an altitude (two below, three above)."""
    if len(levels) <= size:
        return list(levels)
    k = 0
    while k < len(levels) and levels[k] <= alt_ft:
        k += 1
    s = max(0, min(len(levels) - size, k - 2))
    return list(levels[s:s + size])


_NAV_CACHE: dict = {}


def vor_positions(fg_root: str) -> dict:
    """VOR ident -> [(lat, lon)] from FlightGear's Navaids/nav.dat(.gz) (the file findNavaidsByID reads)."""
    key = str(fg_root)
    if key in _NAV_CACHE:
        return _NAV_CACHE[key]
    out: dict = {}
    for name in ("nav.dat.gz", "nav.dat"):
        p = Path(fg_root) / "Navaids" / name
        if not p.is_file():
            continue
        opener = gzip.open if name.endswith(".gz") else open
        with opener(p, "rt", encoding="latin-1", errors="replace") as fh:
            for line in fh:
                f = line.split()
                if len(f) > 8 and f[0] == "3":
                    try:
                        out.setdefault(f[7], []).append((float(f[1]), float(f[2])))
                    except ValueError:
                        continue
        break
    _NAV_CACHE[key] = out
    return out


def nearest_stations(bulletin, lat, lon, fg_root, range_nm=250.0):
    """[(levels, distance_nm, id)] within range, nearest first, and the ids that could not be placed."""
    vors = vor_positions(fg_root) if fg_root else {}
    near, missing = [], []
    for sid, levels in bulletin[3].items():
        cands = vors.get(sid) or []
        if not cands:
            pos = airport_position("K" + sid, fg_root) if fg_root else None
            cands = [pos] if pos else []
        if not cands:
            missing.append(sid)
            continue
        d = min(gc_nm(lat, lon, c[0], c[1]) for c in cands)
        if d <= range_nm:
            near.append((levels, d, sid))
    near.sort(key=lambda x: x[1])
    return near, missing


def winds_table(lat, lon, alt_ft, fg_root, offline=False, now=None, regions=None):
    """What mga-winds.nas would give FlightGear here and now: {status, valid, stations, rows, aloft}.
    rows: every forecast level with each of the nearest stations and the blend; aloft: the five entries."""
    now = time.time() if now is None else now
    if lat is None or lon is None:
        return {"status": "station position unknown (fetch its METAR once online, or check the station)", "rows": [],
                "aloft": [], "stations": [], "valid": ""}
    bulletins, note = load_bulletins(regions or regions_for(lat, lon), offline=offline, now=now)
    b = pick_bulletin(bulletins, now)
    if b is None:
        why = note if not bulletins else "no forecast is valid right now (%s); FlightGear's own upper winds" % note
        return {"status": why, "rows": [], "aloft": [], "stations": [], "valid": ""}
    near, missing = nearest_stations(b, lat, lon, fg_root)
    if not near:
        return {"status": "no NOAA station within 250 nm: FlightGear's own upper winds", "rows": [], "aloft": [],
                "stations": [], "valid": time.strftime("%d %H%MZ", time.gmtime(b[0]))}
    levels = sorted({ft for s in near[:3] for ft in s[0]})
    rows = []
    for ft in levels:
        row = {"ft": ft, "cells": []}
        for lv, _, _ in near[:3]:
            c = lv.get(ft)
            row["cells"].append("" if c is None else ("calm" if c[1] == 0 else "%03d° %d kt" % (c[0], c[1])) +
                                ("" if c[2] is None else " %+d°C" % c[2]))
        bl = blend(near, ft)
        row["blend"] = "" if bl is None else ("calm" if bl[1] < 0.5 else "%03d° %d kt" % (round(bl[0]) % 360, round(bl[1])))
        rows.append(row)
    aloft = []
    win = window(levels, alt_ft)
    top = None
    for ft in win:
        bl = blend(near, ft) or top or (0.0, 0.0)
        top = bl
        aloft.append({"ft": ft, "dir": round(bl[0]) % 360, "kt": round(bl[1])})
    return {"status": "NOAA forecast valid %s, %s" % (time.strftime("%d %H%MZ", time.gmtime(b[0])), note),
            "valid": time.strftime("%d %H%MZ", time.gmtime(b[0])),
            "stations": ["%s %.0f nm" % (s[2], s[1]) for s in near[:3]], "rows": rows, "aloft": aloft,
            "unplaced": missing}


# --------------------------------------------------------------------------------------------------- satellite

# GOES ABI GeoColor sector images from NOAA's STAR site (public US government imagery). The bounds are rough
# boxes to pick a default sector for a station; any sector can be chosen by hand.
GOES_URL = "https://cdn.star.nesdis.noaa.gov/{sat}/ABI/SECTOR/{sector}/GEOCOLOR/600x600.jpg"
SECTORS = [
    {"id": "se", "sat": "GOES19", "title": "Southeast", "box": (24, 37.5, -92, -75)},
    {"id": "ne", "sat": "GOES19", "title": "Northeast", "box": (37.5, 48, -82, -66)},
    {"id": "cgl", "sat": "GOES19", "title": "Great Lakes", "box": (38, 50, -93, -77)},
    {"id": "smv", "sat": "GOES19", "title": "Southern Mississippi Valley", "box": (28, 38, -100, -85)},
    {"id": "umv", "sat": "GOES19", "title": "Upper Mississippi Valley", "box": (38, 50, -103, -88)},
    {"id": "sp", "sat": "GOES19", "title": "Southern Plains", "box": (25, 38, -108, -93)},
    {"id": "sr", "sat": "GOES18", "title": "Southern Rockies", "box": (31, 42, -115, -100)},
    {"id": "nr", "sat": "GOES18", "title": "Northern Rockies", "box": (40, 50, -118, -100)},
    {"id": "psw", "sat": "GOES18", "title": "Pacific Southwest", "box": (30, 42, -125, -112)},
    {"id": "pnw", "sat": "GOES18", "title": "Pacific Northwest", "box": (40, 50, -128, -114)},
    {"id": "car", "sat": "GOES19", "title": "Caribbean", "box": (10, 24, -90, -60)},
]
SKYNET_WX = "https://cosmicindustries.github.io/skynet-wx.html"


def sector_for(lat, lon) -> dict:
    if lat is not None and lon is not None:
        for s in SECTORS:
            a, b, c, d = s["box"]
            if a <= lat <= b and c <= lon <= d:
                return s
    return SECTORS[0]


def fetch_satellite(sector_id: str, offline=False, fetch_bytes=None) -> dict:
    """{path, age, live, note}: the latest GeoColor image for a sector, kept for offline use."""
    s = next((x for x in SECTORS if x["id"] == sector_id), None)
    if s is None:
        raise ValueError("unknown sector")
    path = store.cache_dir() / ("goes-%s.jpg" % s["id"])
    note = "offline"
    if not offline:
        url = GOES_URL.format(sat=s["sat"], sector=s["id"])
        try:
            data = fetch_bytes(url) if fetch_bytes else _get_bytes(url)
            if data[:3] != b"\xff\xd8\xff":
                raise ValueError("not a JPEG")
            path.parent.mkdir(parents=True, exist_ok=True)
            tmp = path.with_suffix(".part")
            tmp.write_bytes(data)
            tmp.replace(path)
            return {"path": str(path), "age": 0.0, "live": True, "note": "%s %s, live from NOAA STAR" % (s["sat"], s["title"])}
        except Exception as e:
            note = "NOAA STAR not reached (%s)" % e.__class__.__name__
    if path.is_file():
        age = time.time() - path.stat().st_mtime
        return {"path": str(path), "age": age, "live": False,
                "note": "%s %s, saved image (%s); %s" % (s["sat"], s["title"], store.age_text(age), note)}
    return {"path": "", "age": None, "live": False, "note": "no image saved yet; " + note}


def _get_bytes(url, limit=4 * 1024 * 1024):
    req = urllib.request.Request(url, headers={"User-Agent": AGENT})
    with urllib.request.urlopen(req, timeout=10) as r:
        data = r.read(limit + 1)
    if len(data) > limit:
        raise ValueError("image over 4 MiB")
    return data


# --------------------------------------------------------------------------------------------------- next flight

APPLY_MODES = ("off", "next", "always")
WEATHER_MODES = ("live", "metar")
WINDS_MODES = ("noaa", "flightgear", "custom")


def default_plan() -> dict:
    return {"version": 1, "apply": "off", "weather": "live", "metar": "", "winds": "noaa", "aloft": [],
            "taf_turbulence": False, "taf_station": ""}


def plan_path() -> Path:
    return store.config_dir() / "weather.json"


def load_plan() -> dict:
    p = store.read_json(plan_path(), None)
    try:
        return validate_plan(p) if p else default_plan()
    except ValueError:
        return default_plan()


def validate_plan(p: dict) -> dict:
    """Checked copy of a weather plan; raises ValueError. Only these fields, only these values."""
    if not isinstance(p, dict):
        raise ValueError("not a plan")
    out = default_plan()
    if p.get("apply") not in APPLY_MODES or p.get("weather") not in WEATHER_MODES or p.get("winds") not in WINDS_MODES:
        raise ValueError("apply/weather/winds value")
    out.update(apply=p["apply"], weather=p["weather"], winds=p["winds"])
    if p["weather"] == "metar":
        raw = str(p.get("metar") or "").strip()
        d = decode_metar(raw)
        if not d["station"] or d["unknown"] or not re.fullmatch(r"[A-Z0-9 /+\-]+", raw) or len(raw) > 200:
            raise ValueError("the METAR has groups FlightGear may not read: %s" % " ".join(d["unknown"]))
        out["metar"] = raw
    aloft = []
    if p["winds"] == "custom":
        for e in (p.get("aloft") or [])[:5]:
            try:
                ft, d, kt = int(e["ft"]), int(e["dir"]), int(e["kt"])
            except (KeyError, TypeError, ValueError):
                raise ValueError("each winds aloft level needs a height (ft), a direction (dir) and a speed (kt)")
            if not (0 <= ft <= 60000 and 0 <= d <= 360 and 0 <= kt <= 250):
                raise ValueError("winds aloft entry out of range")
            aloft.append({"ft": ft, "dir": d % 360, "kt": kt})
        if len(aloft) < 2:
            raise ValueError("give at least two winds aloft levels")
        aloft.sort(key=lambda e: e["ft"])
        if len({e["ft"] for e in aloft}) != len(aloft):
            raise ValueError("two winds aloft levels at the same height")
    out["aloft"] = aloft
    if p.get("taf_turbulence"):
        out["taf_turbulence"] = True
        out["taf_station"] = check_station(str(p.get("taf_station") or ""))
    return out


def taf_sim_args(station: str, now=None, fetch=_ask, offline=False) -> tuple[list[str], str]:
    """FlightGear properties for the turbulence layers the station's TAF forecasts at `now` (its 5-groups,
    prevailing conditions; TEMPO left out), for launcher/sky/mga-taf.nas, and one line saying what was used.
    The TAF is fetched live (one request gives the text, position and field elevation), else the saved copy
    if it is still valid."""
    from datetime import datetime, timezone
    from . import taf as T
    st = check_station(station)
    now = now or datetime.now(timezone.utc)
    row, src = None, "live"
    if not offline:
        status, body = fetch(TAF_JSON_URL.format(id=st))
        if status == 200:
            try:
                data = json.loads(body)
                row = next((r for r in data if isinstance(r, dict) and r.get("rawTAF")), None) if isinstance(data, list) else None
            except ValueError:
                row = None
            if row:
                store.cache_put("taf-json-%s.json" % st, json.dumps(row))
    if row is None:
        text, age = store.cache_get("taf-json-%s.json" % st)
        try:
            row = json.loads(text) if text else None
        except ValueError:
            row = None
        src = "saved copy (%s)" % store.age_text(age) if row else ""
    if not row:
        return [], "%s's TAF: none to be had, so no TAF turbulence" % st
    d = T.decode_taf(str(row["rawTAF"]), now)
    p = T.prevailing(d, now)
    if p["note"]:
        return [], "%s's TAF (%s): %s, so no TAF turbulence" % (st, src, p["note"])
    layers = T.sim_turbulence(d, now)
    try:
        lat, lon = float(row["lat"]), float(row["lon"])
        elev_ft = float(row["elev"]) * 3.28084 if row.get("elev") is not None else None
    except (KeyError, TypeError, ValueError):
        return [], "%s's TAF has no station position, so no TAF turbulence" % st
    if not layers:
        return [], "%s's TAF (%s): no turbulence layers forecast now" % (st, src)
    args = ["--prop:string:/environment/mga-taf/station=%s" % st,
            "--prop:string:/environment/mga-taf/issued=%s" % (d["issued"] or ""),
            "--prop:double:/environment/mga-taf/lat=%.5f" % lat, "--prop:double:/environment/mga-taf/lon=%.5f" % lon,
            "--prop:int:/environment/mga-taf/layer-count=%d" % len(layers)]
    if elev_ft is not None:
        args.append("--prop:double:/environment/mga-taf/elev-ft=%.0f" % elev_ft)
    for i, L in enumerate(layers[:8]):
        args += ["--prop:double:/environment/mga-taf/layer[%d]/base-agl-ft=%d" % (i, L["base_agl_ft"]),
                 "--prop:double:/environment/mga-taf/layer[%d]/top-agl-ft=%d" % (i, L["top_agl_ft"]),
                 "--prop:double:/environment/mga-taf/layer[%d]/magnitude-norm=%.3f" % (i, L["magnitude"])]
    what = "; ".join(T.layer_text(L) for L in layers[:3])
    return args, "%s's TAF turbulence (%s): %s" % (st, src, what)


def save_plan(p: dict) -> dict:
    checked = validate_plan(p)
    store.write_json(plan_path(), checked)
    return checked


def plan_args(p: dict) -> list[str]:
    """FlightGear options for a checked plan (what studio-args.py prints for fgfs-mga)."""
    p = validate_plan(p)
    if p["apply"] == "off":
        return []
    args = []
    if p["weather"] == "metar":
        args += ["--disable-real-weather-fetch", "--metar=" + p["metar"]]
    if p["winds"] == "flightgear":
        args += ["--no-winds-aloft"]              # fgfs-mga's own word: FlightGear's guess, not NOAA's
    elif p["winds"] == "custom":
        args += ["--no-winds-aloft", "--prop:bool:/environment/params/metar-updates-winds-aloft=false"]
        entries = p["aloft"] + [p["aloft"][-1]] * (5 - len(p["aloft"]))
        for i, e in enumerate(entries[:5]):
            ft = e["ft"] if i < len(p["aloft"]) else p["aloft"][-1]["ft"] + 1000 * (i - len(p["aloft"]) + 1)
            args += ["--prop:double:/environment/config/aloft/entry[%d]/elevation-ft=%d" % (i, ft),
                     "--prop:double:/environment/config/aloft/entry[%d]/wind-from-heading-deg=%d" % (i, e["dir"]),
                     "--prop:double:/environment/config/aloft/entry[%d]/wind-speed-kt=%d" % (i, e["kt"])]
    return args
