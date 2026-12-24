#!/usr/bin/env python3
"""live-metar.py STATION: find a METAR source that answers from this computer, for FlightGear's live weather.

FlightGear 2024.1 fetches live weather from one fixed place, the NWS tgftp server
(https://tgftp.nws.noaa.gov/data/observations/metar/stations/[station].TXT, Environment/environment.xml), and
when that gives nothing it flies the set weather without saying so. fgfs-mga runs this before each start and
points FlightGear's /environment/realwx/metar-url at the first National Weather Service source that answers:
the Aviation Weather Center's data API (https://aviationweather.gov/data/api/, US government data, no account;
a custom User-Agent is asked for, at most 100 requests a minute; one request per start here), under its
/api/data path and its newer /api/site path, then tgftp.

Prints two lines: the URL template (FlightGear puts the station in [station]; empty when nothing answered) and a
short note for the launch line saying which source answered, or why none did. Only reads.
"""
import re
import sys
import urllib.error
import urllib.request

SOURCES = [
    ("aviationweather.gov", "https://aviationweather.gov/api/data/metar?ids=[station]"),
    ("aviationweather.gov", "https://aviationweather.gov/api/site/metar?ids=[station]"),
    ("NWS tgftp", "https://tgftp.nws.noaa.gov/data/observations/metar/stations/[station].TXT"),
]
AGENT = "fgfs-mga live weather (FlightGear launcher)"
REPORT = re.compile(r"\b([A-Z][A-Z0-9]{3}) (\d{6})Z\b")
STATION = re.compile(r"^[A-Z0-9]{3,4}$")


def reports(text):
    """METAR lines in a response: [(station, ddhhmm, line)]."""
    out = []
    for line in text.splitlines():
        m = REPORT.search(line)
        if m:
            out.append((m.group(1), m.group(2), line.strip()))
    return out


def ask(url, timeout=5.0):
    """(status, body or reason). status 0 = not reached."""
    req = urllib.request.Request(url, headers={"User-Agent": AGENT})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read(65536).decode("ascii", "replace")
    except urllib.error.HTTPError as e:
        return e.code, "HTTP %d" % e.code
    except urllib.error.URLError as e:       # name lookup, refused, TLS: say which, for the next board log
        return 0, ("URLError " + str(e.reason))[:80]
    except Exception as e:                  # timeout and the rest
        return 0, e.__class__.__name__


def choose(station, fetch=ask):
    """(template, note). FlightGear parses the whole response as one METAR, so a source counts as working
    only when it sends exactly one report (or none for this station: 204 or 404, the source still answered)."""
    answered = None
    why = []
    for name, tpl in SOURCES:
        status, body = fetch(tpl.replace("[station]", station))
        if status == 200:
            rs = reports(body)
            if len(rs) == 1:
                return tpl, "live METAR %s %sZ from %s" % (rs[0][0], rs[0][1], name)
            if len(rs) > 1:
                why.append("%s: %d reports in one answer" % (name, len(rs)))
                continue
            why.append("%s: no METAR in the answer" % name)
            continue
        if status in (204, 404):
            if answered is None:
                answered = (tpl, name)
            continue
        why.append("%s: %s" % (name, body if status == 0 else "HTTP %d" % status))
    if answered:
        return answered[0], "%s answers, no METAR from %s (FlightGear asks the nearest stations)" % (answered[1], station)
    seen = []
    for w in why:                           # both aviationweather.gov paths usually fail the same way
        if w not in seen:
            seen.append(w)
    return "", "no live METAR source answered (%s): FlightGear will fly set weather" % "; ".join(seen)


def main(argv):
    if len(argv) < 2:
        sys.exit(__doc__.splitlines()[0])
    station = argv[1].strip().upper()
    if not STATION.match(station):
        print("")
        print("live weather: %r is not an airport code, METAR source not checked" % argv[1])
        return 0
    tpl, note = choose(station)
    print(tpl)
    print(note)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
