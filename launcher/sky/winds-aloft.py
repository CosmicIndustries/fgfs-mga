#!/usr/bin/env python3
"""winds-aloft.py CACHE_DIR OUT_FILE [REGIONS]: NOAA winds aloft for fgfs-mga's mga-winds.nas.

Fetches the National Weather Service winds and temperatures aloft forecasts (the "FB" or "FD" text
bulletins: 6, 12 and 24 hour forecasts, 3,000 to 39,000 ft) from the Aviation Weather Center's public
data API (https://aviationweather.gov/data/api/, US government data, no account; requests are limited
to 100 a minute, this makes at most 3 per region an hour). Writes OUT_FILE for the Nasal module:

    B|bulletin|valid_epoch|use_from_epoch|use_to_epoch        one line per forecast bulletin
    S|bulletin|ID|ft/dir/kt/temp;ft/dir/kt/temp;...           one line per station

dir is where the wind blows from (degrees true), kt its speed; a calm/light-and-variable level ("9900")
is dir 0, kt 0; temp is degrees C or empty (the bulletins give none at 3,000 ft). A level the bulletin
leaves blank (too close to the station's elevation) is left out. Times are UTC seconds since 1970.

Prints FlightGear --prop options on stdout (nothing when there is no data). Offline it uses the cache
of any age: mga-winds.nas only uses a bulletin inside its own "for use" window, so old data is never
flown as if it were current.

REGIONS is a comma list of the API's region names (default "all,alaska,hawaii"); a station in more than
one region is kept once.
"""
import calendar, os, pathlib, re, sys, tempfile, time, urllib.request

URL = "https://aviationweather.gov/api/data/windtemp?region={}&level=low&fcst={}"
# The Aviation Weather Center's data API page (Dec 2026) lists its REST endpoints under /api/site; /api/data is
# tried first and /api/site when that does not give a bulletin.
URLS = (URL, URL.replace("/api/data/", "/api/site/"))
FORECASTS = ("06", "12", "24")
MAX_AGE = 3600
MAX_BYTES = 2 * 1024 * 1024
REGION_RE = re.compile(r"[a-z][a-z_]{0,15}")
STATION_RE = re.compile(r"[A-Z0-9]{3}")


def region_ok(region):
    return bool(REGION_RE.fullmatch(region))


def decode(field, level_ft):
    """One bulletin field -> (dir_deg, speed_kt, temp_c or None), or None when blank/unreadable.

    DDff: direction in tens of degrees and speed in knots; DD 51-86 means direction DD-50 and 100 kt
    more; 9900 is light and variable. Temperatures follow as +TT/-TT; above 24,000 ft the sign is left
    out and the temperature is always negative.
    """
    f = field.strip()
    if not re.fullmatch(r"\d{4}([+-]\d{2}|\d{2})?", f):
        return None
    dd, ff = int(f[0:2]), int(f[2:4])
    temp = None
    if len(f) > 4:
        temp = int(f[4:]) if f[4] in "+-" else -int(f[4:6])
        if f[4] not in "+-" and level_ft <= 24000:
            return None
    if dd == 99 and ff == 0:
        return 0, 0, temp
    if 51 <= dd <= 86:
        dd -= 50
        ff += 100
    if not 1 <= dd <= 36:
        return None
    return dd * 10, ff, temp


def day_time(ddhhmm, now):
    """'171200' -> UTC epoch of the day of month closest to now (handles month and year ends)."""
    d, h, m = int(ddhhmm[0:2]), int(ddhhmm[2:4]), int(ddhhmm[4:6])
    t = time.gmtime(now)
    best = None
    for dy, dm in ((t.tm_year, t.tm_mon - 1), (t.tm_year, t.tm_mon), (t.tm_year, t.tm_mon + 1)):
        y, mo = dy + (dm - 1) // 12, (dm - 1) % 12 + 1
        if d > calendar.monthrange(y, mo)[1]:
            continue
        e = calendar.timegm((y, mo, d, h, m, 0))
        if best is None or abs(e - now) < abs(best - now):
            best = e
    return best


def use_window(valid, frm, to):
    """'FOR USE 1400-2100Z' around the valid time -> (from_epoch, to_epoch)."""
    def near(hhmm):
        e = valid - valid % 86400 + int(hhmm[:2]) * 3600 + int(hhmm[2:]) * 60
        while e - valid > 12 * 3600:
            e -= 86400
        while valid - e > 12 * 3600:
            e += 86400
        return e
    a, b = near(frm), near(to)
    if b <= a:
        b += 86400
    return a, b


