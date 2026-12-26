#!/usr/bin/env python3
"""Draws the fgfs-mga launcher's background art as SVG (own work, GPL-2.0-or-later, same as FlightGear).

  python3 make_launcher_art.py OUTDIR

Writes mga-sidebar-bg.svg (dusk sky over a pine line with runway lights, behind the page buttons),
mga-header-bg.svg (dark strip with faint chart contours and a course line, behind the menu bar) and
mga-page-bg.svg (the launcher's dark page colour with faint contour lines). Fixed random seed, so the
same files come out every time. Colours follow the launcher's Style.qml (background #17191A, gold #B08D57).
"""
import math
import os
import random
import sys

GOLD = "#B08D57"


def contours(rnd, w, h, n, amp, step, opacity, width=1.0, colour=GOLD):
    """Wavy lines across the picture like a terrain chart's contours."""
    out = []
    for i in range(n):
        y0 = (i + 0.5) * h / n
        ph1, ph2 = rnd.uniform(0, 6.28), rnd.uniform(0, 6.28)
        f1, f2 = rnd.uniform(1.0, 2.2), rnd.uniform(2.5, 4.5)
        pts = []
        x = 0.0
        while x <= w + step:
            y = y0 + amp * math.sin(ph1 + f1 * x / w * 6.28) + amp * 0.35 * math.sin(ph2 + f2 * x / w * 6.28)
            pts.append("%.1f,%.1f" % (x, y))
            x += step
        out.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="%.2f" opacity="%.3f"/>'
                   % (" ".join(pts), colour, width, opacity))
    return out


def pine(x, base, h, colour):
    """One pine: a trunk and three stacked triangles."""
    w = h * 0.36
    parts = ['<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s"/>' % (x - w * 0.06, base - h * 0.12, w * 0.12, h * 0.14, colour)]
    for k, (top, wid) in enumerate(((1.0, 0.55), (0.72, 0.8), (0.45, 1.0))):
        ty = base - h * top
        by = base - h * (top - 0.42) if k < 2 else base - h * 0.08
        parts.append('<polygon points="%.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="%s"/>'
                     % (x, ty, x - w * wid / 2, by, x + w * wid / 2, by, colour))
    return parts


def sidebar(rnd):
    w, h = 200, 1200
    s = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" preserveAspectRatio="xMidYMax slice">' % (w, h),
         '<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">'
         '<stop offset="0" stop-color="#0E1214"/><stop offset="0.55" stop-color="#162027"/>'
         '<stop offset="0.82" stop-color="#2A2A26"/><stop offset="0.9" stop-color="#4A3A22"/>'
         '<stop offset="1" stop-color="#17191A"/></linearGradient>'
         '<radialGradient id="glow" cx="0.5" cy="0.9" r="0.6"><stop offset="0" stop-color="%s" stop-opacity="0.28"/>'
         '<stop offset="1" stop-color="%s" stop-opacity="0"/></radialGradient></defs>' % (GOLD, GOLD),
         '<rect width="%d" height="%d" fill="url(#sky)"/>' % (w, h),
         '<rect width="%d" height="%d" fill="url(#glow)"/>' % (w, h)]
    for _ in range(70):   # stars, thinning toward the horizon
        y = rnd.random() ** 1.8 * h * 0.7
        s.append('<circle cx="%.1f" cy="%.1f" r="%.2f" fill="#F0EEE7" opacity="%.2f"/>'
                 % (rnd.uniform(0, w), y, rnd.uniform(0.4, 1.1), rnd.uniform(0.15, 0.55) * (1 - y / h)))
    base = h * 0.955
    x = -10
    while x < w + 10:   # far pine line, then near
        s += pine(x, base - 18, rnd.uniform(28, 44), "#101315")
        x += rnd.uniform(9, 16)
    x = -6
    while x < w + 10:
        s += pine(x, base, rnd.uniform(40, 70), "#0A0C0D")
        x += rnd.uniform(14, 26)
    s.append('<rect x="0" y="%.1f" width="%d" height="%.1f" fill="#0A0C0D"/>' % (base, w, h - base))
    for i in range(9):   # runway edge lights running away toward the horizon
        t = i / 8.0
        y = base + 2 + (h - base - 6) * (1 - t) ** 1.6
        for side in (-1, 1):
            xx = w / 2 + side * (14 + 70 * (1 - t) ** 1.6)
            s.append('<circle cx="%.1f" cy="%.1f" r="%.2f" fill="#F4C46A" opacity="%.2f"/>'
                     % (xx, y, 0.8 + 1.6 * (1 - t), 0.45 + 0.5 * (1 - t)))
    s.append('</svg>')
    return "\n".join(s)


def header(rnd):
    w, h = 2400, 80
    s = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" preserveAspectRatio="xMinYMid slice">' % (w, h),
         '<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="0">'
         '<stop offset="0" stop-color="#11161A"/><stop offset="0.6" stop-color="#151C21"/>'
         '<stop offset="1" stop-color="#1D2124"/></linearGradient></defs>',
         '<rect width="%d" height="%d" fill="url(#g)"/>' % (w, h)]
    s += contours(rnd, w, h, 7, 9, 24, 0.10, 1.0)
    # a dashed course line with waypoint ticks and a small plane on it, at the right end
    s.append('<line x1="1500" y1="58" x2="2330" y2="22" stroke="%s" stroke-width="1.6" stroke-dasharray="10 7" opacity="0.45"/>' % GOLD)
    for x in (1500, 1780, 2060):
        y = 58 - (x - 1500) * 36.0 / 830
        s.append('<circle cx="%d" cy="%.1f" r="3.5" fill="none" stroke="%s" stroke-width="1.4" opacity="0.6"/>' % (x, y, GOLD))
    s.append('<g transform="translate(2330 22) rotate(-2.5) scale(1.1)" fill="%s" opacity="0.8">'
             '<path d="M14 0 L-10 -2 L-12 -9 L-15 -9 L-14 -1.5 L-18 -1 L-18 1 L-14 1.5 L-15 9 L-12 9 L-10 2 Z"/>'
             '<path d="M3 -1.6 L-4 -17 L-7 -17 L-4 -1.6 Z M3 1.6 L-4 17 L-7 17 L-4 1.6 Z"/></g>' % GOLD)
    s.append('<rect y="%d" width="%d" height="1" fill="%s" opacity="0.55"/>' % (h - 1, w, GOLD))
    s.append('</svg>')
    return "\n".join(s)


def page(rnd):
    w, h = 1600, 1000
    s = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" preserveAspectRatio="xMidYMid slice">' % (w, h),
         '<defs><radialGradient id="v" cx="0.7" cy="0.25" r="0.9"><stop offset="0" stop-color="#1E2326"/>'
         '<stop offset="1" stop-color="#141617"/></radialGradient></defs>',
         '<rect width="%d" height="%d" fill="url(#v)"/>' % (w, h)]
    s += contours(rnd, w, h, 22, 26, 20, 0.045, 1.2)
    s.append('</svg>')
    return "\n".join(s)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)
    for name, fn, seed in (("mga-sidebar-bg.svg", sidebar, 7), ("mga-header-bg.svg", header, 11), ("mga-page-bg.svg", page, 3)):
        with open(os.path.join(out, name), "w") as f:
            f.write(fn(random.Random(seed)) + "\n")
        print("wrote", os.path.join(out, name))


if __name__ == "__main__":
    main()
