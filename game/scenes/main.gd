extends Node3D
## Root playable world coordinator integrating Environment, Streaming, Landmarks, Player, Vehicles, Police, and HUD.

const TRAFFIC_GRAPH_PATH := "res://world/traffic_graph.json"

@onready var env_rig: TimeOfDayController = $EnvironmentRoot/HKEnvironmentRig
@onready var world_env: WorldEnvironment = $EnvironmentRoot/HKEnvironmentRig/WorldEnvironment
@onready var rain_particles: GPUParticles3D = $EnvironmentRoot/HKEnvironmentRig/RainParticles
@onready var world_streamer: Node3D = $WorldRoot/Chunks
@onready var landmark_spawner: LandmarkSpawner = $WorldRoot/Landmarks
@onready var player_spawn: Marker3D = $EntitiesRoot/PlayerSpawn
@onready var player: PlayerController = $EntitiesRoot/Player
@onready var vehicles_root: Node3D = $EntitiesRoot/Vehicles
@onready var police_manager: PolicePursuitManager = $EntitiesRoot/Police
@onready var overview_camera: Camera3D = $OverviewCamera
@onready var game_hud: GameHUD = $GameHUD

var _road_nodes_pos: Array[Vector3] = []
var _spawn_road_pos: Vector3 = Vector3(123.54, 15.0, -179.84)
var _spawn_road_dir: Vector3 = Vector3(0.89, 0.0, 0.45).normalized()
var _initial_grounding_done: bool = false
var _time_preset_idx: int = 1  # 0=day, 1=sunset, 2=rainy_midnight
var _verify_mode: bool = false
var _verify_t016: bool = false
var _verify_frames: int = 0
var _verify_done: bool = false


func _ready() -> void:
	assert(EventBus != null, "EventBus autoload must be initialized.")
	assert(GameState != null, "GameState autoload must be initialized.")

	_verify_mode = OS.get_cmdline_user_args().has("--verify-t007")
	_verify_t016 = OS.get_cmdline_user_args().has("--verify-t016")
	if overview_camera != null:
		overview_camera.current = false
		overview_camera.visible = false
	if world_env != null and world_env.environment != null:
		world_env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX

	_load_central_road_anchor()

	# Place player at Central road anchor before initial streaming poll so LOD0 prioritizes Central
	if player_spawn != null:
		player_spawn.global_position = _spawn_road_pos
	if player != null:
		player.global_position = _spawn_road_pos + Vector3(0.0, 1.0, 0.0)
		player.set_physics_process(false)
		if player.camera != null:
			player.camera.current = true

	for v in _get_initial_vehicles():
		v.freeze = true
		v.global_position = _spawn_road_pos + Vector3(0.0, 2.0, 0.0)

	if world_streamer != null:
		if player != null:
			world_streamer.target_node_path = world_streamer.get_path_to(player)
		world_streamer.child_entered_tree.connect(_on_chunk_loaded)
		if world_streamer.has_method("force_update_streaming"):
			world_streamer.force_update_streaming()

	EventBus.player_entered_vehicle.connect(_on_player_entered_vehicle)
	EventBus.player_exited_vehicle.connect(_on_player_exited_vehicle)


func _process(_delta: float) -> void:
	var focus := _get_active_focus_position()
	if is_instance_valid(rain_particles):
		rain_particles.global_position = Vector3(focus.x, focus.y + 26.0, focus.z)
	if env_rig != null and env_rig.has_method("update_reflection_probe"):
		env_rig.update_reflection_probe(focus)


func _physics_process(_delta: float) -> void:
	if not _initial_grounding_done:
		var counts: Dictionary = world_streamer.get_loaded_chunk_counts() if world_streamer.has_method("get_loaded_chunk_counts") else {}
		if int(counts.get("lod0", 0)) >= 1:
			var hit := _raycast_terrain(_spawn_road_pos.x, _spawn_road_pos.z)
			if not hit.is_empty():
				_ground_initial_entities(hit["position"])
				_initial_grounding_done = true
		return

	if (_verify_mode or _verify_t016) and not _verify_done:
		_verify_frames += 1
		if _verify_frames >= 6:
			_verify_done = true
			if _verify_t016:
				_run_t016_verification()
			else:
				_run_integration_verification()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		match ke.keycode:
			KEY_T:
				_cycle_time_preset()
			KEY_R:
				_toggle_rain()
			KEY_F5:
				respawn_on_nearest_road()
			KEY_K:
				if police_manager != null:
					police_manager.set_wanted_stars(mini(5, GameState.wanted_stars + 1))


