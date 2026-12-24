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
# Small, unheard speed (and so pitch) changes per bed clip, so the same stretch never comes round twice the
# same way: 1.2 % is about a fifth of a semitone, under what a listener notices in rain, wind or insects.
# Song layers (birds) keep their real pitch.
BED_SPEEDS = (1.0, 0.988, 1.012, 0.994, 1.006, 0.982)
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


def load_index(dl):
    try:
        with open(os.path.join(dl, "index.json")) as f:
            return {r["id"]: r for r in json.load(f)}
    except (OSError, ValueError):
        return {}


MAX_TRIES = 3                    # a recording that failed this many Updates running is left until the list changes


def needs_download(sid, known, dl):
    """True for a recording not on disk yet, or one whose last try failed (a network error), up to MAX_TRIES
    times. A recording already downloaded, or turned down for its licence, is not fetched again."""
    r = known.get(sid)
    if r is None:
        return True
    if r.get("status") == "ok":
        return not os.path.exists(os.path.join(dl, "%d.mp3" % sid))
    if r.get("status", "").startswith("failed"):
        return r.get("tries", 1) < MAX_TRIES
    return not r.get("status", "").startswith("rejected")


def to_download(sources, dl, first_only=False):
    """The (layer, id) pairs still to download: first_only, one for each layer that has no recording yet."""
    known, todo = load_index(dl), []
    for layer, spec in sources["layers"].items():
        missing = [sid for sid in spec["ids"] if needs_download(sid, known, dl)]
        if first_only:
            has_one = any(known.get(i, {}).get("status") == "ok" and i not in missing for i in spec["ids"])
            if not has_one and missing:
                todo.append((layer, missing[0]))
        else:
            todo += [(layer, sid) for sid in missing]
    return todo


def fetch(sources, dl, get=_get, pause=1.0, first_only=False):
    """Download the previews into dl. first_only: per layer, stop at the first recording kept (so every layer
    can sound soon); otherwise also the other recordings listed, which give extra clips. Returns the index
    (one record per id tried so far, in sources order); fetch.new is how many were downloaded this call."""
    os.makedirs(dl, exist_ok=True)
    idx_path = os.path.join(dl, "index.json")
    known = load_index(dl)
    fetch.new = 0
    for layer, spec in sources["layers"].items():
        for sid in spec["ids"]:
            mp3 = os.path.join(dl, "%d.mp3" % sid)
            if needs_download(sid, known, dl):
                again = sid in known and known[sid].get("status", "").startswith("failed")
                print("  %-14s %7d  %s..." % (layer, sid, "trying again" if again else "downloading"))
                try:
                    url, body = get("https://freesound.org/s/%d/" % sid)
                    rec = describe(sid, url, body.decode("utf-8", "replace"))
                    if rec["status"] == "ok":
                        if not (os.path.exists(mp3) and os.path.getsize(mp3) > 0):   # else kept from a stopped run
                            _, audio = get(rec["preview"])
                            with open(mp3 + ".part", "wb") as f:
                                f.write(audio)
                            os.replace(mp3 + ".part", mp3)
                        fetch.new += 1
                except Exception as e:  # keep going; the index says what failed and how often
                    rec = {"id": sid, "status": "failed: %s" % e,
                           "tries": known.get(sid, {}).get("tries", 1) + 1 if again else 1}
                rec["layer"] = layer
                known[sid] = rec
                print("  %-14s %7d  %s  %s" % (layer, sid, rec["status"], rec.get("title", "")))
                with open(idx_path, "w") as f:        # saved after each one, so a stopped run keeps its work
                    json.dump([known[i] for i in known], f, indent=1)
                time.sleep(pause)
            if first_only and known[sid].get("status") == "ok":
                break
    return [known[i] for spec in sources["layers"].values() for i in spec["ids"] if i in known]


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


def speeds_for(kind, count):
    return [1.0] * count if kind in ("song", "event") else [BED_SPEEDS[k % len(BED_SPEEDS)] for k in range(count)]


SPEC_HOP_S = 0.125               # spectrogram: 8 frames a second
SPEC_BANDS = 24                  # log-spaced, 100 Hz to 12 kHz
SPEC_LIMIT_DB = 12.0             # a frame this far over the stretch's own spectrum, in several bands, is an intruder
SPEC_MIN_BANDS = 3


