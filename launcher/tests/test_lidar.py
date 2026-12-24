#!/usr/bin/env python3
"""fgfs-mga-buildings lidar heights without the network: a stand-in USGS survey (Entwine Point Tiles,
web mercator, LAZ) served locally, with a 7 m house, a tree beside it and an empty field.

  python3 test_lidar.py            uses the lidar reader in FGFS_MGA_LIDAR_VENV (or the default folder);
                                   says SKIP and passes when no reader is installed
  python3 test_lidar.py --install  first installs the reader from PyPI into a temporary folder (CI)
"""
import gzip, http.server, json, math, os, shutil, subprocess, sys, tempfile, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "src", "fgfs-mga-buildings")
R = 6378137.0
fails = 0


def check(ok, what):
    global fails
    print(("PASS  " if ok else "FAIL  ") + what)
    fails += 0 if ok else 1


def merc(lon, lat):
    return R * math.radians(lon), R * math.log(math.tan(math.pi / 4 + math.radians(lat) / 2))


def unmerc(x, y):
    return math.degrees(x / R), math.degrees(2 * math.atan(math.exp(y / R)) - math.pi / 2)


def rect(cx, cy, w, d):
    """lon/lat ring of a w x d metre box centred on mercator cx, cy"""
    k = 1 / math.cos(math.radians(unmerc(cx, cy)[1]))
    hw, hd = w / 2 * k, d / 2 * k
    return [list(unmerc(cx + a, cy + b)) for a, b in ((-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd), (-hw, -hd))]


def write_laz(path, pts):
    """pts: list of (x, y, z, class[, number of returns]) in mercator metres, written with the reader under test"""
    code = r'''
import sys, json, numpy as np, laspy
pts = np.array([p + [1] * (5 - len(p)) for p in json.load(open(sys.argv[2]))], dtype=float)
h = laspy.LasHeader(point_format=6, version="1.4")
h.scales = [0.01, 0.01, 0.01]; h.offsets = [pts[:, 0].min(), pts[:, 1].min(), 0]
las = laspy.LasData(h)
las.x, las.y, las.z = pts[:, 0], pts[:, 1], pts[:, 2]
las.classification = pts[:, 3].astype(np.uint8)
las.number_of_returns = pts[:, 4].astype(np.uint8)
las.return_number = np.ones(len(pts), dtype=np.uint8)
las.write(sys.argv[1])
'''
    jp = path + ".json"
    json.dump(pts, open(jp, "w"))
    subprocess.run([PY, "-I", "-c", code, path, jp], check=True)
    os.remove(jp)


