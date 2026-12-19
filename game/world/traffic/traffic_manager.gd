extends Node3D
class_name TrafficManager
## Pools civilian Hong Kong vehicles along real OSM traffic_graph.json lanes with obstacle braking,
## siren yielding, and seamless F-key promotion into player-drivable DriftVehicleController.

const VEHICLE_BASE_SCENE := preload("res://entities/vehicles/vehicle_base.tscn")
const PRESET_MODELS := [
	{"preset": "taxi", "path": "res://assets/vehicles/HK_Urban_Taxi.glb", "weight": 0.55},
	{"preset": "minibus", "path": "res://assets/vehicles/Green_Minibus.glb", "weight": 0.25},
	{"preset": "tuner", "path": "res://assets/vehicles/JDM_Street_Tuner.glb", "weight": 0.20},
]
const CELL_SIZE := 500.0

@export var traffic_graph_path: String = "res://world/traffic_graph.json"
@export var target_vehicle_count: int = 30
@export var spawn_min_radius_m: float = 42.0
@export var spawn_max_radius_m: float = 285.0
@export var recycle_radius_m: float = 340.0
@export var lane_offset_m: float = 1.6

var active_vehicle_count: int = 0
var total_distance_traveled: float = 0.0

var _edges: Array[Dictionary] = []
var _node_outgoing: Dictionary = {}  # node_id -> Array[Dictionary {edge_idx, reverse}]
var _cell_edges: Dictionary = {}     # Vector2i -> Array[int]
var _model_scenes: Dictionary = {}   # preset -> PackedScene
var _pool: Array[Dictionary] = []    # {node, preset, wheels, edge_idx, reverse, wp_idx, t, speed, active, spin}
var _promoted_vehicles: Array[DriftVehicleController] = []


func _ready() -> void:
	add_to_group("traffic_manager")
	_preload_models()
	_load_traffic_graph()
	_init_pool()


func _exit_tree() -> void:
	_pool.clear()
	_promoted_vehicles.clear()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact_vehicle") and not GameState.is_in_vehicle:
		var player := GameState.player_node as PlayerController
		if player == null:
			return
		# Only intercept F if no existing DriftVehicleController is already within player's hijack range
		if player.find_nearest_vehicle() != null:
			return
		if hijack_nearest_traffic(player, 7.5) != null:
			get_viewport().set_input_as_handled()


func hijack_nearest_traffic(player_node: PlayerController, max_dist_m: float = 7.5) -> DriftVehicleController:
	if player_node == null:
		return null
	var best_idx := -1
	var best_dist := max_dist_m
	for i in range(_pool.size()):
		var slot: Dictionary = _pool[i]
		if not bool(slot["active"]):
			continue
		var car := slot["node"] as Node3D
		var d := car.global_position.distance_to(player_node.global_position)
		if d < best_dist:
			best_dist = d
			best_idx = i
	if best_idx < 0:
		return null

	var chosen: Dictionary = _pool[best_idx]
	var ai_node := chosen["node"] as Node3D
	var spawn_xf := ai_node.global_transform
	var preset := str(chosen["preset"])

	# Recycle AI slot out of the way
	_recycle(chosen)
	ai_node.global_position = Vector3(0.0, -500.0, 0.0)

	var drivable := VEHICLE_BASE_SCENE.instantiate() as DriftVehicleController
	drivable.vehicle_preset = preset
	drivable.name = "Hijacked_%s_%d" % [preset, _promoted_vehicles.size() + 1]
	var target_parent := get_tree().current_scene.get_node_or_null("EntitiesRoot/Vehicles")
	if target_parent == null:
		target_parent = get_parent()
	target_parent.add_child(drivable)
	drivable.global_transform = spawn_xf
	_promoted_vehicles.append(drivable)
	player_node.enter_vehicle(drivable)
	return drivable


func _preload_models() -> void:
	for cfg in PRESET_MODELS:
		var path := str(cfg["path"])
		if ResourceLoader.exists(path, "PackedScene"):
			_model_scenes[str(cfg["preset"])] = load(path) as PackedScene