def parse(text, now):
    """Bulletin text (one or more bulletins) -> list of (valid, from, to, {station: {ft: (dir, kt, temp)}})."""
    out, cur, cols = [], None, None
    based = valid = None
    for line in text.splitlines():
        line = line.rstrip()
        m = re.search(r"DATA BASED ON (\d{6})Z", line)
        if m:
            based, cur, cols = m.group(1), None, None
            continue
        m = re.search(r"VALID (\d{6})Z\s+FOR USE (\d{4})-(\d{4})Z", line)
        if m:
            v = day_time(m.group(1), now)
            frm, to = use_window(v, m.group(2), m.group(3))
            cur = (v, frm, to, {})
            out.append(cur)
            continue
        if line.startswith("FT ") and cur is not None:
            cols = [int(x) for x in line[3:].split()]
            continue
        if cur is None or not cols or len(line) < 4 or not STATION_RE.fullmatch(line[:3]) or line[3] != " ":
            continue
        # Only the lowest levels are ever left blank (those within about 1,500 ft of the station, or
        # below it), so the fields that are there belong to the highest levels: line them up from the right.
        fields = line[4:].split()
        if len(fields) > len(cols):
            continue
        levels = {}
        for ft, f in zip(cols[len(cols) - len(fields):], fields):
            d = decode(f, ft)
            if d:
                levels[ft] = d
        if levels:
            cur[3][line[:3]] = levels
    return [b for b in out if b[3]]


def fetch(cache, region, fcst):
    if not region_ok(region) or fcst not in FORECASTS:
        raise ValueError("bad region or forecast")
    p = cache / f"windtemp-{region}-{fcst}.txt"
    if not (p.is_file() and time.time() - p.stat().st_mtime < MAX_AGE):
        try:
            text, err = None, None
            for url in URLS:
                try:
                    req = urllib.request.Request(url.format(region, fcst), headers={"User-Agent": "fgfs-mga winds aloft"})
                    with urllib.request.urlopen(req, timeout=8) as r:
                        data = r.read(MAX_BYTES + 1)
                    if len(data) > MAX_BYTES:
                        raise ValueError("response over 2 MiB")
                    t = data.decode("ascii", "replace")
                    if not parse(t, time.time()):
                        raise ValueError("no winds aloft bulletin in the response")
                    text = t
                    break
                except Exception as e:
                    err = e
            if text is None:
                raise err
            fd, tmp = tempfile.mkstemp(prefix="." + p.name + "-", dir=cache)
            try:
                with os.fdopen(fd, "w") as fh:
                    fh.write(text)
                os.replace(tmp, p)
            finally:
                if os.path.exists(tmp):
                    os.remove(tmp)
        except Exception as e:
            print(f"winds-aloft: aviationweather.gov not reached for {region} {fcst} h ({e.__class__.__name__})",
                  file=sys.stderr)
    return (p.read_text(), p.stat().st_mtime) if p.is_file() else ("", 0)


def main(argv):
    if len(argv) < 3:
        sys.exit(__doc__.splitlines()[0])
    cache = pathlib.Path(argv[1]); cache.mkdir(parents=True, exist_ok=True)
    out = pathlib.Path(argv[2])
    regions = []
    for r in (argv[3] if len(argv) > 3 else "all,alaska,hawaii").split(","):
        r = r.strip()
        if region_ok(r):
            regions.append(r)
        elif r:
            print(f"winds-aloft: skipped {r!r}, not a region name", file=sys.stderr)
    bulletins = {}                     # (valid, from, to) -> stations
    for fc in FORECASTS:
        for r in regions:
            text, mtime = fetch(cache, r, fc)
            for v, a, b, st in parse(text, mtime or time.time()):
                merged = bulletins.setdefault((v, a, b), {})
                for k, lv in st.items():
                    merged.setdefault(k, lv)
    if not bulletins:
        return 0
    rows, n = [], 0
    for i, (key, st) in enumerate(sorted(bulletins.items())):
        rows.append("B|%d|%d|%d|%d" % ((i,) + key))
        for k in sorted(st):
            rows.append("S|%d|%s|%s" % (i, k, ";".join(
                "%d/%d/%d/%s" % (ft, d, s, "" if t is None else t) for ft, (d, s, t) in sorted(st[k].items()))))
        n = max(n, len(st))
    out.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix="." + out.name + "-", dir=out.parent)
    with os.fdopen(fd, "w") as fh:
        fh.write("\n".join(rows) + "\n")
    os.replace(tmp, out)
    last = max(k[2] for k in bulletins)
    print(f"--prop:/environment/mga-winds/file={out} --prop:int:/environment/mga-winds/bulletins={len(bulletins)}"
          f" --prop:int:/environment/mga-winds/station-count={n} --prop:int:/environment/mga-winds/use-until={last}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
