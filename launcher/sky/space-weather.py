#!/usr/bin/env python3
"""space-weather.py CACHE_DIR SUN_PNG_TEMPLATE OUT_SUN_PNG: fetch live space weather for fgfs-mga's sky.
Prints FlightGear --prop options on stdout (nothing when no data). Everything is optional: offline it
falls back to a cache under 6 hours old, then to nothing (no aurora, FlightGear's own sun texture).
 - Planetary Kp, observed, 3-hourly: NOAA SWPC services.swpc.noaa.gov (public domain).
 - Sun in visible light with today's sunspots: NASA SDO HMI intensitygram (public domain), turned
   into a sun texture the same size and shape as FlightGear's own sun.png."""
import json, os, sys, time, urllib.request, pathlib
cache = pathlib.Path(sys.argv[1]); cache.mkdir(parents=True, exist_ok=True)
KP_URL = "https://services.swpc.noaa.gov/products/noaa-planetary-k-index.json"
SUN_URL = "https://sdo.gsfc.nasa.gov/assets/img/latest/latest_1024_HMIIC.jpg"
def get(url, path, max_age):
    p = cache / path
    if p.exists() and time.time() - p.stat().st_mtime < max_age:
        return p
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "fgfs-mga"})
        data = urllib.request.urlopen(req, timeout=6).read()
        p.write_bytes(data)
        return p
    except Exception as e:
        print(f"space-weather: {url.split('/')[2]} not reached ({e.__class__.__name__})", file=sys.stderr)
        return p if p.exists() and time.time() - p.stat().st_mtime < 6 * 3600 else None
out = []
p = get(KP_URL, "kp.json", 20 * 60)
if p:
    try:
        rows = json.loads(p.read_text())
        if rows and isinstance(rows[0], list):          # old format: header row then lists
            keys = rows[0]; rows = [dict(zip(keys, r)) for r in rows[1:]]
        last = rows[-1]
        kp = float(last.get("Kp", last.get("kp_index", last.get("kp"))))
        out += [f"--prop:/environment/mga-space-weather/kp={kp:.2f}",
                f"--prop:/environment/mga-space-weather/kp-time={last.get('time_tag', '')}".replace(" ", "T")]
    except Exception as e:
        print(f"space-weather: Kp data not understood ({e})", file=sys.stderr)
if len(sys.argv) > 3:
    s = get(SUN_URL, "sun-hmi.jpg", 6 * 3600)
    if s:
        try:
            from PIL import Image, ImageOps
            import numpy as np
            tpl = Image.open(sys.argv[2]).convert("RGBA")
            ta = np.asarray(tpl)[:, :, 3].astype(float)
            ys, xs = np.nonzero(ta > 128); ty0, ty1, tx0, tx1 = ys.min(), ys.max(), xs.min(), xs.max()
            g = np.asarray(ImageOps.grayscale(Image.open(s))).astype(float)
            h, w = g.shape
            yy, xx = np.mgrid[0:h, 0:w]
            core = g[(yy - h / 2) ** 2 + (xx - w / 2) ** 2 < (0.3 * w) ** 2]
            disc = g > 0.25 * np.percentile(core, 90)
            ys, xs = np.nonzero(disc); cy, cx = (ys.min() + ys.max()) / 2, (xs.min() + xs.max()) / 2
            r = max(ys.max() - ys.min(), xs.max() - xs.min()) / 2
            crop = Image.fromarray(g.clip(0, 255).astype("uint8")).crop((int(cx - r), int(cy - r), int(cx + r), int(cy + r)))
            crop = np.asarray(crop.resize((tx1 - tx0 + 1, ty1 - ty0 + 1), Image.LANCZOS)).astype(float)
            crop = (crop / np.percentile(crop, 99.5)).clip(0, 1)   # quiet photosphere at disc centre = white
            rgb = np.ones((tpl.height, tpl.width), float)
            rgb[ty0:ty1 + 1, tx0:tx1 + 1] = crop
            o = np.asarray(tpl).copy()
            for c in range(3):
                o[:, :, c] = (o[:, :, c].astype(float) * rgb).clip(0, 255).astype("uint8")
            pathlib.Path(sys.argv[3]).parent.mkdir(parents=True, exist_ok=True)
            Image.fromarray(o, "RGBA").save(sys.argv[3])
            out.append(f"--prop:/environment/mga-space-weather/sun-image-time={time.strftime('%Y-%m-%dT%H:%M', time.gmtime(s.stat().st_mtime))}")
        except Exception as e:
            print(f"space-weather: sun image not used ({e})", file=sys.stderr)
print(" ".join(out))
