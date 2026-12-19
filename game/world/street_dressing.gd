extends Node3D
class_name StreetDressing
## High-density MultiMeshInstance3D hillside forest, HK street props, Cantonese neon corridors, and pooled OmniLight3D lights.

const TRAFFIC_GRAPH_PATH := "res://world/traffic_graph.json"
const PROP_DIR := "res://assets/props/"
const ROAD_HASH_CELL := 12.0
const LIGHT_POOL_SIZE := 10

const PROP_PATHS := [
	"res://assets/props/prop_banyan_palm.glb",
	"res://assets/props/prop_canopy_cluster.glb",
	"res://assets/props/prop_hk_streetlamp.glb",
	"res://assets/props/prop_traffic_light.glb",
	"res://assets/props/prop_guardrail.glb",
	"res://assets/props/prop_bus_shelter.glb",
	"res://assets/props/prop_bamboo_scaffolding.glb",
]

const NEON_SPECS := [
	{"tex": "res://assets/props/neon_hk_magenta_vert.png", "size": Vector3(1.85, 3.7, 0.18), "color": Color(1.0, 0.25, 0.82)},
	{"tex": "res://assets/props/neon_hk_cyan_vert.png", "size": Vector3(1.85, 3.7, 0.18), "color": Color(0.18, 0.92, 1.0)},
	{"tex": "res://assets/props/neon_hk_crimson_vert.png", "size": Vector3(1.85, 3.7, 0.18), "color": Color(1.0, 0.28, 0.24)},
	{"tex": "res://assets/props/neon_hk_gold_horiz.png", "size": Vector3(3.9, 1.85, 0.18), "color": Color(1.0, 0.76, 0.20)},
	{"tex": "res://assets/props/neon_hk_jade_horiz.png", "size": Vector3(3.9, 1.85, 0.18), "color": Color(0.22, 0.96, 0.62)},
	{"tex": "res://assets/props/neon_hk_cyber_horiz.png", "size": Vector3(3.9, 1.85, 0.18), "color": Color(0.32, 0.78, 1.0)},
]

var tree_count: int = 0
var streetlamp_count: int = 0
var guardrail_count: int = 0
var palm_count: int = 0
var traffic_light_count: int = 0
var bus_shelter_count: int = 0
var scaffolding_count: int = 0
var neon_count: int = 0

# Mount basis X points out of the wall. The landmark spawner consumes its
# closest sockets first; each remaining socket gets at most one shop sign.
var sockets: Array[Transform3D] = []
var _ground: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _road_hash: Dictionary = {}
var _light_anchors: Array[Dictionary] = []  # {"pos": Vector3, "color": Color, "energy": float}
var _light_pool: Array[OmniLight3D] = []
var _neon_materials: Array[StandardMaterial3D] = []
var _lamp_glow_mat: StandardMaterial3D = null
var _pool_target_energy: float = 0.0
var _pool_timer: float = 0.0
var _verify_t015: bool = false
var _verify_t017: bool = false
var _verify_frames: int = 0
var _verify_done: bool = false


func _ready() -> void:
	_rng.seed = 8521997
	var args := OS.get_cmdline_user_args()
	_verify_t015 = args.has("--verify-t015")
	_verify_t017 = args.has("--verify-t017")

	_load_supports()
	_create_light_pool()
	_populate_city_and_hills()
	_ground.clear()

	if EventBus != null:
		EventBus.time_of_day_changed.connect(_on_time_of_day_changed)
	_on_time_of_day_changed(GameState.time_of_day_hour, GameState.time_phase)
	_update_light_pool()


func _process(delta: float) -> void:
	_pool_timer += delta
	if _pool_timer >= 0.25:
		_pool_timer = 0.0
		_update_light_pool()

	if (_verify_t015 or _verify_t017) and not _verify_done:
		_verify_frames += 1
		if _verify_frames >= 3:
			_verify_done = true
			if _verify_t017:
				_run_t017_verification()
			else:
				_run_t015_verification()


