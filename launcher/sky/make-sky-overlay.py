#!/usr/bin/env python3
"""make-sky-overlay.py [FG_ROOT] [OUT]: write fgfs-mga's sky overlay (a FlightGear --data folder, which
FlightGear searches before FG_ROOT) from this FlightGear data's own ALS shaders. Defaults:
~/.fgfs/fgdata_2024_1 and ~/.local/share/fgfs-mga/sky-overlay. fgfs-mga passes --data only while
OUT/fgdata-version matches FG_ROOT/version (--no-sky or SKY=0 in the config leaves it out). Two edits, each anchored on the 2024.1 text (fails loudly if FlightGear changes):
 - Shaders/hazes.frag fog_func: above 6 km, thin the haze by the mean air density of the column below
   the eye (scale height 8.5 km), so the ground under a high jet isn't veiled white.
 - Effects/stars.eff: stars drawn as 2-pixel points so they can be seen on a small screen.
 - Shaders/skydome-ALS.frag: from above the haze layer, the ground past the drawn terrain shows through
   the haze (aerial perspective, clearer looking down, hazier toward the horizon) instead of one flat
   haze colour, with the same thin-air scaling. GPL-2.0-or-later, like the FlightGear shaders."""
import sys, pathlib
home = pathlib.Path.home()
root = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else home / ".fgfs/fgdata_2024_1"
out = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else home / ".local/share/fgfs-mga/sky-overlay"
COLUMN = ("8500.0/alt * (1.0 - exp(-alt/8500.0)) / 0.7174")   # 1.0 at 6 km, 0.45 at 24 km (80,000 ft)
EDITS = {
 "Shaders/hazes.frag": [(
  "float fog_func (in float targ, in float alt)\n{\n  float fade_mix;\n",
  "float fog_func (in float targ, in float alt)\n{\n  float fade_mix;\n\n"
  "  // fgfs-mga sky: above 6 km the air below the eye is thinner than the visibility setting assumes;\n"
  "  // scale the optical depth by the column's mean density (scale height 8.5 km), floor 0.3.\n"
  "  if (alt > 6000.0) {targ *= max(" + COLUMN + ", 0.3);}\n")],
 "Effects/stars.eff": [(
  "    <pass>\n",
  "    <pass>\n"
  "      <!-- fgfs-mga sky: stars as 2-pixel points. A real star is a point, but one dim pixel on a\n"
  "           1280x720 screen (about 3 arcminutes) cannot show how bright it is, so most stars were\n"
  "           lost; no distance attenuation (the star sphere sits 80 km out). -->\n"
  "      <point>\n"
  "        <size>2.0</size>\n"
  "        <min-size>1.0</min-size>\n"
  "        <max-size>4.0</max-size>\n"
  "        <attenuation><x>1.0</x><y>0.0</y><z>0.0</z></attenuation>\n"
  "      </point>\n")],
 "Shaders/skydome-ALS.frag": [(
  "// blur the upper skydome edge when we're outside the atmosphere\n",
  "// fgfs-mga sky: from above the haze layer the ground past the drawn terrain shows through the haze\n"
  "// (aerial perspective) instead of one flat haze colour, with the same thin-air scaling as hazes.frag.\n"
  "if (delta_z < 0.0)\n"
  "\t{\n"
  "\tfloat mgaBelow = 1.0 - smoothstep(ctterrain - 0.004, ctterrain + 0.001, ct);\n"
  "\tif (mgaBelow > 0.0)\n"
  "\t\t{\n"
  "\t\tfloat mgaS = 1.0;\n"
  "\t\tif (alt > 6000.0) {mgaS = max(" + COLUMN + ", 0.3);}\n"
  "\t\tfloat mgaCt = max(-ct, 0.02);\n"
  "\t\tfloat mgaT = exp(-mgaS * (min(lAltitude/mgaCt, 25000.0)/vis + alt/avisibility/mgaCt));\n"
  "\t\t// grazing lines of sight near the horizon cross hundreds of km of the haze layer: fade to haze there\n"
  "\t\tmgaT *= smoothstep(ctterrain, ctterrain - 0.08, ct);\n"
  "\t\tvec3 mgaGround = vec3(0.135, 0.17, 0.185) * 1.8 * hazeColor * earthShade;\n"
  "\t\tcolor = mix(color, mix(color, mgaGround, mgaT), mgaBelow);\n"
  "\t\t}\n"
  "\t}\n\n"
  "// blur the upper skydome edge when we're outside the atmosphere\n")],
}
texts = {}
for rel, edits in EDITS.items():
    text = (root / rel).read_text()
    for old, new in edits:
        n = text.count(old)
        if n != 1:
            sys.exit(f"{rel}: anchor found {n} times, FlightGear changed this shader; not writing the overlay")
        text = text.replace(old, new)
    texts[rel] = text
for rel, text in texts.items():          # write only once every anchor matched
    dst = out / rel
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text(text)
    print("wrote", dst)
(out / "fgdata-version").write_text((root / "version").read_text())
