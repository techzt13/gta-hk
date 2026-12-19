extends Node3D
class_name LandmarkSpawner
## Spawns Hong Kong hero landmarks and overhanging neon signs from landmarks_manifest.json
## and modulates Mat_NightWindows / Mat_NeonAccent emissive strength with EventBus.time_of_day_changed.

const EXTRA_NEON_CORRIDORS := [
	# Central (Des Voeux / Queen's Rd Central)
	{"pos": [-195.0, 12.5, -210.0], "yaw": 12.0, "glb": "res://assets/landmarks/Neon_Sign_Vertical_Pink.glb"},
	{"pos": [-140.0, 13.0, -185.0], "yaw": 192.0, "glb": "res://assets/landmarks/Neon_Sign_Arch_Gold.glb"},
	{"pos": [-75.0, 14.0, -145.0], "yaw": 15.0, "glb": "res://assets/landmarks/Neon_Sign_Corner_Cyan.glb"},
	{"pos": [65.0, 13.5, -165.0], "yaw": 100.0, "glb": "res://assets/landmarks/Neon_Sign_Vertical_Pink.glb"},
	# Wan Chai (Lockhart / Hennessy / Johnston Rd)
	{"pos": [1580.0, 11.0, 275.0], "yaw": 0.0, "glb": "res://assets/landmarks/Neon_Sign_Arch_Gold.glb"},
	{"pos": [1635.0, 11.5, 290.0], "yaw": 180.0, "glb": "res://assets/landmarks/Neon_Sign_Vertical_Pink.glb"},
	{"pos": [1710.0, 12.0, 310.0], "yaw": 90.0, "glb": "res://assets/landmarks/Neon_Sign_Corner_Cyan.glb"},
	{"pos": [1775.0, 11.5, 330.0], "yaw": 270.0, "glb": "res://assets/landmarks/Neon_Sign_Vertical_Pink.glb"},
	# Causeway Bay (Percival / Russell / Yee Wo St)
	{"pos": [2540.0, 12.0, 145.0], "yaw": 0.0, "glb": "res://assets/landmarks/Neon_Sign_Vertical_Pink.glb"},
	{"pos": [2595.0, 12.5, 165.0], "yaw": 180.0, "glb": "res://assets/landmarks/Neon_Sign_Corner_Cyan.glb"},
	{"pos": [2640.0, 12.0, 195.0], "yaw": 90.0, "glb": "res://assets/landmarks/Neon_Sign_Arch_Gold.glb"},
	{"pos": [2685.0, 12.5, 225.0], "yaw": 270.0, "glb": "res://assets/landmarks/Neon_Sign_Vertical_Pink.glb"},
]

@export var manifest_path: String = "res://assets/landmarks/landmarks_manifest.json"
@export var scatter_extra_neon_signs: bool = true

var spawned_landmark_count: int = 0
var spawned_neon_count: int = 0
var night_window_mats: Array[StandardMaterial3D] = []
var neon_accent_mats: Array[StandardMaterial3D] = []

var _packed_cache: Dictionary = {}


func _ready() -> void:
	EventBus.time_of_day_changed.connect(_on_time_of_day_changed)
	if get_node_or_null("StreetDressing") == null:
		var dressing_script := load("res://world/street_dressing.gd") as Script
		if dressing_script != null:
			var dressing := dressing_script.new() as Node3D
			if dressing != null:
				dressing.name = "StreetDressing"
				add_child(dressing)
	_spawn_from_manifest()
	var shops := get_node_or_null("StreetDressing") as StreetDressing
	if shops != null:
		shops.populate_signs()
	_on_time_of_day_changed(GameState.time_of_day_hour, GameState.time_phase)


