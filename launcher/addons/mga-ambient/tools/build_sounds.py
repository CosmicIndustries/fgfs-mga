#!/usr/bin/env python3
"""Make mga-ambient's clips from real Freesound recordings (fgfs-mga, GPL-2.0-or-later), 2026-12-24.

  build_sounds.py fetch SOURCES.json DLDIR        download previews (needs freesound.org and cdn.freesound.org)
  build_sounds.py cut   SOURCES.json DLDIR OUT     cut the clips into OUT (the add-on's Sounds folder)
  build_sounds.py all   SOURCES.json DLDIR OUT     both; skips the download when DLDIR already has each file
  build_sounds.py uptodate SOURCES.json OUT        exit 0 if OUT was made from this SOURCES.json and this tool

fetch: for every Freesound id in SOURCES.json it reads the sound's own page, takes the licence from it and
keeps the recording only if it is CC0 1.0 or CC BY 3.0/4.0 (not NC, ND, SA or Sampling+). It saves
DLDIR/<id>.mp3 (the 128 kbps preview) and DLDIR/index.json (title, author, page, licence).

cut: per layer, the first recording that was kept. "bed" layers (rain, wind, insects, frogs, traffic) take the
steadiest stretches, without bangs; "song" layers (birds) the busiest stretches in the 1.5-9 kHz band, without
bangs. Each clip is mono 32 kHz 16-bit, A-weighted to the same loudness as the real-sounds engine cruise loop
(so gain 1.0 means the same thing for both), high-passed at 30 Hz, and given a sine fade over its whole length
so two copies half a clip apart sum to a steady level. A clip is LEN - 0.25 s long so a queue is always free
when its next clip is due. Writes OUT/clips.xml (what the add-on loads) and OUT/CREDITS.md (who recorded what,
the licence and the part used). Needs ffmpeg and numpy.
"""
import hashlib, html, json, os, re, subprocess, sys, time, urllib.parse, urllib.request, wave

import numpy as np

RATE = 32000
GAP_S = 0.25                    # clip is this much shorter than its slot
TARGET_DBA_FS = -35.2           # A-weighted RMS, dBFS, of aircraft/real-sounds/Sounds/piston-cruise.wav (a test checks it)
UA = "fgfs-mga ambient (https://github.com/CosmicIndustries/fgfs-mga)"
ALLOWED = {"publicdomain/zero/1.0": "CC0 1.0", "licenses/by/3.0": "CC BY 3.0", "licenses/by/4.0": "CC BY 4.0"}
LICENCE_URL = {"CC0 1.0": "https://creativecommons.org/publicdomain/zero/1.0/",
               "CC BY 3.0": "https://creativecommons.org/licenses/by/3.0/",
               "CC BY 4.0": "https://creativecommons.org/licenses/by/4.0/"}


# ------------------------------------------------------------------ fetch
def licence_of(page):
    """(key, []) when the page names exactly one Creative Commons licence, else (None, all it names)."""
    links = sorted(set(m.group(1) for m in re.finditer(
        r'href="https?://creativecommons\.org/((?:publicdomain|licenses)/[a-z+\-]+/[0-9.]+)/?"', page)))
    return (links[0], []) if len(links) == 1 else (None, links)


def preview_of(page, sid):
    m = re.search(r'https://cdn\.freesound\.org/previews/\d+/%d_\d+-hq\.mp3' % sid, page)
    return m.group(0) if m else ""


def meta(page, prop):
    m = (re.search(r'<meta[^>]+property="%s"[^>]+content="([^"]*)"' % re.escape(prop), page) or
         re.search(r'<meta[^>]+content="([^"]*)"[^>]+property="%s"' % re.escape(prop), page))
    return html.unescape(m.group(1)) if m else ""


def _get(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=20) as r:
        return r.geturl(), r.read()


def describe(sid, url, page):
    """What the index keeps about one sound page (no network)."""
    rec = {"id": sid, "page": url, "title": meta(page, "og:title")}
    m = re.search(r"freesound\.org/people/([^/]+)/sounds/", url)
    rec["author"] = urllib.parse.unquote(m.group(1)) if m else ""
    lic, seen = licence_of(page)
    if lic not in ALLOWED:
        rec["status"] = "rejected: licence %s" % (lic or seen or "not found")
        return rec
    rec["licence"] = ALLOWED[lic]
    rec["preview"] = preview_of(page, sid)
    rec["status"] = "ok" if rec["preview"] else "rejected: no preview on the page"
    return rec


