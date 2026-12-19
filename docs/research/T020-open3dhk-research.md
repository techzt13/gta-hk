# GTA HK — T020 research report
**To Zack / Project Manager · Track B · Read-only investigation**

## Executive recommendation

**Yes, official textured 3D Hong Kong buildings are available for download.** The Lands Department publishes individual building models with textures covering the entire territory, including Central, Admiralty and Wan Chai.

I recommend a **hybrid approach** using official individualised models for the showcase districts, procedural architecture for remaining buildings, and custom hero landmarks for important skyline features.

The main outstanding issue is confirming redistribution rights for modified, converted game assets.

## 1. Official datasets

The [Lands Department's 3D Mapping documentation](https://www.landsd.gov.hk/en/survey-mapping/mapping/3d-mapping.html) confirms territory-wide coverage.

| Dataset | Available formats | Recommended use |
|---|---|---|
| **3D Visualisation Map — Individualised** | glTF, FBX, MAX | **Primary source** for textured buildings |
| **3D Visualisation Map — Tile-based** | OBJ, OSGB, Cesium 3D Tiles | Distant scenery and photogrammetry reference |
| **3D Visualisation Map — Non-textured** | FBX confirmed | Geometry fallback with custom materials |
| **3D Spatial Data API** | Cesium 3D Tiles | Alternative building and infrastructure geometry |
| **Open3Dhk viewer** | Interactive WebGL | Visual inspection and reference |

### Official download links

**A. Individualised textured models — highest priority**

- [DATA.GOV.HK catalogue](https://data.gov.hk/en-data/dataset/hk-landsd-openmap-3d-visualisation-map-individualised-models)
- [CSDI dataset](https://portal.csdi.gov.hk/geoportal/?datasetId=landsd_rcd_1671676915450_88604&lang=en)
- [Official Open3Dhk Download API](https://3d.map.gov.hk/download-api)

These models include geometry and texture maps for buildings, infrastructure, vegetation, terrain and other objects. Individual objects provide the best opportunity to remove duplicate buildings and preserve our existing roads.

**B. Tile-based photogrammetry**

- [DATA.GOV.HK catalogue](https://data.gov.hk/en-data/dataset/hk-landsd-openmap-3d-visualisation-map-tile-based-models)
- [CSDI dataset](https://portal.csdi.gov.hk/geoportal/?datasetId=landsd_rcd_1671677054006_62261&lang=en)

Generated from oblique aerial imagery. These meshes could provide convincing distant scenery, although separating buildings from roads, vegetation and ground surfaces may be difficult.

**C. Non-textured models**

- [CSDI dataset](https://portal.csdi.gov.hk/geoportal/?datasetId=landsd_rcd_1742809441342_98380&lang=en)
- [Official FBX resource](https://data.gov.hk/en-data/dataset/hk-landsd-openmap-3d-visualisation-map-non-textured-models/resource/8947374a-5521-4748-93ec-e01e0a4f75fb)

Useful if the textured models are excessively heavy or visually inconsistent.

**D. Cesium API**

The [official 3D Spatial Data API](https://portal.csdi.gov.hk/csdi-webpage/apidoc/3d-spatial-data-api) documents this endpoint:

```text
https://data.map.gov.hk/api/3d-data/3dsd/WGS84/building/tileset.json?key=<API_KEY>
```

API keys are available free through `3dmap@landsd.gov.hk`.

Texture availability through this particular endpoint remains unverified.

### Coverage confirmation

| District | Published coverage | Individual files inspected |
|---|---|---|
| Central | Confirmed | No |
| Admiralty | Confirmed | No |
| Wan Chai | Confirmed | No |
| Remaining Hong Kong Island | Confirmed | No |

The official Download API supports automated downloads by format and Lands Department 1:1000 map-sheet number.

**Limitation:** The API documentation requires explicit acceptance of its terms before displaying further download instructions. I inspected the terms without accepting them. Exact archive URLs, sheet identifiers, texture resolutions and package sizes remain unverified.

The public [Open3Dhk viewer](https://3d.map.gov.hk/) should be treated separately from the authorised download services. I would avoid extracting undocumented viewer resources.

## 2. Licensing and commercial redistribution

### Initial assessment

| Activity | Assessment |
|---|---|
| Download official datasets | Permitted under published conditions |
| Commercial use | Explicitly permitted |
| Reproduction and distribution | Explicitly permitted, subject to conditions |
| Conversion to optimised GLBs | Requires clarification regarding adaptation rights |
| Shipping modified assets inside a paid game | Obtain written confirmation before release |
| Redistribution of third-party imagery and branding | Unverified |

Both the [CSDI Terms and Conditions](https://portal.csdi.gov.hk/csdi-webpage/doc/TNC) and [Open3Dhk Download API terms](https://3d.map.gov.hk/download-api) expressly permit commercial and non-commercial use, reproduction and distribution under stated conditions.

Those conditions include:

- Clearly identifying the Government and relevant source website.
- Acknowledging government and relevant organisations' intellectual property ownership in copies.
- Complying with the applicable terms and fair-use restrictions.
- Accepting indemnity provisions relating to infringement claims.

The terms do not expressly enumerate modification, mesh decimation, texture repacking or redistribution of converted game assets. They also disclaim warranties concerning infringement.

### Recommended attribution

Include the following draft in the game's credits and bundled third-party notices, subject to confirmation:

> Hong Kong 3D spatial data supplied by the Lands Department, Government of the Hong Kong Special Administrative Region, through Open3Dhk and the Common Spatial Data Infrastructure Portal. Original intellectual property rights belong to the Government and relevant rights holders. Data converted and optimised for use in this game.

### Recommended clarification request

Send to `3dmap@landsd.gov.hk`, copying the dataset contact `smocmut@landsd.gov.hk`.

> We are developing a commercial downloadable 3D game set in Hong Kong. May we convert the 3D Visualisation Map individualised models and associated textures into GLB files, simplify geometry, repack textures, combine buildings into spatial chunks and redistribute those modified assets inside our packaged game? Please confirm applicable attribution requirements and any restrictions involving third-party imagery, building branding or publicly accessible converted assets.

**Release decision:** Proceed with technical evaluation. Keep modified official assets out of public releases until their intended redistribution is confirmed.

## 3. Recommended conversion pipeline

The existing [projection.py](../../tools/map_pipeline/projection.py) already implements the required HK1980 coordinate conversion. The existing [fetch_csdi.py](../../tools/map_pipeline/fetch_csdi.py) supplies building footprints and heights, which remain useful for matching and fallback geometry.

```text
Official individualised glTF downloads
                  ↓
         Local raw-data cache
                  ↓
     Extract geometry and textures
                  ↓
      CRS and elevation validation
                  ↓
       HK1980 → Godot coordinates
                  ↓
    Remove duplicate existing buildings
                  ↓
      Mesh cleanup + texture atlases
                  ↓
        Generate three LOD levels
                  ↓
         500 × 500 metre chunks
                  ↓
    Existing WorldStreamer + manifest
```

### Conversion requirements

1. Prefer glTF, with FBX as the secondary import format.
2. Validate each package's coordinate system, vertical datum, units and local origin before conversion.
3. Preserve the existing Central Waterfront origin at `22.2810° N, 114.1580° E`.
4. Maintain `+X` east, `−Z` north, `+Y` up and one metre per unit.
5. Match official buildings against existing footprints. Remove corresponding procedural extrusions and exclude custom hero landmarks from duplicate placement.
6. Preserve the existing road meshes, traffic graph, terrain and gameplay collision systems.
7. Assign each building to one owning chunk using its footprint centroid. Expand chunk bounds to include buildings crossing boundaries.
8. Export according to [INTERFACES.md](../INTERFACES.md).

```text
game/world/chunks/chunk_<cx>_<cz>_lod0.glb
game/world/chunks/chunk_<cx>_<cz>_lod1.glb
game/world/chunks/chunk_<cx>_<cz>_lod2.glb
```

For Cesium sources, additionally resolve nested tileset transforms, geographic positioning and embedded model offsets before applying the project's projection.

## 4. Apple Silicon performance strategy

The following are proposed starting budgets for profiling, not measured results.

| Feature | LOD0 | LOD1 | LOD2 |
|---|---|---|---|
| Distance | 0–450 m | 450–1,500 m | 1,500 m+ |
| Geometry | Detailed buildings | Simplified massing | Merged skyline |
| Triangle budget per chunk | 100–250k | 20–50k | 2–10k |
| Texture atlases | 2K–4K | 1K | 512px or shared |
| Building collision | Simplified proxies | Disabled | Disabled |
| Street details | Full | Reduced | Disabled |

### Priority optimisations

- Atlas façade textures and share materials across buildings.
- Merge geometry into smaller spatial groups within each chunk to preserve culling.
- Use Godot's VRAM-compressed texture imports with mipmaps.
- Use `MultiMeshInstance3D` for repeated windows, air conditioners, balconies and rooftop equipment.
- Generate simple building collision proxies on collision layer 2, `WorldBuildings`.
- Stream asynchronously with loading hysteresis to prevent repeated chunk swapping.
- Generate separate emissive window masks for the existing day/night system.

Photographic façade textures may contain baked daylight and shadows. These will need colour correction and selective material replacement to remain convincing during nighttime gameplay.

Maintain the existing project targets of 60 FPS, fewer than 1,500 visible draw calls, under 4 GB active memory and minimal streaming hitches. Validate these on both the available M1 MacBook Air and the target M3 hardware before expanding coverage.

## 5. Procedural fallback

If official assets are unavailable, unsuitable or insufficiently licensed, T020 can still satisfy its architectural acceptance criteria using rights-cleared footprint and height data.

| Architectural type | Procedural features |
|---|---|
| Central office towers | Glass curtain walls, stepped crowns, mechanical floors |
| Admiralty commercial complexes | Shared podiums, elevated connections, setback towers |
| Wan Chai residential blocks | Narrow façades, balconies, external AC units, tiled walls |
| Older mixed-use buildings | Recessed shops, projecting signs, awnings and arcades |
| Luxury developments | Reflective glass, rooftop gardens and differentiated podiums |
| Rooftops | Lift overruns, water tanks, cooling towers and occasional helipads |

Use deterministic generation seeded by stable building identifiers, with district-specific material palettes and independently licensed textures.

Retain the existing hero landmarks and Antigravity's five Tripo imports.

This fallback also provides greater control over nighttime lighting, collision geometry, memory consumption and architectural consistency.

## 6. Recommended implementation order for Antigravity

1. Obtain one official individualised glTF sample from Central.
2. Validate texture completeness, placement, geometry quality and licensing.
3. Convert one 500 m showcase chunk.
4. Compare it against an enhanced procedural version under daylight, sunset and rainy nighttime conditions.
5. Profile driving performance and streaming.
6. Expand to Admiralty and Wan Chai if successful.
7. Keep procedural generation available for full-island mode and missing coverage.
8. Complete T020 verification and packaging after the redistribution decision.

**My recommendation is to make enhanced procedural architecture the dependable release baseline, with official textured buildings as a selective upgrade.** This avoids making the final Mac release dependent on an unresolved external data or licensing issue.

---

### Collaboration status (at the time of the original investigation)

- Inbox inspected using `--peek`, preserving unread events.
- No active locks or Syncthing conflicts at inspection.
- Local Git branch `main` is 18 commits behind the locally recorded `origin/main`, with existing workspace changes.
- T020 remains assigned to `antigravity`.
- T019 and all five Tripo imports remain untouched.

No project files were edited, tasks claimed, datasets downloaded, commits made, pushes performed or game builds executed.