func _load_traffic_graph() -> void:
	_edges.clear()
	_node_outgoing.clear()
	_cell_edges.clear()
	if not FileAccess.file_exists(traffic_graph_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(traffic_graph_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed

	for e in data.get("edges", []):
		var rclass := str(e.get("road_class", "residential"))
		if rclass == "service":
			continue
		var raw_wpts: Array = e.get("waypoints", [])
		if raw_wpts.size() < 2:
			continue
		var wpts := PackedVector3Array()
		for wp in raw_wpts:
			wpts.append(Vector3(float(wp[0]), float(wp[1]), float(wp[2])))
		var idx := _edges.size()
		var from_id := int(e["from"])
		var to_id := int(e["to"])
		var oneway := bool(e.get("oneway", false))
		var speed_mps := clampf(float(e.get("speed_limit_kph", 50)) / 3.6 * 0.72, 7.5, 16.5)

		_edges.append({
			"from": from_id,
			"to": to_id,
			"oneway": oneway,
			"offset": 0.0 if oneway else lane_offset_m,
			"speed_mps": speed_mps,
			"wpts": wpts,
		})

		if not _node_outgoing.has(from_id):
			_node_outgoing[from_id] = []
		_node_outgoing[from_id].append({"edge": idx, "reverse": false})
		if not oneway:
			if not _node_outgoing.has(to_id):
				_node_outgoing[to_id] = []
			_node_outgoing[to_id].append({"edge": idx, "reverse": true})

		var mid := wpts[wpts.size() / 2]
		var cell := Vector2i(int(floor(mid.x / CELL_SIZE)), int(floor(mid.z / CELL_SIZE)))
		if not _cell_edges.has(cell):
			_cell_edges[cell] = []
		_cell_edges[cell].append(idx)


func _init_pool() -> void:
	if _edges.is_empty():
		return
	for i in range(target_vehicle_count):
		var r := float(i % 10) / 10.0
		var preset := "taxi" if r < 0.55 else ("minibus" if r < 0.80 else "tuner")
		var car := Node3D.new()
		car.name = "Traffic_%s_%02d" % [preset, i + 1]
		car.visible = false

		var ps: PackedScene = _model_scenes.get(preset, null)
		if ps != null:
			var model := ps.instantiate() as Node3D
			car.add_child(model)
		else:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.8, 1.3, 4.4)
			mi.mesh = bm
			mi.position.y = 0.7
			car.add_child(mi)

		var body := StaticBody3D.new()
		body.collision_layer = 0
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.8, 2.65, 6.8) if preset == "minibus" else Vector3(1.96, 1.45, 4.6)
		col.shape = box
		col.position = Vector3.UP * (box.size.y * .5 + .1)
		body.add_child(col)
		car.add_child(body)

		var wheels: Array[Node3D] = []
		if car.get_child_count() > 0:
			var mroot := car.get_child(0)
			for wname in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
				var wn := mroot.get_node_or_null(wname) as Node3D
				if wn != null:
					wheels.append(wn)

		add_child(car)
		_pool.append({
			"node": car,
			"body": body,
			"box": box,
			"preset": preset,
			"wheels": wheels,
			"edge_idx": -1,
			"reverse": false,
			"wp_idx": 0,
			"t": 0.0,
			"speed": 10.0,
			"cur_speed": 10.0,
			"active": false,
			"spin": 0.0,
		})


func _physics_process(delta: float) -> void:
	if _pool.is_empty() or _edges.is_empty():
		return

	var focus := _get_focus_position()
	var focus_cell := Vector2i(int(floor(focus.x / CELL_SIZE)), int(floor(focus.z / CELL_SIZE)))
	var siren_positions := _collect_siren_positions()
	var active_count := 0
	var spawns_this_frame := 0

	for i in range(_pool.size()):
		var slot: Dictionary = _pool[i]
		var car := slot["node"] as Node3D

		if bool(slot["active"]):
			var dist := car.global_position.distance_to(focus)
			if dist > recycle_radius_m:
				_recycle(slot)
				continue

		if not bool(slot["active"]):
			if spawns_this_frame < 3 and _try_spawn_slot(slot, focus, focus_cell, i):
				spawns_this_frame += 1
			else:
				continue

		_step_slot(slot, delta, siren_positions)
		if slot.active:
			active_count += 1

	active_vehicle_count = active_count


