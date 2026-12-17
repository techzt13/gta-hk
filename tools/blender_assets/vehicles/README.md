# T004 vehicle fleet

Run from the repository root with Blender 5.3.1 and Godot 4.8 on the PATH.

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/blender_assets/vehicles/fleet.py
godot --headless --path game --import
godot --headless --path game --script "$PWD/tools/blender_assets/vehicles/verify.gd"
```

The generator uses Blender's bundled font and exporter. It only replaces changed GLBs. To check byte reproducibility with the same Blender version, export a second copy and compare it.

```sh
out=$(mktemp -d)
blender --background --factory-startup --python-exit-code 1 --python tools/blender_assets/vehicles/fleet.py -- "$out"
for file in "$out"/*.glb; do
    cmp "$file" "game/assets/vehicles/${file##*/}" || exit 1
done
```

Each GLB has a ground-centred root. Blender +Y forward becomes Godot −Z forward, with one unit per metre. The four wheels spin about local X. The right-hand `DriverSeat` is a seated hip anchor. The tinted windows are opaque. Dimensions include mirrors and plates.

| Model | Length (m) | Wheelbase (m) | Tyre radius (m) |
| --- | ---: | ---: | ---: |
| HK_Urban_Taxi | 4.748 | 2.680 | 0.320 |
| Green_Minibus | 7.048 | 3.935 | 0.405 |
| JDM_Street_Tuner | 4.558 | 2.580 | 0.325 |
| HK_Police_Cruiser | 4.898 | 2.820 | 0.345 |

Use the imported scenes at `res://assets/vehicles/<model>.glb`. Keep the adjacent `.glb.import` files and `vehicle_import.gd` together. Godot 4.8's raw GLTFDocument import skips the clearcoat layer. The editor import script restores the GLB's coat factors. The police lightbar uses the separate emissive materials `BeaconRed` and `BeaconBlue` on `Chassis`. The lights are static until a controller animates them.

