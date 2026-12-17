extends Node3D
class_name KowloonSkyline
## Distant illuminated Kowloon / Tsim Sha Tsui / ICC skyline silhouette across Victoria Harbour.

@export var skyline_glb_path: String = "res://assets/skyline/Kowloon_Horizon_Skyline.glb"

var _night_window_mats: Array[StandardMaterial3D] = []
var _neon_accent_mats: Array[StandardMaterial3D] = []
var _mesh_count: int = 0


func _ready() -> void:
	_instantiate_skyline()
	EventBus.time_of_day_changed.connect(_on_time_of_day_changed)
	_on_time_of_day_changed(GameState.time_of_day_hour, GameState.time_phase)


func get_mesh_count() -> int:
	return _mesh_count


func _instantiate_skyline() -> void:
	var inst: Node3D = null
	if ResourceLoader.exists(skyline_glb_path, "PackedScene"):
		var ps := load(skyline_glb_path) as PackedScene
		if ps != null:
			inst = ps.instantiate() as Node3D
	if inst == null:
		var abs_path := ProjectSettings.globalize_path(skyline_glb_path)
		if FileAccess.file_exists(abs_path) or FileAccess.file_exists(skyline_glb_path):
			var gltf := GLTFDocument.new()
			var state := GLTFState.new()
			if gltf.append_from_file(abs_path, state) == OK:
				inst = gltf.generate_scene(state) as Node3D
	if inst != null:
		_collect_materials(inst)
		add_child(inst)


func _collect_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			_mesh_count += 1
			for idx in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(idx) as StandardMaterial3D
				if mat == null:
					continue
				if mat.resource_name == "Mat_NightWindows":
					var dup := mat.duplicate() as StandardMaterial3D
					dup.emission_enabled = true
					mi.set_surface_override_material(idx, dup)
					_night_window_mats.append(dup)
				elif mat.resource_name == "Mat_NeonAccent":
					var dup_n := mat.duplicate() as StandardMaterial3D
					dup_n.emission_enabled = true
					mi.set_surface_override_material(idx, dup_n)
					_neon_accent_mats.append(dup_n)
	for c in node.get_children():
		_collect_materials(c)


func _on_time_of_day_changed(_hour: float, phase_name: String) -> void:
	var win_e := 0.25
	var neon_e := 0.5
	if phase_name == "sunset":
		win_e = 1.65
		neon_e = 2.8
	elif phase_name == "night":
		win_e = 3.0
		neon_e = 5.0
	for mw in _night_window_mats:
		if is_instance_valid(mw):
			mw.emission_energy_multiplier = win_e
	for mn in _neon_accent_mats:
		if is_instance_valid(mn):
			mn.emission_energy_multiplier = neon_e
