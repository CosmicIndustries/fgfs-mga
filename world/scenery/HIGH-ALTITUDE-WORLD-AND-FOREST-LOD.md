# High-altitude world streaming and full-area forest canopy LOD

**Goal:** keep the world readable at high altitude without requiring a dense individual mesh for every tree. Large forests must remain visible as continuous land-cover masses across their full geographic footprint. They must not collapse into a perimeter ring, a few edge trees, or a bare terrain tile.

## 1. The governing range

For a spherical Earth approximation, the geometric sea-level horizon is

`d = sqrt(h (2R + h))`

where `h` is observer height AGL and `R` is mean Earth radius. At 100,000 ft AGL (30.48 km), the geometric horizon is approximately **624 km**. At 1,000 kt, that distance corresponds to about 20.2 minutes of forward travel.

This is a geometric upper bound, not a promise of clear optical visibility. The usable world range is the intersection of:
1. Earth-curvature / terrain line of sight.
2. Atmospheric extinction and weather visibility.
3. The farthest world tiles actually available to the renderer.

Do not set unlimited METAR visibility or turn off fog to imitate a large world. Haze, cloud, aerosols and precipitation must continue to obscure the world according to the selected weather state. The calculations live in `world/scenery/world_visibility.py`; they are range-planning utilities, not a weather override or renderer hook.

## 2. Forest coverage is an area feature

A forest is not a line of trees around its boundary. Its interior has canopy cover, height, density, texture, gaps, streams, clearings, roads and changes in species composition. At distance, these must remain represented across the polygon interior.

The forest LOD system uses four representations:

| LOD | Representation | Intended use |
|---|---|---|
| Near | Individual tree instances and local understorey | Low-level flight, close terrain, landmarks |
| Mid | Instanced 3D canopy-cluster meshes | Broad forest patches, transition from tree detail |
| Far | Continuous canopy surface atlas, with sub-cell coverage mask and canopy-height/density fields | High-speed flight and regional visibility |
| Regional | Coarse land-cover canopy raster draped over terrain tiles | High-altitude / horizon-scale world representation |

The mesh count falls as the view gets farther away, but the forest footprint does not collapse. The far and regional layers fill cells across the polygon interior. The sub-cell mask preserves lakes, clearings, roads and non-forest holes even when a coarse canopy cell spans them.

The renderer should blend between levels using projected cell size and stable dither/coverage transitions rather than abruptly turning whole forests on or off. The initial pixel thresholds in `ForestLodThresholds` are engineering starting points and must be display-calibrated.

## 3. OSM2City lessons

