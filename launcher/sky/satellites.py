#!/usr/bin/env python3
"""satellites.py CACHE_DIR OUT_FILE [GROUPS]: orbital elements for fgfs-mga's satellites in the night sky.

Fetches public two-line element sets (TLEs) from CelesTrak (https://celestrak.org, free, no account) and
writes OUT_FILE, one satellite per line, for mga-satellites.nas, which runs SGP4 in FlightGear:

    norad|name|epoch_jd|bstar|ecc|argp_rad|incl_rad|mean_anom_rad|n_rad_per_min|raan_rad|std_mag

GROUPS is a comma list of CelesTrak group names (default "visual,stations": about 150 of the brightest
objects plus the crewed stations). "starlink" adds several thousand Starlinks; the sim then shows only the
brightest that are sunlit, above the horizon and brighter than the sky allows.

Prints FlightGear --prop options on stdout (nothing when there is no data). Offline it uses a cache of
any age, because SGP4 itself says how old the elements are (mga-satellites.nas warns past 14 days).
CelesTrak asks users not to fetch a group more than once every 2 hours; this fetches at most every 12 h.

Only near-Earth orbits (period under 225 minutes, SGP4 proper) are kept: every naked-eye satellite is in
low Earth orbit. Deep-space objects (GPS, geostationary) would need SDP4 and are left out and counted.

std_mag: brightness at 1,000 km range, half lit (phase angle 90 deg), the Molczan/Matson convention used
with  m = std + 5 log10(range_km / 1000) - 2.5 log10(sin p + (pi - p) cos p).
ISS -1.3 (Matson). Starlink 6.5: between Mallama 2021's 1,000 km means for the original design (5.89)
and VisorSat (7.21). Everything else 4.0, a typical value for the visual list: an estimate, not a
measurement, so a given object can be a magnitude or two off.
"""
import math, os, pathlib, re, sys, tempfile, time, urllib.request

URL = "https://celestrak.org/NORAD/elements/gp.php?GROUP={}&FORMAT=tle"
MAX_AGE = 12 * 3600
MAX_BYTES = 8 * 1024 * 1024
GROUP_RE = re.compile(r"[a-z0-9][a-z0-9-]{0,31}")    # CelesTrak group names: visual, stations, gps-ops ...


def group_ok(group):
    """True for a plain CelesTrak group name; anything else could reach the URL or a cache file name."""
    return bool(GROUP_RE.fullmatch(group))
STD_MAG = {25544: -1.3}                     # ISS (Matson); everything else: group default
GROUP_MAG = {"starlink": 6.5}
DEFAULT_MAG = 4.0
TWO_PI = 2.0 * math.pi
XPDOTP = 1440.0 / TWO_PI                    # rev/day -> rad/min


def checksum_ok(line):
    s = 0
    for ch in line[:68]:
        if ch.isdigit():
            s += int(ch)
        elif ch == "-":
            s += 1
    return line[68:69].isdigit() and s % 10 == int(line[68])


def tle_float(field):
    """TLE implied-decimal exponent field, e.g. ' 34123-4' -> 0.34123e-4."""
    f = field.strip()
    if not f or f in ("00000-0", "00000+0", "+00000-0", "-00000-0"):
        return 0.0
    sign = -1.0 if f[0] == "-" else 1.0
    f = f.lstrip("+-")
    mant, exp = f[:-2], f[-2:]
    return sign * float("0." + mant) * 10.0 ** int(exp)


def epoch_jd(field):
    yy = int(field[:2]); day = float(field[2:])
    year = 2000 + yy if yy < 57 else 1900 + yy
    # Julian date of Jan 0.0 of that year (= Dec 31 0h of the year before), as in Vallado's days2mdhms/jday
    y, m = year - 1, 12
    jd0 = 367 * y - int(7 * (y + int((m + 9) / 12)) / 4) + int(275 * m / 9) + 31 + 1721013.5
    return jd0 + day


