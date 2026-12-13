# Visual calibration, cockpit POV and wildlife LOD

## Goal

Expose optional per-user visual and display calibration so the simulator can tune cockpit viewpoint, display field of view and visual-detail retention to the user's actual perceptual experience. These are configuration inputs, not diagnoses, and they are never inferred from a medical condition.

## Separate the independent variables

| Input | Used for | Does not control |
|---|---|---|
| Physical display width/height and resolution | Monitor horizontal/vertical FOV and pixels per degree | Visual acuity |
| Eye-to-screen distance | Physical monitor FOV calibration | Eye-point inside the aircraft |
| IPD | Stereo separation for supported stereo output | Monitor FOV or mono rendering |
| Cockpit eye-point offset | Camera origin / pilot seating POV | Perceptual acuity |
| Photopic acuity | Detail-retention threshold under bright conditions | Camera FOV |
| Mesopic/scotopic acuity | Detail-retention tuning only when explicitly calibrated | Assumed night vision or automatic brightness |
| Contrast sensitivity by lighting condition | Contrast-dependent detail retention | Aircraft sensor values or weather return data |
| Peripheral detail floor / eccentricity | Optional user-tuned peripheral LOD falloff | Cockpit camera movement |
| Glare sensitivity | Optional bloom/glare post-processing | Actual cockpit brightness, sun position, sensor data or warnings |

aircraft/wildlife/visual_profile.py implements the current pure resolver. visual-profile.schema.json defines a local configuration contract. The neutral profile default-visual-profile.json is a software default, not an estimate of any user's eyes.

## Calibration workflow

1. **Display geometry:** enter physical monitor width/height, resolution and eye-to-screen distance. The resolver calculates physical display FOV using the screen subtended angle. Allow a verified FOV override for unusual multi-monitor or projection geometry.
2. **Cockpit POV:** move to a known reference sightline and calibrate eye-point offset in aircraft body coordinates. Keep eye-point alignment separate for each cockpit/seat/aircraft. For VR/stereo, optionally calibrate IPD and verify the stereo camera separation.
3. **Bright-light acuity / contrast:** offer optional high-contrast and low-contrast target tasks at known angular sizes. Treat results as simulator calibration estimates; do not label them clinical visual acuity tests.
4. **Mesopic / scotopic calibration:** repeat at controlled simulator luminance steps. Store values only when explicitly supplied/calibrated. Never infer near-perfect night vision, low-light sensitivity or a disease effect from astigmatism or any other diagnosis.
5. **Peripheral calibration:** show target-identification tasks at known eccentricity and allow the user to tune the peripheral detail falloff. The present falloff equation is an engineering renderer heuristic, not a physiological model.
6. **Validate:** compare cockpit sightlines, label readability, wildlife silhouette discrimination and object-identification distance. Record target conditions and screen geometry with the result.

## LOD policy

Near and mid-range bird/insect models must remain 3D geometry:
- Full articulated 3D mesh where projected size supports it.
- Simplified 3D mesh at intermediate projected size.
- Low-polygon 3D mesh at small projected size.
- Billboard sprite only in the far field after both the distance and projected-pixel gates are met.

The current default far-sprite gate is 750 m and 1.5 projected pixels or less. This is an initial engineering threshold and must be profiled on each target. Interactive, collision-relevant or trainer-relevant wildlife never becomes a sprite, regardless of range. User-calibrated acuity can retain richer geometry longer; it cannot remove collision or physics updates.

## Safety and simulation integrity

- Do not store diagnoses or infer visual function from medical conditions.
- The user owns and may clear the local profile.
- Ocular settings may change only renderer detail selection, post-processing and camera calibration.
- They must never change flight-model physics, source property values, annunciation logic, weather measurements or trainer scoring.
- An unset low-light calibration remains unset; do not silently copy photopic values into the profile.
- A profile is **user-calibrated** only after an explicit in-simulator target procedure. A JSON file by itself is only configured.

## Implementation status

- Pure visual/LOD resolver and unit tests exist in aircraft/wildlife/visual_profile.py.
- Physical display FOV, IPD output and cockpit eye-point offset are calculable.
- Acuity/contrast inputs adjust projected detail thresholds; scotopic values are optional and explicitly supplied only.
- Actual per-cockpit eye-point application in FlightGear, visual calibration UI in Panel Studio, and target-display testing remain pending.


## Aircraft and jet visibility retention

Aircraft use a separate LOD resolver from wildlife. The previous wildlife cutoff (`0.45` projected pixels) was too aggressive for distant jet spotting on the current ocular path. The aircraft resolver now uses these initial thresholds:

| Aircraft LOD | Projected width |
|---|---:|
| Full mesh | 20 px and above |
| Simplified mesh | 6 px to below 20 px |
| Low-poly mesh | 1 px to below 6 px |
| Far 3D silhouette | 0.18 px to below 1 px |
| Visual cull | Below 0.18 px |

This retains an aircraft silhouette to a smaller projected size than the wildlife cull gate. For the same physical target and display geometry, moving from 0.45 px to 0.18 px extends the angular-distance limit by 2.5×. It is still an engineering starting point and must be calibrated on each screen, projection, renderer and contrast condition.

Aircraft do **not** become billboard sprites: orientation and silhouette remain meaningful for spotting and formation/traffic awareness. The visibility resolver changes rendering only. Flight dynamics, traffic state, collision processing, sensor data and trainer updates continue independently of whether a far aircraft mesh is drawn.

The implementation currently lives in `aircraft/wildlife/visual_profile.py::resolve_aircraft_lod` with unit tests comparing aircraft and wildlife at the same projected angular size. It is a tested policy function, not yet a verified binding to the FlightGear renderer or every jet model. The next runtime step is to route the actual aircraft/AI model visibility decision through this resolver and measure draw calls, frame time and target-acquisition distance in the simulator.
