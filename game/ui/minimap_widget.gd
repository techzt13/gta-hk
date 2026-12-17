extends Control
class_name HKMinimapWidget
## Real Hong Kong Island vector GPS minimap driven by traffic_graph.json and landmarks_manifest.json.

@export var traffic_graph_path: String = "res://world/traffic_graph.json"
@export var landmarks_manifest_path: String = "res://assets/landmarks/landmarks_manifest.json"
@export var map_radius_m: float = 280.0
@export var rotate_with_heading: bool = true

var loaded_edge_count: int = 0
var loaded_landmark_count: int = 0
var gps_route_points: PackedVector2Array = PackedVector2Array()
var has_gps_target: bool = false
var gps_target_xz: Vector2 = Vector2.ZERO

var _edges: Array[Dictionary] = []
var _node_pos: Dictionary = {}   # int -> Vector2(x, z)
var _adj: Dictionary = {}        # int -> Array[Dictionary]
var _landmarks: Array[Dictionary] = []
var _pulse_time: float = 0.0


func _ready() -> void:
	clip_contents = true
	_load_traffic_graph()
	_load_landmarks()


func _process(delta: float) -> void:
	_pulse_time += delta
	queue_redraw()


func set_gps_target(world_pos: Vector3) -> bool:
	gps_target_xz = Vector2(world_pos.x, world_pos.z)
	has_gps_target = true
	var tracked := _get_tracked_pos_and_yaw()
	var start_xz := Vector2(tracked["pos"].x, tracked["pos"].z)
	gps_route_points = _compute_astar_route(start_xz, gps_target_xz)
	queue_redraw()
	return not gps_route_points.is_empty()


func clear_gps_target() -> void:
	has_gps_target = false
	gps_route_points = PackedVector2Array()
	queue_redraw()