func _try_spawn_slot(slot: Dictionary, focus: Vector3, focus_cell: Vector2i, seed_idx: int) -> bool:
	var candidate_edges: Array[int] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var cell := Vector2i(focus_cell.x + dx, focus_cell.y + dz)
			for eidx in _cell_edges.get(cell, []):
				candidate_edges.append(int(eidx))
	if candidate_edges.is_empty():
		return false

	for attempt in range(10):
		var pick := candidate_edges[(seed_idx * 17 + attempt * 31 + Time.get_ticks_msec()) % candidate_edges.size()]
		var ed: Dictionary = _edges[pick]
		var wpts: PackedVector3Array = ed["wpts"]
		var rev := (not bool(ed["oneway"])) and ((attempt + seed_idx) % 2 == 1)
		var first := wpts.size() - 1 if rev else 0
		var following := first + (-1 if rev else 1)
		var fwd := wpts[following] - wpts[first]
		fwd.y = 0.0
		if fwd.length_squared() < .01:
			continue
		fwd = fwd.normalized()
		var pose := _lane_point(wpts, first, rev, ed.offset)
		var d := Vector2(pose.x - focus.x, pose.z - focus.z).length()
		if d < spawn_min_radius_m or d > spawn_max_radius_m:
			continue
		var ground := _raycast_ground(pose.x, pose.z, pose.y)
		if ground < -50.0 or absf(ground - pose.y) > .75:
			continue
		pose.y = ground + .02
		if _is_crowded(pose, slot.node) or not _can_occupy(slot, pose, fwd):
			continue
		slot["edge_idx"] = pick
		slot["reverse"] = rev
		slot["wp_idx"] = (wpts.size() - 1) if rev else 0
		slot["t"] = 0.0
		slot["speed"] = float(ed["speed_mps"])
		slot["cur_speed"] = float(ed["speed_mps"])
		var car := slot["node"] as Node3D
		car.global_transform = Transform3D(Basis.looking_at(fwd), pose)
		# Reserve synchronously: the next slot sees this transform even before
		# PhysicsServer updates its broad phase for the newly enabled body.
		slot.active = true
		slot.body.collision_layer = GameState.LAYER_VEHICLES
		car.visible = true
		return true
	return false