func _cycle_time_preset() -> void:
	if env_rig == null:
		return
	_time_preset_idx = (_time_preset_idx + 1) % 3
	match _time_preset_idx:
		0:
			env_rig.set_preset_day()
		1:
			env_rig.set_preset_sunset()
		2:
			env_rig.set_preset_rainy_midnight()


func _toggle_rain() -> void:
	if env_rig == null:
		return
	var next_rain := 0.0 if env_rig.target_rain_intensity > 0.2 else 0.85
	env_rig.set_rain(next_rain, 0.9 if next_rain > 0.2 else 0.08)


func respawn_on_nearest_road() -> void:
	var target_node: Node3D = GameState.current_vehicle if (GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle)) else player
	if target_node == null:
		return
	var cur := target_node.global_position
	var best_pos := _spawn_road_pos
	var best_dist := INF
	for rp in _road_nodes_pos:
		var d := Vector2(rp.x - cur.x, rp.z - cur.z).length()
		if d < best_dist:
			best_dist = d
			best_pos = rp
	var hit := _raycast_terrain(best_pos.x, best_pos.z)
	var ground_y := float(hit["position"].y) if not hit.is_empty() else best_pos.y
	if target_node is RigidBody3D:
		var rb := target_node as RigidBody3D
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.global_position = Vector3(best_pos.x, ground_y + 0.35, best_pos.z)
		rb.rotation = Vector3(0.0, rb.rotation.y, 0.0)
	else:
		if target_node is CharacterBody3D:
			(target_node as CharacterBody3D).velocity = Vector3.ZERO
		target_node.global_position = Vector3(best_pos.x, ground_y + 0.25, best_pos.z)


func _on_player_entered_vehicle(vehicle: Node3D) -> void:
	if world_streamer != null and is_instance_valid(vehicle):
		world_streamer.target_node_path = world_streamer.get_path_to(vehicle)


func _on_player_exited_vehicle(_vehicle: Node3D) -> void:
	if world_streamer != null and is_instance_valid(player):
		world_streamer.target_node_path = world_streamer.get_path_to(player)


func _on_chunk_loaded(chunk_node: Node) -> void:
	if chunk_node == null:
		return
	if env_rig != null and env_rig.has_method("apply_lookdev_materials"):
		env_rig.apply_lookdev_materials(chunk_node)


func _get_active_focus_position() -> Vector3:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		return GameState.current_vehicle.global_position
	if is_instance_valid(player):
		return player.global_position
	return _spawn_road_pos


func _get_initial_vehicles() -> Array[DriftVehicleController]:
	var out: Array[DriftVehicleController] = []
	if vehicles_root == null:
		return out
	for child in vehicles_root.get_children():
		if child is DriftVehicleController:
			out.append(child as DriftVehicleController)
	return out


