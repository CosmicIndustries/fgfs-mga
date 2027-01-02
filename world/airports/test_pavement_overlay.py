"""Checks for pavement_overlay.py (KEZM's real taxiways and ramps over FlightGear's 2013 ground)."""
import json, math, os, re, shutil, subprocess, sys, tempfile, unittest
from pathlib import Path
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import pavement_overlay as po   # noqa: E402
from earcut import earcut, area_error   # noqa: E402
SRC = HERE / "source" / "KEZM.apt.dat"
FGDATA = Path(os.environ.get("FG_ROOT", "/root/fgbench/fgdata_2024_1"))


def read_ac(path):
    objs, cur, L, i = [], None, path.read_text().split("\n"), 0
    while i < len(L):
        t = L[i].split()
        if t and t[0] == "name":
            cur = {"name": t[1].strip('"'), "v": [], "f": [], "tex": None}
            objs.append(cur)
        elif t and t[0] == "texture":
            cur["tex"] = t[1].strip('"')
        elif t and t[0] == "numvert":
            n = int(t[1]); cur["v"] = [tuple(map(float, L[i + 1 + k].split())) for k in range(n)]; i += n
        elif t and t[0] == "refs":
            cur["f"].append([int(L[i + 1 + k].split()[0]) for k in range(int(t[1]))]); i += int(t[1])
        i += 1
    return objs


class Earcut(unittest.TestCase):
    def test_shapes(self):
        sq = [0, 0, 10, 0, 10, 10, 0, 10]
        self.assertEqual(area_error(sq, [], earcut(sq)), 0.0)
        d = sq + [3, 3, 7, 3, 7, 7, 3, 7]
        t = earcut(d, [4])
        self.assertEqual(len(t) // 3, 8)
        self.assertEqual(area_error(d, [4], t), 0.0)


class Overlay(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp())
        cls.d = cls.tmp / "Objects" / "w090n30" / "w084n32"
        cls.d.mkdir(parents=True)
        (cls.d / "1580683.stg").write_text("# fgfs-mga lidar models begin\nOBJECT_STATIC campus.ac -83.1 32.2 87 0\n"
                                           "# fgfs-mga lidar models end\n")
        cls.report = po.build(str(SRC), "KEZM", str(cls.tmp), fg_root=str(FGDATA) if FGDATA.exists() else None, flat=91.0)
        cls.objs = [o for o in read_ac(cls.d / "fgfs-mga-KEZM-pavement.ac") if o["name"] != "world"]

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp)

    def test_tile_is_the_boards(self):
        # board, 2027-01-02: KEZM's TerraSync STG is Terrain/w090n30/w084n32/1580683.stg
        self.assertEqual(po.tile_index(32.216388889, -83.128666667), 1580683)
        self.assertEqual(po.tile_path(32.216388889, -83.128666667), "w090n30/w084n32")
        self.assertEqual(po.tile_index(21.3272889, -157.9059667), 367568)      # the bench's Hawaii tile

    def test_counts(self):
        r = self.report
        self.assertEqual(r["pavements"], 67)          # every asphalt and concrete area of the 2023 file
        self.assertEqual(r["signs"], 32)
        self.assertGreater(r["lines"], 150)
        self.assertLess(r["worst_area_error"], 0.02)

    def test_stg_keeps_other_lines(self):
        stg = (self.d / "1580683.stg").read_text()
        self.assertIn("OBJECT_STATIC campus.ac", stg)
        self.assertIn(po.BEGIN, stg)
        self.assertIn("OBJECT_STATIC fgfs-mga-KEZM-pavement.xml -83.1286667 32.2163889 91.00 0", stg)
        self.assertEqual(len(re.findall(r"^OBJECT_SIGN ", stg, re.M)), 32)
        self.assertIn("OBJECT_SIGN {@Y,^l}A{^r,@L}D{@@,@Y,^l}B{^r,@L}D{@R}02-20 ", stg)

    def test_faces_up_and_whole(self):
        up = down = 0
        for o in self.objs:
            V = o["v"]
            for f in o["f"]:
                self.assertEqual(len(set(f)), 3)
                a, b, c = (V[i] for i in f)
                u = [b[j] - a[j] for j in range(3)]; w = [c[j] - a[j] for j in range(3)]
                ny = u[2] * w[0] - u[0] * w[2]
                up += ny > 0; down += ny < 0
        self.assertGreater(up / (up + down), 0.95)

    def test_lies_on_the_ground(self):
        lift = {"pavement": po.LIFT["pavement"], "line": po.LIFT["line"]}
        for o in self.objs:
            kind = o["name"].split("-")[0]
            for x, y, z in o["v"]:
                d = po.horizon_drop(-z, -x)
                self.assertAlmostEqual(y + d, lift[kind], places=2)

    def test_textures_are_flightgears(self):
        texs = {o["tex"] for o in self.objs}
        self.assertIn("pa_tiedown.png", texs)
        self.assertIn("lf_runway_hold.png", texs)
        if FGDATA.exists():
            for t in texs:
                self.assertTrue((self.d / t).exists(), t)

    def test_taxiway_a_where_the_faa_has_it(self):
        # FAA diagram AL-5469, cycle 2613, measured at 1.27 m per pixel: A's pavement at 32.2120 N is at 83.12876 W
        local = po.Local(32.216388889, -83.128666667)
        e0, n0 = local.en(32.2120, -83.12876)
        near = 0
        for o in self.objs:
            if o["name"].startswith("pavement"):
                near += sum(1 for x, y, z in o["v"] if math.hypot(-z - e0, -x - n0) < 12)
        self.assertGreater(near, 0)

    def test_if_needed_skips(self):
        r = po.build(str(SRC), "KEZM", str(self.tmp), flat=91.0, if_needed=True)
        self.assertTrue(r.get("skipped"))

    def test_remove_keeps_other_lines(self):
        tmp = Path(tempfile.mkdtemp())
        try:
            d = tmp / "Objects" / "w090n30" / "w084n32"; d.mkdir(parents=True)
            (d / "1580683.stg").write_text("OBJECT_STATIC campus.ac -83.1 32.2 87 0\n")
            po.build(str(SRC), "KEZM", str(tmp), fg_root=str(FGDATA) if FGDATA.exists() else None, flat=91.0)
            po.remove("KEZM", str(tmp), 32.216388889, -83.128666667)
            self.assertEqual((d / "1580683.stg").read_text(), "OBJECT_STATIC campus.ac -83.1 32.2 87 0\n")
            self.assertFalse((d / "fgfs-mga-KEZM-pavement.ac").exists())
            self.assertEqual(sorted(p.name for p in d.iterdir()), ["1580683.stg"])
        finally:
            shutil.rmtree(tmp)


