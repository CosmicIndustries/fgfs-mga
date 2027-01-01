#!/usr/bin/env python3
"""Measure how bright the Warrior's panel is in a bench 'panel' screenshot (fgfs-mga, GPL-2.0-or-later).
   python3 -I panel_light.py SHOT.png [SHOT2.png ...]
Prints, per picture, the median luma (0-255, Rec. 601) of bare panel face between the six-pack gauges, of the
lower switch panel, and of the sky above the glareshield for scale
(800x600 capture, view pitched 12 deg down)."""
import sys
from PIL import Image

BARE = [(330, 308, 470, 314), (440, 356, 462, 366), (590, 355, 600, 372)]   # left, top, right, bottom, 800x600
LOWER = [(330, 419, 360, 423), (460, 419, 560, 423)]                        # the switch panel under the gauges
SKY = [(150, 20, 650, 120)]


def values(img, boxes):
    w, h = img.size
    sx, sy = w / 800.0, h / 600.0
    v = []
    for b in boxes:
        crop = img.crop((int(b[0] * sx), int(b[1] * sy), int(b[2] * sx), int(b[3] * sy))).convert("L")
        v += list(crop.tobytes())
    return sorted(v)


def median(v):
    return v[len(v) // 2]


def main(paths):
    for p in paths:
        img = Image.open(p).convert("RGB")
        print(f"{p}: bare panel {median(values(img, BARE))}, switch panel {median(values(img, LOWER))}, "
              f"sky {median(values(img, SKY))}")


if __name__ == "__main__":
    main(sys.argv[1:])
