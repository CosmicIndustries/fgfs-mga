#!/usr/bin/env python3
"""fgfs-mga-buildings without the network: stand-in footprints, an OpenStreetMap building already in
TerraSync (list row and mesh), an FAA obstacle record and a heights file; a stand-in fgelev answers 25 m.
Checks the overlap rule, the height order (file, FAA, default), the FlightGear files, and that a second
build replaces only its own files."""
import gzip, http.server, importlib.util, json, math, os, subprocess, sys, tempfile, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "src", "fgfs-mga-buildings")
fails = 0


def check(ok, what):
    global fails
    print(("PASS  " if ok else "FAIL  ") + what)
    fails += 0 if ok else 1


def load():
    import importlib.machinery
    loader = importlib.machinery.SourceFileLoader("fmb", TOOL)
    spec = importlib.util.spec_from_loader("fmb", loader)
    m = importlib.util.module_from_spec(spec)
    loader.exec_module(m)
    return m


def house(m, local, e, n, w, d, bearing):
    """Footprint (lon/lat ring) of a w x d box centred at e,n with its w side along bearing."""
    a = math.radians(bearing)
    ue, un = math.sin(a), math.cos(a)
    ve, vn = math.sin(a + math.pi / 2), math.cos(a + math.pi / 2)
    pts = []
    for su, sv in ((-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5), (-0.5, -0.5)):
        pts.append(local.lonlat(e + ue * w * su + ve * d * sv, n + un * w * su + vn * d * sv))
    return pts


def dof_line(lat, lon, kind, agl_ft):
    def dms(v, w):
        v = abs(v); d = int(v); mi = int((v - d) * 60); s = (v - d - mi / 60) * 3600
        return str(d).zfill(w), "%02d" % mi, "%05.2f" % s
    la, lo = dms(lat, 2), dms(lon, 3)
    rec = list(" " * 134)
    def put(col, text):
        for i, ch in enumerate(text):
            rec[col - 1 + i] = ch
    put(1, "13-012345"); put(11, "O"); put(13, "US"); put(16, "GA"); put(19, "EASTMAN")
    put(36, la[0]); put(39, la[1]); put(42, la[2]); put(47, "N" if lat >= 0 else "S")
    put(49, lo[0]); put(53, lo[1]); put(56, lo[2]); put(61, "W" if lon < 0 else "E")
    put(63, kind); put(82, "1"); put(84, "%05d" % agl_ft); put(90, "%05d" % (agl_ft + 200))
    return "".join(rec) + "\n"