class GrassCover(unittest.TestCase):
    """FlightGear's 2013 KEZM taxiway (board, Jan 2 2027: pa_tiedown about 32 m west of the FAA's A) gets grass
    where the real pavement isn't, and none where the real pavement is."""
    def test_old_taxiway_grassed_only_off_the_new_pavement(self):
        local = po.Local(32.216388889, -83.128666667)
        def tri(e, n, s=4.0):
            return [local.latlon(e, n), local.latlon(e + s, n), local.latlon(e, n + s)]
        e_a, n_a = local.en(32.2120, -83.12876)      # on the real taxiway A
        fake = {"pa_tiedown": tri(e_a - 60, n_a) + tri(e_a - 1, n_a - 1, 1.0)}
        old = (po.find_airport_btg, po.read_btg_tris)
        tmp = Path(tempfile.mkdtemp())
        (tmp / "fake.btg.gz").write_bytes(b"x")
        po.find_airport_btg = lambda *a: str(tmp / "fake.btg.gz")
        po.read_btg_tris = lambda path: fake
        try:
            r = po.build(str(SRC), "KEZM", str(tmp), scenery="x", flat=91.0)
        finally:
            po.find_airport_btg, po.read_btg_tris = old
            shutil.rmtree(tmp)
        self.assertGreater(r["covered_old"], 0)
        self.assertLess(r["covered_old"], 10)

    def test_no_tile_no_model(self):
        tmp = Path(tempfile.mkdtemp())
        old = po.find_airport_btg
        po.find_airport_btg = lambda *a: None
        try:
            with self.assertRaises(SystemExit):
                po.build(str(SRC), "KEZM", str(tmp), scenery="x")
            self.assertFalse(any(tmp.rglob("*.ac")))
        finally:
            po.find_airport_btg = old
            shutil.rmtree(tmp)


@unittest.skipUnless((FGDATA / "Scenery/Terrain/w160n20/w158n21/PHNL.btg.gz").exists(), "needs fgdata's PHNL tile")
class BtgReader(unittest.TestCase):
    def test_reads_a_real_airport(self):
        t = po.read_btg_tris(str(FGDATA / "Scenery/Terrain/w160n20/w158n21/PHNL.btg.gz"))
        pts = [p for m, ps in t.items() for p in ps]
        self.assertTrue(any(m.startswith("pa_") or m.startswith("pc_") for m in t))
        la = sum(p[0] for p in pts) / len(pts); lo = sum(p[1] for p in pts) / len(pts)
        self.assertLess(abs(la - 21.32), 0.05)
        self.assertLess(abs(lo + 157.92), 0.05)


if __name__ == "__main__":
    unittest.main()
