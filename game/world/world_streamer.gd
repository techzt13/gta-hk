extends Node3D
## Asynchronous 500m x 500m multi-LOD Hong Kong Island chunk streamer.

@export var manifest_path: String = "res://world/chunk_manifest.json"
@export var lod0_distance: float = 450.0
@export var lod1_distance: float = 1500.0
@export var lod2_distance: float = 10000.0
@export var lod_hysteresis: float = 50.0
@export var update_interval_sec: float = 0.25
@export var max_loads_per_frame: int = 1
@export var max_in_flight_loads: int = 2
@export var defer_lod2_frames: int = 10
@export var target_node_path: NodePath

var chunk_size_m: float = 500.0
var _chunks_by_id: Dictionary = {}
var _loaded_chunks: Dictionary = {}   # id -> { "lod": int, "node": Node3D }
var _pending_loads: Dictionary = {}   # id -> { "lod": int, "path": String, "threaded": bool }
var _queued_loads: Array[Dictionary] = []
var _timer: float = 0.0
var _rendered_frames: int = 0
var _last_district: String = ""
var _verify_printed: bool = false


func _ready() -> void:
	_load_manifest()
	if OS.get_cmdline_user_args().has("--verify-t020"):
		_verify_t020.call_deferred()
	force_update_streaming()


func _exit_tree() -> void:
	_queued_loads.clear()
	for req in _pending_loads.values():
		if bool(req.get("threaded", false)):
			ResourceLoader.load_threaded_get(str(req["path"]))
	_pending_loads.clear()


func _process(delta: float) -> void:
	_rendered_frames += 1
	_poll_pending_loads()
	_dispatch_queued_loads()
	if _rendered_frames == defer_lod2_frames:
		_evaluate_streaming()
	if not _verify_printed and OS.get_cmdline_user_args().has("--verify-streamer"):
		if _rendered_frames >= defer_lod2_frames and _pending_loads.is_empty() and _queued_loads.is_empty():
			_verify_printed = true
			var counts := get_loaded_chunk_counts()
			print("WORLD_STREAMER_OK ", JSON.stringify(counts), " district=", GameState.current_district)
	_timer += delta
	if _timer >= update_interval_sec:
		_timer = 0.0
		_evaluate_streaming()


func force_update_streaming() -> void:
	_evaluate_streaming()
	_dispatch_queued_loads()
	_poll_pending_loads()


func get_loaded_chunk_counts() -> Dictionary:
	var counts := {
		"total": 0,
		"lod0": 0,
		"lod1": 0,
		"lod2": 0,
		"colliders": 0,
		"pending": _pending_loads.size() + _queued_loads.size(),
	}
	for entry in _loaded_chunks.values():
		counts["total"] += 1
		var key := "lod%d" % int(entry["lod"])
		counts[key] = counts.get(key, 0) + 1
		counts["colliders"] += int(entry.get("colliders", 0))
	return counts


func _load_manifest() -> void:
	_chunks_by_id.clear()
	if not FileAccess.file_exists(manifest_path):
		push_warning("WorldStreamer: manifest not found at %s" % manifest_path)
		return
	var raw_text := FileAccess.get_file_as_string(manifest_path)
	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("WorldStreamer: invalid JSON in %s" % manifest_path)
		return
	var data: Dictionary = parsed
	chunk_size_m = float(data.get("chunk_size_m", 500.0))
	for item in data.get("chunks", []):
		if typeof(item) == TYPE_DICTIONARY and item.has("id"):
			_chunks_by_id[str(item["id"])] = item


func _get_target_position() -> Vector3:
	if not target_node_path.is_empty():
		var explicit := get_node_or_null(target_node_path) as Node3D
		if explicit != null:
			return explicit.global_position
	if GameState.is_in_vehicle and GameState.current_vehicle != null:
		return GameState.current_vehicle.global_position
	if GameState.player_node != null:
		return GameState.player_node.global_position
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		return cam.global_position
	return Vector3.ZERO


func _desired_lod_for_chunk(dist_m: float, current_lod: int) -> int:
	var d0 := lod0_distance + (lod_hysteresis if current_lod == 0 else 0.0)
	var d1 := lod1_distance + (lod_hysteresis if current_lod == 1 else 0.0)
	var d2 := lod2_distance + (lod_hysteresis if current_lod == 2 else 0.0)
	if dist_m <= d0:
		return 0
	if dist_m <= d1:
		return 1
	if dist_m <= d2:
		return 2
	return -1


