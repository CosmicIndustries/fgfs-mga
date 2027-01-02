"""Checks on the generated KEZM airport data (python3 -m unittest discover -s world/airports)."""
import math
import os
import re
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from collections import defaultdict, deque
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import aptdat_to_fg as conv  # noqa: E402

SRC = HERE / "source" / "KEZM.apt.dat"
OUT = HERE / "scenery"
GN = OUT / "Airports" / "K" / "E" / "Z" / "KEZM.groundnet.xml"
DATUM = (32.216388889, -83.128666667)   # FAA reference point (1302 datum rows)
RWY = ((32.20781504, -83.13145194), (32.22501456, -83.12588143))   # 02 and 20 thresholds


def fg_position(s):
    """FlightGear 2024.1.7 dynamicloader.cxx processPosition()."""
    sign = -1 if s[0] in "SW" else 1
    deg, minutes = s[1:].split(" ", 1)
    return sign * (int(deg) + float(minutes) / 60.0)


def load():
    root = ET.parse(GN).getroot()
    nodes = {}
    for n in root.iter("node"):
        nodes[int(n.get("index"))] = dict(lat=fg_position(n.get("lat")), lon=fg_position(n.get("lon")),
                                          rwy=n.get("isOnRunway") == "1", hold=n.get("holdPointType"))
    parks = {}
    for p in root.iter("Parking"):
        parks[int(p.get("index"))] = dict(lat=fg_position(p.get("lat")), lon=fg_position(p.get("lon")),
                                          name=p.get("name"), hdg=float(p.get("heading")))
    arcs = [(int(a.get("begin")), int(a.get("end"))) for a in root.iter("arc")]
    return root, nodes, parks, arcs


def cross_track_m(lat, lon):
    (la, lo), (lb, lob) = RWY
    ax, ay = conv.to_xy(la, lo, lat, lon)
    bx, by = conv.to_xy(lb, lob, lat, lon)
    _, _, _, d = conv.project(0, 0, ax, ay, bx, by)
    return d


