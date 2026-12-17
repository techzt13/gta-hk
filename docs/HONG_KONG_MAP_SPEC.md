# GTA HK — Hong Kong Island Real Map Specification

## 1. Geographic Scope

The playable world encompasses **the entirety of Hong Kong Island**, naturally bounded on all sides by **Victoria Harbour** to the north and the **South China Sea** to the east, west, and south.

- **Approximate Geographic Bounds (WGS84):**
  - Latitude: `22.190° N` (Cape D'Aguilar / Stanley tip) to `22.295° N` (North Point / Central waterfront)
  - Longitude: `114.112° E` (Kennedy Town / Mount Davis) to `114.262° E` (Chai Wan / Shek O)
- **Playable Scale:** ~`13.5 km` East–West × `9.5 km` North–South (1:1 real geographic proportions, with road widths normalized cleanly for arcade-sim multi-lane driving).
- **Surrounding Waters & Horizon:**
  - Animated 3D ocean surface surrounding the entire island coastline, piers, and breakwaters.
  - Across Victoria Harbour on the northern horizon: a stylized, illuminated **Kowloon / Tsim Sha Tsui / ICC Tower skyline** silhouette providing authentic harbour depth without requiring full Kowloon street collision.

---

## 2. Real Districts & Biomes

| Zone | Real Districts Included | Gameplay & Visual Character |
| :--- | :--- | :--- |
| **North Shore Urban Core** | Kennedy Town, Sai Ying Pun, Sheung Wan, **Central**, Admiralty, **Wan Chai**, **Causeway Bay**, North Point, Quarry Bay, Chai Wan | Dense glass skyscrapers, hanging Cantonese neon signs, tight grid alleys, harbourfront promenades, tramways, and the elevated **Island Eastern Corridor** highway |
| **Mountain Spine** | **Victoria Peak**, Mid-Levels, Happy Valley hills, Wong Nai Chung Gap, Tai Tam Reservoir | Dramatic elevation climb (up to 552m at Victoria Peak), hairpin drift switchbacks, tunnels/overlooks, lush subtropical hillsides |
| **South Shore Coastal** | **Aberdeen Harbour**, Wong Chuk Hang, Deep Water Bay, **Repulse Bay**, **Stanley**, **Shek O** | Sweeping coastal cliff highways, harbour fishing piers, sandy beaches, hillside luxury villas, high-speed scenic escapes |

---

## 3. Real Geospatial Data Sources

Our automated Python pipeline (`tools/map_pipeline/`) fuses three real-world open datasets:

1. **Hong Kong Lands Department Open 3D Spatial Data (CSDI / `data.gov.hk`):**
   - **3D-BIT00 / 3D Visualisation Map:** Official Hong Kong government open building footprints, roof heights, podiums, and terrain structures (`portal.csdi.gov.hk` / `data.gov.hk`).
2. **OpenStreetMap (OSM via Geofabrik / Overpass API):**
   - Exact road network centerlines, highway classifications (`motorway`, `trunk`, `primary`, `secondary`, `residential`, `service`), lane counts, one-way flags, bridges/flyovers, tunnels, tram tracks, piers, parks, and coastline polygons.
   - Fallback building footprints and `building:levels` / `height` tags where needed.
3. **Elevation Terrain (DEM):**
   - Copernicus / SRTM 30m (or HK Lands Dept DTM) heightmap covering Hong Kong Island, smoothed along OSM road splines so highways, ramps, and Peak switchbacks sit seamlessly on the terrain with clean cut-and-fill embankments.

---

## 4. Coordinate Projection & Map Pipeline Architecture

```text
[CSDI 3D-BIT00] + [OSM Extract] + [HK DEM GeoTIFF]
                       │
                       ▼  (Python Geo Pipeline)
       1. Project WGS84 -> Local Meters (Origin: Central / 22.28°N, 114.158°E)
       2. Carve & smooth road corridors into terrain heightmap
       3. Generate road ribbon meshes + intersections + sidewalks + tram rails
       4. Extrude & UV-map procedural HK buildings + assign facade archetypes
       5. Split island into 500m x 500m spatial chunks (LOD0 / LOD1 / LOD2)
       6. Export traffic/pedestrian lane graph JSON + minimap vector tiles
                       │
                       ▼
   game/world/chunks/chunk_X_Z_{lod0,lod1,lod2}.glb + chunk_manifest.json
```

### Coordinate System
- **Local Origin `(0, 0, 0)`:** Central Waterfront / Connaught Road (`~22.281° N, 114.158° E`, sea level `Y = 0.0 m`).
- **Projection:** Local tangent-plane / HK1980 Grid metric projection (`+X` = East, `-Z` = North, `+Y` = Up in Godot right-handed meters).

---

## 5. Spatial Chunking & Streaming Budget

To keep the full real island smooth at 60 FPS on Apple Silicon:
- **Chunk Grid:** `500 m × 500 m` tiles across the island bounding box (`~28 × 20` grid; ocean-only cells omitted, leaving ~180–220 active land/coastal chunks).
- **3-Tier LOD Streaming:**
  - **LOD0 (`0 m – 450 m`):** Full road markings, sidewalks, curbs, streetlamps, traffic lights, hanging neon signs, detailed PBR buildings with parallax interior windows, and static `Trimesh` physics colliders.
  - **LOD1 (`450 m – 1,500 m`):** Simplified terrain skirt, merged arterial roads, simplified building silhouettes without small street props or physics colliders.
  - **LOD2 (`1,500 m+`):** Low-poly island mountain mass and merged skyline blocks so Victoria Peak and Central towers remain visible across the entire island.

---

## 6. Hero Landmarks & Authentic Hong Kong Street Dressing

Generic geospatial building extrusions in key focal areas are replaced with **custom Blender-scripted `.glb` hero landmarks**:

1. **Bank of China Tower (Central)** — Signature triangular glass prism geometry and illuminated night truss accents.
2. **Two IFC (Central)** — Iconic stepped waterfront supertall tower anchoring the Central skyline.
3. **HSBC Main Building (Central)** — Distinct exoskeleton steel-truss facade overlooking Statue Square.
4. **Hong Kong Convention & Exhibition Centre (Wan Chai)** — Sweeping gull-wing roof extending into Victoria Harbour.
5. **The Peak Tower (Victoria Peak)** — Anvil-shaped mountain-top overlook above Central.
6. **Central Star Ferry Pier & Clock/Harbour Promenade** — Authentic waterfront entry landmark.

### Street-Level Dressing (Procedural Instanced MultiMesh)
- Overhanging double-sided **Cantonese vertical neon signs** along Wan Chai, Causeway Bay, and Central side streets.
- **Bamboo scaffolding** wraps on select urban renovation blocks.
- Double-yellow/white HK road markings, zig-zag pedestrian crossings, metal pedestrian railings along dense avenues, streetlamps, bus shelters, and red pillar postboxes.