def band_levels(x, rate=RATE):
    """Spectrogram in SPEC_BANDS log-spaced bands: dB per frame (rows) and band (columns)."""
    hop = int(SPEC_HOP_S * rate)
    n = 4096                                         # 128 ms frames, so the low bands hold several bins
    edges = np.geomspace(100, 12000, SPEC_BANDS + 1)
    f = np.fft.rfftfreq(n, 1 / rate)
    which = np.digitize(f, edges) - 1
    win = np.hanning(n)
    frames = (len(x) - n) // hop + 1
    out = np.empty((max(frames, 0), SPEC_BANDS))
    for i0 in range(0, max(frames, 0), 512):         # in blocks, so a 5-minute recording stays small in memory
        i1 = min(frames, i0 + 512)
        idx = np.arange(i0, i1)[:, None] * hop + np.arange(n)[None, :]
        p = np.abs(np.fft.rfft(x[idx] * win, axis=1)) ** 2
        for b in range(SPEC_BANDS):
            m = which == b
            out[i0:i1, b] = 10 * np.log10(np.maximum(p[:, m].sum(axis=1), 1e-18))
    return out


SONG_OWN_HZ = (1500, 12000)


def intruder_db(spec_win, kind, own_hz=None):
    """How far the worst frame of a stretch sticks out of the stretch's own median spectrum, in dB, counting
    only frames where at least SPEC_MIN_BANDS bands do. own_hz: the layer's own range (birds, frogs,
    insects), left out, because their calls are short, harmonic, often two-voiced bursts by nature; something
    else in the recording still shows outside it. Birds default to SONG_OWN_HZ."""
    if own_hz is None and kind == "song":
        own_hz = SONG_OWN_HZ
    if own_hz:
        edges = np.geomspace(100, 12000, SPEC_BANDS + 1)
        lo_b, hi_b = edges[:-1], edges[1:]
        keep = (hi_b <= own_hz[0]) | (lo_b >= own_hz[1])
        if not np.any(keep):
            return 0.0
        spec_win = spec_win[:, keep]
    med = np.median(spec_win, axis=0)
    live = med > np.max(med) - 40                       # bands with next to nothing in them only add chance
    if not np.any(live):
        return 0.0
    spec_win, med = spec_win[:, live], med[live]
    dev = spec_win - med
    worst = np.sort(dev, axis=1)[:, -min(SPEC_MIN_BANDS, dev.shape[1])]   # the 3rd-highest band of each frame
    return float(np.max(worst)) if len(worst) else 0.0


BUFFET_HZ = (30, 300)            # where wind hitting a microphone sits (real wind in leaves is a higher rustle)
BUFFET_STD_DB = 3.0              # gusty swings in that band beyond this count against a stretch
BUFFET_LIMIT_DB = 6.0            # a stretch swinging more than this there, with the low band on top, is passed over


# Steady hiss under animal recordings (the recorder's own noise, a far road or stream) is taken out by spectral
# gating: each frequency's floor is learnt from the quiet moments of the whole recording, and in each frame a
# frequency that stands no higher than its floor is turned down, by at most DENOISE_MAX_DB (some air is left,
# as there is outdoors). Calls stand well over the floor and are left as they are.
DENOISE_FRAME = 1024             # 32 ms at 32 kHz
DENOISE_HOP = 256
DENOISE_FLOOR_PCT = 20           # a frequency's floor is read from the quietest fifth of the recording
DENOISE_OVER = 2.0               # power over the floor that counts as noise (about 3 dB)
DENOISE_MAX_DB = 15.0            # turned down by at most this much


def _stft(x, frame=DENOISE_FRAME, hop=DENOISE_HOP, step=1):
    win = np.hanning(frame + 1)[:-1]
    starts = range(0, max(1, len(x) - frame + 1), hop * step)
    return np.array([np.fft.rfft(win * x[i:i + frame]) for i in starts]), win