func _step_slot(slot: Dictionary, delta: float, siren_positions: Array[Vector3]) -> void:
	var ed: Dictionary = _edges[int(slot["edge_idx"])]
	var wpts: PackedVector3Array = ed["wpts"]
	var rev: bool = bool(slot["reverse"])
	var wp_idx: int = int(slot["wp_idx"])
	var car := slot["node"] as Node3D

	var next_wp := (wp_idx - 1) if rev else (wp_idx + 1)
	if next_wp < 0 or next_wp >= wpts.size():
		_recycle(slot)
		return

	var p0 := _segment_point(wpts, wp_idx, next_wp, ed.offset)
	var p1 := _segment_point_end(wpts, wp_idx, next_wp, ed.offset)
	var seg_vec := Vector2(p1.x - p0.x, p1.z - p0.z)
	var seg_len := maxf(0.1, seg_vec.length())
	var fwd := Vector3(seg_vec.x / seg_len, 0.0, seg_vec.y / seg_len)

	# Obstacle & siren yielding check
	var target_speed := float(slot["speed"])
	var yield_offset := 0.0
	var cur_pos := car.global_position
	for sp in siren_positions:
		if cur_pos.distance_to(sp) < 32.0:
			target_speed *= 0.25
			yield_offset += .6
			break

	var clearance := _forward_clearance(cur_pos, fwd, car)
	if clearance < 7.0:
		target_speed = 0.0
	elif clearance < 15.0:
		target_speed *= clampf((clearance - 7.0) / 8.0, 0.0, 1.0)

	var cur_speed := move_toward(float(slot["cur_speed"]), target_speed, delta * 9.5)
	slot["cur_speed"] = cur_speed

	var step_dist := cur_speed * delta
	var previous_edge := int(slot.edge_idx)
	var previous_rev := rev
	var previous_speed := float(slot.speed)
	var t := float(slot["t"]) + step_dist / seg_len
	while t >= 1.0:
		var remaining := (t - 1.0) * seg_len
		wp_idx = next_wp
		next_wp = (wp_idx - 1) if rev else (wp_idx + 1)
		if next_wp < 0 or next_wp >= wpts.size():
			if not _transition_next_edge(slot, ed, rev):
				_recycle(slot)
				return
			ed = _edges[int(slot["edge_idx"])]
			wpts = ed["wpts"]
			rev = bool(slot["reverse"])
			wp_idx = wpts.size() - 1 if rev else 0
			next_wp = (wp_idx - 1) if rev else (wp_idx + 1)
			if next_wp < 0 or next_wp >= wpts.size():
				_recycle(slot)
				return
		p0 = _segment_point(wpts, wp_idx, next_wp, ed.offset)
		p1 = _segment_point_end(wpts, wp_idx, next_wp, ed.offset)
		seg_vec = Vector2(p1.x - p0.x, p1.z - p0.z)
		seg_len = maxf(0.1, seg_vec.length())
		fwd = Vector3(seg_vec.x / seg_len, 0.0, seg_vec.y / seg_len)

		t = remaining / seg_len

	var left_vec := Vector3.UP.cross(fwd).normalized()
	var target := p0.lerp(p1, t) + left_vec * yield_offset
	# Interpolate offset changes at bends instead of jumping across the junction.
	var pos := cur_pos.move_toward(target, step_dist * 1.15)
	var yaw := rotate_toward(car.rotation.y, atan2(-fwd.x, -fwd.z), delta * 2.8)
	var heading := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var ground := _raycast_ground(pos.x, pos.z, pos.y)
	if ground < -50.0 or absf(ground - pos.y) > .85:
		_recycle(slot)
		return
	pos.y = ground + .02
	if not _can_occupy(slot, pos, heading):
		# Keep the old edge/station and body together while giving way.
		slot.edge_idx = previous_edge
		slot.reverse = previous_rev
		slot.speed = previous_speed
		slot.cur_speed = 0.0
		return
	slot.wp_idx = wp_idx
	slot.t = t
	total_distance_traveled += pos.distance_to(cur_pos)
	car.global_transform = Transform3D(Basis.looking_at(heading), pos)

	var spin := float(slot["spin"]) - (cur_speed / 0.34) * delta
	slot["spin"] = spin
	for wn in slot["wheels"]:
		(wn as Node3D).rotation.x = spin


func _transition_next_edge(slot: Dictionary, prev_edge: Dictionary, was_reverse: bool) -> bool:
	var arrival_node := int(prev_edge["from"]) if was_reverse else int(prev_edge["to"])
	var choices: Array = _node_outgoing.get(arrival_node, [])
	if choices.is_empty():
		return false
	var prev_idx := int(slot["edge_idx"])
	var filtered: Array = []
	for ch in choices:
		if int(ch["edge"]) != prev_idx:
			filtered.append(ch)
	if filtered.is_empty():
		filtered = choices
	var pick: Dictionary = filtered[randi() % filtered.size()]
	var next_idx := int(pick["edge"])
	var next_rev := bool(pick["reverse"])
	var next_ed: Dictionary = _edges[next_idx]
	slot["edge_idx"] = next_idx
	slot["reverse"] = next_rev

	slot["speed"] = float(next_ed["speed_mps"])
	return true


func _lane_point(wpts: PackedVector3Array, idx: int, rev: bool, offset: float) -> Vector3:
	var other := maxi(0, idx - 1) if rev else mini(wpts.size() - 1, idx + 1)
	if other == idx:
		return wpts[idx]
	var a := wpts[idx]
	var b := wpts[other]
	var fwd := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var left_vec := Vector3.UP.cross(fwd).normalized()
	return a + left_vec * offset


func _segment_point(wpts: PackedVector3Array, idx0: int, idx1: int, offset: float) -> Vector3:
	var a := wpts[idx0]
	var b := wpts[idx1]
	var fwd := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	return a + Vector3.UP.cross(fwd).normalized() * offset


