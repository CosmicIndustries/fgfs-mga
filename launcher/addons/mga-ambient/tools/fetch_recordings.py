#!/usr/bin/env python3
"""Download Freesound previews for mga-ambient and keep only CC0 / CC BY recordings.

  fetch_recordings.py CANDIDATES.json OUTDIR

For every Freesound sound id it reads the sound's own page, takes its licence from the page and its
128 kbps preview from the page's og:audio tag, and saves OUTDIR/<id>.mp3 plus OUTDIR/index.json
(id, layer, title, author, page, licence, preview url, status). A sound whose licence is not CC0 or
CC BY (non-commercial, no-derivatives, share-alike, Sampling+) is listed as rejected and not saved.
Needs network access to freesound.org and cdn.freesound.org (run it on a CI runner or the board).
"""
import html, json, os, re, sys, time, urllib.request

UA = "fgfs-mga ambient fetch (https://github.com/CosmicIndustries/fgfs-mga)"
ALLOWED = {
    "publicdomain/zero/1.0": "CC0 1.0",
    "licenses/by/3.0": "CC BY 3.0",
    "licenses/by/4.0": "CC BY 4.0",
}


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.geturl(), r.read()


def licence_of(page):
    """The licence the page states for the sound, as a key of ALLOWED, or the raw link, or None."""
    links = set(m.group(1).rstrip("/") for m in
                re.finditer(r'href="https?://creativecommons\.org/((?:publicdomain|licenses)/[a-z+\-]+/[0-9.]+)/?"', page))
    if len(links) != 1:
        return None, sorted(links)
    return links.pop(), []


def meta(page, prop):
    m = re.search(r'<meta[^>]+property="%s"[^>]+content="([^"]+)"' % re.escape(prop), page)
    return html.unescape(m.group(1)) if m else ""


def main(cand_path, out):
    os.makedirs(out, exist_ok=True)
    cands = json.load(open(cand_path))
    index = []
    for layer, ids in cands.items():
        if layer.startswith("_"):
            continue
        for sid in ids:
            rec = {"id": sid, "layer": layer}
            try:
                url, body = get("https://freesound.org/s/%d/" % sid)
                page = body.decode("utf-8", "replace")
                rec["page"] = url
                rec["title"] = meta(page, "og:title")
                m = re.search(r"freesound\.org/people/([^/]+)/sounds/", url)
                rec["author"] = urllib.parse.unquote(m.group(1)) if m else ""
                lic, seen = licence_of(page)
                rec["licence_link"] = lic or seen
                if lic not in ALLOWED:
                    rec["status"] = "rejected: licence %s" % (lic or seen)
                    index.append(rec); print(sid, rec["status"]); continue
                rec["licence"] = ALLOWED[lic]
                prev = meta(page, "og:audio")
                if not prev.startswith("https://cdn.freesound.org/previews/"):
                    rec["status"] = "rejected: no preview"
                    index.append(rec); print(sid, rec["status"]); continue
                rec["preview"] = prev
                _, audio = get(prev)
                with open(os.path.join(out, "%d.mp3" % sid), "wb") as f:
                    f.write(audio)
                rec["bytes"] = len(audio)
                rec["status"] = "ok"
            except Exception as e:  # keep going; the index says what failed
                rec["status"] = "failed: %s" % e
            index.append(rec)
            print(sid, layer, rec.get("status"), rec.get("licence", ""), rec.get("title", ""))
            time.sleep(1.0)  # be gentle with freesound
    with open(os.path.join(out, "index.json"), "w") as f:
        json.dump(index, f, indent=1)
    ok = sum(1 for r in index if r["status"] == "ok")
    print("%d of %d kept" % (ok, len(index)))
    return 0 if ok else 1


if __name__ == "__main__":
    import urllib.parse
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2]))
