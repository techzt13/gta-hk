extends Node3D
class_name PolicePursuitManager
## Escalating 1-to-5 Star Hong Kong Police pursuit manager (cruisers + pursuit helicopter).

const VEHICLE_BASE_SCENE := preload("res://entities/vehicles/vehicle_base.tscn")
const STAR_UNIT_CAPS := {0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5}

@export var spawn_radius_m: float = 42.0
@export var despawn_radius_m: float = 280.0
@export var detection_radius_m: float = 75.0
@export var helicopter_detection_radius_m: float = 120.0
@export var cooldown_duration_sec: float = 14.0

var wanted_stars: int = 0
var cooldown_progress: float = 0.0
var heat_score: float = 0.0

var _cruisers: Array[Dictionary] = []  # { "node": DriftVehicleController, "flank": float, "stuck_t": float }
var _helicopter: Node3D = null
var _helicopter_rotor: MeshInstance3D = null
var _helicopter_tail_rotor: MeshInstance3D = null
var _helicopter_spot: SpotLight3D = null
var _orbit_angle: float = 0.0
var _last_emitted_stars: int = -1
var _last_emitted_cooldown: float = -1.0


func _ready() -> void:
	add_to_group("police_manager")


func _exit_tree() -> void:
	_despawn_all_units()


func report_crime(heat_delta: float, min_stars: int = 1) -> void:
	heat_score += maxf(0.0, heat_delta)
	var target_stars := maxi(min_stars, clampi(int(ceil(heat_score / 25.0)), 1, 5))
	if target_stars > wanted_stars:
		set_wanted_stars(target_stars)
	else:
		cooldown_progress = 0.0
		_sync_wanted_state(true)


func set_wanted_stars(stars: int) -> void:
	wanted_stars = clampi(stars, 0, 5)
	cooldown_progress = 0.0
	if wanted_stars == 0:
		heat_score = 0.0
		_despawn_all_units()
	else:
		heat_score = maxf(heat_score, float(wanted_stars) * 25.0)
	_sync_wanted_state(true)


func clear_wanted() -> void:
	set_wanted_stars(0)


func get_active_unit_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in _cruisers:
		var c := entry["node"] as DriftVehicleController
		if is_instance_valid(c):
			out.append({
				"type": "cruiser",
				"pos": c.global_position,
				"yaw": c.rotation.y,
			})
	if is_instance_valid(_helicopter):
		out.append({
			"type": "helicopter",
			"pos": _helicopter.global_position,
			"yaw": _helicopter.rotation.y,
		})
	return out


func _physics_process(delta: float) -> void:
	if wanted_stars <= 0:
		return

	var target_node := _get_target_node()
	if target_node == null:
		return

	var target_pos := target_node.global_position
	var target_vel := _get_target_velocity(target_node)

	_reconcile_unit_counts(target_pos)
	var any_detected := _update_cruisers(delta, target_pos, target_vel)
	if _update_helicopter(delta, target_pos):
		any_detected = true

	var stealth_mult := 1.0
	var p := GameState.player_node as PlayerController
	if p != null and p.smoke_stealth_timer > 0.0:
		any_detected = false
		stealth_mult = 2.2

	if any_detected:
		if cooldown_progress > 0.0:
			cooldown_progress = maxf(0.0, cooldown_progress - delta * 0.4)
			_sync_wanted_state(false)
	else:
		cooldown_progress += (delta * stealth_mult) / maxf(1.0, cooldown_duration_sec)
		if cooldown_progress >= 1.0:
			clear_wanted()
		else:
			_sync_wanted_state(false)


func _get_target_node() -> Node3D:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		return GameState.current_vehicle
	if is_instance_valid(GameState.player_node):
		return GameState.player_node
	return null


func _get_target_velocity(target_node: Node3D) -> Vector3:
	if target_node is RigidBody3D:
		return (target_node as RigidBody3D).linear_velocity
	if target_node is CharacterBody3D:
		return (target_node as CharacterBody3D).velocity
	return Vector3.ZERO