def noise_floor(x, frame=DENOISE_FRAME, hop=DENOISE_HOP):
    """Per-frequency magnitude floor of a whole recording (every 4th frame read, to keep memory low)."""
    mags = []
    for c in range(0, len(x), 60 * RATE):
        spec, _ = _stft(np.asarray(x[c:c + 60 * RATE + frame], dtype=np.float64), frame, hop, step=4)
        if len(spec):
            mags.append(np.abs(spec).astype(np.float32))
    # A steady noise's power per frequency is spread exponentially frame to frame, so its p-th percentile is
    # -ln(1 - p) times its mean: the mean is read from the quiet end, which calls rarely reach.
    q = np.percentile(np.concatenate(mags) ** 2, DENOISE_FLOOR_PCT, axis=0)
    return np.sqrt(q / -np.log(1 - DENOISE_FLOOR_PCT / 100.0))


def denoise(seg, floor, frame=DENOISE_FRAME, hop=DENOISE_HOP):
    """seg with its steady hiss gated down (see DENOISE_*), same length."""
    seg = np.asarray(seg, dtype=np.float64)
    pad = np.concatenate([np.zeros(frame), seg, np.zeros(frame)])
    spec, win = _stft(pad, frame, hop)
    p = np.abs(spec) ** 2
    g = np.clip(1.0 - DENOISE_OVER * floor.astype(np.float64) ** 2 / np.maximum(p, 1e-20), 0.0, 1.0)
    g = np.maximum(np.sqrt(g), 10 ** (-DENOISE_MAX_DB / 20))
    k = np.ones(3) / 3                                       # smooth over neighbouring frames and frequencies
    g = np.apply_along_axis(lambda r: np.convolve(r, k, "same"), 0, g)
    g = np.apply_along_axis(lambda r: np.convolve(r, k, "same"), 1, g)
    out = np.zeros(len(pad)); wsum = np.zeros(len(pad))
    for j, row in enumerate(np.fft.irfft(spec * g, frame)):
        i = j * hop
        out[i:i + frame] += row * win; wsum[i:i + frame] += win ** 2
    out = out / np.maximum(wsum, 1e-9)
    return out[frame:frame + len(seg)]


# Sharp short calls (a cardinal's metallic chip in the background of a close-miked wren) jump out of a song
# clip far more than they would from across a yard. They are kept, but a quick level limit relative to the
# song around them turns down only what stands more than SOFTEN_ABOVE_DB over it, by at most SOFTEN_MAX_DB
# (the user: "maybe not so loud?", Dec 24 2026). Sustained song is left as it is.
SOFTEN_ABOVE_DB = 8.0
SOFTEN_RATIO = 3.0
SOFTEN_MAX_DB = 9.0


