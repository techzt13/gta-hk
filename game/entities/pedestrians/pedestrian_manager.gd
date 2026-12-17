extends Node3D
class_name PedestrianManager
## Pools sidewalk Hong Kong pedestrians along urban streets that stroll and flee from fast cars or police heat.

const CELL_SIZE := 500.0
const OUTFIT_COLORS := [
	Color(0.18, 0.24, 0.36),
	Color(0.72, 0.22, 0.26),
	Color(0.82, 0.78, 0.70),
	Color(0.22, 0.44, 0.36),
	Color(0.26, 0.26, 0.30),
	Color(0.86, 0.58, 0.22),
]

@export var traffic_graph_path: String = "res://world/traffic_graph.json"
@export var target_pedestrian_count: int = 28
@export var spawn_min_radius_m: float = 18.0
@export var spawn_max_radius_m: float = 135.0
@export var recycle_radius_m: float = 165.0
@export var sidewalk_offset_m: float = 4.8

var active_pedestrian_count: int = 0
var fleeing_count: int = 0

var _sidewalk_edges: Array[Dictionary] = []
var _cell_edges: Dictionary = {}
var _pool: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("pedestrian_manager")
	_load_sidewalks()
	_init_pool()


func _exit_tree() -> void:
	_pool.clear()


func _load_sidewalks() -> void:
	_sidewalk_edges.clear()
	_cell_edges.clear()
	if not FileAccess.file_exists(traffic_graph_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(traffic_graph_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed

	for e in data.get("edges", []):
		var rclass := str(e.get("road_class", ""))
		if rclass not in ["primary", "secondary", "tertiary", "residential"]:
			continue
		var raw_wpts: Array = e.get("waypoints", [])
		if raw_wpts.size() < 2:
			continue
		var p0 := Vector3(float(raw_wpts[0][0]), float(raw_wpts[0][1]), float(raw_wpts[0][2]))
		var p1 := Vector3(float(raw_wpts[raw_wpts.size() - 1][0]), float(raw_wpts[raw_wpts.size() - 1][1]), float(raw_wpts[raw_wpts.size() - 1][2]))
		if p0.distance_to(p1) < 6.0:
			continue
		var idx := _sidewalk_edges.size()
		_sidewalk_edges.append({"p0": p0, "p1": p1})
		var mid := (p0 + p1) * 0.5
		var cell := Vector2i(int(floor(mid.x / CELL_SIZE)), int(floor(mid.z / CELL_SIZE)))
		if not _cell_edges.has(cell):
			_cell_edges[cell] = []
		_cell_edges[cell].append(idx)


func _init_pool() -> void:
	if _sidewalk_edges.is_empty():
		return
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.86, 0.72, 0.60)
	skin_mat.roughness = 0.6

	var outfit_mats: Array[StandardMaterial3D] = []
	for col in OUTFIT_COLORS:
		var om := StandardMaterial3D.new()
		om.albedo_color = col
		om.roughness = 0.72
		outfit_mats.append(om)

	for i in range(target_pedestrian_count):
		var npc := Node3D.new()
		npc.name = "Pedestrian_%02d" % (i + 1)
		npc.visible = false

		var visuals := Node3D.new()
		visuals.name = "Visuals"
		npc.add_child(visuals)

		var torso := MeshInstance3D.new()
		var tm := CapsuleMesh.new()
		tm.radius = 0.22
		tm.height = 1.15
		tm.material = outfit_mats[i % outfit_mats.size()]
		torso.mesh = tm
		torso.position = Vector3(0.0, 0.68, 0.0)
		visuals.add_child(torso)

		var head := MeshInstance3D.new()
		var hm := SphereMesh.new()
		hm.radius = 0.16
		hm.height = 0.32
		hm.material = skin_mat
		head.mesh = hm
		head.position = Vector3(0.0, 1.48, 0.0)
		visuals.add_child(head)

		var body := StaticBody3D.new()
		body.collision_layer = GameState.LAYER_PEDESTRIANS
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.28
		cap.height = 1.65
		col.shape = cap
		col.position = Vector3(0.0, 0.85, 0.0)
		body.add_child(col)
		npc.add_child(body)

		add_child(npc)
		_pool.append({
			"node": npc,
			"visuals": visuals,
			"p0": Vector3.ZERO,
			"p1": Vector3.ZERO,
			"dir": 1.0,
			"t": 0.0,
			"walk_speed": 1.25 + float(i % 4) * 0.12,
			"bob_phase": float(i) * 0.7,
			"fleeing": false,
			"active": false,
		})


func _physics_process(delta: float) -> void:
	if _pool.is_empty() or _sidewalk_edges.is_empty():
		return

	var focus := _get_focus_position()
	var focus_cell := Vector2i(int(floor(focus.x / CELL_SIZE)), int(floor(focus.z / CELL_SIZE)))
	var threat := _find_panic_threat(focus)
	var global_panic := GameState.wanted_stars >= 1

	var active_cnt := 0
	var flee_cnt := 0
	var spawns_this_frame := 0

	for i in range(_pool.size()):
		var slot: Dictionary = _pool[i]
		var npc := slot["node"] as Node3D

		if bool(slot["active"]):
			if npc.global_position.distance_to(focus) > recycle_radius_m:
				slot["active"] = false
				npc.visible = false
				continue

		if not bool(slot["active"]):
			if spawns_this_frame < 4 and _try_spawn_slot(slot, focus, focus_cell, i):
				spawns_this_frame += 1
			else:
				continue

		active_cnt += 1
		var is_fleeing := global_panic or (threat.w > 0.5 and npc.global_position.distance_to(Vector3(threat.x, threat.y, threat.z)) < 16.0)
		slot["fleeing"] = is_fleeing
		if is_fleeing:
			flee_cnt += 1
			_step_flee(slot, delta, Vector3(threat.x, threat.y, threat.z) if threat.w > 0.5 else focus)
		else:
			_step_stroll(slot, delta)

	active_pedestrian_count = active_cnt
	fleeing_count = flee_cnt


func _try_spawn_slot(slot: Dictionary, focus: Vector3, focus_cell: Vector2i, seed_idx: int) -> bool:
	var candidates: Array[int] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for idx in _cell_edges.get(Vector2i(focus_cell.x + dx, focus_cell.y + dz), []):
				candidates.append(int(idx))
	if candidates.is_empty():
		return false

	for attempt in range(10):
		var pick := candidates[(seed_idx * 13 + attempt * 29 + Time.get_ticks_msec()) % candidates.size()]
		var ed: Dictionary = _sidewalk_edges[pick]
		var a: Vector3 = ed["p0"]
		var b: Vector3 = ed["p1"]
		var mid := (a + b) * 0.5
		var d := Vector2(mid.x - focus.x, mid.z - focus.z).length()
		if d < spawn_min_radius_m or d > spawn_max_radius_m:
			continue

		var fwd := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var side_sign := 1.0 if ((seed_idx + attempt) % 2 == 0) else -1.0
		var side_vec := Vector3.UP.cross(fwd).normalized() * (side_sign * sidewalk_offset_m)
		var sa := a + side_vec
		var sb := b + side_vec
		var t := fmod(float(seed_idx) * 0.17 + 0.1, 1.0)
		var pos := sa.lerp(sb, t)
		var gy := _raycast_ground(pos.x, pos.z, pos.y)
		if gy > -50.0:
			pos.y = gy + 0.04

		slot["p0"] = sa
		slot["p1"] = sb
		slot["dir"] = 1.0 if (seed_idx % 2 == 0) else -1.0
		slot["t"] = t
		slot["active"] = true
		var npc := slot["node"] as Node3D
		npc.global_position = pos
		npc.visible = true
		return true
	return false


func _step_stroll(slot: Dictionary, delta: float) -> void:
	var a: Vector3 = slot["p0"]
	var b: Vector3 = slot["p1"]
	var seg_len := maxf(1.0, Vector2(b.x - a.x, b.z - a.z).length())
	var dir: float = float(slot["dir"])
	var t := float(slot["t"]) + dir * (float(slot["walk_speed"]) * delta / seg_len)
	if t >= 1.0:
		t = 1.0
		dir = -1.0
	elif t <= 0.0:
		t = 0.0
		dir = 1.0
	slot["t"] = t
	slot["dir"] = dir

	var pos := a.lerp(b, t)
	var gy := _raycast_ground(pos.x, pos.z, pos.y)
	if gy > -50.0:
		pos.y = gy + 0.04

	var npc := slot["node"] as Node3D
	npc.global_position = pos
	var look_dir := (b - a) * dir
	look_dir.y = 0.0
	if look_dir.length() > 0.05:
		npc.look_at(pos + look_dir.normalized() * 3.0, Vector3.UP)

	var phase := float(slot["bob_phase"]) + delta * 6.5
	slot["bob_phase"] = phase
	(slot["visuals"] as Node3D).position.y = absf(sin(phase)) * 0.05


func _step_flee(slot: Dictionary, delta: float, threat_pos: Vector3) -> void:
	var npc := slot["node"] as Node3D
	var away := npc.global_position - threat_pos
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(1.0, 0.0, 0.0)
	away = away.normalized()
	var pos := npc.global_position + away * (4.2 * delta)
	var gy := _raycast_ground(pos.x, pos.z, pos.y)
	if gy > -50.0:
		pos.y = gy + 0.04
	npc.global_position = pos
	npc.look_at(pos + away * 3.0, Vector3.UP)

	var phase := float(slot["bob_phase"]) + delta * 14.0
	slot["bob_phase"] = phase
	(slot["visuals"] as Node3D).position.y = absf(sin(phase)) * 0.09


func _find_panic_threat(focus: Vector3) -> Vector4:
	# Returns Vector4(x, y, z, 1.0) if a fast vehicle is nearby, else w=0
	for vnode in get_tree().get_nodes_in_group("vehicles"):
		var rb := vnode as RigidBody3D
		if rb != null and rb.linear_velocity.length() > 10.0 and rb.global_position.distance_to(focus) < 160.0:
			var p := rb.global_position
			return Vector4(p.x, p.y, p.z, 1.0)
	if GameState.wanted_stars >= 1:
		return Vector4(focus.x, focus.y, focus.z, 1.0)
	return Vector4.ZERO


func _raycast_ground(x: float, z: float, hint_y: float) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return -999.0
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(x, hint_y + 12.0, z),
		Vector3(x, hint_y - 16.0, z),
		GameState.LAYER_WORLD_TERRAIN
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := space.intersect_ray(query)
	return float(hit["position"].y) if not hit.is_empty() else -999.0


func _get_focus_position() -> Vector3:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		return GameState.current_vehicle.global_position
	if is_instance_valid(GameState.player_node):
		return GameState.player_node.global_position
	return Vector3.ZERO