func _create_light_pool() -> void:
	var pool_root := Node3D.new()
	pool_root.name = "DynamicLightPool"
	add_child(pool_root)
	for i in range(LIGHT_POOL_SIZE):
		var omni := OmniLight3D.new()
		omni.name = "StreetPoolLight_%02d" % (i + 1)
		omni.omni_range = 19.5
		omni.omni_attenuation = 1.4
		omni.shadow_enabled = false
		omni.light_energy = 0.0
		omni.visible = false
		pool_root.add_child(omni)
		_light_pool.append(omni)


func _populate_city_and_hills() -> void:
	if not FileAccess.file_exists(TRAFFIC_GRAPH_PATH):
		push_warning("StreetDressing: missing %s" % TRAFFIC_GRAPH_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TRAFFIC_GRAPH_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	var edges: Array = data.get("edges", [])
	var nodes: Array = data.get("nodes", [])

	# Build 2D spatial hash of all road points for fast tree clearance checks
	var hill_edges: Array[Dictionary] = []
	var urban_edges: Array[Dictionary] = []
	var node_degree := {}

	var edge_counter := 0
	for e in edges:
		edge_counter += 1
		var raw_wpts: Array = e.get("waypoints", [])
		if raw_wpts.size() < 2:
			continue
		var p0 := Vector3(float(raw_wpts[0][0]), float(raw_wpts[0][1]), float(raw_wpts[0][2]))
		var p1 := Vector3(float(raw_wpts[raw_wpts.size() - 1][0]), float(raw_wpts[raw_wpts.size() - 1][1]), float(raw_wpts[raw_wpts.size() - 1][2]))

		for w in raw_wpts:
			_add_road_point_to_hash(Vector3(float(w[0]), float(w[1]), float(w[2])), edge_counter)
		var seg_len := Vector2(p1.x - p0.x, p1.z - p0.z).length()
		var steps := maxi(1, int(floor(seg_len / 6.0)))
		for s in range(1, steps):
			_add_road_point_to_hash(p0.lerp(p1, float(s) / float(steps)), edge_counter)

		if seg_len < 6.0:
			continue
		var mid := (p0 + p1) * 0.5
		var rclass := str(e.get("road_class", ""))
		var lanes := int(e.get("lanes", 2))

		if mid.y >= 24.0 and mid.z > -280.0:
			hill_edges.append({"p0": p0, "p1": p1, "len": seg_len})

		if (
			rclass in ["primary", "secondary", "tertiary", "residential"]
			and mid.x >= -650.0 and mid.x <= 3250.0
			and mid.z >= -480.0 and mid.z <= 650.0
			and mid.y >= 1.2 and mid.y < 36.0
		):
			urban_edges.append({"p0": p0, "p1": p1, "len": seg_len, "rclass": rclass, "lanes": lanes, "eid": edge_counter})
			var fid := int(e.get("from", -1))
			var tid := int(e.get("to", -1))
			node_degree[fid] = int(node_degree.get(fid, 0)) + 1
			node_degree[tid] = int(node_degree.get(tid, 0)) + 1

	# 1. Hillside Victoria Peak & Mid-Levels forest canopy (>= 1,500 trees)
	var canopy_xforms: Array[Transform3D] = []
	var hill_banyan_xforms: Array[Transform3D] = []
	for he in hill_edges:
		var a: Vector3 = he["p0"]
		var b: Vector3 = he["p1"]
		var dir_xz := Vector3(b.x - a.x, 0.0, b.z - a.z)
		if dir_xz.length_squared() < 1.0:
			continue
		var fwd := dir_xz.normalized()
		var right := Vector3(-fwd.z, 0.0, fwd.x)

		for attempt in 4:
			var side := -1.0 if attempt % 2 == 0 else 1.0
			var t := _rng.randf_range(0.15, 0.85)
			var base_pt := a.lerp(b, t)
			var lat := _rng.randf_range(12.5, 48.0)
			var pos: Vector3 = base_pt + right * (side * lat)
			pos.y = _terrain_height(pos)
			if pos.z <= -280.0 or pos.y < 22.0:
				continue
			if not _is_clear_of_roads(pos.x, pos.z, 10.5):
				continue
			# Embed slightly (-1.2 m) into hillside slope so trunks sit cleanly on terrain
			pos.y -= 1.2
			var yaw := _rng.randf_range(0.0, TAU)
			var sc := _rng.randf_range(0.95, 1.65)
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * _rng.randf_range(0.9, 1.25), sc)), pos)
			if canopy_xforms.size() < 1050 and _rng.randf() < 0.62:
				canopy_xforms.append(xf)
			else:
				hill_banyan_xforms.append(xf)
			if canopy_xforms.size() + hill_banyan_xforms.size() >= 1850:
				break
		if canopy_xforms.size() + hill_banyan_xforms.size() >= 1850:
			break

	# 2. Urban street props & overhanging Cantonese neon corridors
	var lamp_xforms: Array[Transform3D] = []
	var guardrail_xforms: Array[Transform3D] = []
	var street_palm_xforms: Array[Transform3D] = []
	var shelter_xforms: Array[Transform3D] = []
	var scaffold_xforms: Array[Transform3D] = []

	var edge_idx := 0
	for ue in urban_edges:
		edge_idx += 1
		var a: Vector3 = ue["p0"]
		var b: Vector3 = ue["p1"]
		var elen: float = float(ue["len"])
		var rclass: String = str(ue["rclass"])
		var lanes: int = int(ue["lanes"])
		var eid: int = int(ue["eid"])
		var fwd := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var right := Vector3(-fwd.z, 0.0, fwd.x)
		var curb_dist := clampf(float(lanes) * 1.85 + 1.55, 4.0, 7.8)

		var num_lamps := clampi(int(floor(elen / 20.0)), 1, 5)
		for li in range(num_lamps):
			var t := (float(li) + 0.5) / float(num_lamps)
			var road_pt := a.lerp(b, t)
			var side := 1.0 if ((edge_idx + li) % 2 == 0) else -1.0
			var curb_pos := road_pt + right * (side * curb_dist)
			if _is_clear_of_other_roads(curb_pos.x, curb_pos.z, eid, 4.0):
				var to_road := -right * side
				var lamp_basis := Basis.looking_at(to_road, Vector3.UP)
				lamp_xforms.append(Transform3D(lamp_basis, curb_pos))
				_light_anchors.append({
					"pos": curb_pos + to_road * 1.7 + Vector3(0.0, 6.7, 0.0),
					"color": Color(1.0, 0.78, 0.42),
					"energy": 1.0,
				})

			# Pedestrian kerb guardrails along opposite or same curb
			if guardrail_xforms.size() < 320 and (li % 2 == 0 or rclass in ["primary", "secondary"]):
				var g_side := -side
				var g_pos := road_pt + right * (g_side * (curb_dist - 0.50))
				if _is_clear_of_other_roads(g_pos.x, g_pos.z, eid, 3.6):
					var g_basis := Basis.looking_at(right * g_side, Vector3.UP)
					guardrail_xforms.append(Transform3D(g_basis, g_pos))

		# Street palms along wider avenues & waterfront
		if street_palm_xforms.size() < 120 and (rclass in ["primary", "secondary"] or a.y < 10.0) and edge_idx % 3 == 0:
			var p_side := 1.0 if (edge_idx % 2 == 0) else -1.0
			var p_pos := a.lerp(b, 0.32) + right * (p_side * (curb_dist + 0.9))
			if _is_clear_of_other_roads(p_pos.x, p_pos.z, eid, 4.2) and _clear_of_signs(p_pos):
				var p_sc := _rng.randf_range(0.85, 1.15)
				street_palm_xforms.append(Transform3D(Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * p_sc), p_pos))

		# Bus shelters
		if shelter_xforms.size() < 42 and rclass in ["primary", "secondary"] and elen > 24.0 and edge_idx % 7 == 0:
			var s_side := 1.0 if (edge_idx % 2 == 0) else -1.0
			var s_pos := a.lerp(b, 0.6) + right * (s_side * (curb_dist + 1.1))
			if _is_clear_of_other_roads(s_pos.x, s_pos.z, eid, 4.5):
				var s_basis := Basis.looking_at(-right * s_side, Vector3.UP)
				shelter_xforms.append(Transform3D(s_basis, s_pos))

		# Bamboo scaffolding frames against adjacent facades
		if scaffold_xforms.size() < 32 and rclass in ["secondary", "tertiary"] and edge_idx % 11 == 0:
			var sc_side := -1.0 if (edge_idx % 2 == 0) else 1.0
			var sc_pos := a.lerp(b, 0.5) + right * (sc_side * (curb_dist + 3.4))
			var sc_basis := Basis.looking_at(-right * sc_side, Vector3.UP)
			scaffold_xforms.append(Transform3D(sc_basis, sc_pos))

	# Traffic lights at major urban intersections
	var traffic_xforms: Array[Transform3D] = []
	for nd in nodes:
		var nid := int(nd.get("id", -1))
		if int(node_degree.get(nid, 0)) < 3:
			continue
		var np: Array = nd.get("pos", [0.0, 0.0, 0.0])
		var pos := Vector3(float(np[0]), float(np[1]), float(np[2]))
		if pos.x < -600.0 or pos.x > 3200.0 or pos.z < -450.0 or pos.z > 600.0 or pos.y < 1.2 or pos.y > 35.0:
			continue
		var offset := Vector3(5.2, 0.0, 5.2) if (traffic_xforms.size() % 2 == 0) else Vector3(-5.2, 0.0, -5.2)
		var yaw := float(traffic_xforms.size() % 4) * (PI * 0.5)
		traffic_xforms.append(Transform3D(Basis(Vector3.UP, yaw), pos + offset))
		if traffic_xforms.size() >= 65:
			break

	# Build all MultiMeshInstance3D batches
	var mesh_canopy := _extract_mesh_from_glb("res://assets/props/prop_canopy_cluster.glb")
	var mesh_banyan := _extract_mesh_from_glb("res://assets/props/prop_banyan_palm.glb")
	var mesh_lamp := _extract_mesh_from_glb("res://assets/props/prop_hk_streetlamp.glb")
	var mesh_traffic := _extract_mesh_from_glb("res://assets/props/prop_traffic_light.glb")
	var mesh_rail := _extract_mesh_from_glb("res://assets/props/prop_guardrail.glb")
	var mesh_shelter := _extract_mesh_from_glb("res://assets/props/prop_bus_shelter.glb")
	var mesh_scaffold := _extract_mesh_from_glb("res://assets/props/prop_bamboo_scaffolding.glb")

	if mesh_lamp != null:
		_prepare_lamp_glow_material(mesh_lamp)

	if mesh_canopy != null:
		_build_multimesh("HillsideCanopyMM", mesh_canopy, canopy_xforms, false)
	if mesh_banyan != null:
		_build_multimesh("HillsideBanyanMM", mesh_banyan, hill_banyan_xforms, false)
		_build_multimesh("StreetPalmsMM", mesh_banyan, street_palm_xforms, false)
	if mesh_lamp != null:
		_build_multimesh("StreetlampsMM", mesh_lamp, lamp_xforms, false)
	if mesh_rail != null:
		_build_multimesh("GuardrailsMM", mesh_rail, guardrail_xforms, false)
	if mesh_traffic != null:
		_build_multimesh("TrafficLightsMM", mesh_traffic, traffic_xforms, false)
	if mesh_shelter != null:
		_build_multimesh("BusSheltersMM", mesh_shelter, shelter_xforms, false)
	if mesh_scaffold != null:
		_build_multimesh("BambooScaffoldingMM", mesh_scaffold, scaffold_xforms, false)

	tree_count = canopy_xforms.size() + hill_banyan_xforms.size()
	palm_count = street_palm_xforms.size()
	streetlamp_count = lamp_xforms.size()
	guardrail_count = guardrail_xforms.size()
	traffic_light_count = traffic_xforms.size()
	bus_shelter_count = shelter_xforms.size()
	scaffolding_count = scaffold_xforms.size()


