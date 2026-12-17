extends SceneTree
## Run after headless project import. Check both raw GLBs and Godot PackedScenes.

# Expected length (including plates), front axle Z, rear axle Z and tyre radius in metres.
const FLEET := {
	"HK_Urban_Taxi": [4.748, -1.36, 1.32, 0.32],
	"Green_Minibus": [7.048, -2.34, 1.595, 0.405],
	"JDM_Street_Tuner": [4.558, -1.31, 1.27, 0.325],
	"HK_Police_Cruiser": [4.898, -1.48, 1.34, 0.345],
}
const EPS := 0.0001
var failures := 0
var context := ""


func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(context + ": " + detail)


func materials(part: MeshInstance3D) -> Dictionary:
	var result := {}
	for i in part.mesh.get_surface_count():
		var mat := part.mesh.surface_get_material(i) as StandardMaterial3D
		if mat:
			result[mat.resource_name] = mat
	return result


func verify(root: Node3D, model: String, imported: bool) -> void:
	var spec: Array = FLEET[model]
	check(root.transform.is_equal_approx(Transform3D.IDENTITY), "root transform")
	var bounds := AABB()
	var first := true
	for child in root.get_children():
		check(child.basis.is_equal_approx(Basis.IDENTITY), str(child.name) + " basis")
		if child is MeshInstance3D:
			var box: AABB = child.transform * child.get_aabb()
			check(box.is_finite() and box.has_volume(), str(child.name) + " bounds")
			bounds = box if first else bounds.merge(box)
			first = false
	var center := bounds.get_center()
	check(absf(center.x) < EPS and absf(center.z) < EPS, "off-centre pivot")
	check(absf(bounds.position.y) < EPS, "ground contact")
	check(absf(bounds.size.z - spec[0]) < EPS, "length in metres")
	var seat := root.get_node_or_null("DriverSeat") as Node3D
	check(seat != null and not seat is MeshInstance3D and bounds.has_point(seat.position)
		and seat.position.x > 0 and seat.position.z < 0, "right-hand driver seat")
	var chassis := root.get_node_or_null("Chassis") as MeshInstance3D
	check(chassis != null and chassis.position.is_zero_approx(), "chassis")
	if not chassis:
		return
	var mats := materials(chassis)
	check(mats.has_all(["Clearcoat", "Chrome", "TintedGlass"]), "body materials")
	if imported and mats.has("Clearcoat"):
		check(mats.Clearcoat.clearcoat_enabled and is_equal_approx(mats.Clearcoat.clearcoat, 0.85),
			"paint clearcoat lost during import")
	if model == "HK_Police_Cruiser":
		for beacon in ["BeaconRed", "BeaconBlue"]:
			check(mats.has(beacon) and mats[beacon].emission_enabled, beacon)
	for side in ["L", "R"]:
		var sign_x := -1 if side == "L" else 1
		for front in [true, false]:
			var wheel_name: String = "Wheel_" + ("F" if front else "R") + side
			var wheel := root.get_node_or_null(wheel_name) as MeshInstance3D
			check(wheel != null, wheel_name)
			if wheel:
				var tyre := wheel.get_aabb()
				check(wheel.position.x * sign_x > 0 and
					absf(wheel.position.z - spec[1 if front else 2]) < EPS and
					absf(wheel.position.y - spec[3]) < EPS, wheel_name + " axle position")
				check(absf(tyre.get_center().y) < EPS and absf(tyre.get_center().z) < EPS
					and absf(tyre.position.y + wheel.position.y) < EPS, wheel_name + " pivot")
			var light_name: String = ("Headlight_" if front else "Taillight_") + side
			var light := root.get_node_or_null(light_name) as MeshInstance3D
			check(light != null, light_name)
			if light:
				var key := "LowBeam" if front else "Brake"
				var lenses := materials(light)
				check(light.position.x * sign_x > 0 and
					light.position.z * (-1 if front else 1) > spec[0]*0.45, light_name + " position")
				check(lenses.has(key) and lenses[key].emission_enabled, light_name + " emission")
	print(context, "  ", bounds.size, " m")


func _init() -> void:
	quit(1) # Keep a failing exit status on script errors.
	for model in FLEET:
		var path := "res://assets/vehicles/%s.glb" % model
		context = model + " raw"
		var state := GLTFState.new()
		var doc := GLTFDocument.new()
		var err := doc.append_from_file(ProjectSettings.globalize_path(path), state)
		check(err == OK, "GLB decode")
		if err != OK:
			continue
		var raw := doc.generate_scene(state)
		verify(raw, model, false)
		raw.free()
		context = model + " imported"
		var packed := load(path) as PackedScene
		check(packed != null, "run godot --headless --import first")
		if packed:
			var scene := packed.instantiate()
			verify(scene, model, true)
			scene.free()
	print("Vehicle verification failures: ", failures)
	quit(1 if failures else 0)