def soften_transients(seg, rate=RATE):
    """seg with sharp short peaks pulled down toward the level of the song around them (see SOFTEN_*)."""
    seg = np.asarray(seg, dtype=np.float64)
    n = len(seg)
    if n < rate // 2:
        return seg
    fr = max(1, rate // 200)                                  # 5 ms frames
    m = n // fr
    e = np.sqrt(np.mean(seg[:m * fr].reshape(m, fr) ** 2, axis=1) + 1e-20)
    short_db = 20 * np.log10(e)
    k = 100                                                   # the song around it: median over 0.5 s,
    pad = np.pad(short_db, k // 2, mode="edge")               # read every 50 ms and joined up
    at = np.arange(0, m, 10)
    local = np.interp(np.arange(m), at, [np.median(pad[i:i + k]) for i in at])
    over = short_db - local - SOFTEN_ABOVE_DB
    cut = np.clip(over * (1 - 1 / SOFTEN_RATIO), 0, SOFTEN_MAX_DB)
    cut = np.maximum(cut, np.concatenate([[0], cut[:-1]]))    # catch the frame's onset too
    for i in range(1, m):                                     # let go over about 30 ms
        cut[i] = max(cut[i], cut[i - 1] - SOFTEN_MAX_DB / 6)
    g = 10 ** (-cut / 20)
    gs = np.interp(np.arange(n), np.arange(m) * fr + fr / 2, g)
    return seg * gs


def low_cut(x, hz, rate=RATE):
    """x with everything below hz removed (by spectrum, steep). The layer's own sound is all above it."""
    if not hz or hz <= 30:
        return x
    return band(x, hz, rate / 2, rate)


def buffet_db(x, s, w, hop, rate=RATE, _cache={}):
    """How gusty the lowest band is over a stretch (std of its 0.25 s levels, dB), and how far that band sits
    over the mid band (dB): wind on the microphone, not part of the scene."""
    key = (id(x), len(x))
    if _cache.get("key") != key:
        _cache.clear()
        _cache["key"] = key
        _cache["low"] = frame_db(band(x, BUFFET_HZ[0], BUFFET_HZ[1], rate), hop)
        _cache["mid"] = frame_db(band(x, 300, 4000, rate), hop)
    lo, mid = _cache["low"][s:s + w], _cache["mid"][s:s + w]
    return float(np.std(lo)), float(np.median(lo) - np.median(mid))


def choose(x, kind, clip_s, count, rate=RATE, spectral=True, own_hz=None, raw=None, buffet=False):
    """Start times (s) of `count` non-overlapping clip_s windows, best first.

    First pass (cheap): A-weighted level in 0.25 s frames: steadiest stretches for beds, busiest bird band for
    song, both without bangs. Second pass, on the first pass's ranking: a spectrogram, so a stretch with
    something short and narrow-band that the level hides (a voice, a dog, a car going by) is passed over."""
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
        pen = 0.0
        if buffet:                                          # layers with a low cut: wind on the microphone
            gust, over = buffet_db(raw if raw is not None else x, s, w, hop, rate)
            if gust > BUFFET_LIMIT_DB and over > 0:
                continue
            pen = max(0.0, gust - BUFFET_STD_DB)
        if kind == "bed":
            score = float(np.std(seg)) + 2 * bang + 1.5 * pen
        else:
            busy = float(np.median(act[s:s + w]) - med)  # bird band against everything
            score = 0.3 * float(np.std(seg)) + 2 * bang - busy + 1.5 * pen
        scores.append((score, s))
    scores.sort()
    spec = band_levels(x, rate) if spectral else None
    fpq = int(round(0.25 / SPEC_HOP_S))                 # spectrogram frames per level frame
    picked, passed_over = [], []
    for score, s in scores:
        if any(abs(s - p) < w for p in picked):
            continue
        if spec is not None:
            win = spec[s * fpq:(s + w) * fpq]
            if intruder_db(win, kind, own_hz) > SPEC_LIMIT_DB:
                passed_over.append(s)
                continue
        picked.append(s)
        if len(picked) == count:
            break
    choose.passed_over = len(passed_over)
    return [p * 0.25 for p in picked]


EVENT_FADE_S = 0.4
EVENT_MIN_DB = 6.0               # an event stands at least this far over the recording's median in its band
EVENT_EDGE_DB = 3.0              # and has died down at the clip's ends (not cut off mid-bark)


EVENT_CLINK_DB = 11.0            # 10 ms peak over the loudest 0.25 s by more than this: a clink, not a bark or a word


def choose_events(x, clip_s, count, band_hz, rate=RATE):
    """Start times (s) of up to `count` non-overlapping clip_s windows that each hold one clear event (a bark
    bout, a few words) well inside them: loudest in band_hz, quiet again at both ends, no clipping-loud bang."""
    hop = int(0.25 * rate)
    aw = a_weighted(x, rate)
    lev = frame_db(aw, hop)
    short = frame_db(aw, hop // 25)                     # 10 ms frames: a clink or a tap stands out here
    act = frame_db(band(x, band_hz[0], band_hz[1], rate), hop)
    w = int(round(clip_s / 0.25))
    if len(lev) < w:
        raise ValueError("recording (%.1f s) is shorter than a clip (%.1f s)" % (len(x) / rate, clip_s))
    med, lmed = float(np.median(act)), float(np.median(lev))
    e = max(2, int(round(EVENT_FADE_S / 0.25)) + 1)
    scores = []
    for s in range(0, len(lev) - w + 1, 2):
        peak = float(np.max(act[s + e:s + w - e])) - med
        edges = float(max(np.max(act[s:s + e]), np.max(act[s + w - e:s + w]))) - med
        if peak < EVENT_MIN_DB or float(np.max(lev[s:s + w])) - lmed > 30:
            continue
        # a sharp clink (a collar tag, a glass, cutlery) in the window: its 10 ms peak stands far over the
        # loudest quarter second, which a bark or a voice does not; such a window is not used
        if float(np.max(short[s * 25:(s + w) * 25])) - float(np.max(lev[s:s + w])) > EVENT_CLINK_DB:
            continue
        scores.append((-peak + max(0.0, edges - EVENT_EDGE_DB), s))
    scores.sort()
    picked = []
    for score, s in scores:
        if all(abs(s - p) >= w for p in picked):
            picked.append(s)
        if len(picked) == count:
            break
    return [p * 0.25 for p in picked]


def make_event_clip(x, start_s, slot_s, rate=RATE, floor=None):
    """One event clip: slot_s - GAP_S long, its loudest second levelled to the engine loop's loudness (so gain
    1.0 puts that second at REF_DBA), with short fades at the ends."""
    n = int(round((slot_s - GAP_S) * rate))
    seg = np.array(x[int(round(start_s * rate)):][:n], dtype=np.float64)
    if len(seg) < n:
        raise ValueError("clip runs past the end of the recording")
    if floor is not None:
        seg = denoise(seg, floor)
    aw = a_weighted(seg, rate)
    loud = max(frame_db(aw, int(1.0 * rate)))
    seg *= 10 ** ((TARGET_DBA_FS - loud) / 20)
    f = int(EVENT_FADE_S * rate)
    ramp_ = 0.5 - 0.5 * np.cos(np.pi * (np.arange(f) + 0.5) / f)
    seg[:f] *= ramp_; seg[-f:] *= ramp_[::-1]
    peak = float(np.max(np.abs(seg)))
    if peak > 0.98:
        seg *= 0.98 / peak
    return seg


def resample(seg, n):
    """seg stretched or squeezed to n samples by its spectrum (no new content: the same sound, a touch
    faster or slower)."""
    m = len(seg)
    if m == n:
        return seg
    spec = np.fft.rfft(seg)
    k = n // 2 + 1
    out = np.zeros(k, dtype=complex)
    out[:min(k, len(spec))] = spec[:min(k, len(spec))]
    return np.fft.irfft(out, n) * (n / m)


def make_clip(x, start_s, slot_s, rate=RATE, speed=1.0, floor=None, soften=False):
    """One clip: slot_s - GAP_S long, played `speed` times as fast as recorded, levelled and sine-faded."""
    n = int(round((slot_s - GAP_S) * rate))
    m = int(round(n * speed))
    seg = np.array(x[int(round(start_s * rate)):][:m], dtype=np.float64)
    if len(seg) < m:
        raise ValueError("clip runs past the end of the recording")
    if floor is not None:
        seg = denoise(seg, floor)
    if soften:
        seg = soften_transients(seg, rate)
    seg = resample(seg, n)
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
               "loudness and faded in and out over each clip; birds, dogs and voices have the recording's steady hiss turned down (by at most 15 dB); in bird song, sharp calls that jump far out of the song are turned down by up to 9 dB; steady sounds (not birds) are also played up to 1.8 % "
               "faster or slower per clip so a loop never repeats exactly. Only CC0 and CC BY recordings are used.", "",
               "| Layer | Recording | Recorded by | Licence | Parts used |", "|---|---|---|---|---|"]
    made = {}
    for layer, spec in sources["layers"].items():
        recs = [index[i] for i in spec["ids"] if i in index and index[i].get("status") == "ok"
                and os.path.exists(os.path.join(dl, "%d.mp3" % i))]
        if not recs:
            print("  %-14s no recording (none of %s downloaded with an allowed licence)" % (layer, spec["ids"]))
            continue
        want = spec["variants"]
        speeds = speeds_for(spec["kind"], want)
        need = (spec["length_s"] - GAP_S) * max(speeds)   # the fastest speed reads the most
        files, used = [], []
        for r_i, rec in enumerate(recs):                   # best recording first, the rest share what is left
            left = want - len(files)
            if left <= 0:
                break
            quota = -(-left // (len(recs) - r_i))           # ceil: split the rest evenly over what remains
            raw = decoder(os.path.join(dl, "%d.mp3" % rec["id"]))
            x = low_cut(raw, spec.get("highpass_hz", 30))  # the layer's own sound only; mic rumble off
            try:
                if spec["kind"] == "event":
                    starts = choose_events(x, spec["length_s"] - GAP_S, quota, spec.get("band", (300, 4000)))
                else:
                    starts = choose(x, spec["kind"], need, quota, own_hz=spec.get("own_hz"), raw=raw,
                                    buffet="highpass_hz" in spec)
            except ValueError as e:
                print("  %-14s %d: %s" % (layer, rec["id"], e)); continue
            # animal calls and events: steady hiss off (rain, wind and insects are themselves steady sound)
            floor = noise_floor(x) if spec.get("denoise", spec["kind"] in ("song", "event")) else None
            parts = []
            for st in starts:
                v = speeds[len(files)]
                name = "%s-%d.wav" % (layer, len(files) + 1)
                clip = (make_event_clip(x, st, spec["length_s"], floor=floor) if spec["kind"] == "event"
                        else make_clip(x, st, spec["length_s"], speed=v, floor=floor,
                                       soften=spec.get("soften", spec["kind"] == "song")))
                write_wav(os.path.join(out, name), clip)
                files.append(name)
                parts.append("%.1f-%.1f s%s" % (st, st + (spec["length_s"] - GAP_S) * v,
                                                "" if v == 1.0 else " at %+.1f %% speed" % ((v - 1) * 100)))
            del x, raw
            used.append(rec)
            credits.append("| %s | \"%s\" — %s | %s | %s (%s) | %s |" % (
                layer, rec.get("title", "").replace("|", "/"), rec.get("page", ""), rec.get("author", ""),
                rec["licence"], LICENCE_URL[rec["licence"]], ", ".join(parts)))
        if not files:
            continue
        made[layer] = files
        xml += ["  <layer>", "    <name>%s</name>" % layer, "    <kind>%s</kind>" % spec["kind"],
                "    <length-s type=\"double\">%g</length-s>" % spec["length_s"]]
        xml += ["    <file>%s</file>" % f for f in files] + ["  </layer>"]
        print("  %-14s %d clips from %s" % (layer, len(files), ", ".join(
            "%d (%s, %s)" % (r["id"], r.get("author"), r["licence"]) for r in used)))
    xml.append("</PropertyList>")
    credits += ["", "CC BY recordings: changed as above (trimmed, steady hiss reduced, levelled, faded, made mono, resampled and, for steady "
                "sounds, sped up or slowed down slightly)."]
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
    if argv[1] in ("cut", "all") and len(argv) < 5:
        sys.exit(__doc__)

    def do_cut():
        print("  cutting the clips (a minute or two)")
        for f in os.listdir(argv[4]) if os.path.isdir(argv[4]) else []:
            if f.endswith(".wav"):
                os.remove(os.path.join(argv[4], f))        # clips from an older cut
        made = cut(sources, argv[3], argv[4])
        print("%d of %d layers have clips" % (len(made), len(sources["layers"])))
        return made

    if argv[1] == "fetch":
        idx = fetch(sources, argv[3])
        print("%d of %d recordings kept" % (sum(r["status"] == "ok" for r in idx), len(idx)))
        return 0
    if argv[1] == "cut":
        made = do_cut()
    else:
        # one recording per layer first and cut, so every layer sounds even if this is stopped; then the
        # rest, which give extra clips, and cut again if any came
        first = to_download(sources, argv[3], first_only=True)
        if first:
            print("  downloading %d recording(s) so every layer has one; each prints when it lands" % len(first))
            fetch(sources, argv[3], first_only=True)
        rest = to_download(sources, argv[3])
        if rest:                       # cut now so every layer sounds even if the rest is stopped
            made = do_cut()
            print("  downloading %d more recording(s) listed, for extra clips" % len(rest))
            idx = fetch(sources, argv[3])
        else:
            idx = list(load_index(argv[3]).values())
            print("  all recordings already downloaded (%d kept in %s); nothing to download"
                  % (sum(r.get("status") == "ok" for r in idx), argv[3]))
        print("%d recordings kept" % sum(r.get("status") == "ok" for r in idx))
        if fetch.new or not rest:
            made = do_cut()
    with open(os.path.join(argv[4], ".built-from"), "w") as f:
        f.write(sources_hash(argv[2]) + "\n")
    return 0 if made else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