func _reconcile_unit_counts(target_pos: Vector3) -> void:
	# Prune invalid or distant cruisers
	var kept: Array[Dictionary] = []
	for entry in _cruisers:
		var c := entry["node"] as DriftVehicleController
		if is_instance_valid(c) and c.global_position.distance_to(target_pos) <= despawn_radius_m:
			kept.append(entry)
		elif is_instance_valid(c):
			c.queue_free()
	_cruisers = kept

	var desired_cruisers := int(STAR_UNIT_CAPS.get(wanted_stars, 0))
	while _cruisers.size() < desired_cruisers:
		_spawn_cruiser(target_pos, _cruisers.size())

	var wants_chopper := wanted_stars >= 4
	if wants_chopper and not is_instance_valid(_helicopter):
		_spawn_helicopter(target_pos)
	elif not wants_chopper and is_instance_valid(_helicopter):
		_helicopter.queue_free()
		_helicopter = null


func _spawn_cruiser(target_pos: Vector3, slot_idx: int) -> void:
	var cruiser := VEHICLE_BASE_SCENE.instantiate() as DriftVehicleController
	cruiser.vehicle_preset = "police"
	cruiser.is_police = true
	cruiser.name = "PoliceCruiser_%d" % (slot_idx + 1)

	var angle := float(slot_idx) * (TAU / 5.0) + 0.65
	var offset := Vector3(cos(angle) * spawn_radius_m, 1.2, sin(angle) * spawn_radius_m)
	add_child(cruiser)
	cruiser.global_position = target_pos + offset
	cruiser.look_at(target_pos + Vector3(0.0, 1.2, 0.0), Vector3.UP)
	cruiser.set_siren_active(true)
	cruiser.set_headlights(true)

	var flank := 0.0 if slot_idx == 0 else (-5.5 if slot_idx % 2 == 1 else 5.5)
	_cruisers.append({"node": cruiser, "flank": flank, "stuck_t": 0.0})


func _spawn_helicopter(target_pos: Vector3) -> void:
	var chopper := Node3D.new()
	chopper.name = "PolicePursuitHelicopter"
	add_child(chopper)
	chopper.global_position = target_pos + Vector3(32.0, 44.0, 32.0)

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.11, 0.14, 0.22)
	dark_mat.metallic = 0.45
	dark_mat.roughness = 0.35

	var body := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(2.2, 1.8, 5.4)
	bmesh.material = dark_mat
	body.mesh = bmesh
	chopper.add_child(body)

	var boom := MeshInstance3D.new()
	var boom_mesh := BoxMesh.new()
	boom_mesh.size = Vector3(0.45, 0.5, 4.6)
	boom_mesh.material = dark_mat
	boom.mesh = boom_mesh
	boom.position = Vector3(0.0, 0.2, 4.2)
	chopper.add_child(boom)

	var rotor_mat := StandardMaterial3D.new()
	rotor_mat.albedo_color = Color(0.25, 0.28, 0.32)
	var main_rotor := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(9.5, 0.08, 0.32)
	rm.material = rotor_mat
	main_rotor.mesh = rm
	main_rotor.position = Vector3(0.0, 1.25, 0.0)
	chopper.add_child(main_rotor)

	var tail_rotor := MeshInstance3D.new()
	var trm := BoxMesh.new()
	trm.size = Vector3(0.08, 1.8, 0.18)
	trm.material = rotor_mat
	tail_rotor.mesh = trm
	tail_rotor.position = Vector3(0.32, 0.4, 6.2)
	chopper.add_child(tail_rotor)

	var spot := SpotLight3D.new()
	spot.name = "Searchlight"
	spot.position = Vector3(0.0, -0.9, -1.6)
	spot.light_color = Color(0.92, 0.96, 1.0)
	spot.light_energy = 12.0
	spot.spot_range = 135.0
	spot.spot_angle = 26.0
	spot.shadow_enabled = false
	chopper.add_child(spot)

	_helicopter = chopper
	_helicopter_rotor = main_rotor
	_helicopter_tail_rotor = tail_rotor
	_helicopter_spot = spot