func _evaluate_streaming() -> void:
	if _chunks_by_id.is_empty():
		return
	var pos := _get_target_position()
	var player_cx := int(floor(pos.x / chunk_size_m))
	var player_cz := int(floor(pos.z / chunk_size_m))
	var current_chunk_id := "chunk_%d_%d" % [player_cx, player_cz]
	if _chunks_by_id.has(current_chunk_id):
		var district := str(_chunks_by_id[current_chunk_id].get("district", ""))
		if not district.is_empty() and district != _last_district:
			_last_district = district
			GameState.set_district(district)

	var desired_queue: Array[Dictionary] = []
	for cid in _chunks_by_id.keys():
		var meta: Dictionary = _chunks_by_id[cid]
		var cx := int(meta.get("cx", 0))
		var cz := int(meta.get("cz", 0))
		var center_x := (float(cx) + 0.5) * chunk_size_m
		var center_z := (float(cz) + 0.5) * chunk_size_m
		var dist := Vector2(pos.x - center_x, pos.z - center_z).length()

		var loaded_lod := -1
		if _loaded_chunks.has(cid):
			loaded_lod = int(_loaded_chunks[cid]["lod"])

		var desired_lod := _desired_lod_for_chunk(dist, loaded_lod)
		if desired_lod < 0:
			_unload_chunk(cid)
			continue
		if desired_lod == 2 and _rendered_frames < defer_lod2_frames:
			continue

		if loaded_lod == desired_lod:
			continue

		var lods: Dictionary = meta.get("lods", {})
		var lod_key := str(desired_lod)
		if not lods.has(lod_key):
			continue
		var res_path := str(lods[lod_key])

		if _pending_loads.has(cid) and int(_pending_loads[cid]["lod"]) == desired_lod:
			continue

		desired_queue.append({"id": cid, "lod": desired_lod, "path": res_path, "dist": dist})

	desired_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))
	_queued_loads = desired_queue


func _dispatch_queued_loads() -> void:
	while not _queued_loads.is_empty() and _pending_loads.size() < max_in_flight_loads:
		var item: Dictionary = _queued_loads.pop_front()
		var cid := str(item["id"])
		var desired_lod := int(item["lod"])
		var res_path := str(item["path"])
		if _pending_loads.has(cid):
			continue
		_request_chunk_load(cid, desired_lod, res_path)


func _request_chunk_load(cid: String, lod: int, res_path: String) -> void:
	if ResourceLoader.exists(res_path, "PackedScene"):
		var err := ResourceLoader.load_threaded_request(res_path, "PackedScene")
		if err == OK:
			_pending_loads[cid] = {"lod": lod, "path": res_path, "threaded": true}
			return
	_pending_loads[cid] = {"lod": lod, "path": res_path, "threaded": false}


func _poll_pending_loads() -> void:
	if _pending_loads.is_empty():
		return
	var processed := 0
	var done_ids: Array[String] = []
	for cid in _pending_loads.keys():
		if processed >= max_loads_per_frame:
			break
		var req: Dictionary = _pending_loads[cid]
		var res_path := str(req["path"])
		var lod := int(req["lod"])
		var is_threaded := bool(req.get("threaded", false))

		var instance: Node3D = null
		if is_threaded:
			var status := ResourceLoader.load_threaded_get_status(res_path)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				var packed := ResourceLoader.load_threaded_get(res_path) as PackedScene
				if packed != null:
					instance = packed.instantiate() as Node3D
			done_ids.append(cid)
		else:
			instance = _load_glb_direct(res_path)
			done_ids.append(cid)

		if instance != null:
			_activate_chunk(cid, lod, instance)
			processed += 1

	for cid in done_ids:
		_pending_loads.erase(cid)


func _load_glb_direct(res_path: String) -> Node3D:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path) and not FileAccess.file_exists(res_path):
		return null
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var err := gltf.append_from_file(abs_path, state)
	if err != OK:
		push_warning("WorldStreamer: failed to load GLB %s (err=%d)" % [res_path, err])
		return null
	return gltf.generate_scene(state) as Node3D


