# Community reuse and integration register

Updated 2026-12-27. This document maps community work onto the current fgfs-mga architecture. It is a reuse register, not a claim that every upstream project or asset has been installed.

## Integration policy

- Reuse upstream interfaces and data where they already solve the problem.
- Do not create parallel world, OSM, wildlife, photoscenery, or aircraft-audio systems.
- Keep generated outputs in their current locations and preserve existing backup/undo semantics.
- Keep each asset's author, source, date, and licence with the asset. A repository licence does not automatically license every bundled sound, model or texture.
- Mark inferred values as estimates. OSM coverage does not establish measured canopy height, species, or exact object geometry.
- Do not import source trees or binary assets until target-architecture compatibility, upstream revision, and licence have been checked.
- Network downloads and system-file modifications are explicit user actions; opening World Studio does not perform them.

## Already integrated or provided by FlightGear

| Upstream capability | Existing MGA integration | Decision |
|---|---|---|
| FlightGear OSM2City via TerraSync | `fgfs-mga --osm`, `--osm-download`, and existing presets | Use this, do not build another OSM renderer. |
| FlightGear TerraSync | Existing scenery distribution and local cache | Keep the standard scenery path and tile lifecycle. |
| Photoscenery/Orthophotos | `~/.fgfs/Scenery-Addons/Orthophotos`, DDS staging, snow analysis and seasonal shader fix | Use as the canonical orthophoto output location. |
| Wildlife actor/population model | `launcher/addons/mga-wildlife`, supported by `aircraft/wildlife/` research and tests | Preserve as the one wildlife simulation. |
| Ambient field-recording audio | `launcher/addons/mga-ambient` | Preserve the separate bed/song/event cutter and licence gate. |
| Forest area LOD / streaming | `world/scenery/forest_lod.py`, `osm_forest_adapter.py`, `world_tile_streaming.py`, `world_visibility.py`, `elevation_fusion.py` | Extend the existing world package; do not duplicate its data model. |
| AI aircraft audio hook | FlightGear aircraft AI sound configuration | Reference for aircraft/traffic emitters; not the same thing as listener-centred habitat ambience. |

Useful upstream references:
- OSM2City architecture: https://osm2city.readthedocs.io/en/latest/how_it_works.html
- OSM2City preparation/elevation: https://osm2city.readthedocs.io/en/latest/preparation.html
- FlightGear OSM2City overview: https://wiki.flightgear.org/OSM2City
- FlightGear photoscenery: https://wiki.flightgear.org/Photoscenery
- FlightGear AI aircraft sounds: https://wiki.flightgear.org/Sounds_for_AI_aircraft
- FlightGear scenery portal: https://wiki.flightgear.org/Portal:Scenery

## Optional external tools

### Útil Paisagem photoscenery

- Upstream: https://github.com/leandroarndt/util-paisagem
- Latest inspected release: v0.8.1 (2026-12-17).
- Source licence: BSD 3-Clause.
- Current Linux AppImage published by upstream: x86_64 only. Windows installer is also published.
- Upstream source instructions require Python 3.15 or higher.
- The ROCK 5B+ target is aarch64. Therefore the published x86_64 AppImage is **not** a drop-in board install.
- No upstream binary or code is vendored here. When a compatible native executable is installed separately, World Studio can launch it explicitly. Export its orthophoto tiles into the existing `Orthophotos` directory; the existing MGA pipeline handles DDS staging and snow/season metadata.
- A separate x86_64 host is also a viable producer. The simulator board need only consume the resulting scenery.

## Community aircraft and sound implementation references

| Project | Useful material | Reuse status |
|---|---|---|
| https://github.com/FGMEMBERS/PA28-Warrior | PA-28 aircraft structure and sound directory | Compare against the installed FGAddon base; no wholesale import. |
| https://github.com/HHS81/c182s | Property-driven engine/propeller and positioned aircraft sound examples | Implementation reference only until the exact upstream revision and licence are reviewed. |
| https://github.com/c172p-team/c172p | GA aircraft sounds and rain/wind/water effect examples | Reference only; inspect each asset's credits before reuse. |
| https://sites.google.com/view/fgukhangar/flightgear-uk-home-page/hangar/rotary-wing/bell-412 | Rotor wash, visual effects and state-driven rotor sound references | Reference only; do not copy model or audio assets without file-level licence checks. |

## Video and community walkthroughs

These are demonstrations, not licences or source packages:
- FlightGear customization / aircraft setup: https://www.youtube.com/watch?v=5TeJZF3XO0c
- Custom scenery installation: https://www.youtube.com/watch?v=TNN_AZhaHPU
- OSM2City Warsaw scenery generation: https://www.youtube.com/watch?v=IlqbLg7FE_M
- Photoscenery using Julia Photoscenery: https://www.youtube.com/watch?v=PbYAvxmAkIc
- Aircraft/cabin auditory realism reference: https://www.youtube.com/watch?v=-znC4CAS2_c (the author did not release the referenced pack because of licensing concerns; reference only).

## Sound-source candidate handling

The separately researched Freesound register currently contains 207 unique CC0-labelled discovery candidates. They are **not** promoted into `launcher/addons/mga-ambient/sources.json` by this integration:
- Discovery-page labels are not a substitute for rechecking each recording's item page and exact licence.
- The current cutter remains the authority for accepting/rejecting sources and writing credits.
- Keep bed, song and event classes distinct.
- A future import should pass candidate IDs through the existing licence-fetch/check path, verify actual download and conversion, then add only accepted sources to the active manifest.

## Spatial audio boundary

The current wildlife and ambient subsystems remain separate. The current ambient event logic can estimate distance/bearing and apply wind-relative gain, but it does not yet provide a validated world-positioned source for all event sounds. FlightGear's AI-aircraft sound hook is useful for aircraft movement, while geographic animals, roads, industry and water need a tested source-position, range attenuation, Doppler/occlusion and terrain-transition model. Do not describe bearing-derived gain as 3D panning.
