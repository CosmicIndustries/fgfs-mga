#!/usr/bin/env python3
"""Build MGA Aviation liveries for the FGAddon Zlin-50lx and c182s (stand-ins in the fgfs-mga fleet).

Usage: make_mga_liveries.py AIRCRAFT_ROOT OUT_DIR
  AIRCRAFT_ROOT holds the stock FGAddon folders Zlin-50lx/ and c182s/ (read only).
  OUT_DIR gets Zlin-50lx/Models/Liveries/... and c182s/Models/Liveries/... ready to copy.

Colours: MGA brand palette (purple #633393, dark purple #42337E, gray #B0B6BB), as the Warrior livery.
No MGA logo or seal. Livery name N0MGA is the fleet's fictional registration (N-numbers cannot start with 0). The c182s and Zlin
draw their registration from their own menus, so it is not painted on.
Needs python3 with numpy and Pillow.
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

PURPLE = np.array([0x63, 0x33, 0x93]); DPURPLE = np.array([0x42, 0x33, 0x7E]); GRAY = np.array([0xB0, 0xB6, 0xBB])
WHITE = np.array([246, 246, 246])
FONTS = ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"]

def font(h):
    for f in FONTS:
        if os.path.exists(f):
            return ImageFont.truetype(f, h)
    return ImageFont.load_default()

def text(img, s, h, color, center, rot=0, flip=False):
    f = font(h); bb = f.getbbox(s); pad = 4
    L = Image.new("RGBA", (bb[2] - bb[0] + 2 * pad, bb[3] - bb[1] + 2 * pad), (0, 0, 0, 0))
    ImageDraw.Draw(L).text((pad - bb[0], pad - bb[1]), s, font=f, fill=tuple(int(c) for c in color) + (255,))
    if flip:
        L = L.transpose(Image.FLIP_LEFT_RIGHT)
    if rot:
        L = L.rotate(rot, expand=True, resample=Image.BICUBIC)
    img.alpha_composite(L, (int(center[0] - L.size[0] / 2), int(center[1] - L.size[1] / 2)))

def livery_xml(name, texture, extra=""):
    return """<?xml version="1.0" encoding="UTF-8"?>
<!-- MGA Aviation livery (fictional N0MGA), fgfs-mga aircraft/liveries. Texture derived from the stock FGAddon paint (GPL v2+). -->
<PropertyList>
  <sim>
    <model>
      <livery>
        <name type="string">%s</name>
        <texture type="string">%s</texture>%s
      </livery>
    </model>
  </sim>