def fetch(sources, dl, get=_get, pause=1.0):
    os.makedirs(dl, exist_ok=True)
    idx_path = os.path.join(dl, "index.json")
    old = {}
    if os.path.exists(idx_path):
        with open(idx_path) as f:
            old = {r["id"]: r for r in json.load(f)}
    index = []
    for layer, spec in sources["layers"].items():
        for sid in spec["ids"]:
            mp3 = os.path.join(dl, "%d.mp3" % sid)
            if sid in old and old[sid].get("status") == "ok" and os.path.exists(mp3):
                index.append(old[sid]); continue
            print("  %-14s %7d  downloading..." % (layer, sid))
            try:
                url, body = get("https://freesound.org/s/%d/" % sid)
                rec = describe(sid, url, body.decode("utf-8", "replace"))
                if rec["status"] == "ok":
                    _, audio = get(rec["preview"])
                    with open(mp3 + ".part", "wb") as f:
                        f.write(audio)
                    os.replace(mp3 + ".part", mp3)
            except Exception as e:  # keep going; the index says what failed
                rec = {"id": sid, "status": "failed: %s" % e}
            rec["layer"] = layer
            index.append(rec)
            print("  %-14s %7d  %s  %s" % (layer, sid, rec["status"], rec.get("title", "")))
            time.sleep(pause)
    with open(idx_path, "w") as f:
        json.dump(index, f, indent=1)
    return index


# ------------------------------------------------------------------ audio
def decode(path):
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-t", "300", "-i", path, "-ac", "1", "-ar", str(RATE),
                          "-af", "highpass=f=30", "-f", "f32le", "-"], stdin=subprocess.DEVNULL, capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(np.float64)


def a_weight_db(f):
    f = np.maximum(np.asarray(f, dtype=np.float64), 1e-3)
    f2 = f * f
    ra = (12194.0 ** 2 * f2 * f2) / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194.0 ** 2))
    return 20 * np.log10(ra) + 2.0


def a_weighted(x, rate=RATE):
    spec = np.fft.rfft(x)
    spec *= 10 ** (a_weight_db(np.fft.rfftfreq(len(x), 1 / rate)) / 20)
    return np.fft.irfft(spec, len(x))


def rms_db(x):
    return 20 * np.log10(max(np.sqrt(np.mean(np.asarray(x) ** 2)), 1e-9))


