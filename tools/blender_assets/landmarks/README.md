# T005 — Headless Blender Hero Hong Kong Landmarks

Generates 6 real-scale Hong Kong hero landmarks + 3 cantilevered vertical neon signs in `game/assets/landmarks/` and their WGS84 / local-meter placement manifest (`landmarks_manifest.json`).

## Reproducing

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/blender_assets/landmarks/build_landmarks.py
tools/map_pipeline/.venv/bin/python tools/blender_assets/landmarks/generate_manifest.py
godot --headless --path game --import --quit
godot --headless --path game --script "$PWD/tools/blender_assets/landmarks/verify.gd"
```

## Byte Determinism Check

```sh
out=$(mktemp -d)
blender --background --factory-startup --python-exit-code 1 --python tools/blender_assets/landmarks/build_landmarks.py -- "$out"
for file in "$out"/*.glb; do
    cmp "$file" "game/assets/landmarks/${file##*/}" || exit 1
done
```
