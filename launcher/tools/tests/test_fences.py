"""Tests for launcher/src/fgfs-mga-fences (fgfs-mga, GPL-2.0-or-later). No network: the Overpass answer
is a small made-up one in the real format, and the servers are pointed at an address that refuses."""
import importlib.machinery, importlib.util, json, math, os, sys, tempfile, unittest
from pathlib import Path

SRC = Path(__file__).resolve().parents[2] / "src" / "fgfs-mga-fences"


def load(cache):
    os.environ["FGFS_MGA_FENCES_CACHE"] = cache
    os.environ["FGFS_MGA_OVERPASS"] = "http://127.0.0.1:9/api/interpreter"
    loader = importlib.machinery.SourceFileLoader("fences_mod", str(SRC))
    spec = importlib.util.spec_from_loader("fences_mod", loader)
    m = importlib.util.module_from_spec(spec)
    loader.exec_module(m)
    return m


LAT, LON = 32.2142, -83.1287


def sample():
    # A square 8 ft chain-link perimeter (200 m sides) with one gate, a wire farm fence, a wall.
    els = []
    nid = 1
    corners = []
    for de, dn in ((0, 0), (200, 0), (200, 200), (0, 200), (0, 0)):
        corners.append((LAT + dn / 111320.0, LON + de / (111320.0 * math.cos(math.radians(LAT)))))
    ids = []
    for k, (la, lo) in enumerate(corners[:-1]):
        els.append({"type": "node", "id": nid, "lat": la, "lon": lo}); ids.append(nid); nid += 1
        if k == 0:   # a gate halfway along the first side
            nx = corners[1]
            els.append({"type": "node", "id": 900, "lat": (la + nx[0]) / 2, "lon": (lo + nx[1]) / 2,
                        "tags": {"barrier": "gate"}}); ids.append(900)
    ids.append(ids[0])
    els.append({"type": "way", "id": 10, "nodes": ids,
                "tags": {"barrier": "fence", "fence_type": "chain_link", "height": "8 ft"}})
    els += [{"type": "node", "id": 50, "lat": LAT - 0.002, "lon": LON}, {"type": "node", "id": 51, "lat": LAT - 0.002, "lon": LON + 0.002}]
    els.append({"type": "way", "id": 11, "nodes": [50, 51], "tags": {"barrier": "fence", "fence_type": "barbed_wire"}})
    els += [{"type": "node", "id": 60, "lat": LAT + 0.003, "lon": LON}, {"type": "node", "id": 61, "lat": LAT + 0.003, "lon": LON + 0.0005}]
    els.append({"type": "way", "id": 12, "nodes": [60, 61], "tags": {"barrier": "wall"}})
    return {"elements": els}


class FenceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.m = load(self.tmp)

    def test_heights(self):
        self.assertAlmostEqual(self.m.num_height("8 ft"), 2.4384, places=3)
        self.assertAlmostEqual(self.m.num_height("2.5"), 2.5)
        self.assertAlmostEqual(self.m.num_height("6'6\""), 1.9812, places=3)
        self.assertIsNone(self.m.num_height("tall"))

    def test_parse_gate_gap_and_proofing(self):
        f = self.m.parse(sample())
        chain = [x for x in f if x["kind"] == "chain_link"]
        self.assertEqual(len(chain), 2, "the gate splits the perimeter into two runs")
        self.assertTrue(all(x["deer"] == 1 and x["coyote"] == 1 for x in chain))
        # the gap at the gate is 4 m
        a = chain[0]["pts"][-1]; b = chain[1]["pts"][0]
        self.assertAlmostEqual(math.hypot(*self.m.en(a, b)), 4.0, delta=0.2)
        wire = [x for x in f if x["kind"] == "barbed_wire"][0]
        self.assertEqual((wire["deer"], wire["coyote"]), (0, 0))
        wall = [x for x in f if x["kind"] == "wall"][0]
        self.assertEqual((wall["deer"], wall["coyote"]), (0, 1), "a 2 m wall keeps coyotes out, deer clear it")

    def test_build_offline_uses_saved_copy_and_says_so(self):
        raw = os.path.join(self.tmp, "osm.json")
        json.dump(sample(), open(raw, "w"))
        json.dump({"lat": LAT, "lon": LON, "km": 5}, open(raw + ".meta.json", "w"))
        st = self.m.build(LAT, LON, 5, "", "")
        self.assertTrue(st["source"].startswith("saved copy"))
        self.assertEqual(st["fences"], 4)
        text = open(os.path.join(self.tmp, "fences.txt")).read()
        self.assertEqual(sum(1 for l in text.splitlines() if l.startswith("F ")), 4)
        ms = [l for l in text.splitlines() if l.startswith("M ")]
        self.assertGreater(len(ms), 10, "a 800 m perimeter in 60 m pieces")
        for l in ms:
            path = l.split()[1]
            self.assertTrue(os.path.exists(path))
            self.assertEqual(l.split()[4], "nan", "no fgelev here: the add-on finds the ground")
        ac = open(ms[0].split()[1]).read()
        self.assertTrue(ac.startswith("AC3Db") and "fabric" in ac)

    def test_no_data_no_saved_copy_fails_cleanly(self):
        with self.assertRaises(SystemExit):
            self.m.build(LAT, LON, 5, "", "")

    def test_chunks_cover_length(self):
        pts = [(LAT, LON), (LAT, LON + 300 / (111320.0 * math.cos(math.radians(LAT))))]
        pieces = self.m.chunk_runs(pts)
        total = sum(math.hypot(*self.m.en(p[0], p[-1])) for p in pieces)
        self.assertAlmostEqual(total, 300, delta=1)
        self.assertTrue(all(math.hypot(*self.m.en(p[0], p[-1])) <= 60.5 for p in pieces))


if __name__ == "__main__":
    unittest.main()
