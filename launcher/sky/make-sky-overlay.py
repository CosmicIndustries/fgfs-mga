#!/usr/bin/env python3
"""make-sky-overlay.py [FG_ROOT] [OUT]: write fgfs-mga's sky overlay (a FlightGear --data folder, which
FlightGear searches before FG_ROOT) from this FlightGear data's own ALS shaders. Defaults:
~/.fgfs/fgdata_2024_1 and ~/.local/share/fgfs-mga/sky-overlay. fgfs-mga passes --data only while
OUT/fgdata-version matches FG_ROOT/version (--no-sky or SKY=0 in the config leaves it out). Two edits, each anchored on the 2024.1 text (fails loudly if FlightGear changes):
 - Shaders/hazes.frag fog_func: above 6 km, thin the haze by the mean air density of the column below
   the eye (scale height 8.5 km), so the ground under a high jet isn't veiled white.
 - Effects/moon.eff + Shaders/mga-moon.*: the moon lit by the sun's direction (it was dim grey at night).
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
 "Effects/moon.eff": [(
  "  <!-- Fixed-pipeline fallback -->\n",
  "  <!-- fgfs-mga sky: the moon lit as the real moon is. The fixed pipeline lit it with the scene's\n"
  "       sun light, which FlightGear darkens at night, so the full moon came out dim grey. This\n"
  "       shades it by the sun's direction alone (Lommel-Seeliger, so the full moon stays bright\n"
  "       to its edge) and keeps FlightGear's reddening near the horizon. Surface colour comes from\n"
  "       FlightGear's own moon_color.png (a measured lunar albedo map, same layout as moon.png, which\n"
  "       has shading baked in and made the moon too dark). -->\n"
  "  <technique n=\"10\">\n"
  "    <pass>\n"
  "      <program>\n"
  "        <vertex-shader>Shaders/mga-moon.vert</vertex-shader>\n"
  "        <fragment-shader>Shaders/mga-moon.frag</fragment-shader>\n"
  "      </program>\n"
  "      <texture-unit><unit>1</unit><image>Textures/Sky/moon_color.png</image>\n"
  "        <filter>linear-mipmap-linear</filter><wrap-s>repeat</wrap-s><wrap-t>clamp</wrap-t></texture-unit>\n"
  "      <uniform><name>moonTex</name><type>sampler-2d</type><value type=\"int\">0</value></uniform>\n"
  "      <uniform><name>moonColor</name><type>sampler-2d</type><value type=\"int\">1</value></uniform>\n"
  "    </pass>\n"
  "  </technique>\n\n"
  "  <!-- Fixed-pipeline fallback -->\n")],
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
NEW = {   # whole new files, fgfs-mga's own (GPL-2.0-or-later)
 "Shaders/mga-moon.vert": """#version 120
// fgfs-mga sky: moon, see Effects/moon.eff
varying vec3 vN;
varying vec3 vP;
void main()
{
  vec4 ep = gl_ModelViewMatrix * gl_Vertex;
  vP = ep.xyz;
  vN = gl_NormalMatrix * gl_Normal;
  gl_TexCoord[0] = gl_MultiTexCoord0;
  gl_Position = ftransform();
}
""",
 "Shaders/mga-moon.frag": """#version 120
// fgfs-mga sky: moon lit by the sun's direction only. Lommel-Seeliger: brightness ~ mu0/(mu0+mu),
// scaled so the full moon is 1.0; the moon has almost no limb darkening, and a thin crescent is bright.
uniform sampler2D moonTex;    // moon.png: used only for its alpha
uniform sampler2D moonColor;  // moon_color.png: albedo
varying vec3 vN;
varying vec3 vP;
void main()
{
  vec4 lp = gl_LightSource[0].position;
  vec3 L = normalize(lp.w == 0.0 ? lp.xyz : lp.xyz - vP);
  vec3 N = normalize(vN);
  vec3 V = normalize(-vP);
  float mu0 = max(dot(N, L), 0.0);
  float mu = max(dot(N, V), 0.001);
  float b = min(2.0 * mu0 / (mu0 + mu), 1.5);
  vec4 tex = texture2D(moonTex, gl_TexCoord[0].st);
  vec3 albedo = texture2D(moonColor, gl_TexCoord[0].st).rgb;
  vec4 tint = gl_FrontMaterial.diffuse;   // FlightGear's horizon reddening (SGMoon::repaint)
  gl_FragColor = vec4(albedo * tint.rgb * b, tex.a * tint.a);
}
""",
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
texts.update(NEW)
for rel, text in texts.items():          # write only once every anchor matched
    dst = out / rel
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text(text)
    print("wrote", dst)
(out / "fgdata-version").write_text((root / "version").read_text())