func _load_traffic_graph() -> void:
	_edges.clear()
	_node_pos.clear()
	_adj.clear()
	if not FileAccess.file_exists(traffic_graph_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(traffic_graph_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed

	for n in data.get("nodes", []):
		var nid := int(n["id"])
		var p: Array = n["pos"]
		_node_pos[nid] = Vector2(float(p[0]), float(p[2]))

	for e in data.get("edges", []):
		var rclass := str(e.get("road_class", "residential"))
		var wpts: Array = e.get("waypoints", [])
		if wpts.size() < 2:
			continue
		var pts := PackedVector2Array()
		var min_x := INF
		var max_x := -INF
		var min_z := INF
		var max_z := -INF
		for wp in wpts:
			var vx := float(wp[0])
			var vz := float(wp[2])
			pts.append(Vector2(vx, vz))
			min_x = minf(min_x, vx)
			max_x = maxf(max_x, vx)
			min_z = minf(min_z, vz)
			max_z = maxf(max_z, vz)

		var style := _style_for_road_class(rclass)
		_edges.append({
			"pts": pts,
			"color": style["color"],
			"width": style["width"],
			"min_x": min_x,
			"max_x": max_x,
			"min_z": min_z,
			"max_z": max_z,
		})

		var from_id := int(e["from"])
		var to_id := int(e["to"])
		if _node_pos.has(from_id) and _node_pos.has(to_id):
			var seg_cost: float = _node_pos[from_id].distance_to(_node_pos[to_id])
			if not _adj.has(from_id):
				_adj[from_id] = []
			_adj[from_id].append({"to": to_id, "cost": seg_cost})
			if not bool(e.get("oneway", false)):
				if not _adj.has(to_id):
					_adj[to_id] = []
				_adj[to_id].append({"to": from_id, "cost": seg_cost})

	loaded_edge_count = _edges.size()


func _load_landmarks() -> void:
	_landmarks.clear()
	if not FileAccess.file_exists(landmarks_manifest_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(landmarks_manifest_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for lm in (parsed as Dictionary).get("landmarks", []):
		var lp: Array = lm.get("local_pos", [0.0, 0.0, 0.0])
		_landmarks.append({
			"name": str(lm.get("name", "")),
			"xz": Vector2(float(lp[0]), float(lp[2])),
		})
	loaded_landmark_count = _landmarks.size()


func _style_for_road_class(rclass: String) -> Dictionary:
	match rclass:
		"motorway", "trunk", "motorway_link", "trunk_link":
			return {"color": Color(0.95, 0.72, 0.28, 0.92), "width": 3.0}
		"primary", "primary_link":
			return {"color": Color(0.84, 0.87, 0.92, 0.88), "width": 2.3}
		"secondary", "secondary_link", "tertiary":
			return {"color": Color(0.62, 0.68, 0.76, 0.78), "width": 1.6}
		_:
			return {"color": Color(0.40, 0.46, 0.54, 0.62), "width": 1.1}


func _find_nearest_node_id(pos_xz: Vector2) -> int:
	var best_id := -1
	var best_dist_sq := INF
	for nid in _node_pos.keys():
		if not _adj.has(nid):
			continue
		var d2: float = pos_xz.distance_squared_to(_node_pos[nid])
		if d2 < best_dist_sq:
			best_dist_sq = d2
			best_id = int(nid)
	return best_id


func _compute_astar_route(start_xz: Vector2, goal_xz: Vector2) -> PackedVector2Array:
	var start_id := _find_nearest_node_id(start_xz)
	var goal_id := _find_nearest_node_id(goal_xz)
	if start_id < 0 or goal_id < 0:
		return PackedVector2Array()
	if start_id == goal_id:
		return PackedVector2Array([start_xz, goal_xz])

	var open_list: Array[int] = [start_id]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start_id: 0.0}
	var f_score: Dictionary = {start_id: _node_pos[start_id].distance_to(_node_pos[goal_id])}
	var closed: Dictionary = {}
	var iterations := 0

	while not open_list.is_empty() and iterations < 4000:
		iterations += 1
		var best_idx := 0
		var best_f := float(f_score.get(open_list[0], INF))
		for i in range(1, open_list.size()):
			var f := float(f_score.get(open_list[i], INF))
			if f < best_f:
				best_f = f
				best_idx = i
		var current := open_list[best_idx]
		open_list.remove_at(best_idx)
		if current == goal_id:
			var path := PackedVector2Array([goal_xz])
			var cur := current
			while came_from.has(cur):
				path.append(_node_pos[cur])
				cur = int(came_from[cur])
			path.append(_node_pos[start_id])
			path.append(start_xz)
			path.reverse()
			return path

		closed[current] = true
		for edge in _adj.get(current, []):
			var nxt := int(edge["to"])
			if closed.has(nxt):
				continue
			var tent_g := float(g_score[current]) + float(edge["cost"])
			if tent_g < float(g_score.get(nxt, INF)):
				came_from[nxt] = current
				g_score[nxt] = tent_g
				f_score[nxt] = tent_g + _node_pos[nxt].distance_to(_node_pos[goal_id])
				if not open_list.has(nxt):
					open_list.append(nxt)

	return PackedVector2Array([start_xz, goal_xz])


func _get_tracked_pos_and_yaw() -> Dictionary:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		var v := GameState.current_vehicle
		return {"pos": v.global_position, "yaw": v.rotation.y}
	if is_instance_valid(GameState.player_node):
		var p := GameState.player_node
		var yaw := p.rotation.y
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			yaw = cam.global_rotation.y
		return {"pos": p.global_position, "yaw": yaw}
	return {"pos": Vector3.ZERO, "yaw": 0.0}


func _world_to_minimap(wxz: Vector2, center_xz: Vector2, yaw: float, scale_px: float, center_px: Vector2) -> Vector2:
	var rel := wxz - center_xz
	if rotate_with_heading:
		rel = rel.rotated(yaw)
	return center_px + rel * scale_px


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var center_px := size * 0.5
	var min_dim := minf(size.x, size.y)
	var scale_px := (min_dim * 0.5) / maxf(50.0, map_radius_m)

	# Victoria Harbour backdrop + radar frame
	draw_rect(rect, Color(0.05, 0.08, 0.13, 0.90), true)

	var tracked := _get_tracked_pos_and_yaw()
	var center_xz := Vector2(tracked["pos"].x, tracked["pos"].z)
	var yaw := float(tracked["yaw"]) if rotate_with_heading else 0.0
	var cull_r := map_radius_m * 1.45

	# Roads from real HK traffic_graph.json
	for edge in _edges:
		if float(edge["max_x"]) < center_xz.x - cull_r or float(edge["min_x"]) > center_xz.x + cull_r:
			continue
		if float(edge["max_z"]) < center_xz.y - cull_r or float(edge["min_z"]) > center_xz.y + cull_r:
			continue
		var pts: PackedVector2Array = edge["pts"]
		var mapped := PackedVector2Array()
		mapped.resize(pts.size())
		for i in range(pts.size()):
			mapped[i] = _world_to_minimap(pts[i], center_xz, yaw, scale_px, center_px)
		draw_polyline(mapped, edge["color"], float(edge["width"]), true)

	# GPS shortest-path route
	if has_gps_target and gps_route_points.size() >= 2:
		var route_px := PackedVector2Array()
		route_px.resize(gps_route_points.size())
		for i in range(gps_route_points.size()):
			route_px[i] = _world_to_minimap(gps_route_points[i], center_xz, yaw, scale_px, center_px)
		draw_polyline(route_px, Color(0.16, 0.92, 1.0, 0.95), 3.2, true)
		var goal_px := _world_to_minimap(gps_target_xz, center_xz, yaw, scale_px, center_px)
		draw_circle(goal_px, 5.0, Color(0.16, 0.95, 1.0, 1.0))

	# Hero landmarks
	for lm in _landmarks:
		var lp := _world_to_minimap(lm["xz"], center_xz, yaw, scale_px, center_px)
		if rect.has_point(lp):
			var d := PackedVector2Array([
				lp + Vector2(0, -4.5),
				lp + Vector2(4.5, 0),
				lp + Vector2(0, 4.5),
				lp + Vector2(-4.5, 0),
			])
			draw_colored_polygon(d, Color(1.0, 0.80, 0.24, 0.95))

	# Police units (cruisers & pursuit helicopter)
	var flash_red := fmod(_pulse_time * 5.0, 2.0) < 1.0
	var police_col := Color(1.0, 0.22, 0.28, 1.0) if flash_red else Color(0.24, 0.56, 1.0, 1.0)
	for mgr in get_tree().get_nodes_in_group("police_manager"):
		if mgr.has_method("get_active_unit_markers"):
			for unit in mgr.get_active_unit_markers():
				var upos: Vector3 = unit["pos"]
				var mp := _world_to_minimap(Vector2(upos.x, upos.z), center_xz, yaw, scale_px, center_px)
				var clamped := mp.clamp(Vector2(6, 6), size - Vector2(6, 6))
				if str(unit["type"]) == "helicopter":
					draw_arc(clamped, 7.0, 0.0, TAU, 16, police_col, 2.0)
					draw_circle(clamped, 2.6, Color(1.0, 1.0, 1.0, 0.95))
				else:
					draw_circle(clamped, 4.2, police_col)

	# Player center chevron
	var chev := PackedVector2Array([
		center_px + Vector2(0, -7),
		center_px + Vector2(5, 5),
		center_px + Vector2(0, 2),
		center_px + Vector2(-5, 5),
	])
	draw_colored_polygon(chev, Color(0.98, 0.98, 1.0, 1.0))

	# North indicator & border
	var north_dir := Vector2(0.0, -1.0).rotated(yaw)
	var north_pt := center_px + north_dir * (min_dim * 0.43)
	draw_circle(north_pt, 6.0, Color(0.88, 0.22, 0.24, 0.95))
	draw_rect(rect, Color(0.32, 0.44, 0.58, 0.85), false, 2.0)
