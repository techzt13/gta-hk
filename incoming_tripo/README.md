# Tripo Studio Web Pro — Drop-In Folder (`incoming_tripo/`)

Generate your 3D models in **Tripo Studio Web (`https://studio.tripo3d.ai`)** using your existing **Pro plan** credits (no extra Tripo Open API credits required), export as **`.glb`** with **PBR textures ON**, and save them directly into this folder using the exact filenames below.

You can drop all 5 at once or drop a few at a time—running `T019` (`tools/blender_assets/tripo_postprocess.py`) automatically normalizes, rigs/anchors, imports, and rebuilds `GTA_HK.app` for whichever `.glb` files are present here.

---

## Expected Filenames & Copy-Paste Tripo Studio Prompts

### 1. `HK_Urban_Taxi.glb` *(Target length ~4.6 m)*
> **Prompt:** `Red and silver Toyota Crown Comfort Hong Kong urban taxi sedan, white roof TAXI sign, realistic clean game-ready 3D vehicle, neutral pose, no ground plane`

### 2. `Green_Minibus.glb` *(Target length ~6.8 m)*
> **Prompt:** `Cream and green Hong Kong 19-seat public light bus Toyota Coaster minibus, realistic clean game-ready 3D vehicle, no ground plane`

### 3. `JDM_Street_Tuner.glb` *(Target length ~4.5 m)*
> **Prompt:** `Sleek 1990s JDM Nissan Skyline GT-R street tuner drift coupe, metallic midnight blue, realistic clean game-ready 3D vehicle, no ground plane`

### 4. `HK_Police_Cruiser.glb` *(Target length ~4.7 m)*
> **Prompt:** `Hong Kong Police Force white sedan patrol car with blue and red side stripes and roof lightbar, realistic clean game-ready 3D vehicle, no ground plane`

### 5. `hk_protagonist.glb` *(Target height ~1.78 m — click **Auto-Rig** in Tripo Studio!)*
> **Prompt:** `Realistic Hong Kong young male streetwear protagonist in dark leather bomber jacket, jeans, sneakers, sunglasses, T-pose, game-ready character`

---

## Export Checklist in Tripo Studio
- **Format:** `GLB`
- **Textures / Materials:** `PBR` enabled
- **Protagonist:** Generate in `T-pose`, then click **Rig** (`Biped`) in Tripo Studio before exporting `.glb`
- **Orientation / Scale:** Don't worry if Tripo exports rotated or oversized—`tools/blender_assets/tripo_postprocess.py` automatically aligns `-Z` forward, `+Y` up, `Y = 0` ground pivot, scales to real meters, decimates safely if > 45k triangles, and attaches all Godot vehicle anchors (`Chassis`, `Wheel_FL/FR/RL/RR`, `Headlight_L/R`, `Taillight_L/R`, `DriverSeat`).
