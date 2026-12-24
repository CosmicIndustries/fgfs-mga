# Fleet detail: worn, mipmapped textures for MGA's fleet (2026-12-17)

The user asked for "hyper detailed mga fleet with mipmap scratches etc". This package gives the outside of the
FlightGear aircraft that stand in for MGA's fleet the wear a working school airplane has, drawn by FlightGear's own
ALS model shader (`model-combined`), with no change to any stock file:

| fgfs-mga name | Model | Wear maps (each 2048 x 2048, 12 mip levels) |
|---|---|---|
| `warrior`, `archer`, `archer-trainer`, `arrow` | FGAddon PA28 (one outside atlas) | `PA28-exterior-wear`, `PA28-exterior-normal` |
| `seminole`, `seminole-nxi` | FGAddon SenecaII (fuselage and wing atlases) | `SenecaII-fuselage-*`, `SenecaII-wings-*` |
| `cabri` (and `r22`) | FGAddon R22 airframe | `R22-paint-*` |

Not covered yet: the Zlin and 182S (their stock models already carry their own textures; next round), and the
Cosmic Citabria, Decathlon and Air Tractors, which have no texture coordinates to paint on (they need UVs first).

## What is on the airplane

Baked in 3D from the real model (`tools/bake_wear.py`), so each mark sits where it comes from on the real aircraft
whatever the texture layout:

- **exhaust soot** streaking aft from the exhaust outlet(s), heavier under the cowl and belly
- **oil streaks** from the breather, thin runs along the belly
- **wheel spray and grime** on the gear legs, fairings and the belly behind each tyre; a dusty film on undersides;
  rain runs down the sides
- **scuffs and scratches** where people climb on: the right wing walk and step, door handle and edges, cowl
  latches and oil door, baggage door; 100LL stains around the fuel caps
- **chipped paint** and small dings on the leading edges (wings, tail, spinner, wheel fairings), bug strikes,
  chipped prop blade tips; fine hairline scratches everywhere, denser where hands and boots go
- a **normal map** with the scratch grooves, chip edges and dings (on top of the aircraft's own panel-line normal
  map where it has one); its alpha is a specular mask, so dirty, sooty and scratched paint shines less

## Every map type the shader takes (2026-12-23, "add all map types")

FlightGear 2024.1.7 draws aircraft with ALS's `model-combined` shader (its PBR effect, `Effects/model-pbr`, is an
empty placeholder in 2024.1). These are all the maps that shader reads, and what each plane now has in it:

| Map | Slot | What is in it |
|---|---|---|
| Colour (albedo) | texture 0 | the livery's own paint (MGA N0MGA or any other), unchanged |
| Normal + specular | texture 2, RGB + alpha | panel lines (the model's own normal map) plus scratch grooves, chip edges and dings; alpha = specular (dirty, sooty, scratched paint shines less) Not on the Seminole: its stock mesh gives the shader no usable tangents, so its scratches and chips are in the dirt masks only |
| Light map (glow) | texture 3, four channels | glow on the skin around the beacon (R), red nav light (G), green nav light (B) and strobes (A), each switched by the light's own property; the PA28's own beacon glow kept; the R22 keeps its own |
| Dirt + gloss | texture 4, RGB + alpha | soot, grime and bare metal/primer masks; alpha = reflection (gloss) map: clear-coat paint a little, chips more, dirty paint hardly at all |
| Environment | texture 5 | the aircraft's own sky cube map |
| Ambient occlusion | texture 7 (grain slot) | darkening in creases, wing roots, under the wing on the fuselage, inside wheel fairings, at the tail roots; baked by ray-marching the model itself |

Not in this shader, so not made: metalness/roughness as separate maps (the gloss and specular maps do that job),
height/parallax and displacement. They come with FlightGear's PBR renderer in a later release.

The wear masks go into ALS's dirt layer (texture 4, RGB = soot, grime, bare metal/primer colours), so the paint
underneath stays the livery's own: the MGA N0MGA paint, or any other livery, wears the same way.

## Mipmaps and size

`install-fleet-detail.sh` turns each baked PNG into a DXT `.dds` with the full mip chain (ImageMagick): DXT1 for
plain masks, DXT5 for normal maps and for the R22 mask (it keeps the R22's own reflection map in alpha). The board's
Mali-G610 (Panfrost) takes S3TC/DXT directly, like the compressed photo scenery. GPU memory per aircraft, mips
included: PA28 14 MB (two 2048 maps, two 1024 maps), SenecaII 28 MB (two atlases), R22 13 MB (2048 RGBA
uncompressed with mips would be 22 MB per map). FlightGear reads DDS rows top-down, so the installer flips them. `--png` (or no ImageMagick) uses
the PNGs and lets FlightGear make the mipmaps.

## Install, fly, undo

    bash aircraft/fleet-detail/install-fleet-detail.sh          # into ~/.fgfs/Aircraft (the Board update runs it)
    fgfs-mga archer                                             # flies the worn model by itself
    fgfs-mga archer --no-detail                                 # the plain one
    bash aircraft/fleet-detail/install-fleet-detail.sh --undo   # puts back what the last install replaced

The installer writes `Models/Detail/` and `Models/<model>-detail.xml` wrappers (`<PropertyList include=...>`)
next to the stock files; a wrapper is written only when the model it includes is there. `fgfs-mga` (1.7.0) reads
`Models/Detail/models.txt` and passes `--prop:/sim/model/path=` for that aircraft, unless you give a model path
yourself or `--no-detail`.

## Rebuild the maps

    python3 tools/bake_wear.py specs/PA28.json   ~/.fgfs/Aircraft/PA28     built/PA28/Models/Detail
    python3 tools/bake_wear.py specs/SenecaII.json ~/.fgfs/Aircraft/SenecaII built/SenecaII/Models/Detail
    python3 tools/bake_wear.py specs/R22.json    ~/.fgfs/Aircraft/R22      built/R22/Models/Detail

numpy and Pillow only; about 2 minutes per atlas on 4 cores. `--preview` also writes the atlas with the wear mixed
in. The specs hold the real places (exhaust, breather, step, wing walk, fuel caps, wheels) in the model's AC
coordinates (+x aft, +y up, +z left). Baked from FGAddon r21935 (the board's PA28 revision). Tests:
`tests/test-fleet-detail.sh`.

Licence: GPL-2.0-or-later like the aircraft they go on (PA28: Josh Davidson / Octal450; SenecaII: Torsten
Dreyer; R22: Syd Adams, Maik Justus, Heiko Schulz). The wear is generated from the models' geometry; no outside
textures or photos are used. The R22 mask keeps the R22's own reflection map in its alpha channel; the PA28 normal
map includes the PA28's own normal map.

## Stretched and shared texture areas (`uv_guard`)

Some stock models squeeze part of the skin (the Seminole's belly) into a thin sliver of texture, or let the top and
bottom of a wing share one patch. Wear baked at one 3D place would smear along the sliver or show on both sides.
With `"uv_guard": true` in a spec, the bake leaves those texels clean (soot, chips, scratch depth, occlusion and glow
left out; 40% of the dust kept) and prints how much of the atlas that was.