def band(x, lo, hi, rate=RATE):
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / rate)
    spec[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(spec, len(x))


def frame_db(x, hop):
    n = len(x) // hop
    fr = x[:n * hop].reshape(n, hop)
    return 10 * np.log10(np.maximum(np.mean(fr * fr, axis=1), 1e-18))


def choose(x, kind, clip_s, count, rate=RATE):
    """Start times (s) of `count` non-overlapping clip_s windows, best first."""
    hop = int(0.25 * rate)
    lev = frame_db(a_weighted(x, rate), hop)
    act = frame_db(band(x, 1500, 9000, rate), hop) if kind == "song" else None
    w = int(round(clip_s / 0.25))
    if len(lev) < w:
        raise ValueError("recording (%.1f s) is shorter than a clip (%.1f s)" % (len(x) / rate, clip_s))
    scores = []
    for s in range(0, len(lev) - w + 1, 2):            # every 0.5 s
        seg = lev[s:s + w]
        med = np.median(seg)
        bang = max(0.0, float(np.max(seg) - med - (10 if kind == "song" else 6)))
        if kind == "bed":
            score = float(np.std(seg)) + 2 * bang
        else:
            busy = float(np.median(act[s:s + w]) - med)  # bird band against everything
            score = 0.3 * float(np.std(seg)) + 2 * bang - busy
        scores.append((score, s))
    scores.sort()
    picked = []
    for score, s in scores:
        if all(abs(s - p) >= w for p in picked):
            picked.append(s)
        if len(picked) == count:
            break
    return [p * 0.25 for p in picked]


def make_clip(x, start_s, slot_s, rate=RATE):
    n = int(round((slot_s - GAP_S) * rate))
    seg = np.array(x[int(round(start_s * rate)):][:n], dtype=np.float64)
    if len(seg) < n:
        raise ValueError("clip runs past the end of the recording")
    seg *= 10 ** ((TARGET_DBA_FS - rms_db(a_weighted(seg, rate))) / 20)
    seg *= np.sin(np.pi * (np.arange(n) + 0.5) / n)   # sine fade over the whole clip
    peak = float(np.max(np.abs(seg)))
    if peak > 0.98:
        seg *= 0.98 / peak
    return seg


def write_wav(path, x, rate=RATE):
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def cut(sources, dl, out, decoder=None):
    decoder = decoder or decode
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(dl, "index.json")) as f:
        index = {r["id"]: r for r in json.load(f)}
    xml = ['<?xml version="1.0" encoding="UTF-8"?>',
           "<!-- written by tools/build_sounds.py; see CREDITS.md -->", "<PropertyList>"]
    credits = ["# mga-ambient recordings", "",
               "Cut from Freesound (freesound.org) recordings, from their 128 kbps previews, by "
               "`tools/build_sounds.py`: mono, 32 kHz, high-passed at 30 Hz, levelled to the engine pack's "
               "loudness and faded in and out over each clip. Only CC0 and CC BY recordings are used.", "",
               "| Layer | Recording | Recorded by | Licence | Parts used |", "|---|---|---|---|---|"]
    made = {}
    for layer, spec in sources["layers"].items():
        rec = next((index[i] for i in spec["ids"] if i in index and index[i].get("status") == "ok"
                    and os.path.exists(os.path.join(dl, "%d.mp3" % i))), None)
        if rec is None:
            print("  %-14s no recording (none of %s downloaded with an allowed licence)" % (layer, spec["ids"]))
            continue
        x = decoder(os.path.join(dl, "%d.mp3" % rec["id"]))
        try:
            starts = choose(x, spec["kind"], spec["length_s"] - GAP_S, spec["variants"])
        except ValueError as e:
            print("  %-14s %s" % (layer, e)); continue
        files = []
        for k, st in enumerate(starts):
            name = "%s-%d.wav" % (layer, k + 1)
            write_wav(os.path.join(out, name), make_clip(x, st, spec["length_s"]))
            files.append(name)
        made[layer] = files
        xml += ["  <layer>", "    <name>%s</name>" % layer,
                "    <length-s type=\"double\">%g</length-s>" % spec["length_s"]]
        xml += ["    <file>%s</file>" % f for f in files] + ["  </layer>"]
        parts = ", ".join("%.1f-%.1f s" % (s, s + spec["length_s"] - GAP_S) for s in starts)
        credits.append("| %s | \"%s\" — %s | %s | %s (%s) | %s |" % (
            layer, rec.get("title", "").replace("|", "/"), rec.get("page", ""), rec.get("author", ""),
            rec["licence"], LICENCE_URL[rec["licence"]], parts))
        print("  %-14s %d clips from %d (%s, %s)" % (layer, len(files), rec["id"], rec.get("author"), rec["licence"]))
    xml.append("</PropertyList>")
    credits += ["", "CC BY recordings: changed as above (trimmed, levelled, faded, made mono and resampled)."]
    with open(os.path.join(out, "clips.xml"), "w") as f:
        f.write("\n".join(xml) + "\n")
    with open(os.path.join(out, "CREDITS.md"), "w") as f:
        f.write("\n".join(credits) + "\n")
    return made


def sources_hash(path):
    h = hashlib.sha256()
    for p in (path, __file__):
        with open(p, "rb") as f:
            h.update(f.read())
    return h.hexdigest()[:16]


def main(argv):
    # Show each line as it happens, also when the Board window reads this through a pipe.
    sys.stdout.reconfigure(line_buffering=True)
    if len(argv) == 4 and argv[1] == "uptodate":
        try:
            with open(os.path.join(argv[3], ".built-from")) as f:
                built = f.read().strip()
        except OSError:
            return 1
        return 0 if built == sources_hash(argv[2]) and os.path.exists(os.path.join(argv[3], "clips.xml")) else 1
    if len(argv) < 4 or argv[1] not in ("fetch", "cut", "all"):
        sys.exit(__doc__)
    with open(argv[2]) as f:
        sources = json.load(f)
    if argv[1] in ("fetch", "all"):
        n = sum(len(spec["ids"]) for spec in sources["layers"].values())
        print("  downloading up to %d recordings from Freesound (a few minutes; each prints when it lands)" % n)
        idx = fetch(sources, argv[3])
        print("%d of %d recordings kept" % (sum(r["status"] == "ok" for r in idx), len(idx)))
    if argv[1] in ("cut", "all"):
        if len(argv) < 5:
            sys.exit(__doc__)
        print("  cutting the clips (a minute or two)")
        made = cut(sources, argv[3], argv[4])
        with open(os.path.join(argv[4], ".built-from"), "w") as f:
            f.write(sources_hash(argv[2]) + "\n")
        print("%d of %d layers have clips" % (len(made), len(sources["layers"])))
        return 0 if made else 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