func _load_supports() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://world/street_supports.json"))
	if not data is Dictionary:
		return
	for row in data.mounts:
		var x := Vector3(row[3], 0, row[4]).normalized()
		sockets.append(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), Vector3(row[0], row[1], row[2])))
	for key in data.ground:
		_ground[key] = Marshalls.base64_to_raw(data.ground[key])


func _clear_of_signs(pos: Vector3) -> bool:
	# Keep canopies out of both approaches to the projecting sign faces.
	for mount in sockets:
		var local := mount.basis.transposed() * (pos - mount.origin)
		if absf(local.z) < 10.0 and local.x > -1.0 and local.x < 8.0:
			return false
	return true


func _terrain_height(pos: Vector3) -> float:
	var tile := Vector2i(floori(pos.x / 500.0), floori(pos.z / 500.0))
	var key := "%d,%d" % [tile.x, tile.y]
	if not _ground.has(key):
		return -INF
	var bytes: PackedByteArray = _ground[key]
	var uv := (Vector2(pos.x, pos.z) / 500.0 - Vector2(tile)) * 64.0
	var cell := Vector2i(uv).min(Vector2i(63, 63))
	var offset := 2 * (cell.x + 65 * cell.y)
	var f := uv - Vector2(cell)
	# Barycentric weights for the exported p00-p11 diagonal, in decimetres.
	return 0.1 * (bytes.decode_s16(offset) * (1.0 - maxf(f.x, f.y))
		+ bytes.decode_s16(offset + 132) * minf(f.x, f.y)
		+ bytes.decode_s16(offset + 2) * maxf(0.0, f.x - f.y)
		+ bytes.decode_s16(offset + 130) * maxf(0.0, f.y - f.x))