def main():
    global PY
    tmp = tempfile.mkdtemp(prefix="fgfs-mga-lidar-")
    env = dict(os.environ, FGFS_MGA_BUILDINGS_CACHE=os.path.join(tmp, "cache"))
    venv = os.environ.get("FGFS_MGA_LIDAR_VENV", os.path.join(os.path.expanduser("~"), ".local", "share", "fgfs-mga", "lidar-venv"))
    if "--install" in sys.argv:
        venv = os.path.join(tmp, "lidar-venv")
        env["FGFS_MGA_LIDAR_VENV"] = venv
        p = subprocess.run([sys.executable, TOOL, "install-lidar"], env=env, capture_output=True, text=True)
        check(p.returncode == 0 and "lidar reader installed" in p.stdout, "install-lidar: laspy and lazrs from PyPI in their own folder")
        p = subprocess.run([sys.executable, TOOL, "install-lidar"], env=env, capture_output=True, text=True)
        check(p.returncode == 0 and "already installed" in p.stdout, "install-lidar again: already installed, nothing done")
        check(os.path.exists(os.path.join(venv, "fgfs-mga-lidar.txt")), "the reader's folder carries a note saying how to remove it")
    env["FGFS_MGA_LIDAR_VENV"] = venv
    PY = os.path.join(venv, "bin", "python")
    if not (os.path.exists(PY) and subprocess.run([PY, "-I", "-c", "import laspy, lazrs"], capture_output=True).returncode == 0):
        print("SKIP  no lidar reader installed (python3 test_lidar.py --install puts one in a temporary folder)")
        shutil.rmtree(tmp, ignore_errors=True)
        return 0

    lon0, lat0 = -83.1785, 32.1985
    x0, y0 = merc(lon0, lat0)
    k = 1 / math.cos(math.radians(lat0))
    # the survey's cube, and the depth-8 cell around the start
    bx0, by0 = x0 - 40000, y0 - 40000
    width = 80000.0
    D = 8
    ci, cj = int((x0 - bx0) / width * 2 ** D), int((y0 - by0) / width * 2 ** D)
    srv = os.path.join(tmp, "srv"); proj = os.path.join(srv, "TEST_Survey_2019")
    os.makedirs(os.path.join(proj, "ept-hierarchy")); os.makedirs(os.path.join(proj, "ept-data"))
    ept = {"bounds": [bx0, by0, -500, bx0 + width, by0 + width, width - 500], "dataType": "laszip", "hierarchyType": "json",
           "points": 0, "span": 128, "version": "1.0.0", "srs": {"authority": "EPSG", "horizontal": "3857"}, "schema": []}
    json.dump(ept, open(os.path.join(proj, "ept.json"), "w"))
    house_c = (x0, y0); field_c = (x0 + 60 * k, y0 + 60 * k); tree_c = (x0 + 12 * k, y0)
    shaded_c = (x0 - 60 * k, y0 - 60 * k)               # a house under tall pines: the lidar sees the trees
    pts = []
    for i in range(-30, 31, 2):                         # ground at 100 m all around, 2 m apart
        for j in range(-30, 31, 2):
            gx, gy = x0 + i * k, y0 + j * k
            inside_house = abs(i) <= 6 and abs(j) <= 5
            if not inside_house:
                pts.append([gx, gy, 100.0, 2])
            pts.append([field_c[0] + i * k / 3, field_c[1] + j * k / 3, 100.0, 2])
    for i in range(-5, 6):                              # flat roof at 107 m over the 12 x 10 m house
        for j in range(-4, 5):
            pts.append([x0 + i * k, y0 + j * k, 107.0, 1])
    for i in range(-2, 3):                              # a 15 m tree just east of it (vegetation, class 5)
        for j in range(-2, 3):
            pts.append([tree_c[0] + i * k, tree_c[1] + j * k, 115.0, 5])
    for i in range(-5, 6):                              # pine tops 22 m up over the shaded house: split returns
        for j in range(-4, 5):
            pts.append([shaded_c[0] + i * k, shaded_c[1] + j * k, 122.0, 1, 3])
            pts.append([shaded_c[0] + i * k + 0.3 * k, shaded_c[1] + j * k, 112.0, 5, 3])
    for i in range(-12, 13, 2):
        for j in range(-12, 13, 2):
            if abs(i) > 6 or abs(j) > 5:
                pts.append([shaded_c[0] + i * k, shaded_c[1] + j * k, 100.0, 2])
    for n in range(3):                                  # noise high above the house: must not count
        pts.append([x0 + n * k, y0, 160.0, 7])
    root = "0-0-0-0"; d6 = "6-%d-%d-0" % (ci >> 2, cj >> 2); d8 = "8-%d-%d-0" % (ci, cj)
    write_laz(os.path.join(proj, "ept-data", d8 + ".laz"), pts[: len(pts) * 3 // 4])
    write_laz(os.path.join(proj, "ept-data", root + ".laz"), pts[len(pts) * 3 // 4:])
    json.dump({root: 10, d6: -1}, open(os.path.join(proj, "ept-hierarchy", root + ".json"), "w"))
    json.dump({d6: 0, d8: 10}, open(os.path.join(proj, "ept-hierarchy", d6 + ".json"), "w"))
    area = [[lon0 - 0.05, lat0 - 0.05], [lon0 + 0.05, lat0 - 0.05], [lon0 + 0.05, lat0 + 0.05], [lon0 - 0.05, lat0 + 0.05], [lon0 - 0.05, lat0 - 0.05]]

    class H(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *a): pass
    httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), lambda *a, **kw: H(*a, directory=srv, **kw))
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    base = "http://127.0.0.1:%d/" % httpd.server_port
    idx = {"type": "FeatureCollection", "features": [
        {"type": "Feature", "properties": {"name": "TEST_Old_2010", "url": base + "TEST_Old_2010/ept.json"},
         "geometry": {"type": "Polygon", "coordinates": [area]}},
        {"type": "Feature", "properties": {"name": "TEST_Survey_2019", "url": base + "TEST_Survey_2019/ept.json"},
         "geometry": {"type": "Polygon", "coordinates": [area]}}]}
    json.dump(idx, open(os.path.join(srv, "resources.geojson"), "w"))
    env.update(FGFS_MGA_LIDAR_INDEX=base + "resources.geojson")
    fpd = os.path.join(tmp, "cache", "footprints"); os.makedirs(fpd)
    with gzip.open(os.path.join(fpd, "032003223-part-0.csv.gz"), "wt") as f:
        for ring in (rect(*house_c, 12, 10), rect(*field_c, 10, 10), rect(*shaded_c, 12, 10)):
            f.write(json.dumps({"type": "Feature", "properties": {"height": 9.0 if ring == rect(*shaded_c, 12, 10) else -1},
                                "geometry": {"type": "Polygon", "coordinates": [ring]}}) + "\n")

    # system python (no laspy) hands the command to the reader's own python
    p = subprocess.run([sys.executable, "-I", TOOL, "lidar", str(lat0), str(lon0), "1"], env=env, capture_output=True, text=True)
    csvp = os.path.join(tmp, "cache", "lidar-heights.csv")
    allrows = [l.split(",") for l in open(csvp).read().splitlines()[2:]] if os.path.exists(csvp) else []
    rows = [r for r in allrows if r[2] != "trees"]
    check(p.returncode == 0 and "TEST_Survey_2019" in p.stdout, "the newest survey over the point is used (2019, not 2010)")
    check(len(rows) == 1 and abs(float(rows[0][2]) - 7.0) < 0.15,
          "house measured at 7 m: roof minus ground, the tree and the noise left out (%s)" % (rows or p.stdout[-300:]))
    check("1 without enough points" in p.stdout or "1 not standing" in p.stdout, "the empty field gets no lidar height")
    check("1 roofs hidden by trees" in p.stdout and sum(1 for r in allrows if r[2] == "trees") == 1,
          "a house under 22 m pines gets no lidar height (tree tops aren't a roof; board, Dec 23: towers)")
    p = subprocess.run([sys.executable, "-I", TOOL, "lidar", str(lat0), str(lon0), "1", "--if-needed"], env=env, capture_output=True, text=True)
    check(p.returncode == 0 and "nothing to do" in p.stdout, "--if-needed: same survey, same footprints: not measured again")
    # a new version of the survey (USGS re-processed it): measured again, old tiles dropped
    ept["points"] = 1
    json.dump(ept, open(os.path.join(proj, "ept.json"), "w"))
    os.utime(os.path.join(proj, "ept.json"), (time.time() + 5, time.time() + 5))
    p = subprocess.run([sys.executable, "-I", TOOL, "lidar", str(lat0), str(lon0), "1", "--if-needed"], env=env, capture_output=True, text=True)
    vers = [d for d in os.listdir(os.path.join(tmp, "cache", "lidar", "TEST_Survey_2019")) if d.startswith("v-")]
    check(p.returncode == 0 and "lidar heights for 1 of 3" in p.stdout and len(vers) == 1,
          "live: a newer version of the survey is measured again and the old tiles go (%s)" % vers)
    httpd.shutdown(); httpd.server_close()
    p = subprocess.run([sys.executable, "-I", TOOL, "lidar", str(lat0), str(lon0), "1", "--if-needed"], env=env, capture_output=True, text=True)
    check(p.returncode == 0 and "using the saved copy" in p.stdout and "nothing to do" in p.stdout,
          "offline: the saved survey is used and the output says so")

    # the build uses it: lidar ranks above the FAA and Microsoft's estimate
    fake = os.path.join(tmp, "fgelev")
    open(fake, "w").write("#!/usr/bin/env python3\nimport sys\nfor l in sys.stdin:\n    print(l.split()[0] + ': 25.000 solid')\n")
    os.chmod(fake, 0o755)
    benv = dict(env, FGELEV=fake, FGFS_MGA_SCENERY=os.path.join(tmp, "out"), FGFS_MGA_TERRASYNC=os.path.join(tmp, "TerraSync"))
    p = subprocess.run([sys.executable, "-I", TOOL, "build", str(lat0), str(lon0), "0"], env=benv, capture_output=True, text=True)
    hl = [l for l in p.stdout.splitlines() if "heights:" in l]
    check(p.returncode == 0 and "USGS 3DEP lidar (measured) 1" in p.stdout, "build: the house takes its lidar height (%s)" % hl)
    check("default (lidar: roof hidden by trees) 1" in p.stdout,
          "build: the house under pines keeps a default height, not Microsoft's image-based 9 m (%s)" % hl)

    # remove-lidar only removes a folder it made
    other = os.path.join(tmp, "not-ours"); os.makedirs(other)
    p = subprocess.run([sys.executable, TOOL, "remove-lidar"], env=dict(env, FGFS_MGA_LIDAR_VENV=other), capture_output=True, text=True)
    check(p.returncode == 1 and os.path.isdir(other), "remove-lidar leaves a folder it didn't make")
    if "--install" in sys.argv:
        p = subprocess.run([sys.executable, TOOL, "remove-lidar"], env=env, capture_output=True, text=True)
        check(p.returncode == 0 and not os.path.exists(venv), "remove-lidar removes the reader's folder")
    shutil.rmtree(tmp, ignore_errors=True)
    print("ALL PASSED" if not fails else "%d FAILED" % fails)
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