def main():
    m = load()
    # geometry: a 20 x 10 box along east-west comes back as such
    r = m.min_rect([(0, 0), (20, 0), (20, 10), (0, 10)])
    check(abs(r[1] - 20) < 1e-6 and abs(r[2] - 10) < 1e-6 and abs(r[3] - 90) < 1e-6, "min_rect: 20 x 10 box, long side east-west")
    # the row puts the building where the footprint is: rebuild the corners from the row
    local = m.Local(-83.125, 32.1875)
    row = m.building_row((100.0, 50.0), 20.0, 10.0, 30.0, local, 0.0, 0, 3.0, 2.0, 2, 1, 7).split()
    x, y, rr, w, d = float(row[0]), float(row[1]), float(row[3]), float(row[5]), float(row[6])
    be, bn = math.sin(math.radians(rr)), math.cos(math.radians(rr))
    ce, cn = y + be * d / 2, -x + bn * d / 2
    check(abs(ce - 100) < 0.11 and abs(cn - 50) < 0.11, "BUILDING_LIST row: building centred on the footprint")
    check(abs((rr - 30 - 90) % 180) < 1e-6 and w == 20.0 and d == 10.0, "BUILDING_LIST row: width along the long side")
    check(m.default_shape(150, 10, 0)[1:5] == (3.0, 2.4, 4, 1), "default: house-size footprint is one storey, hipped")

    with tempfile.TemporaryDirectory() as t:
        lon0, lat0 = -83.18, 32.20
        b = m.Bucket(lon0, lat0); alon, alat = b.center
        loc = m.Local(alon, alat)
        e0, n0 = loc.en(lon0, lat0)
        feats = []
        for k in range(40):                                  # 40 houses on a street grid
            feats.append(house(m, loc, e0 + (k % 8) * 40, n0 + (k // 8) * 40, 16, 11, 0 if k % 2 else 90))
        feats.append(house(m, loc, e0 + 500, n0, 60, 40, 15))        # FAA lists this one: 120 ft
        feats.append(house(m, loc, e0 + 600, n0, 30, 20, 0))         # heights file: 9 m
        feats.append(house(m, loc, e0 + 700, n0, 2, 3, 0))           # too small (6 m2)
        osm_e, osm_n = e0 + 800, n0
        feats.append(house(m, loc, osm_e, osm_n, 14, 10, 0))         # OpenStreetMap has it (list row)
        mesh_e, mesh_n = e0 + 900, n0
        feats.append(house(m, loc, mesh_e, mesh_n, 40, 30, 0))       # OpenStreetMap has it (mesh)
        est_ring = house(m, loc, e0 + 1000, n0, 25, 18, 0)              # Microsoft estimates 7.5 m
        tree_ring = house(m, loc, e0 + 1100, n0, 14, 10, 0)             # Microsoft says 21 m for a house: a tree
        feats.append(house(m, loc, e0, n0 + 17000, 16, 11, 0))      # 17 km north, same tile: beyond 15 km, left out
        fp = os.path.join(t, "footprints")                               # Microsoft's layout: .csv.gz, one feature a line
        os.makedirs(fp)
        with gzip.open(os.path.join(fp, "032003223-part-0.csv.gz"), "wt") as f:
            for ring in feats + [est_ring, tree_ring]:
                f.write(json.dumps({"type": "Feature", "properties": {"height": 7.5 if ring is est_ring else 21.0 if ring is tree_ring else -1.0, "confidence": 0.9},
                                    "geometry": {"type": "Polygon", "coordinates": [[list(p) for p in ring]]}}) + "\n")
        faa_lon, faa_lat = loc.lonlat(e0 + 500, n0)
        dof = os.path.join(t, "13-GA.Dat")
        with open(dof, "w") as f:
            f.write("  CURRENCY DATE = 12/23/26\n header\n header\n" + "-" * 127 + "\n")
            f.write(dof_line(faa_lat, faa_lon, "BLDG", 120))
            tw_lon, tw_lat = loc.lonlat(e0 + 40, n0)
            f.write(dof_line(tw_lat, tw_lon, "TOWER", 300))            # a tower: not a building height
        hl, ht = loc.lonlat(e0 + 600, n0)
        hcsv = os.path.join(t, "h.csv")
        open(hcsv, "w").write("lon,lat,height_m,source\n%.7f,%.7f,9.0,Dodge County assessor (3 stories)\n" % (hl, ht))
        ts = os.path.join(t, "TerraSync", "Buildings", "w090n30", "w084n32")
        os.makedirs(ts)
        # an OSM BUILDING_LIST row: front face middle south of the house, body to the north (r = 0)
        ae, an = osm_e, osm_n - 5
        te, tn = e0 + 1300, n0 + 300                    # and an OSM tower, 27 m: the report names it
        open(os.path.join(ts, "osm-list.txt"), "w").write("%.1f %.1f 30 0 0 14 10 3 2 2 0 1 0 0\n%.1f %.1f 30 0 2 20 20 27 0 0 0 1 0 0\n"
                                                          % (-an, ae, -tn, te))
        me, mn = loc.en(*loc.lonlat(mesh_e, mesh_n))
        ac = ("AC3Db\nMATERIAL \"m\" rgb 1 1 1 amb 1 1 1 emis 0 0 0 spec 0 0 0 shi 0 trans 0\nOBJECT world\nkids 1\n"
              "OBJECT poly\nname \"b\"\nnumvert 4\n" +
              "".join("%.2f 8 %.2f\n" % (-(mn + dn), -(me + de)) for de, dn in ((-20, -15), (20, -15), (20, 15), (-20, 15))) +
              "numsurf 1\nSURF 0x10\nmat 0\nrefs 4\n0 0 0\n1 0 0\n2 0 0\n3 0 0\nkids 0\n")
        open(os.path.join(ts, "osm-mesh.ac"), "w").write(ac)
        open(os.path.join(ts, "%d.stg" % b.index), "w").write(
            "BUILDING_LIST osm-list.txt OSMBuildings %.6f %.6f 0\nOBJECT_BUILDING_MESH_ROUGH osm-mesh.ac %.6f %.6f 0 0\n"
            % (alon, alat, alon, alat))
        fake = os.path.join(t, "fgelev")
        open(fake, "w").write("#!/usr/bin/env python3\nimport sys\nfor l in sys.stdin:\n    print(l.split()[0] + ': 25.000 solid')\n")
        os.chmod(fake, 0o755)
        out = os.path.join(t, "out")
        env = dict(os.environ, FGELEV=fake, FGFS_MGA_SCENERY=out, FGFS_MGA_TERRASYNC=os.path.join(t, "TerraSync"),
                   FGFS_MGA_BUILDINGS_CACHE=os.path.join(t, "cache"))
        cmd = [sys.executable, TOOL, "build", str(lat0), str(lon0), "0", "--footprints", fp, "--dof", dof, "--heights", hcsv]
        p = subprocess.run(cmd, env=env, capture_output=True, text=True)
        check(p.returncode == 0, "build runs" + ("" if p.returncode == 0 else ": " + p.stdout + p.stderr))
        stats = json.load(open(os.path.join(out, "Buildings", "fgfs-mga-buildings.json")))
        check(stats["buildings"] == 44, "44 buildings added (40 houses, FAA one, heights-file one, Microsoft-estimate one, tree-height house): %d" % stats["buildings"])
        check("ours over 15 m: 1; tallest 37 m" in p.stdout and "FAA DOF" in p.stdout.split("ours over 15 m")[1].splitlines()[0],
              "report: our tallest is the FAA building, with its source")
        check("OpenStreetMap's own buildings over 15 m within 15 km: 1; tallest 27 m" in p.stdout,
              "report: OpenStreetMap's own 27 m tower is named, so a tall one can be traced (board, Dec 23)")
        check(stats["skipped_osm"] == 2, "2 left out that OpenStreetMap has (list row and mesh): %d" % stats["skipped_osm"])
        check(stats["skipped_small"] == 1, "1 too small left out")
        hs = stats["height_sources"]
        check(hs.get("FAA DOF (measured)") == 1 and hs.get("Dodge County assessor (3 stories)") == 1
              and hs.get("Microsoft height estimate (aerial imagery)") == 1
              and hs.get("default (no public height)") == 41,
              "height sources: FAA 1, assessor 1, Microsoft 1, default 41 (a 21 m Microsoft height on a house-size outline is a tree) (%s)" % hs)
        d = os.path.join(out, "Buildings", "w090n30", "w084n32")
        stg = open(os.path.join(d, "%d.stg" % b.index)).read()
        check("BUILDING_LIST mga-footprints-%d.txt OSMBuildings %.6f %.6f 0.00" % (b.index, alon, alat) in stg, "STG names the list, inside its own tile")
        rows = [l.split() for l in open(os.path.join(d, "mga-footprints-%d.txt" % b.index)) if not l.startswith("#")]
        check(all(len(r) == 14 for r in rows), "every row has the 14 fields SimGear reads")
        tall = [r for r in rows if abs(float(r[7]) - 120 * 0.3048) < 0.2]
        check(len(tall) == 1 and tall[0][4] == "2" and tall[0][8] == "0.0", "FAA building stands 36.6 m (120 ft), flat, large (11 storeys)")
        check(all(abs(float(r[2]) + m.horizon_drop(float(r[1]), -float(r[0])) - 25) < 0.02 for r in rows),
              "bases sit on FlightGear's ground (25 m) less the Earth's curve")
        # fgelev prints -1000 where it finds no terrain: a miss takes the nearest found ground, never -1000
        miss = os.path.join(t, "fgelev-miss")
        open(miss, "w").write("#!/usr/bin/env python3\nimport sys\nfor l in sys.stdin:\n    i = int(l.split()[0])\n"
                              "    print(str(i) + (': -1000' if i % 3 == 1 else ': 25.000 solid'))\n")
        os.chmod(miss, 0o755)
        p = subprocess.run(cmd, env=dict(env, FGELEV=miss), capture_output=True, text=True)
        rows = [l.split() for l in open(os.path.join(d, "mga-footprints-%d.txt" % b.index)) if not l.startswith("#")]
        worst = max(abs(float(r[2]) + m.horizon_drop(float(r[1]), -float(r[0])) - 25) for r in rows)
        check(p.returncode == 0 and len(rows) == 44 and worst < 0.02,
              "fgelev misses every third point: all 44 still on the found ground (25 m), worst %.2f m off" % worst)
        none = os.path.join(t, "fgelev-none")
        open(none, "w").write("#!/usr/bin/env python3\nimport sys\nfor l in sys.stdin:\n    print(l.split()[0] + ': -1000')\n")
        os.chmod(none, 0o755)
        p = subprocess.run(cmd, env=dict(env, FGELEV=none), capture_output=True, text=True)
        st = json.load(open(os.path.join(out, "Buildings", "fgfs-mga-buildings.json")))
        check(p.returncode == 0 and st["buildings"] == 0 and st["skipped_no_ground"] == 44 and "terrain isn't there" in p.stdout,
              "fgelev finds no terrain at all: none placed, all 44 counted and reported (%s, %s)" % (st["buildings"], st.get("skipped_no_ground")))
        p = subprocess.run(cmd, env=env, capture_output=True, text=True)      # back to the normal build for what follows
        open(os.path.join(d, "keep-me.stg"), "w").write("OBJECT_SHARED Models/x.xml 0 0 0 0\n")
        p = subprocess.run(cmd, env=env, capture_output=True, text=True)
        check(p.returncode == 0 and os.path.exists(os.path.join(d, "keep-me.stg")), "second build keeps files that aren't its own")
        p = subprocess.run(cmd + ["--if-needed"], env=env, capture_output=True, text=True)
        check(p.returncode == 0 and "nothing to do" in p.stdout, "--if-needed: an unchanged build is skipped")
        p = subprocess.run([sys.executable, TOOL, "build", "32.2", "-83.18", "9"], env=env, capture_output=True, text=True)
        check(p.returncode == 2, "RING over 3 refused")
        # an earlier, wider build left our files in a tile that's now out of range: they go, others' stay
        wide = os.path.join(out, "Buildings", "w090n30", "w083n32"); os.makedirs(wide, exist_ok=True)
        open(os.path.join(wide, "mga-footprints-1.txt"), "w").write("# old\n")
        open(os.path.join(wide, "1.stg"), "w").write("# fgfs-mga-buildings: footprints OpenStreetMap doesn't have yet\n")
        open(os.path.join(wide, "2.stg"), "w").write("OBJECT_SHARED Models/x.xml 0 0 0 0\n")
        p = subprocess.run([sys.executable, TOOL, "build", str(lat0), str(lon0), "1", "--footprints", fp, "--dof", dof, "--heights", hcsv],
                           env=env, capture_output=True, text=True)
        check(p.returncode == 0 and sorted(os.listdir(wide)) == ["2.stg"] and "within 15 km" in p.stdout,
              "out-of-range tile: our old files removed, others kept (%s)" % sorted(os.listdir(wide)))
        # the FAA's daily zip: one file for all states (or one per state in a folder): cut to the area
        import zipfile
        for inner in ("DOF.DAT", "DOF_261223/13-GA.Dat"):
            zp = os.path.join(t, "dof.zip")
            with zipfile.ZipFile(zp, "w") as z:
                z.writestr(inner, "  CURRENCY DATE = 12/23/26\n" + "-" * 127 + "\n" + dof_line(faa_lat, faa_lon, "BLDG", 120)
                           + dof_line(30.27, -97.74, "BLDG", 300))      # Austin, Texas: far away
            cut = os.path.join(t, "cut.Dat")
            n = m.dof_cut(zp, cut, m.km_box(lat0, lon0, 17), "x")
            got = m.read_dof(cut, (lon0 - 1, lat0 - 1, lon0 + 1, lat0 + 1))
            check(n == 1 and len(got) == 1 and abs(got[0][2] - 120 * 0.3048) < 0.01,
                  "FAA zip with %s: only the record near the start kept, and it reads back" % inner)

        # ---- downloads: a stand-in of Microsoft's two hosts and the FAA, served locally
        srv = os.path.join(t, "srv"); os.makedirs(os.path.join(srv, "new", "UnitedStates"))
        qk = m.quadkey(lon0, lat0)
        gz = os.path.join(srv, "new", "UnitedStates", "part-1.csv.gz")
        with gzip.open(gz, "wt") as f:
            f.write(json.dumps({"type": "Feature", "properties": {"height": -1},
                                "geometry": {"type": "Polygon", "coordinates": [[list(p) for p in feats[0]]]}}) + "\n")
        h = http.server.SimpleHTTPRequestHandler
        class H(h):
            def log_message(self, *a): pass
            def do_GET(self):
                if self.path.startswith("/gone/"):
                    self.send_error(409, "Public access is not permitted on this storage account.")
                    return
                return h.do_GET(self)
        httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), lambda *a, **k: H(*a, directory=srv, **k))
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        base = "http://127.0.0.1:%d/" % httpd.server_port
        open(os.path.join(srv, "new", "dataset-links.csv"), "w").write(
            "Location,QuadKey,Url,Size,UploadDate\nUnitedStates,%s,%snew/UnitedStates/part-1.csv.gz,1KB,2026-08-13\n"
            "Canada,%s,%sgone/x.csv.gz,1KB,2026-08-13\n" % (qk.lstrip("0"), base, qk, base))
        env2 = dict(env, FGFS_MGA_BUILDINGS_CACHE=os.path.join(t, "cache2"),
                    FGFS_MGA_FOOTPRINTS_INDEX=base + "gone/dataset-links.csv " + base + "new/dataset-links.csv",
                    FGFS_MGA_DOF_URL=base + "gone/DOF.ZIP")
        # the first index refuses (409, like the old Georgia link) at once, then the stand-in current one
        mod = TOOL
        t0 = time.time()
        p = subprocess.run([sys.executable, mod, "fetch", str(lat0), str(lon0), "0"], env=env2, capture_output=True, text=True)
        took = time.time() - t0
        fpd = os.path.join(t, "cache2", "footprints")
        got = [f for f in os.listdir(fpd) if not f.endswith(".meta.json")] if os.path.isdir(fpd) else []
        check(p.returncode == 0 and len(got) == 1, "fetch: refused index skipped, footprints for the map square downloaded (%s)" % (p.stdout[-300:] if p.returncode else got))
        check("trying again" not in p.stdout and took < 20, "fetch: HTTP 409 stops at once, no retry loop (%.1f s)" % took)
        check("FAA obstacle file not downloaded" in p.stdout, "fetch: FAA refusal is reported and the build goes on without it")
        env3 = dict(env2, FGFS_MGA_BUILDINGS_CACHE=os.path.join(t, "cache3"))
        p = subprocess.run([sys.executable, mod, "fetch", str(lat0), str(lon0), "0"],
                           env=dict(env3, FGFS_MGA_FOOTPRINTS_LOCATION="Nowhere"), capture_output=True, text=True)
        check(p.returncode == 3 and "has no Nowhere footprints" in p.stdout, "fetch: nothing to download is a clear failure (exit 3)")
        # live: every run asks the server; unchanged files are not downloaded again, changed ones are
        fp1 = os.path.join(fpd, got[0]) if got else ""
        m1 = os.path.getmtime(fp1) if fp1 else 0
        p = subprocess.run([sys.executable, mod, "fetch", str(lat0), str(lon0), "0"], env=env2, capture_output=True, text=True)
        check(p.returncode == 0 and "downloaded new" not in p.stdout and os.path.getmtime(fp1) == m1,
              "live: an unchanged footprint file is checked, not downloaded again")
        with gzip.open(gz, "wt") as f:
            for ring in feats[:2]:
                f.write(json.dumps({"type": "Feature", "properties": {"height": -1},
                                    "geometry": {"type": "Polygon", "coordinates": [[list(q) for q in ring]]}}) + "\n")
        os.utime(gz, (time.time() + 5, time.time() + 5))
        p = subprocess.run([sys.executable, mod, "fetch", str(lat0), str(lon0), "0"], env=env2, capture_output=True, text=True)
        n2 = sum(1 for _ in gzip.open(fp1, "rt")) if fp1 else 0
        check(p.returncode == 0 and "downloaded new footprints" in p.stdout and n2 == 2,
              "live: Microsoft's newer file replaces the saved one (%d footprints)" % n2)
        os.makedirs(os.path.join(srv, "dof"), exist_ok=True)
        with zipfile.ZipFile(os.path.join(srv, "dof", "DAILY_DOF_DAT.ZIP"), "w") as z:
            z.writestr("DOF.DAT", dof_line(lat0, lon0, "BLDG", 120) + dof_line(30.27, -97.74, "BLDG", 300))
        p = subprocess.run([sys.executable, mod, "fetch", str(lat0), str(lon0), "0"],
                           env=dict(env2, FGFS_MGA_DOF_URL=base + "dof/DAILY_DOF_DAT.ZIP"), capture_output=True, text=True)
        near = os.path.join(t, "cache2", "dof-near.Dat")
        check(p.returncode == 0 and "FAA obstacle file: 1 obstacles near the start, 1 of them buildings" in p.stdout and os.path.exists(near),
              "fetch: the FAA file is saved where the build looks for it (board run Dec 23 lost it)")
        p = subprocess.run([sys.executable, mod, "fetch", str(lat0), str(lon0), "0"],
                           env=dict(env2, FGFS_MGA_DOF_URL=base + "dof/DAILY_DOF_DAT.ZIP"), capture_output=True, text=True)
        check("FAA obstacle file updated" not in p.stdout and "FAA obstacle file unchanged: 1 obstacles near the start, 1 of them buildings" in p.stdout,
              "fetch again: unchanged FAA file, same area: not cut again, and still says what it holds (board, Dec 23)")
        httpd.shutdown(); httpd.server_close()
        t0 = time.time()
        p = subprocess.run([sys.executable, mod, "fetch", str(lat0), str(lon0), "0"], env=env2, capture_output=True, text=True)
        check(p.returncode == 0 and "using the saved copy" in p.stdout and time.time() - t0 < 20,
              "offline: the saved copy is used and the output says so (%.1f s)" % (time.time() - t0))
    print("ALL PASSED" if not fails else "%d FAILED" % fails)
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