func _activate_chunk(cid: String, lod: int, chunk_node: Node3D) -> void:
	_unload_chunk(cid)
	var meta: Dictionary = _chunks_by_id[cid]
	var cx := int(meta.get("cx", 0))
	var cz := int(meta.get("cz", 0))
	chunk_node.name = "%s_LOD%d" % [cid, lod]
	chunk_node.position = Vector3(float(cx) * chunk_size_m, 0.0, float(cz) * chunk_size_m)
	var collider_count := 0
	if lod == 0:
		collider_count = _attach_lod0_colliders(chunk_node)
	add_child(chunk_node)
	_loaded_chunks[cid] = {"lod": lod, "node": chunk_node, "colliders": collider_count}


func _unload_chunk(cid: String) -> void:
	if not _loaded_chunks.has(cid):
		return
	var entry: Dictionary = _loaded_chunks[cid]
	var node := entry.get("node") as Node3D
	if is_instance_valid(node):
		node.queue_free()
	_loaded_chunks.erase(cid)


func _attach_lod0_colliders(root_node: Node) -> int:
	var count := 0
	for child in root_node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null and mi.name != &"Buildings_Markings":
				var layer := _collision_layer_for_node_name(mi.name)
				var body := StaticBody3D.new()
				body.name = "%s_Collision" % mi.name
				body.collision_layer = layer
				body.collision_mask = 0
				var shape := CollisionShape3D.new()
				shape.shape = mi.mesh.create_trimesh_shape()
				body.add_child(shape)
				mi.add_child(body)
				count += 1
		count += _attach_lod0_colliders(child)
	return count


func _collision_layer_for_node_name(node_name: String) -> int:
	if node_name.begins_with("Buildings"):
		return GameState.LAYER_WORLD_BUILDINGS
	return GameState.LAYER_WORLD_TERRAIN


func _verify_t020() -> void:
	# Load the same imported resources in the editor and exported PCK. Never rely
	# on assertions (stripped in release) or raw GLB files on the host filesystem.
	var samples := {"chunk_0_0": "Central", "chunk_1_0": "Admiralty", "chunk_3_0": "Wan Chai"}
	var total := 0
	for cid in samples:
		var entry: Dictionary = _chunks_by_id.get(cid, {})
		var path := str(entry.get("lods", {}).get("0", ""))
		if chunk_size_m != 500.0 or entry.get("district") != samples[cid] or not ResourceLoader.exists(path, "PackedScene"):
			push_error("T020: invalid district or missing LOD0: " + str(cid))
			get_tree().quit(1)
			return
		var packed := load(path) as PackedScene
		var root := packed.instantiate() if packed != null else null
		var triangles := _check_city_meshes(root) if root != null else 0
		if root != null:
			root.free()
		if triangles == 0:
			push_error("T020: invalid building geometry in " + path)
			get_tree().quit(1)
			return
		total += triangles
	print("T020_REAL_HK_RELEASE_OK districts=3 lod0=3 building_triangles=", total)
	get_tree().quit(0)


func _check_city_meshes(root: Node) -> int:
	var triangles := 0
	var soffits := 0
	var terraces := {}
	var batches := {}
	for node in root.find_children("Buildings_*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			return 0
		batches[str(mi.name)] = true
		for surface in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(surface) == null:
				return 0
			var arrays := mi.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_NORMAL] == null or arrays[Mesh.ARRAY_TEX_UV] == null or arrays[Mesh.ARRAY_INDEX] == null:
				return 0
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if vertices.is_empty() or vertices.size() != normals.size() or vertices.size() != uv.size():
				return 0
			if indices.is_empty() or indices.size() % 3 != 0:
				return 0
			for index in indices:
				if index < 0 or index >= vertices.size():
					return 0
			for i in vertices.size():
				if not vertices[i].is_finite() or not normals[i].is_finite() or not uv[i].is_finite():
					return 0
				if mi.name == &"Buildings_Arcade" and normals[i].y < -0.95:
					soffits += 1
				if mi.name == &"Buildings_GlassTower" and normals[i].y > 0.95:
					terraces[roundi(vertices[i].y)] = true
			triangles += int(indices.size() / 3.0)
	if soffits < 3 or terraces.size() < 3 or not batches.has_all(["Buildings_Podium", "Buildings_Plant", "Buildings_Markings"]):
		return 0
	return triangles