def segments_cross(p1, p2, q1, q2):
    def o(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    return o(p1, p2, q1) * o(p1, p2, q2) < 0 and o(q1, q2, p1) * o(q1, q2, p2) < 0


class KezmGroundnet(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.root, cls.nodes, cls.parks, cls.arcs = load()
        cls.all = {**cls.nodes, **cls.parks}
        cls.out = defaultdict(set)
        for a, b in cls.arcs:
            cls.out[a].add(b)

    def reach(self, start):
        seen, q = {start}, deque([start])
        while q:
            for n in self.out[q.popleft()]:
                if n not in seen:
                    seen.add(n)
                    q.append(n)
        return seen

    def test_regenerates_byte_for_byte(self):
        with tempfile.TemporaryDirectory() as d:
            conv.write_all(SRC, "KEZM", Path(d))
            for f in sorted(Path(d).rglob("*")):
                if f.is_file():
                    rel = f.relative_to(d)
                    self.assertEqual(f.read_bytes(), (OUT / rel).read_bytes(), f"{rel} is stale: rerun the converter")

    def test_indices_unique_and_arcs_valid(self):
        self.assertFalse(set(self.nodes) & set(self.parks))
        self.assertEqual(len(self.arcs), len(set(self.arcs)), "duplicate arc")
        for a, b in self.arcs:
            self.assertIn(a, self.all)
            self.assertIn(b, self.all)
            self.assertNotEqual(a, b)
        used = {x for arc in self.arcs for x in arc}
        self.assertEqual(used, set(self.all), "a node or parking spot has no arc")

    def test_every_spot_reaches_both_runway_ends_and_back(self):
        rwy_nodes = [i for i, n in self.nodes.items() if n["rwy"]]
        ends = [min(rwy_nodes, key=lambda i: conv.dist_m(self.nodes[i]["lat"], self.nodes[i]["lon"], *t)) for t in RWY]
        for t, e in zip(RWY, ends):
            self.assertLess(conv.dist_m(self.nodes[e]["lat"], self.nodes[e]["lon"], *t), 30, "runway end node")
        for p, info in self.parks.items():
            r = self.reach(p)
            for e in ends:
                self.assertIn(e, r, f"{info['name']} can't taxi to runway node {e}")
                self.assertIn(p, self.reach(e), f"can't taxi back to {info['name']}")

    def test_hold_short_before_every_runway_entry(self):
        holds = 0
        for a, b in self.arcs:
            if a in self.nodes and b in self.nodes and not self.nodes[a]["rwy"] and self.nodes[b]["rwy"]:
                self.assertEqual(self.nodes[a]["hold"], "normal", f"node {a} enters the runway without a hold point")
                holds += 1
        self.assertGreaterEqual(holds, 6)   # taxiways C, D, E, F, G, H meet runway 02/20
        for i, n in self.nodes.items():
            if n["rwy"]:
                self.assertLess(cross_track_m(n["lat"], n["lon"]), 3, f"runway node {i} off the centreline")
                self.assertEqual(n["hold"], "none")

    def test_parking_off_the_runway_and_joins_do_not_cross_it(self):
        lat0, lon0 = DATUM
        r1 = conv.to_xy(*RWY[0], lat0, lon0)
        r2 = conv.to_xy(*RWY[1], lat0, lon0)
        for p, info in self.parks.items():
            self.assertGreater(cross_track_m(info["lat"], info["lon"]), 75, f"{info['name']} too near the runway")
            for b in self.out[p]:
                q = self.all[b]
                self.assertFalse(segments_cross(conv.to_xy(info["lat"], info["lon"], lat0, lon0),
                                                conv.to_xy(q["lat"], q["lon"], lat0, lon0), r1, r2),
                                 f"{info['name']} link crosses the runway")
                self.assertLess(conv.dist_m(info["lat"], info["lon"], q["lat"], q["lon"]), 80)
            self.assertTrue(0 <= info["hdg"] < 360)

    def test_everything_inside_the_airport(self):
        for i, n in self.all.items():
            self.assertLess(conv.dist_m(n["lat"], n["lon"], *DATUM), 1500, f"index {i}")

    def test_written_positions_match_the_source(self):
        ap = conv.parse(conv.airport_entry(conv.read_lines(SRC), "KEZM"), "KEZM")
        for p in ap.parkings:
            q = self.parks[p.index]
            self.assertLess(conv.dist_m(p.lat, p.lon, q["lat"], q["lon"]), 0.5)
        for idx, n in ap.nodes.items():
            q = self.nodes[idx + conv.NODE_OFFSET]
            self.assertLess(conv.dist_m(n.lat, n.lon, q["lat"], q["lon"]), 0.5)

    def test_taxiway_names_match_faa_diagram(self):
        # FAA airport diagram AL-5469, cycle 2613 (24 Dec 2026 to 21 Jan 2027): taxiways A to H only
        names = {a.get("name") for a in self.root.iter("arc")}
        self.assertEqual(names - {"", "02/20", "runway 02/20", "parking"}, set("ABCDEFGH"))
        dat = (OUT / "NavData" / "apt" / "fgfs-mga-KEZM.dat").read_text(encoding="latin-1").splitlines()
        self.assertFalse([l for l in dat if l.split()[:1] == ["1202"] and l.split()[5:] == ["I"]])

    def test_real_radio_frequencies(self):
        f = {e.tag: int(e.text) for e in self.root.find("frequencies")}
        self.assertEqual(f["TOWER"], 12455)    # Heart of Georgia Tower / CTAF 124.55 (AirNav, Dec 2026)
        self.assertEqual(f["GROUND"], 12117)   # 121.175
        dat = (OUT / "NavData" / "apt" / "fgfs-mga-KEZM.dat").read_text(encoding="latin-1").splitlines()
        self.assertEqual(dat[0], "I")
        self.assertTrue(re.match(r"^1[012]00 Version", dat[1]))
        self.assertEqual(dat[-1], "99")
        self.assertIn("1054 124550 Tower", dat)
        # Atlanta Approach rows left out so Red Griffin's tower handles arrivals (LEAVE_OUT_ROWS)
        self.assertFalse([l for l in dat if l.split()[:1] in (["1055"], ["1056"])])
        self.assertNotIn("APPROACH", f)
        self.assertNotIn("DEPARTURE", f)
        self.assertEqual(sum(1 for l in dat if l.split()[:1] == ["1"]), 1, "exactly one airport")

    def test_tower_view(self):
        t = ET.parse(OUT / "Airports" / "K" / "E" / "Z" / "KEZM.twr.xml").getroot().find("tower/twr")
        lat, lon = float(t.find("lat").text), float(t.find("lon").text)
        self.assertLess(conv.dist_m(lat, lon, *DATUM), 1500)


if __name__ == "__main__":
    unittest.main()