func _sign_mesh(size: Vector3, face: Material, steel: Material) -> ArrayMesh:
	# A BoxMesh uses a 3x2 atlas. Give each outward-facing quad a full UV
	# rectangle instead, rotating (not mirroring) the second one by 180°.
	var mesh := ArrayMesh.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size.x, size.y)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var pose := Transform3D(Basis(Vector3.UP, PI if side < 0 else 0.0), Vector3(0, 0, side * (size.z * 0.5 + 0.005)))
		surface.append_from(quad, 0, pose)
	surface.set_material(face)
	surface.commit(mesh)
	var box := BoxMesh.new()
	box.size = size
	surface.clear()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.append_from(box, 0, Transform3D.IDENTITY)
	box.size = Vector3(0.48, 0.12, 0.12)
	for side: float in [-1.0, 1.0]:
		var arm := Vector3(-size.x * 0.5 - 0.19, side * size.y * 0.33, 0.0)
		surface.append_from(box, 0, Transform3D(Basis.IDENTITY, arm))
	surface.set_material(steel)
	surface.commit(mesh)
	return mesh


func populate_signs() -> void:
	var neon_xforms: Array[Array] = [[], [], [], [], [], []]
	for i in sockets.size():
		var mount := sockets[i]
		if mount == Transform3D.IDENTITY:
			continue
		var bucket := (i + 3) % NEON_SPECS.size()
		var size: Vector3 = NEON_SPECS[bucket].size
		var pose := mount.translated_local(Vector3(size.x * 0.5 + 0.38, 0.0, 0.0))
		neon_xforms[bucket].append(pose)
		if i % 2 == 0:
			_light_anchors.append({"pos": pose.origin + Vector3.DOWN, "color": NEON_SPECS[bucket].color, "energy": 1.25})
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.115, 0.135, 0.16)
	steel.metallic = 0.55
	steel.roughness = 0.48
	# Build 6 neon sign MultiMesh batches with high-contrast Cantonese emissive textures
	for bi in range(NEON_SPECS.size()):
		var spec: Dictionary = NEON_SPECS[bi]
		var batch: Array = neon_xforms[bi]
		if batch.is_empty():
			continue
		var tex := load(str(spec["tex"])) as Texture2D
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.roughness = 0.32
		mat.metallic = 0.30
		mat.emission_enabled = true
		mat.emission = spec["color"]
		mat.emission_texture = tex
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mat.emission_energy_multiplier = 1.25
		var sign_mesh := _sign_mesh(spec["size"], mat, steel)
		_neon_materials.append(mat)
		var typed_xforms: Array[Transform3D] = []
		for xf in batch:
			typed_xforms.append(xf)
		_build_multimesh("CantoneseNeonMM_%d" % bi, sign_mesh, typed_xforms, false)
		neon_count += typed_xforms.size()
	_on_time_of_day_changed(GameState.time_of_day_hour, GameState.time_phase)