def parse(text, group):
    """Yield (norad, record) for every valid 3-line entry; raises nothing on bad entries (skips them)."""
    lines = [l.rstrip() for l in text.splitlines() if l.strip()]
    i = 0
    while i + 2 < len(lines):
        name, l1, l2 = lines[i], lines[i + 1], lines[i + 2]
        if not (l1.startswith("1 ") and l2.startswith("2 ")):
            i += 1
            continue
        i += 3
        if len(l1) < 69 or len(l2) < 69 or not (checksum_ok(l1) and checksum_ok(l2)):
            continue
        try:
            norad = int(l1[2:7])
            rec = {
                "name": name.strip().replace("|", "/")[:24],
                "epoch": epoch_jd(l1[18:32]),
                "bstar": tle_float(l1[53:61]),
                "incl": math.radians(float(l2[8:16])),
                "raan": math.radians(float(l2[17:25])),
                "ecc": float("0." + l2[26:33].strip()),
                "argp": math.radians(float(l2[34:42])),
                "ma": math.radians(float(l2[43:51])),
                "n": float(l2[52:63]) / XPDOTP,
            }
        except ValueError:
            continue
        rec["mag"] = STD_MAG.get(norad, GROUP_MAG.get(group, DEFAULT_MAG))
        yield norad, rec


def fetch(cache, group):
    if not group_ok(group):
        raise ValueError(f"not a CelesTrak group name: {group!r}")
    p = cache / f"tle-{group}.txt"
    fresh = p.is_file() and time.time() - p.stat().st_mtime < MAX_AGE
    if not fresh:
        try:
            req = urllib.request.Request(URL.format(group), headers={"User-Agent": "fgfs-mga"})
            with urllib.request.urlopen(req, timeout=8) as r:
                data = r.read(MAX_BYTES + 1)
            if len(data) > MAX_BYTES:
                raise ValueError("response over 8 MiB")
            text = data.decode("ascii")
            if not any(True for _ in parse(text, group)):
                raise ValueError("no valid TLE in the response")
            fd, tmp = tempfile.mkstemp(prefix="." + p.name + "-", dir=cache)
            try:
                with os.fdopen(fd, "w") as fh:
                    fh.write(text)
                os.replace(tmp, p)
            finally:
                if os.path.exists(tmp):
                    os.remove(tmp)
        except Exception as e:
            print(f"satellites: celestrak.org not reached for {group} ({e.__class__.__name__})", file=sys.stderr)
    return p.read_text() if p.is_file() else ""


def main(argv):
    if len(argv) < 3:
        sys.exit(__doc__.splitlines()[0])
    cache = pathlib.Path(argv[1]); cache.mkdir(parents=True, exist_ok=True)
    out = pathlib.Path(argv[2])
    groups = []
    for g in (argv[3] if len(argv) > 3 else "visual,stations").split(","):
        g = g.strip()
        if group_ok(g):
            groups.append(g)
        elif g:
            print(f"satellites: skipped {g!r}, not a CelesTrak group name", file=sys.stderr)
    sats, deep = {}, 0
    for g in groups:
        for norad, rec in parse(fetch(cache, g), g):
            if TWO_PI / rec["n"] >= 225.0:          # minutes per orbit: deep space, needs SDP4
                deep += 1
                continue
            if norad not in sats or rec["epoch"] > sats[norad]["epoch"]:
                sats[norad] = rec
    if not sats:
        return 0
    rows = ["%d|%s|%.8f|%.8e|%.7f|%.10f|%.10f|%.10f|%.12e|%.10f|%.2f" % (
        k, r["name"], r["epoch"], r["bstar"], r["ecc"], r["argp"], r["incl"], r["ma"], r["n"], r["raan"], r["mag"])
        for k, r in sorted(sats.items())]
    out.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix="." + out.name + "-", dir=out.parent)
    with os.fdopen(fd, "w") as fh:
        fh.write("\n".join(rows) + "\n")
    os.replace(tmp, out)
    newest = max(r["epoch"] for r in sats.values())
    print(f"--prop:/environment/mga-satellites/file={out} --prop:int:/environment/mga-satellites/count={len(sats)}"
          f" --prop:int:/environment/mga-satellites/deep-space-left-out={deep}"
          f" --prop:/environment/mga-satellites/newest-epoch-jd={newest:.5f}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