</PropertyList>
""" % (name, texture, extra)

# ---------------------------------------------------------------- Zlin 50 LX
# texture.png is 2048x2048; the stock paint is an airbrushed flame scheme on a red (154,36,0) page.
# Each painted UV island is found by flood fill from a seed inside it; holes left by flame strokes that
# match the page colour are filled per row and per column. Everything else (canopy, prop, cockpit swatches)
# keeps its stock pixels.
ZLIN_BG = np.array([154, 36, 0])
ZLIN_PARTS = {  # seed (x, y) inside the island, box (x0, y0, x1, y1) that holds it
    "fus_r": ((1300, 380), (620, 0, 2010, 490)),
    "fus_l": ((700, 640), (10, 270, 1400, 745)),
    "wing_top": ((690, 1000), (0, 775, 1390, 1125)),
    "wing_bot": ((300, 1300), (0, 1126, 1390, 1535)),
    "stab_top": ((1660, 1560), (1290, 1440, 2015, 1708)),
    "stab_bot": ((1500, 1800), (1290, 1709, 2015, 1975)),
    "spats": ((150, 1700), (0, 1620, 625, 1845)),
}
# fin-and-rudder tips: the flame strokes reach the island edge there, so those corners are filled to their convex hull
ZLIN_FIN_BOXES = {"fus_r": (1780, 0, 2048, 260), "fus_l": (0, 270, 260, 600)}
# the fuselage spine aft of the canopy (orange in the stock paint) sits between the two wing islands
ZLIN_SPINE_BOX = (600, 1100, 800, 1220)
# fuselage centre line, nose point -> tail point (texture pixels), measured on the stock texture
ZLIN_LINES = {"fus_r": ((636, 388), (1997, 318)), "fus_l": ((1390, 636), (22, 606))}

def island(a, seed, box):
    """Largest connected non-page region in the box (seed is only a hint, tried first)."""
    from PIL import ImageDraw as _D
    x0, y0, x1, y1 = box
    sub = a[y0:y1, x0:x1]
    m = (np.abs(sub - ZLIN_BG).sum(-1) > 40)
    base = Image.fromarray((m * 255).astype(np.uint8), "L")
    best, tried = None, np.zeros_like(m)
    pts = [(seed[0] - x0, seed[1] - y0)] + [(x, y) for y in range(5, y1 - y0, 30) for x in range(5, x1 - x0, 30)]
    for (x, y) in pts:
        if not m[y, x] or tried[y, x]:
            continue
        L = base.copy(); _D.floodfill(L, (x, y), 128, thresh=0)
        c = np.array(L) == 128; tried |= c
        if best is None or c.sum() > best.sum():
            best = c
    comp = best
    assert comp is not None and comp.sum() > 2000, ("no island found", box)
    fill = comp.copy()
    for c in np.where(comp.any(0))[0]:
        r = np.where(comp[:, c])[0]; fill[r.min():r.max() + 1, c] = True
    rowfill = comp.copy()
    for r in np.where(comp.any(1))[0]:
        c = np.where(comp[r, :])[0]; rowfill[r, c.min():c.max() + 1] = True
    # row and column fill together close the flame holes without reaching into a neighbouring island
    return fill & rowfill

def hull_fill(mask):
    """Fill a boolean mask to the convex hull of its pixels (monotone chain on per-row extremes)."""
    pts = []
    for r in np.where(mask.any(1))[0]:
        c = np.where(mask[r])[0]; pts += [(int(c.min()), int(r)), (int(c.max()), int(r))]
    pts = sorted(set(pts))
    if len(pts) < 3:
        return mask
    def cross(o, a, b): return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, up = [], []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0: lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(up) >= 2 and cross(up[-2], up[-1], p) <= 0: up.pop()
        up.append(p)
    L = Image.new("L", (mask.shape[1], mask.shape[0]), 0)
    ImageDraw.Draw(L).polygon(lo[:-1] + up[:-1], fill=255, outline=255)
    return mask | (np.array(L) > 0)

def zlin(src, out):
    im = Image.open(os.path.join(src, "Models/texture.png")).convert("RGB")
    a = np.array(im).astype(int)
    o = a.copy()
    for name, (seed, box) in ZLIN_PARTS.items():
        x0, y0, x1, y1 = box
        sub = a[y0:y1, x0:x1]
        mask = island(a, seed, box)
        if name in ZLIN_FIN_BOXES:
            fx0, fy0, fx1, fy1 = ZLIN_FIN_BOXES[name]
            sl = (slice(max(fy0 - y0, 0), fy1 - y0), slice(max(fx0 - x0, 0), fx1 - x0))
            mask[sl] = hull_fill(mask[sl])
        h, w = mask.shape
        yy, xx = np.mgrid[0:h, 0:w]
        paint = np.broadcast_to(WHITE, sub.shape).copy()
        cols = np.where(mask.any(0))[0]
        c0, c1 = cols.min(), cols.max(); span = c1 - c0
        if name.startswith("wing") or name.startswith("stab"):
            tip = (xx < c0 + 0.12 * span) | (xx > c1 - 0.12 * span)
            paint[tip] = PURPLE
            band = ((xx >= c0 + 0.12 * span) & (xx < c0 + 0.135 * span)) | ((xx <= c1 - 0.12 * span) & (xx > c1 - 0.135 * span))
            paint[band] = GRAY
        if name.startswith("fus"):
            (nx, ny), (tx, ty) = ZLIN_LINES[name]
            nx -= x0; tx -= x0; ny -= y0; ty -= y0
            yl = ny + (ty - ny) * (xx - nx) / float(tx - nx)        # centre line height at each column
            d = yy - yl                                               # + below the line
            paint[(d >= 4) & (d < 10)] = PURPLE                       # pinstripe
            paint[(d >= 16) & (d < 52)] = DPURPLE                     # cheat line
            bot = np.full(w, -1)
            for c in cols:
                bot[c] = np.where(mask[:, c])[0].max()
            belly = yy >= (bot[None, :] - 26)
            paint[belly & (bot[None, :] >= 0) & (d > 52)] = GRAY
        if name == "spats":
            paint[:] = PURPLE
        # keep the stock panel lines as a light multiply so the parts aren't flat
        lum = sub.mean(-1)
        edges = np.zeros_like(lum, dtype=float)
        edges[1:-1, 1:-1] = np.abs(4 * lum[1:-1, 1:-1] - lum[:-2, 1:-1] - lum[2:, 1:-1] - lum[1:-1, :-2] - lum[1:-1, 2:])
        shade = 1.0 - np.clip((edges - 60) / 400.0, 0, 0.35)
        paint = (paint * shade[..., None]).astype(int)
        o[y0:y1, x0:x1][mask] = paint[mask]
    sx0, sy0, sx1, sy1 = ZLIN_SPINE_BOX
    sp = o[sy0:sy1, sx0:sx1]
    orange = (sp[..., 0] > 180) & (sp[..., 1] > 50) & (sp[..., 1] < 170) & (sp[..., 2] < 60)
    sp[orange] = WHITE
    img = Image.fromarray(o.astype(np.uint8), "RGB").convert("RGBA")
    # No painted registration: the Zlin draws its own from its Immatriculation menu (stock: the callsign or F-HLBL).
    d = os.path.join(out, "Zlin-50lx/Models/Liveries")
    os.makedirs(os.path.join(d, "2048x2048"), exist_ok=True)
    img.convert("RGB").save(os.path.join(d, "2048x2048/MGA-N0MGA.png"), optimize=True)
    open(os.path.join(d, "MGA-N0MGA.xml"), "w").write(livery_xml("MGA Aviation N0MGA", "Liveries/2048x2048/MGA-N0MGA.png", """
        <specular>
          <red type="float">0.03</red>
          <green type="float">0.03</green>
          <blue type="float">0.03</blue>
        </specular>"""))
    return img

# ---------------------------------------------------------------- Cessna 182S
# Default.png (4096x2048 RGBA) is Blank.png plus the factory swoosh in black and gray. The swoosh mask is
# where Default differs from Blank; it is repainted in MGA purples with Blank's shading kept.
def c182s(src, out):
    D = np.array(Image.open(os.path.join(src, "Models/Liveries/Default.png")).convert("RGBA")).astype(float)
    B = np.array(Image.open(os.path.join(src, "Models/Liveries/Blank.png")).convert("RGB")).astype(float)
    dl = D[..., :3].mean(-1); bl = B.mean(-1)
    mask = (bl - dl > 18) & (bl > 120)          # darker than the white base: swoosh stripes only
    ratio = np.clip(dl / np.maximum(bl, 1), 0, 1)
    t = np.clip((ratio - 0.30) / (0.65 - 0.30), 0, 1)[..., None]   # 0 = black stripe, 1 = gray stripe
    col = DPURPLE * (1 - t) + PURPLE * t
    shade = np.clip(bl / 235.0, 0.5, 1.05)[..., None]
    o = D.copy()
    o[..., :3][mask] = (col * shade)[mask]
    # soften the mask edge one pixel so the anti-aliasing of the stock swoosh survives
    img = Image.fromarray(np.clip(o, 0, 255).astype(np.uint8), "RGBA")
    d = os.path.join(out, "c182s/Models/Liveries")
    os.makedirs(d, exist_ok=True)
    img.save(os.path.join(d, "MGA-N0MGA.png"), optimize=True)
    stock = open(os.path.join(src, "Models/Liveries/D-ELFP.xml")).read()
    x = stock.replace("<name type=\"string\">D-ELFP</name>", "<name type=\"string\">MGA Aviation N0MGA</name>")
    x = x.replace("<index type=\"int\">1</index>", "<index type=\"int\">20</index>")
    x = x.replace("Liveries/D-ELFP.png", "Liveries/MGA-N0MGA.png")
    x = x.replace("<?xml version=\"1.0\"?>", "<?xml version=\"1.0\"?>\n<!-- MGA Aviation livery (fictional N0MGA), fgfs-mga aircraft/liveries; from the stock D-ELFP entry, texture derived from the stock Default/Blank paint (GPL v2+). -->", 1)
    assert "MGA-N0MGA.png" in x and "MGA Aviation N0MGA" in x
    open(os.path.join(d, "MGA-N0MGA.xml"), "w").write(x)
    return img, int(mask.sum())

if __name__ == "__main__":
    root, out = sys.argv[1], sys.argv[2]
    zlin(os.path.join(root, "Zlin-50lx"), out)
    _, n = c182s(os.path.join(root, "c182s"), out)
    print("zlin ok; c182s swoosh pixels", n)