OSM2City is a procedural FlightGear scenery enrichment pipeline. Its generators create buildings, roads, railways, pylons, power lines, piers and platforms from OSM features plus default FlightGear World Scenery data. The OSM data is interpreted through topology-aware heuristics and parameters rather than treated as a complete measurement of every structure. See the [OSM2City architecture overview](https://osm2city.readthedocs.io/en/latest/how_it_works.html).

Three implementation lessons are directly relevant:

- **Use the existing terrain datum and surface as the placement authority.** OSM2City documents that it obtains elevation from the FlightGear scenery to keep generated objects aligned with the loaded terrain. Our GNSS/LiDAR elevation fusion should not silently replace or vertically shift the base terrain; it should carry a declared vertical datum and explicit bias correction before any surface product is merged. See [OSM2City elevation preparation](https://osm2city.readthedocs.io/en/latest/preparation.html).
- **Assign objects to distinct LOD bands at generation time.** OSM2City's building pipeline targets FlightGear's "detailed" and "rough" schemes and does not use "bare" for individual buildings. User-side documentation exposes the corresponding static LOD properties and shows that a page-object limit affects resource use. See [generated-scene LOD controls](https://osm2city.readthedocs.io/en/latest/using.html).
- **Prevent duplicate scene generators.** The OSM2City docs recommend disabling FlightGear random buildings/urban shader in regions where generated OSM buildings are authoritative. The same principle applies to vegetation: do not overlay generic random forests on top of an authoritative classified canopy/land-cover tile, and do not remove all procedural background coverage where no source data exists.

For our renderer, this suggests a source-priority policy per tile: authoritative surveyed or generated objects first; OSM semantic features second; regional biome/land-cover defaults only where source coverage is missing. Preserve provenance and coverage gaps rather than making invented detail look surveyed.

OSM is useful for forest extent (`landuse=forest`, `natural=wood`) and mapped attributes such as `leaf_type`, `leaf_cycle` and `name`. OSM does not generally provide a consistent canopy-height surface, tree-species inventory or point-cloud-quality ground model. Unknown height/species stays unknown until supplied by LiDAR, GEDI or another suitable dataset.

## 4. Blackshark.ai / SYNTH3D lessons

Blackshark.ai's published SYNTH3D product description describes a planet-scale geotypical 3D representation with terrain elevation, buildings, vegetation coverage and infrastructure. It also describes semantic metadata being exposed alongside rendered content. See the [SYNTH3D product description](https://marketplace.microsoft.com/en-us/product/blacksharkaigmbh1614000240874.syhth3d-base?tab=overview).

The useful architectural pattern is **a low-resolution global world with separately managed high-resolution areas of interest (AOIs)**. A public procurement specification describing SYNTH3D content lists a low-resolution globe (10 m imagery/material and 90 m DEM) for horizon rendering and a high-resolution AOI package with 50 cm imagery, 30 m elevation, 3 m land-use/land-cover material and extracted buildings, roads and vegetation. Those figures describe that procurement specification, not a universal requirement or a guarantee that every SYNTH3D deployment uses those exact resolutions. See the [public terrain specification summary](https://www.cleat.ai/government/contracts/vrat-terrain-idiq-ystw).

Adapt the pattern without copying proprietary algorithms or assuming access to proprietary data:

- **Global fallback:** coarse elevation, imagery, land cover, hydrography and atmospheric/weather layers sufficient to provide a continuous world toward the geometric horizon.
- **High-resolution AOIs:** airports, cities, landmarks, training areas, coastlines, and selected forest regions receive denser elevation, orthophoto, semantic surfaces and 3D objects.
- **Semantic surface:** retain classes, confidence, source date and source identifier with each pixel/cell. Forest pixels carry canopy cover, height and uncertainty when measured; a land-cover label alone does not invent canopy structure.
- **Multi-source reconstruction:** combine orthophoto RGB, multispectral imagery, DEM/DTM, DSM, OSM vectors, LiDAR point clouds and suitable radar-derived products. Radar backscatter is a measurement signal/classification input, not a bare-earth elevation value.
- **World index and streaming:** use georeferenced tile keys, resolution, acquisition epoch, quality, and AOI priority to request coarse tiles first, then refine visible or predicted regions around the aircraft.

A satellite texture alone is not a forest volume. A far-field forest needs an area-preserving land-cover/canopy surface and terrain-relative height fields; the close-in region can progressively add clusters and individual trees.

## 5. FlightGear integration constraints

FlightGear's classic scenery path already separates detailed objects, rough scenery/trees and bare terrain. The documented default ranges are approximately 1.5 km detailed, 9 km rough and 30 km bare; trees fade in around the rough band to reduce sudden forest appearance. Scenery tiles are paged and expired, and the PagedLOD limit is shared with other paged objects, including AI aircraft.

Implications:
- Do not just increase the global PagedLOD cap and assume the world is fixed. More loaded objects cost memory, compile/merge work and draw calls.
- Keep per-tree PagedLOD local. The distant forest should be a small number of canopy/land-cover tiles, not millions of individually paged trunks.
- Read pager file/compile/merge queue sizes, tile load latency, expiry count and memory pressure before tuning cache limits.
- Existing FlightGear scenery LOD ranges are established during scenery loading; changes to them may require a scenery reload.
- Keep terrain and land-cover tile keys geospatially aligned. Reproject source polygons into an appropriate metre-based local CRS before rasterization; never treat longitude/latitude degrees as metres.

## 6. Current implementation

`world/scenery/osm_forest_adapter.py` converts OSM GeoJSON `landuse=forest` and `natural=wood` Polygon/MultiPolygon features into provenance-labelled `ForestPatch` records. The caller injects a projection from longitude/latitude into a local metre-based CRS (normally via pyproj); no inaccurate degrees-as-metres shortcut is used.

`world/scenery/forest_lod_flightgear_export.py` connects the far/regional levels to FlightGear's existing scenery object path. It writes AC3D full-area canopy meshes, a deterministic PNG canopy texture, model XML range animations and `OBJECT_STATIC` entries for the tile's STG file. The exporter accepts a terrain-height sampler in the exact FlightGear terrain vertical reference, drapes each mesh vertex to that surface, and writes provenance metadata. The OSM convenience writer connects `osm_forest_adapter.py` directly to this export path. The far mesh is range-gated at 25–200 km and the regional mesh at 200–650 km by default.
The AC3D vertices are transformed for SimGear's actual model pipeline: AC3D Y-up coordinates are converted to FlightGear's local Z-up frame, whose horizontal axes are south/east. The exporter maps projected east/north offsets into that frame; a regression test checks the emitted vertex axes and canopy elevation so forests are not rotated or mirrored when placed by STG.

`world/scenery/forest_lod.py` currently provides a deterministic, pure-Python tile-data generator:
- Accepts a forest polygon, optional interior holes, projected metre coordinates, biome, canopy height and canopy density.
- Creates four resolution levels (16 m, 64 m, 256 m and 1,024 m cells) for one requested tile.
- Fills all cells intersecting the polygon, including interior cells.
- Emits per-cell coverage masks plus the exact source polygon and hole rings, so a coarse canopy surface can preserve clearings instead of rendering a solid rectangular patch.
- Carries provenance for mapped land-cover, canopy height and canopy density; visual defaults are explicitly labelled as not measured.
- Fails closed when the candidate/output cell budget is exceeded.
- Chooses LOD by projected pixel size, not aircraft type or a fixed distance.

`world/scenery/world_visibility.py` calculates geometric horizon and the conservative minimum of geometry, atmosphere and loaded-world range.

`world/scenery/world_tile_streaming.py` plans a bounded set of geographic tile requests for a selected view sector:
- Computes the horizon cap from observer height and spherical-Earth geometry.
- Optionally intersects that cap with measured atmospheric visibility and the current loaded-world range.
- Enumerates a regular geographic tile matrix with antimeridian and polar handling.
- Prioritizes global low-resolution terrain, imagery, land cover and hydrography.
- Adds separate AOI elevation, imagery, surface-material and semantic building/road/vegetation layers only where requested AOI bounds intersect.
- Limits request counts and marks truncated plans rather than silently claiming full world coverage.

The planner is an index/priority contract only. A future adapter must map its keys to the actual FlightGear scenery database, TerrainSync/WS3 paging, COG/GeoTIFF, COPC/LAZ and any selected AOI store. It does not itself download or draw those assets. Unit tests cover the 100,000-ft geometry, atmospheric/loaded-world limits, view-sector selection, antimeridian handling, AOI promotion and request budgets, along with forest coverage and hole preservation.

**Not yet implemented:** GeoTIFF ingestion, LiDAR/DSM fusion, canopy-height estimation from remote sensing, texture-atlas baking from measured imagery, flight-path prefetch, independent per-mesh PagedLOD streaming, and ROCK 5B+ runtime profiling. Terrain draping and native FlightGear STG/model hookup are implemented at the asset-export level, but have not yet been visually validated in a running simulator. The OSM adapter handles vector forest footprints only; it does not infer measured canopy height or species from missing tags. The exported far/regional meshes are simplified canopy surfaces, not individual 3D tree models. `OBJECT_STATIC` ties them to the parent scenery tile lifecycle; range animations hide them outside their LOD bands but do not independently page each forest mesh.

## 7. Performance and validation gates

Benchmark 1 km, 4 km and 16 km forest tiles with:
- Solid forest, fragmented woodland, mixed deciduous/evergreen, clearings, lakes, road corridors and narrow hedgerows.
- Near/mid/far/regional cells generated independently and as a full LOD transition.
- Vertex/index counts, mask/atlas bytes, draw calls, pager queue sizes, tile latency, CPU/GPU time and resident memory.
- 250, 500 and 1,000 kt low-level passes, plus high-altitude views at 10,000, 30,000, 60,000 and 100,000 ft AGL.
- Cloud, haze, dusk, night and low-visibility weather cases.

Acceptance requires the full forest footprint to remain recognizable at range without false clearings being filled, while terrain/weather visibility remains truthful. No ROCK 5B+ performance result is claimed until measured on the board.