func _add_road_point_to_hash(pt: Vector3, edge_id: int = -1) -> void:
	var key := Vector2i(int(floor(pt.x / ROAD_HASH_CELL)), int(floor(pt.z / ROAD_HASH_CELL)))
	if not _road_hash.has(key):
		_road_hash[key] = []
	_road_hash[key].append({"pt": Vector2(pt.x, pt.z), "edge": edge_id})


func _is_clear_of_roads(x: float, z: float, min_dist: float) -> bool:
	var cx := int(floor(x / ROAD_HASH_CELL))
	var cz := int(floor(z / ROAD_HASH_CELL))
	var min_sq := min_dist * min_dist
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for item in _road_hash.get(Vector2i(cx + dx, cz + dz), []):
				var r2: Vector2 = item["pt"]
				var ddx := r2.x - x
				var ddz := r2.y - z
				if ddx * ddx + ddz * ddz < min_sq:
					return false
	return true


func _is_clear_of_other_roads(x: float, z: float, own_edge_id: int, min_dist: float) -> bool:
	var cx := int(floor(x / ROAD_HASH_CELL))
	var cz := int(floor(z / ROAD_HASH_CELL))
	var min_sq := min_dist * min_dist
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for item in _road_hash.get(Vector2i(cx + dx, cz + dz), []):
				if int(item["edge"]) == own_edge_id:
					continue
				var r2: Vector2 = item["pt"]
				var ddx := r2.x - x
				var ddz := r2.y - z
				if ddx * ddx + ddz * ddz < min_sq:
					return false
	return true


