#!/usr/bin/env python3
"""Test for fgfs-mga-fences (fgfs-mga, GPL-2.0-or-later): ground heights where fgelev finds no terrain.

fgelev prints -1000 for a point where its ray meets no terrain (the tile isn't there, or a hole). Before
2026-12-25 that was taken as a real height, so a fence piece could stand 1,000 m below the ground or reach
1,000 m up from it. A stand-in Overpass server gives two fences near KEZM, a stand-in fgelev answers 120 m
but misses every third point, then every point of the second fence. Checks: no -1000 reaches fences.txt or
a model, a piece with some misses keeps heights near 120 m, a piece with all misses is left to the add-on
(elevation nan, flat), and the status counts it.
"""
import http.server, json, os, subprocess, sys, tempfile, threading

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "src", "fgfs-mga-fences")

LAT, LON = 32.2135, -82.9997
OSM = {"elements": [
    # fence 1: chain-link, 8 points about 25 m apart going east
    *[{"type": "node", "id": 100 + i, "lat": LAT, "lon": LON + i * 0.00027} for i in range(8)],
    {"type": "way", "id": 1, "nodes": [100 + i for i in range(8)], "tags": {"barrier": "fence", "fence_type": "chain_link"}},
    # fence 2: wire, 3 points going north
    *[{"type": "node", "id": 200 + i, "lat": LAT + 0.001 + i * 0.0002, "lon": LON} for i in range(3)],
    {"type": "way", "id": 2, "nodes": [200, 201, 202], "tags": {"barrier": "fence", "fence_type": "wire"}},
]}

FAKE_FGELEV = r'''#!/usr/bin/env python3
import sys
for line in sys.stdin:
    p = line.split()
    if not p:
        continue
    i, lon, lat = int(p[0]), float(p[1]), float(p[2])
    if lat > 32.2140 or i % 3 == 1:
        print("%d: -1000" % i)          # fgelev's answer where it finds no terrain
    else:
        print("%d: %.3f solid" % (i, 120.0 + i * 0.1))
'''

passed = failed = 0


def check(cond, what):
    global passed, failed
    if cond:
        passed += 1
        print("PASS", what)
    else:
        failed += 1
        print("FAIL", what)


class Overpass(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length", 0)))
        body = json.dumps(OSM).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


def ac_heights(path):
    """The up coordinate of every vertex in a piece (AC y = FG up)."""
    lines = open(path).read().splitlines()
    k = next(i for i, l in enumerate(lines) if l.startswith("numvert"))
    n = int(lines[k].split()[1])
    return [float(lines[k + 1 + j].split()[1]) for j in range(n)]


def main():
    srv = http.server.HTTPServer(("127.0.0.1", 0), Overpass)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    with tempfile.TemporaryDirectory() as tmp:
        fake = os.path.join(tmp, "fgelev")
        with open(fake, "w") as f:
            f.write(FAKE_FGELEV)
        os.chmod(fake, 0o755)
        cache = os.path.join(tmp, "cache")
        env = dict(os.environ, FGELEV=fake, FGFS_MGA_FENCES_CACHE=cache,
                   FGFS_MGA_OVERPASS="http://127.0.0.1:%d/api/interpreter" % srv.server_port)
        r = subprocess.run([sys.executable, "-I", TOOL, "build", str(LAT), str(LON), "--km", "1",
                            "--fg-root", tmp, "--fg-scenery", tmp], env=env, capture_output=True, text=True, timeout=60)
        check(r.returncode == 0, "build runs (%s)" % (r.stderr.strip()[-200:] or "ok"))
        txt = open(os.path.join(cache, "fences.txt")).read()
        m_lines = [l.split() for l in txt.splitlines() if l.startswith("M ")]
        check(len(m_lines) >= 2, "pieces drawn: %d" % len(m_lines))
        check("-1000" not in txt, "no -1000 height in fences.txt")
        east = [m for m in m_lines if float(m[2]) < 32.2140]
        north = [m for m in m_lines if float(m[2]) > 32.2140]
        check(all(m[4] != "nan" and 119 < float(m[4]) < 122 for m in east),
              "pieces with some misses stand on found ground: %s" % [m[4] for m in east])
        check(north and all(m[4] == "nan" for m in north), "the piece fgelev missed entirely is left to the add-on (nan)")
        worst = 0.0
        for m in m_lines:
            zs = ac_heights(m[1])
            worst = max(worst, max(abs(z) for z in zs))
        check(worst < 10, "every model vertex within 10 m of its piece's base (largest %.2f m)" % worst)
        st = json.load(open(os.path.join(cache, "status.json")))
        check(st.get("ground_missed_pieces") == len(north), "status counts pieces with no ground found: %s" % st.get("ground_missed_pieces"))
    srv.shutdown()
    print("%d passed, %d failed" % (passed, failed))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