func _update_cruisers(delta: float, target_pos: Vector3, target_vel: Vector3) -> bool:
	var detected := false
	var lead_sec := 0.8 if wanted_stars >= 2 else 0.3
	for entry in _cruisers:
		var cruiser := entry["node"] as DriftVehicleController
		if not is_instance_valid(cruiser):
			continue
		if cruiser.emp_stall_timer > 0.0:
			cruiser.set_ai_inputs(0.0, 0.0, true)
			continue

		var dist := cruiser.global_position.distance_to(target_pos)
		if dist <= detection_radius_m:
			detected = true

		var right_vec := Vector3.UP.cross(target_vel.normalized() if target_vel.length() > 1.0 else Vector3.FORWARD)
		var flank_offset := right_vec * float(entry["flank"]) * (1.0 if dist > 16.0 else 0.25)
		var aim_pos := target_pos + target_vel * lead_sec + flank_offset
		var to_aim := aim_pos - cruiser.global_position
		to_aim.y = 0.0

		var fwd := -cruiser.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var dir := to_aim.normalized() if to_aim.length() > 0.1 else fwd

		var cross_y := fwd.cross(dir).y
		var dot_f := fwd.dot(dir)
		var steer := clampf(cross_y * 2.4, -1.0, 1.0)
		if dot_f < 0.0:
			steer = 1.0 if cross_y >= 0.0 else -1.0

		var speed_mps := cruiser.linear_velocity.length()
		var stuck_t := float(entry["stuck_t"])
		if speed_mps < 1.1 and dist > 9.0:
			stuck_t += delta
		else:
			stuck_t = maxf(0.0, stuck_t - delta * 2.0)
		entry["stuck_t"] = stuck_t

		var throttle := 0.92 if wanted_stars >= 3 else 0.78
		var handbrake := false
		if stuck_t > 1.4 and stuck_t < 2.4:
			throttle = -0.85
			steer = -steer
		elif dist < 11.0 and wanted_stars < 3:
			throttle = 0.25
			handbrake = speed_mps > 8.0
		elif absf(steer) > 0.75 and speed_mps > 16.0:
			handbrake = true

		cruiser.set_ai_inputs(throttle, steer, handbrake)
	return detected


func _update_helicopter(delta: float, target_pos: Vector3) -> bool:
	if not is_instance_valid(_helicopter):
		return false
	_orbit_angle += delta * 0.45
	var desired := target_pos + Vector3(cos(_orbit_angle) * 26.0, 44.0, sin(_orbit_angle) * 26.0)
	_helicopter.global_position = _helicopter.global_position.lerp(desired, clampf(delta * 1.8, 0.0, 1.0))
	var look_pt := target_pos + Vector3(0.0, 1.2, 0.0)
	if _helicopter.global_position.distance_to(look_pt) > 1.0:
		_helicopter.look_at(look_pt, Vector3.UP)
	if is_instance_valid(_helicopter_rotor):
		_helicopter_rotor.rotate_y(delta * 26.0)
	if is_instance_valid(_helicopter_tail_rotor):
		_helicopter_tail_rotor.rotate_x(delta * 32.0)
	if is_instance_valid(_helicopter_spot):
		_helicopter_spot.look_at(look_pt, Vector3.UP)
	return _helicopter.global_position.distance_to(target_pos) <= helicopter_detection_radius_m


func _despawn_all_units() -> void:
	for entry in _cruisers:
		var c := entry["node"] as Node
		if is_instance_valid(c):
			c.queue_free()
	_cruisers.clear()
	if is_instance_valid(_helicopter):
		_helicopter.queue_free()
		_helicopter = null


func _sync_wanted_state(force: bool) -> void:
	if force or wanted_stars != _last_emitted_stars or absf(cooldown_progress - _last_emitted_cooldown) >= 0.03:
		_last_emitted_stars = wanted_stars
		_last_emitted_cooldown = cooldown_progress
		GameState.set_wanted_level(wanted_stars, cooldown_progress)
