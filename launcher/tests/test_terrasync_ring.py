#!/usr/bin/env python3
"""fgfs-mga-terrasync with a RING: fetches the 3x3 tiles around KEZM (terrain, objects and the five OSM 3D
layers) from a local stand-in server laid out like TerraSync's two servers, unpacks the osm2city packs,
and keeps tiles that are already current on the second run. No network needed."""
import hashlib, http.server, io, os, subprocess, sys, tarfile, tempfile, threading

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "src", "fgfs-mga-terrasync")
OSM = ("Buildings", "Roads", "Pylons", "Trees", "Details")
fails = 0


def check(ok, what):
    global fails
    print(("PASS  " if ok else "FAIL  ") + what)
    fails += 0 if ok else 1


def sha1(b):
    return hashlib.sha1(b).hexdigest()


def build_server(root):
    """Files for every 1x1 tile from lon -86..-81, lat 30..34 on both stand-in servers."""
    tens = {}
    for lat in range(30, 35):
        for lon in range(-86, -81):
            ten = "w%03dn%02d" % (abs((lon // 10) * 10), (lat // 10) * 10)
            one = "w%03dn%02d" % (abs(lon), lat)
            for kind in ("Terrain", "Objects"):
                d = os.path.join(root, "ws20", kind, ten, one)
                os.makedirs(d, exist_ok=True)
                data = ("%s %s\n" % (kind, one)).encode()
                open(os.path.join(d, "1.stg"), "wb").write(data)
                open(os.path.join(d, ".dirindex"), "w").write("version:1\nf:1.stg:%s:%d\n" % (sha1(data), len(data)))
            for kind in OSM:
                buf = io.BytesIO()
                with tarfile.open(fileobj=buf, mode="w:xz") as tf:
                    body = ("OBJECT_STATIC %s.ac\n" % kind).encode()
                    ti = tarfile.TarInfo(one + "/9.stg"); ti.size = len(body); ti.mode = 0o644
                    di = tarfile.TarInfo(one); di.type = tarfile.DIRTYPE; di.mode = 0o755
                    tf.addfile(di); tf.addfile(ti, io.BytesIO(body))
                d = os.path.join(root, "o2c", kind, ten)
                os.makedirs(d, exist_ok=True)
                open(os.path.join(d, one + ".txz"), "wb").write(buf.getvalue())
                tens.setdefault((kind, ten), []).append("t:%s.txz:%s:%d" % (one, sha1(buf.getvalue()), len(buf.getvalue())))
    for (kind, ten), lines in tens.items():
        open(os.path.join(root, "o2c", kind, ten, ".dirindex"), "w").write("version:1\n" + "\n".join(lines) + "\n")


def main():
    with tempfile.TemporaryDirectory() as t:
        srv = os.path.join(t, "srv"); build_server(srv)
        h = http.server.SimpleHTTPRequestHandler
        handler = lambda *a, **k: h(*a, directory=srv, **k)
        h.log_message = lambda *a: None
        httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        base = "http://127.0.0.1:%d/" % httpd.server_port
        env = dict(os.environ, HOME=os.path.join(t, "home"), FGFS_MGA_TS_WS20=base + "ws20/", FGFS_MGA_TS_O2C=base + "o2c/")
        run = lambda *a: subprocess.run([sys.executable, TOOL, *a], env=env, capture_output=True, text=True)
        ts = os.path.join(t, "home", ".fgfs", "TerraSync")
        r = run("32.2139", "-83.1276", "1")
        check(r.returncode == 0, "ring 1 around KEZM downloads cleanly")
        want = ["w%03dn%02d" % (lo, la) for la in (31, 32, 33) for lo in (83, 84, 85)]
        got = sorted(d for d in os.listdir(os.path.join(ts, "Terrain", "w090n30")))
        check(got == sorted(want), "terrain for the 9 tiles around KEZM: " + ", ".join(got))
        check(all(os.path.isfile(os.path.join(ts, k, "w090n30", one, "9.stg")) for k in OSM for one in want),
              "all five OSM 3D layers unpacked for all 9 tiles")
        check(r.stdout.splitlines()[0].count("w084n32") == 1 and "(w084n32," in r.stdout.splitlines()[0],
              "KEZM's own tile comes first")
        r2 = run("32.2139", "-83.1276", "1")
        check(r2.returncode == 0 and r2.stdout.count("already current") == 45, "second run keeps the 45 current OSM packs")
        r0 = run("32.2139", "-83.1276")
        check(r0.returncode == 0 and "1 tile(s) (w084n32)" in r0.stdout, "no RING: only the tile around the point")
        check(run("32.2", "-83.1", "9").returncode == 2, "RING over 3 refused")
        import time as _t
        t0 = _t.time()
        r = subprocess.run([sys.executable, TOOL, "32.2139", "-83.1276", "1"], capture_output=True, text=True,
                           env=dict(env, FGFS_MGA_TS_WS20="http://127.0.0.1:9/", FGFS_MGA_TS_O2C="http://127.0.0.1:9/"))
        check(r.returncode == 1 and "skipping the rest" in r.stdout and _t.time() - t0 < 40,
              "no network: gives up on the server after the first tile, not 63 times (%.0f s)" % (_t.time() - t0))
        httpd.shutdown()
    print("ALL PASSED" if not fails else "%d FAILED" % fails)
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