func _extract_mesh_from_glb(res_path: String) -> Mesh:
	var root: Node3D = null
	if ResourceLoader.exists(res_path, "PackedScene"):
		var ps := load(res_path) as PackedScene
		if ps != null:
			root = ps.instantiate() as Node3D
	if root == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var gltf := GLTFDocument.new()
			var state := GLTFState.new()
			if gltf.append_from_file(abs_path, state) == OK:
				root = gltf.generate_scene(state) as Node3D
	if root == null:
		return null
	var mi := _find_first_mesh_instance(root)
	var out_mesh: Mesh = mi.mesh.duplicate() if (mi != null and mi.mesh != null) else null
	root.queue_free()
	return out_mesh


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_first_mesh_instance(child)
		if found != null:
			return found
	return null


func _prepare_lamp_glow_material(lamp_mesh: Mesh) -> void:
	for si in range(lamp_mesh.get_surface_count()):
		var mat := lamp_mesh.surface_get_material(si) as StandardMaterial3D
		if mat != null and mat.resource_name == "Mat_LampGlow":
			var dup := mat.duplicate() as StandardMaterial3D
			dup.emission_enabled = true
			dup.emission = Color(1.0, 0.80, 0.45)
			lamp_mesh.surface_set_material(si, dup)
			_lamp_glow_mat = dup
			break


func _build_multimesh(node_name: String, mesh: Mesh, transforms: Array[Transform3D], cast_shadows: bool) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	mmi.multimesh = mm
	add_child(mmi)
	return mmi