func _load_central_road_anchor() -> void:
	_road_nodes_pos.clear()
	if not FileAccess.file_exists(TRAFFIC_GRAPH_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TRAFFIC_GRAPH_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed

	for n in data.get("nodes", []):
		var p: Array = n["pos"]
		_road_nodes_pos.append(Vector3(float(p[0]), float(p[1]), float(p[2])))

	var best_score := INF
	for e in data.get("edges", []):
		var rclass := str(e.get("road_class", ""))
		if rclass != "primary" and rclass != "trunk" and rclass != "secondary":
			continue
		var wpts: Array = e.get("waypoints", [])
		if wpts.size() < 2:
			continue
		var p0 := Vector3(float(wpts[0][0]), float(wpts[0][1]), float(wpts[0][2]))
		var p1 := Vector3(float(wpts[wpts.size() - 1][0]), float(wpts[wpts.size() - 1][1]), float(wpts[wpts.size() - 1][2]))
		var mid := (p0 + p1) * 0.5
		var seg_len := Vector2(p1.x - p0.x, p1.z - p0.z).length()
		var dist_origin := Vector2(mid.x, mid.z).length()
		if seg_len >= 25.0 and dist_origin < 450.0 and mid.y < 18.0 and absf(p1.y - p0.y) < 2.5:
			if dist_origin < best_score:
				best_score = dist_origin
				_spawn_road_pos = mid
				var dir_xz := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
				if dir_xz.length() > 0.1:
					_spawn_road_dir = dir_xz.normalized()


func _raycast_terrain(x: float, z: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(x, 320.0, z),
		Vector3(x, -40.0, z),
		GameState.LAYER_WORLD_TERRAIN
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space.intersect_ray(query)


func _ground_initial_entities(road_hit: Vector3) -> void:
	var fwd := _spawn_road_dir
	var right := Vector3.UP.cross(fwd).normalized()

	if player != null:
		var p_xz := road_hit + right * 4.2
		var p_hit := _raycast_terrain(p_xz.x, p_xz.z)
		var p_y := float(p_hit["position"].y) if not p_hit.is_empty() else road_hit.y
		player.global_position = Vector3(p_xz.x, p_y + 0.18, p_xz.z)
		player.velocity = Vector3.ZERO
		player.set_physics_process(true)
		if player_spawn != null:
			player_spawn.global_position = player.global_position

	var vehicles := _get_initial_vehicles()
	for i in range(vehicles.size()):
		var v := vehicles[i]
		var slot_xz := road_hit + fwd * (float(i - 1) * 7.8)
		var v_hit := _raycast_terrain(slot_xz.x, slot_xz.z)
		var v_y := float(v_hit["position"].y) if not v_hit.is_empty() else road_hit.y
		v.global_position = Vector3(slot_xz.x, v_y + 0.14, slot_xz.z)
		v.look_at(v.global_position + fwd * 10.0, Vector3.UP)
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
		v.freeze = false


func _count_chunk_colliders(node: Node, out_counts: Dictionary) -> void:
	if node is StaticBody3D:
		var sb := node as StaticBody3D
		if (sb.collision_layer & GameState.LAYER_WORLD_TERRAIN) != 0:
			out_counts["terrain"] = int(out_counts["terrain"]) + 1
		if (sb.collision_layer & GameState.LAYER_WORLD_BUILDINGS) != 0:
			out_counts["buildings"] = int(out_counts["buildings"]) + 1
	for child in node.get_children():
		_count_chunk_colliders(child, out_counts)


func _run_integration_verification() -> void:
	_verify_done = true

	assert(env_rig != null and world_env != null and world_env.environment != null, "Missing HKEnvironmentRig")
	assert(world_env.environment.tonemap_mode == Environment.TONE_MAPPER_AGX, "Expected AgX tonemap")
	assert(overview_camera == null or not overview_camera.current, "OverviewCamera must be disabled")

	var counts: Dictionary = world_streamer.get_loaded_chunk_counts()
	assert(int(counts.get("lod0", 0)) >= 1, "Expected at least 1 LOD0 chunk loaded")
	var col_counts := {"terrain": 0, "buildings": 0}
	_count_chunk_colliders(world_streamer, col_counts)
	assert(int(col_counts["terrain"]) >= 1 and int(col_counts["buildings"]) >= 1, "Missing Layer 1/2 LOD0 colliders")

	assert(landmark_spawner.spawned_landmark_count == 6, "Expected 6 hero landmarks, got %d" % landmark_spawner.spawned_landmark_count)
	assert(landmark_spawner.spawned_neon_count >= 6, "Expected >= 6 neon signs, got %d" % landmark_spawner.spawned_neon_count)
	assert(not landmark_spawner.night_window_mats.is_empty() and not landmark_spawner.neon_accent_mats.is_empty(), "Missing night emissive slots")

	var vehicles := _get_initial_vehicles()
	assert(vehicles.size() == 4, "Expected 4 Central HK vehicles, got %d" % vehicles.size())
	for v in vehicles:
		var v_hit := _raycast_terrain(v.global_position.x, v.global_position.z)
		assert(not v_hit.is_empty(), "Vehicle not over terrain: " + v.name)
		assert(absf(v.global_position.y - float(v_hit["position"].y)) < 2.5, "Vehicle not grounded: " + v.name)

	assert(police_manager != null and game_hud != null, "Missing PolicePursuitManager or GameHUD")
	assert(game_hud.minimap.loaded_edge_count > 1000 and game_hud.minimap.loaded_landmark_count == 6, "Minimap data missing")

	# Verify dynamic WorldStreamer target switch on vehicle enter/exit
	var taxi := vehicles[0]
	assert(player.enter_vehicle(taxi), "Failed entering taxi in Main")
	assert(world_streamer.target_node_path == world_streamer.get_path_to(taxi), "WorldStreamer did not switch target to vehicle")
	assert(player.exit_vehicle(), "Failed exiting taxi in Main")
	assert(world_streamer.target_node_path == world_streamer.get_path_to(player), "WorldStreamer did not restore target to player")

	# Verify sunset/night modulation of Mat_NightWindows / Mat_NeonAccent
	env_rig.set_preset_day()
	var day_win := landmark_spawner.night_window_mats[0].emission_energy_multiplier
	env_rig.set_preset_rainy_midnight()
	var night_win := landmark_spawner.night_window_mats[0].emission_energy_multiplier
	assert(night_win > day_win, "Night window emission did not increase at night")

	assert(world_streamer.max_loads_per_frame == 1 and world_streamer.max_in_flight_loads == 2, "Expected frame-budgeted streaming caps")
	print(
		"T007_INTEGRATION_OK chunks=%d lod0=%d terrain_cols=%d bld_cols=%d landmarks=%d neons=%d vehicles=%d"
		% [
			int(counts.get("total", 0)),
			int(counts.get("lod0", 0)),
			int(col_counts["terrain"]),
			int(col_counts["buildings"]),
			landmark_spawner.spawned_landmark_count,
			landmark_spawner.spawned_neon_count,
			vehicles.size(),
		]
	)
	print("T012_STARTUP_FIX_OK max_loads=%d max_in_flight=%d defer_lod2=%d" % [world_streamer.max_loads_per_frame, world_streamer.max_in_flight_loads, world_streamer.defer_lod2_frames])
	get_tree().quit(0)


func _run_t016_verification() -> void:
	assert(world_env != null and world_env.environment != null and world_env.environment.sky != null, "Missing Sky environment")
	var sky_mat := world_env.environment.sky.sky_material as ShaderMaterial
	assert(sky_mat != null and sky_mat.shader != null, "Expected ShaderMaterial sky")
	assert(sky_mat.shader.resource_path == "res://shaders/hk_sky.gdshader", "Expected hk_sky.gdshader")
	assert(world_env.environment.tonemap_mode == Environment.TONE_MAPPER_AGX, "Expected AgX tonemapper")
	assert(not world_env.environment.sdfgi_enabled, "Default Medium preset should keep SDFGI off")

	var probe := env_rig.get_node_or_null("CityReflectionProbe") as ReflectionProbe
	assert(probe != null, "Missing CityReflectionProbe in HKEnvironmentRig")
	assert(probe.update_mode == ReflectionProbe.UPDATE_ONCE, "ReflectionProbe should use UPDATE_ONCE")
	var base_pos := _get_active_focus_position()
	env_rig.update_reflection_probe(base_pos, true)
	var before_updates := env_rig.reflection_probe_updates
	assert(not env_rig.update_reflection_probe(base_pos + Vector3(15.0, 0.0, 10.0), false), "ReflectionProbe should throttle < 50m move")
	assert(env_rig.update_reflection_probe(base_pos + Vector3(85.0, 0.0, 0.0), false), "ReflectionProbe should update > 50m move")
	assert(env_rig.reflection_probe_updates == before_updates + 1, "ReflectionProbe update counter mismatch")

	assert(absf(env_rig.start_hour - 18.4) < 0.05, "Expected 18:25 Golden Neon Dusk start_hour ~ 18.4")
	assert(env_rig.road_wetness >= 0.30, "Expected damp dusk road_wetness >= 0.30")

	var dressing := landmark_spawner.get_node_or_null("StreetDressing") as StreetDressing
	assert(dressing != null, "StreetDressing should be mounted under Landmarks")
	assert(dressing.tree_count >= 1500 and dressing.streetlamp_count >= 300 and dressing.neon_count >= 120, "StreetDressing counts insufficient")
	assert(player != null and player._limb_hips != null, "Protagonist articulated limbs missing")

	print("T016_VISUAL_OVERHAUL_OK sky=hk_sky probe_updates=%d hour=%.2f wetness=%.2f trees=%d neons=%d" % [
		env_rig.reflection_probe_updates,
		env_rig.current_hour,
		env_rig.road_wetness,
		dressing.tree_count,
		dressing.neon_count,
	])
	get_tree().quit(0)