func _segment_point_end(wpts: PackedVector3Array, idx0: int, idx1: int, offset: float) -> Vector3:
	var a := wpts[idx0]
	var b := wpts[idx1]
	var fwd := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	return b + Vector3.UP.cross(fwd).normalized() * offset


func _recycle(slot: Dictionary) -> void:
	slot.active = false
	slot.node.visible = false
	slot.body.collision_layer = 0


func _can_occupy(slot: Dictionary, pos: Vector3, fwd: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = slot.box
	query.transform = Transform3D(Basis.looking_at(fwd), pos + Vector3.UP * (slot.box.size.y * .5 + .1))
	query.margin = .14
	query.exclude = [slot.body.get_rid()]
	query.collision_mask = (GameState.LAYER_WORLD_BUILDINGS | GameState.LAYER_PLAYER
		| GameState.LAYER_VEHICLES | GameState.LAYER_POLICE)
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _is_crowded(pos: Vector3, ignore_node: Node3D) -> bool:
	if is_instance_valid(GameState.player_node) and GameState.player_node.global_position.distance_to(pos) < 12.0:
		return true
	for bay in get_tree().get_nodes_in_group("reserved_bays"):
		if bay.global_position.distance_to(pos) < 10.0:
			return true
	for parked in get_tree().get_nodes_in_group("vehicles"):
		if parked.global_position.distance_to(pos) < 10.0:
			return true
	for slot in _pool:
		if not bool(slot["active"]):
			continue
		var n := slot["node"] as Node3D
		if n != ignore_node and n.global_position.distance_to(pos) < 12.0:
			return true
	return false


func _forward_clearance(pos: Vector3, fwd: Vector3, self_node: Node3D) -> float:
	var best := 999.0
	for slot in _pool:
		if not bool(slot["active"]):
			continue
		var other := slot["node"] as Node3D
		if other == self_node:
			continue
		var to_other := other.global_position - pos
		var d := to_other.length()
		if absf(to_other.y) < 2.5 and to_other.dot(fwd) > 0 and absf(to_other.dot(Vector3.UP.cross(fwd))) < 2.35:
			best = minf(best, d)
	for parked in get_tree().get_nodes_in_group("vehicles"):
		var gap: Vector3 = parked.global_position - pos
		if absf(gap.y) < 2.5 and gap.dot(fwd) > 0 and absf(gap.dot(Vector3.UP.cross(fwd))) < 2.35:
			best = minf(best, gap.length())
	# A driven vehicle is already in the vehicles group. Only brake for a
	# pedestrian in the lane, not someone approaching the taxi on the footway.
	if not GameState.is_in_vehicle and is_instance_valid(GameState.player_node):
		var to_pl := GameState.player_node.global_position - pos
		if absf(to_pl.y) < 2.5 and to_pl.dot(fwd) > 0 and absf(to_pl.dot(Vector3.UP.cross(fwd))) < 1.7:
			best = minf(best, to_pl.length())
	for tr in get_tree().get_nodes_in_group("hk_trams"):
		var tr_node := tr as Node3D
		if tr_node != null:
			var to_tr := tr_node.global_position - pos
			var dtr := to_tr.length()
			if dtr < 18.0 and dtr > 0.1 and (to_tr / dtr).dot(fwd) > 0.55:
				best = minf(best, dtr)
	return best


func _collect_siren_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for u in get_tree().get_nodes_in_group("police_units"):
		var dv := u as DriftVehicleController
		if dv != null and dv.siren_active:
			out.append(dv.global_position)
	return out


func _raycast_ground(x: float, z: float, hint_y: float) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return -999.0
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(x, hint_y + 1.0, z),
		Vector3(x, hint_y - 1.0, z),
		GameState.LAYER_WORLD_TERRAIN
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := space.intersect_ray(query)
	return float(hit.position.y) if not hit.is_empty() and hit.collider.name == &"Roads_Collision" else -999.0


func _get_focus_position() -> Vector3:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		return GameState.current_vehicle.global_position
	if is_instance_valid(GameState.player_node):
		return GameState.player_node.global_position
	return Vector3.ZERO