func _spawn_from_manifest() -> void:
	if not FileAccess.file_exists(manifest_path):
		push_warning("LandmarkSpawner: manifest missing at %s" % manifest_path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("LandmarkSpawner: invalid JSON in %s" % manifest_path)
		return
	var data: Dictionary = parsed

	for lm in data.get("landmarks", []):
		if typeof(lm) != TYPE_DICTIONARY:
			continue
		var glb_path := str(lm.get("glb_path", ""))
		var inst := _instantiate_glb(glb_path)
		if inst == null:
			continue
		inst.name = str(lm.get("id", "HeroLandmark"))
		var lp: Array = lm.get("local_pos", [0.0, 0.0, 0.0])
		inst.position = Vector3(float(lp[0]), float(lp[1]), float(lp[2]))
		inst.rotation_degrees = Vector3(0.0, float(lm.get("rotation_y_deg", 0.0)), 0.0)
		_attach_building_colliders(inst)
		_collect_emissive_materials(inst)
		add_child(inst)
		spawned_landmark_count += 1

	var shops := get_node_or_null("StreetDressing") as StreetDressing
	if shops == null:
		return
	var requests: Array = data.get("neon_sign_clusters", [])
	if scatter_extra_neon_signs:
		requests.append_array(EXTRA_NEON_CORRIDORS)
	for request in requests:
		var coords: Array = request.get("local_pos", request.get("pos", []))
		var target := Vector2(coords[0], coords[2])
		var best := 100.0
		var chosen := -1
		for i in shops.sockets.size():
			var socket := shops.sockets[i]
			if socket == Transform3D.IDENTITY:
				continue
			var distance := Vector2(socket.origin.x, socket.origin.z).distance_to(target)
			if distance < best:
				chosen = i
				best = distance
		if chosen < 0:
			continue
		var path := str(request.get("glb_path", request.get("glb", "")))
		var inst := _instantiate_glb(path)
		if inst == null:
			continue
		# Steel arms start at local X=0. Align the midpoint of each GLB to the socket.
		var center := 2.9 if path.contains("Vertical") else (1.3 if path.contains("Arch") else 2.3)
		inst.transform = shops.sockets[chosen].translated_local(Vector3(-0.025, -center, 0.0))
		shops.sockets[chosen] = Transform3D.IDENTITY
		inst.name = "NeonSign_%02d" % (spawned_neon_count + 1)
		_collect_emissive_materials(inst)
		add_child(inst)
		spawned_neon_count += 1


func _instantiate_glb(res_path: String) -> Node3D:
	if res_path.is_empty():
		return null
	if not _packed_cache.has(res_path) and ResourceLoader.exists(res_path, "PackedScene"):
		var packed := load(res_path) as PackedScene
		if packed != null:
			_packed_cache[res_path] = packed
	if _packed_cache.has(res_path):
		var ps: PackedScene = _packed_cache[res_path]
		return ps.instantiate() as Node3D
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path) or FileAccess.file_exists(res_path):
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		if gltf.append_from_file(abs_path, state) == OK:
			return gltf.generate_scene(state) as Node3D
	return null


func _attach_building_colliders(root_node: Node) -> void:
	for child in root_node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				var body := StaticBody3D.new()
				body.name = "%s_Collision" % mi.name
				body.collision_layer = GameState.LAYER_WORLD_BUILDINGS
				body.collision_mask = 0
				var shape := CollisionShape3D.new()
				shape.shape = mi.mesh.create_trimesh_shape()
				body.add_child(shape)
				mi.add_child(body)
		_attach_building_colliders(child)


func _collect_emissive_materials(root_node: Node) -> void:
	if root_node is MeshInstance3D:
		var mi := root_node as MeshInstance3D
		if mi.mesh != null:
			for idx in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(idx) as StandardMaterial3D
				if mat == null:
					continue
				if mat.resource_name == "Mat_NightWindows":
					var dup := mat.duplicate() as StandardMaterial3D
					dup.emission_enabled = true
					mi.set_surface_override_material(idx, dup)
					night_window_mats.append(dup)
				elif mat.resource_name == "Mat_NeonAccent":
					var dup_n := mat.duplicate() as StandardMaterial3D
					dup_n.emission_enabled = true
					mi.set_surface_override_material(idx, dup_n)
					neon_accent_mats.append(dup_n)
	for child in root_node.get_children():
		_collect_emissive_materials(child)


func _on_time_of_day_changed(_hour: float, phase_name: String) -> void:
	var win_energy := 0.2
	var neon_energy := 0.45
	if phase_name == "sunset":
		win_energy = 1.6
		neon_energy = 1.05
	elif phase_name == "night":
		win_energy = 2.8
		neon_energy = 1.35

	for mat_w in night_window_mats:
		if is_instance_valid(mat_w):
			mat_w.emission_energy_multiplier = win_energy
	for mat_n in neon_accent_mats:
		if is_instance_valid(mat_n):
			mat_n.emission_energy_multiplier = neon_energy
