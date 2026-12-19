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
# Surveyed sidewalk and left kerbs on graph approaches 2721, 4308, 4352 and 3875.
# Y is a deck hint only; no body is exposed until its own LOD0 support exists.
const ARRIVAL := Vector3(237.201, 3.92, -136.239)
const ARRIVAL_YAW := -2.13
const PARKING := {
	"taxi": [Vector3(239.979, 3.847, -132.894), Vector3(.940269, 0, .340434)],
	"tuner": [Vector3(128.601, 3.81, -171.203), Vector3(.911309, 0, .411723)],
	"minibus": [Vector3(353.532, 4.74, -346.243), Vector3(-.277844, 0, .960626)],
	"police": [Vector3(390.340, 2.96, -268.820), Vector3(.940686, 0, .339280)],
}
var _parked: Dictionary = {}
var _vacated: Array[DriftVehicleController] = []
var _continue_disabled: bool
var _initial_grounding_done: bool = false
var _time_preset_idx: int = 1  # 0=day, 1=sunset, 2=rainy_midnight
var _verify_mode: bool = false
var _verify_t016: bool = false
var _verify_frames: int = 0
var _verify_done: bool = false


func _enter_tree() -> void:
	# Before the children register physics bodies or the streamer polls its target.
	$EntitiesRoot/Player.position = ARRIVAL
	for car in $EntitiesRoot/Vehicles.get_children():
		var bay: Array = PARKING[car.vehicle_preset]
		car.transform = Transform3D(Basis.looking_at(bay[1]), bay[0])
		car.freeze = true
		car.visible = false
		car.process_mode = Node.PROCESS_MODE_DISABLED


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

	_load_respawn_nodes()

	player_spawn.global_position = ARRIVAL
	player.set_physics_process(false)
	player._yaw = ARRIVAL_YAW
	player._pitch = -.085
	player.camera_pivot.rotation = Vector3(player._pitch, ARRIVAL_YAW, 0)
	player.visuals.rotation.y = ARRIVAL_YAW
	player.camera.current = true
	_continue_disabled = $MenusRoot.continue_button.disabled
	$MenusRoot.continue_button.disabled = true
	$MenusRoot.play_button.disabled = true
	for car in _get_initial_vehicles():
		_parked[car] = Vector2i(car.collision_layer, car.collision_mask)
		car.set_physics_process(false)  # Frozen spring forces would accumulate until entry.
		car.collision_layer = 0
		car.collision_mask = 0
		car.remove_from_group("vehicles")
		car.add_to_group("reserved_bays")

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
	if not _initial_grounding_done or Engine.get_physics_frames() % 12 == 0:
		_refresh_parking()
	if not _initial_grounding_done:
		var foot := _surface(ARRIVAL, &"Sidewalks_Collision")
		if foot.is_empty() or not $EntitiesRoot/Vehicles/HK_Urban_Taxi.visible:
			return
		player.global_position = foot.position + Vector3.UP * .035
		player.velocity = Vector3.ZERO
		player_spawn.global_position = player.global_position
		player.set_physics_process(true)
		_initial_grounding_done = true
		$MenusRoot.continue_button.disabled = _continue_disabled
		$MenusRoot.play_button.disabled = false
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
	var best_pos := ARRIVAL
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
	_vacated.erase(vehicle)
	if _parked.erase(vehicle):
		vehicle.remove_from_group("reserved_bays")
		(vehicle as RigidBody3D).freeze = false
		vehicle.set_physics_process(true)
	if world_streamer != null and is_instance_valid(vehicle):
		world_streamer.target_node_path = world_streamer.get_path_to(vehicle)


func _on_player_exited_vehicle(vehicle: Node3D) -> void:
	if vehicle is DriftVehicleController and vehicle.get_parent() == vehicles_root:
		_vacated.append(vehicle)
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
	return ARRIVAL


func _get_initial_vehicles() -> Array[DriftVehicleController]:
	var out: Array[DriftVehicleController] = []
	if vehicles_root == null:
		return out
	for child in vehicles_root.get_children():
		if child is DriftVehicleController:
			out.append(child as DriftVehicleController)
	return out


func _load_respawn_nodes() -> void:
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


func _surface(p: Vector3, expected: StringName) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP, p - Vector3.UP, GameState.LAYER_WORLD_TERRAIN)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.collider.name != expected or hit.normal.y < .96:
		return {}
	return hit


func _refresh_parking() -> void:
	# Cars left behind can coast normally. When their chunk loses collision,
	# suspend them at the last pose instead of losing them below the map.
	for car in _vacated:
		if not is_instance_valid(car):
			continue
		var pos := car.global_position
		var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP, pos - Vector3.UP * 3.0, GameState.LAYER_WORLD_TERRAIN)
		var loaded := not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
		if loaded == car.visible:
			continue
		if not loaded and pos.distance_to(_get_active_focus_position()) < 100.0:
			continue
		car.freeze = not loaded
		car.set_physics_process(loaded)
		car.process_mode = Node.PROCESS_MODE_INHERIT if loaded else Node.PROCESS_MODE_DISABLED
		car.visible = loaded
		if loaded:
			car.add_to_group("vehicles")
		else:
			car.linear_velocity = Vector3.ZERO
			car.angular_velocity = Vector3.ZERO
			car.remove_from_group("vehicles")

	for car: DriftVehicleController in _parked:
		var bay: Array = PARKING[car.vehicle_preset]
		var pos: Vector3 = bay[0]
		var hit := _surface(pos, &"Roads_Collision")
		if hit.is_empty():
			if car.visible:
				car.hide()
				car.collision_layer = 0
				car.collision_mask = 0
				car.remove_from_group("vehicles")
				car.process_mode = Node.PROCESS_MODE_DISABLED
			continue
		if car.visible:
			continue
		var supported := true
		var half_length := 3.0 if car.vehicle_preset == "minibus" else 2.0
		var half_width := 1.4 if car.vehicle_preset == "minibus" else .98
		for end in [-half_length, half_length]:
			for side in [-half_width, half_width]:
				var corner := pos + car.basis * Vector3(side, 0, end)
				if _surface(corner, &"Roads_Collision").is_empty():
					supported = false
		if not supported:
			continue
		car.global_position = hit.position + Vector3.UP * .08
		var layers: Vector2i = _parked[car]
		car.collision_layer = layers.x
		car.collision_mask = layers.y
		car.process_mode = Node.PROCESS_MODE_INHERIT
		car.add_to_group("vehicles")
		car.show()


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
		assert(v.visible and v.collision_layer != 0 and v.is_in_group("vehicles"), "Inactive bay: " + v.name)
		assert(not _surface(v.global_position, &"Roads_Collision").is_empty(), "Wrong surface: " + v.name)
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