func _on_time_of_day_changed(_hour: float, phase_name: String) -> void:
	var neon_energy := 0.35
	var lamp_energy := 0.15
	_pool_target_energy = 0.0
	if phase_name == "sunset":
		neon_energy = 0.86
		lamp_energy = 2.6
		_pool_target_energy = 2.4
	elif phase_name == "night":
		neon_energy = 1.05
		lamp_energy = 4.2
		_pool_target_energy = 3.8

	for mat in _neon_materials:
		if is_instance_valid(mat):
			mat.emission_energy_multiplier = neon_energy
	if _lamp_glow_mat != null:
		_lamp_glow_mat.emission_energy_multiplier = lamp_energy
	_update_light_pool()


func _update_light_pool() -> void:
	if _light_pool.is_empty():
		return
	if _pool_target_energy <= 0.01 or _light_anchors.is_empty():
		for omni in _light_pool:
			omni.light_energy = 0.0
			omni.visible = false
		return

	var focus := _get_focus_position()
	# Partial selection of closest LIGHT_POOL_SIZE anchors
	var chosen_idx: Array[int] = []
	var chosen_d2: Array[float] = []
	for i in range(_light_anchors.size()):
		var p: Vector3 = _light_anchors[i]["pos"]
		var d2 := focus.distance_squared_to(p)
		if d2 > 22500.0:  # 150m cutoff
			continue
		if chosen_idx.size() < LIGHT_POOL_SIZE:
			chosen_idx.append(i)
			chosen_d2.append(d2)
		else:
			var worst_k := 0
			var worst_val := chosen_d2[0]
			for k in range(1, chosen_d2.size()):
				if chosen_d2[k] > worst_val:
					worst_val = chosen_d2[k]
					worst_k = k
			if d2 < worst_val:
				chosen_idx[worst_k] = i
				chosen_d2[worst_k] = d2

	for slot in range(_light_pool.size()):
		var omni := _light_pool[slot]
		if slot < chosen_idx.size():
			var anch: Dictionary = _light_anchors[chosen_idx[slot]]
			omni.global_position = anch["pos"]
			omni.light_color = anch["color"]
			omni.light_energy = _pool_target_energy * float(anch.get("energy", 1.0))
			omni.visible = true
		else:
			omni.light_energy = 0.0
			omni.visible = false


func _get_focus_position() -> Vector3:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		return GameState.current_vehicle.global_position
	if is_instance_valid(GameState.player_node):
		return GameState.player_node.global_position
	return Vector3(123.54, 15.0, -179.84)


func _run_t015_verification() -> void:
	for pp in PROP_PATHS:
		assert(FileAccess.file_exists(pp), "Missing prop GLB: " + pp)
	for ns in NEON_SPECS:
		var t := load(str(ns["tex"])) as Texture2D
		assert(t != null, "Missing neon texture: " + str(ns["tex"]))

	assert(tree_count >= 1500, "Expected >= 1500 hillside trees, got %d" % tree_count)
	assert(streetlamp_count >= 300, "Expected >= 300 streetlamps, got %d" % streetlamp_count)
	assert(guardrail_count >= 200, "Expected >= 200 guardrails, got %d" % guardrail_count)
	assert(palm_count >= 80, "Expected >= 80 street palms, got %d" % palm_count)
	assert(neon_count >= 120, "Expected >= 120 neon signs, got %d" % neon_count)
	assert(_light_pool.size() == LIGHT_POOL_SIZE, "Expected 10 pooled OmniLight3Ds")

	_on_time_of_day_changed(12.5, "day")
	assert(not _light_pool[0].visible and _light_pool[0].light_energy == 0.0, "Light pool should be off during day")
	_on_time_of_day_changed(0.0, "night")
	assert(_light_pool[0].visible and _light_pool[0].light_energy > 2.0, "Light pool should illuminate at night")

	print("T015_STREET_DRESSING_OK trees=%d streetlamps=%d guardrails=%d palms=%d neons=%d lights=%d" % [
		tree_count,
		streetlamp_count,
		guardrail_count,
		palm_count,
		neon_count,
		_light_pool.size(),
	])
	get_tree().quit(0)


