# World Audio

The world acoustic catalogue is the acquisition and architecture layer for environmental sound. The simulator's existing **mga-ambient** add-on remains the playback engine and the existing **build_sounds.py** remains the source-rights and clip-processing gate.

## Repository alignment

- `world/audio/world-acoustic-catalog.json` is the machine-readable taxonomy: 16 world-sound domains, six asset classes, current coverage, candidate counts, regional leads, priorities and integration rules.
- `launcher/addons/mga-ambient/sources.json` remains the live 12-layer / 29-ID acquisition manifest. Do not add candidates merely because a search result labelled them CC0.
- `launcher/addons/mga-ambient/tools/build_sounds.py` is still authoritative for individual Freesound page inspection, exact CC0/CC BY acceptance, fetching, cutting, level matching and credits.
- `aircraft/real-sounds/` remains the separate engine/aircraft state-sound pipeline. Do not merge it into the ambient BED/CHORUS/EVENT cutter.
- The standalone `mga-sound-studio` implementation is not present in this repository. The MGA Studio Sound tab is an integration wrapper, not an editor that can be audited here.

## Asset classes

| Class | Meaning | Processing/runtime |
|---|---|---|
| BED | Continuous environmental texture | Stable/quiet segment selection, level match, loop fades and overlapping playback |
| CHORUS | Repeated biological or collective calls | Activity-rich selection; keep species call bands; preserve natural pitch |
| EVENT | Discrete one-shot or occasional occurrence | Event isolation, quiet edges, natural pitch, probabilistic scheduling |
| LOOP | Mechanically repeatable recording | Find a stable cycle and reconstruct the boundary with a crossfade |
| STATE | Sound driven by simulator properties (RPM, airspeed, gear, actuator state) | FlightGear sound XML/property curves; aircraft engine work remains in `aircraft/real-sounds/` |
| IR | Acoustic-space impulse response | Reverberation/occlusion profile; not a foreground sound effect |

The six classes are not six labels for one generic cutter. BED, CHORUS and EVENT already have separate acquisition/cutting behavior. LOOP, STATE and IR need their own validation and runtime handling.

## Existing processing methods to preserve

**Beds:** mono 32 kHz working audio, layer-specific high-pass, A-weighted 0.25-second loudness frames, steady-window scoring, bang and transient rejection, low-band microphone-buffet checks, spectrogram screening, non-overlapping variants, level matching and sine fades. Small playback-speed variation belongs only to suitable continuous beds.

**Choruses:** rank active 1.5–9 kHz intervals, preserve the target animal's own frequency band, estimate and gate steady hiss, soften dominating sharp peaks, preserve natural pitch. Do not apply bed-speed randomization to birds or other animal calls.

**Events:** search configured frequency bands, require a clear event with quieter edges, reject unrelated clinks and anomalous peaks, normalize around the loudest second, apply short fades, preserve natural pitch and source spacing.

**Aircraft loops:** the separate real-sounds pipeline uses mono 44.1 kHz / 16-bit audio, high-pass filtering and an equal-power tail-to-head crossfade. Keep this separate from environmental clip extraction.

## Candidate source queue

The 27 December 2026 source hunt surfaced **207 Freesound candidates**: 60 suggested beds, 79 suggested choruses and 68 suggested events. The full per-record CSV and JSON are in the companion research bundle, not the live ambient manifest.

Candidate item pages/search results displayed CC0, but that is not a completed rights audit. Re-open each current item page and require the existing build tool to accept its exact licence before it is promoted. The current builder also records creator/title/page/licence in generated credits. Some candidate source formats are MP3, M4A, FLAC, OGG or AIFF, so format conversion and decoder support need to be checked before bulk intake.

### Regional leads worth prioritizing

| Sound ID | Candidate | Region | Initial use |
|---|---|---|---|
| [774237](https://freesound.org/s/774237/) | Southern chorus frog | Vidalia, Georgia | Southeastern wetland CHORUS |
| [784150](https://freesound.org/s/784150/) | Frogs after rain | Savannah, Georgia | Rain/wetland transition |
| [398019](https://freesound.org/s/398019/) | Summer cicadas and crickets | Gainesville, Georgia | Warm-season insect CHORUS |
| [692921](https://freesound.org/s/692921/) | Pond frogs | Jacksonville, Florida | Coastal Plain wetland chorus |
| [711208](https://freesound.org/s/711208/) | Creek and bird ambience | Creston, North Carolina | Mixed creek/woodland source; separate usable layers |
| [376793](https://freesound.org/s/376793/) | Gulf Coast surf and gulls | Destin, Florida | Coastal BED/CHORUS separation |
| [272198](https://freesound.org/s/272198/) | Tractor digging | Georgian village field | Rural/agricultural EVENT or machinery STATE study |
| [251971](https://freesound.org/s/251971/) | Propeller Plane | LAX area | Aircraft pass-by reference; not automatically ambient |
| [251977](https://freesound.org/s/251977/) | Runway ambience | LAX area | Airport/ramp BED candidate |

These are priority review leads, not pre-approved assets. A mixed recording should be cut into independent layers only when the target sound is separable and the rights gate passes.

### Other acquisition pools

The source hunt also identified SFXMint, Kaino, Para SFX, Music Hub CC0 packs and aggregated sound libraries. Treat each as an independent source adapter and verify every asset individually. An aggregate collection may mix CC0, public domain, Unlicense, attribution and other terms. Never infer a whole-library licence from its marketing description.

## Runtime architecture and known gap

The current ambient system models environmental layer levels from simulated weather, local time/solar elevation, season, temperature, wind, habitat, altitude, airspeed, view and cabin state. Habitat comes from the existing geographic model. Continuous clips currently play listener-centred; occasional dog/voice events calculate distance and bearing and apply wind-relative gain, but the event audio is not yet a fully positioned world source.

The next spatial-audio step should use a common emitter record with:

- world position and optional moving-source trajectory;
- source type, habitat, activity window, seasonal/temperature gates and event rate;
- reference level, directivity, audible range and distance attenuation;
- Doppler from relative radial velocity;
- terrain/building/vegetation occlusion and line-of-sight transitions;
- source-to-listener propagation and wind-relative effects;
- mix priority, concurrency cap, deterministic seeding and telemetry.

Do not call a gain-only bearing estimate 3D panning. Validate source positioning and attenuation on the actual FlightGear 2024.1.7 build before moving the complete ambient system.

## Build-out order

1. Finish the southeastern-US low-altitude GA world: pine/forest wind, local bird groups, frogs, cicadas/crickets, farm and livestock sounds, rural roads and airport ramp.
2. Implement and test geographic moving emitters, propagation, Doppler, occlusion and scene transitions.
3. Add explicit regional/species ranges and seasonality for broader global coverage.
4. Expand rail, maritime, city, industrial, interior/IR and rare geophysical scenes.

## Rights and provenance

Every admitted recording must carry source ID, item URL, title, creator, exact licence identifier and URL, date checked, source format, transform/cutter version, segment offsets, processing parameters and output hash. Store the source master separately from generated clips. Do not import audio from reference aircraft repositories simply because the repository's source code is GPL; per-file recording rights remain separate. The FL2070 A340-600 sound video is a mix-quality reference only; its creator withheld the pack over licensing concerns, so do not extract or redistribute it.
