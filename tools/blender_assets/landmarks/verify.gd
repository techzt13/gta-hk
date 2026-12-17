extends SceneTree
## Headless Godot 4.8 verification for T005 hero landmarks, neon signs, and manifest.


func _collect_materials(node: Node, out_names: Dictionary) -> int:
	var mesh_count := 0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			mesh_count += 1
			for idx in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(idx)
				if mat != null and not mat.resource_name.is_empty():
					out_names[mat.resource_name] = true
	for child in node.get_children():
		mesh_count += _collect_materials(child, out_names)
	return mesh_count


func _collect_bounds(node: Node, xf: Transform3D, bounds: Array) -> void:
	if node is Node3D:
		xf = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb := mi.mesh.get_aabb()
			for corner_idx in range(8):
				var world_pt := xf * aabb.get_endpoint(corner_idx)
				bounds[0] = bounds[0].min(world_pt)
				bounds[1] = bounds[1].max(world_pt)
	for child in node.get_children():
		_collect_bounds(child, xf, bounds)


func _verify_glb(glb_path: String, expected_emissive: Array) -> void:
	assert(ResourceLoader.exists(glb_path, "PackedScene"), "Missing imported GLB: " + glb_path)
	var scene := load(glb_path) as PackedScene
	assert(scene != null, "Failed loading PackedScene: " + glb_path)
	var inst := scene.instantiate() as Node3D
	assert(inst != null, "Failed instantiating: " + glb_path)

	var mat_names := {}
	var mesh_count := _collect_materials(inst, mat_names)
	assert(mesh_count >= 1, "No meshes found in " + glb_path)
	for req_mat in expected_emissive:
		assert(mat_names.has(req_mat), "Missing emissive material %s in %s (got %s)" % [req_mat, glb_path, mat_names.keys()])

	var bounds := [Vector3(INF, INF, INF), Vector3(-INF, -INF, -INF)]
	_collect_bounds(inst, Transform3D.IDENTITY, bounds)
	var size: Vector3 = bounds[1] - bounds[0]
	assert(absf(bounds[0].y) < 0.25, "Expected ground pivot near Y=0 in %s, got min_y=%f" % [glb_path, bounds[0].y])
	assert(size.length() > 1.0, "Degenerate bounds in " + glb_path)
	inst.free()


func _init() -> void:
	var manifest_path := "res://assets/landmarks/landmarks_manifest.json"
	assert(FileAccess.file_exists(manifest_path), "Missing landmarks_manifest.json")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	assert(typeof(parsed) == TYPE_DICTIONARY, "Invalid landmarks_manifest.json")
	var data: Dictionary = parsed

	var landmarks: Array = data.get("landmarks", [])
	assert(landmarks.size() == 6, "Expected 6 hero landmarks, got %d" % landmarks.size())
	for lm in landmarks:
		_verify_glb(str(lm["glb_path"]), ["Mat_NightWindows", "Mat_NeonAccent"])

	var neon_glbs := {}
	for nc in data.get("neon_sign_clusters", []):
		neon_glbs[str(nc["glb_path"])] = true
	assert(neon_glbs.size() == 3, "Expected 3 neon sign GLBs referenced in manifest")
	for np in neon_glbs.keys():
		_verify_glb(str(np), ["Mat_NeonAccent"])

	print("T005_LANDMARKS_VERIFY_OK landmarks=%d neon_types=%d" % [landmarks.size(), neon_glbs.size()])
	quit(0)