func _run_t017_verification() -> void:
	var asphalt_sh := load("res://shaders/wet_asphalt.gdshader") as Shader
	var sidewalk_sh := load("res://shaders/hk_sidewalk.gdshader") as Shader
	assert(asphalt_sh != null and sidewalk_sh != null, "Missing road/sidewalk shader")
	assert(sidewalk_sh.code.contains("v_world_pos.xz * 0.45"), "Sidewalk shader should use world-space XZ UVs")
	assert(asphalt_sh.code.contains("is_deck"), "Asphalt shader should mask road markings to deck normal")

	# Verify regenerated 65x65 LOD0 terrain vertex count (via PackedScene in exported .pck or GLTFDocument in editor/CLI)
	var chunk_path := "res://world/chunks/chunk_0_-1_lod0.glb"
	var chunk_scene: Node3D = null
	if ResourceLoader.exists(chunk_path, "PackedScene"):
		var packed := load(chunk_path) as PackedScene
		if packed != null:
			chunk_scene = packed.instantiate() as Node3D
	if chunk_scene == null:
		var abs_chunk := ProjectSettings.globalize_path(chunk_path)
		if FileAccess.file_exists(abs_chunk):
			var gltf := GLTFDocument.new()
			var state := GLTFState.new()
			if gltf.append_from_file(abs_chunk, state) == OK:
				chunk_scene = gltf.generate_scene(state) as Node3D
	assert(chunk_scene != null, "Failed to load regenerated Central LOD0 chunk")
	var terrain_mi := chunk_scene.find_child("Terrain", true, false) as MeshInstance3D if chunk_scene != null else null
	assert(terrain_mi != null and terrain_mi.mesh != null, "Missing Terrain mesh in Central LOD0")
	var terrain_verts := 0
	if terrain_mi != null and terrain_mi.mesh != null:
		var arrays := terrain_mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		terrain_verts = verts.size()
	if chunk_scene != null:
		chunk_scene.queue_free()
	assert(terrain_verts >= 4225, "Expected >= 65x65 (4225) LOD0 terrain vertices, got %d" % terrain_verts)

	# Verify Heist & Safehouse beacons use TorusMesh ground rings & hide slim beams within 25m
	var hm := get_tree().get_first_node_in_group("heist_manager")
	var sm := get_tree().get_first_node_in_group("safehouse_manager")
	assert(hm != null and sm != null, "Missing HeistManager or SafehouseManager")
	for mgr in [hm, sm]:
		for entry in mgr._beacon_beams:
			var beam := entry["beam"] as MeshInstance3D
			var bm := beam.mesh as CylinderMesh
			assert(bm != null and bm.top_radius <= 0.2, "Beacon beam must be slim (<=0.2m radius)")
			var root_n := entry["root"] as Node3D
			assert(root_n.get_node_or_null("GroundRing") is MeshInstance3D, "Missing GroundRing TorusMesh")
			var ring_mi := root_n.get_node("GroundRing") as MeshInstance3D
			assert(ring_mi.mesh is TorusMesh, "Expected TorusMesh on GroundRing")

	# Verify neon materials are tinted and capped <= 1.4
	_on_time_of_day_changed(0.0, "night")
	for nmat in _neon_materials:
		assert(nmat.emission != Color.WHITE, "Neon emission must be color-tinted, not white")
		assert(nmat.emission_energy_multiplier <= 1.4, "Neon emission too high: %.2f" % nmat.emission_energy_multiplier)

	assert(tree_count >= 1500 and streetlamp_count >= 300 and guardrail_count >= 200 and neon_count >= 120,
		"StreetDressing counts dropped below thresholds")

	print("T017_ROAD_VISUAL_FIX_OK terrain_verts=%d beacons_ring=1 neon_energy=%.2f streetlamps=%d" % [
		terrain_verts,
		_neon_materials[0].emission_energy_multiplier if not _neon_materials.is_empty() else 0.0,
		streetlamp_count,
	])
	get_tree().quit(0)
