extends CharacterBody3D
class_name PlayerController
## Third-person on-foot Hong Kong protagonist controller with vaulting, melee, gadgets, and F vehicle hijack.

const GADGETS := ["EMP Pulse", "Smoke Canister", "Boost Ram"]

@export var walk_speed: float = 5.2
@export var sprint_speed: float = 9.2
@export var jump_velocity: float = 6.2
@export var gravity: float = 18.0
@export var mouse_sensitivity: float = 0.0028
@export var hijack_range_m: float = 4.8

@onready var visuals: Node3D = $Visuals
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var vault_low_ray: RayCast3D = $Visuals/VaultLowRay
@onready var vault_high_ray: RayCast3D = $Visuals/VaultHighRay

var nearby_vehicle_prompt: String = ""
var selected_gadget_index: int = 0
var gadget_cooldown: float = 0.0
var smoke_stealth_timer: float = 0.0
var boost_ram_timer: float = 0.0
var melee_combo_step: int = 0
var melee_combo_timer: float = 0.0
var vault_timer: float = 0.0

var _yaw: float = 0.0
var _pitch: float = -0.25
var _active_vehicle: DriftVehicleController = null

var _limb_hips: Node3D = null
var _limb_torso: Node3D = null
var _limb_head: Node3D = null
var _limb_arm_l: Node3D = null
var _limb_arm_r: Node3D = null
var _limb_leg_l: Node3D = null
var _limb_leg_r: Node3D = null
var _hips_rest_y: float = 0.92
var _anim_time: float = 0.0
var _anim_state: String = "idle"
var _verify_t014: bool = false
var _verify_t014_frames: int = 0
var _verify_t014_done: bool = false
var _verify_t018: bool = false
var _verify_t018_frames: int = 0
var _verify_t018_done: bool = false


func _ready() -> void:
	add_to_group("player")
	collision_layer = GameState.LAYER_PLAYER
	collision_mask = (
		GameState.LAYER_WORLD_TERRAIN
		| GameState.LAYER_WORLD_BUILDINGS
		| GameState.LAYER_VEHICLES
		| GameState.LAYER_POLICE
		| GameState.LAYER_TRIGGERS
	)
	GameState.player_node = self
	_bind_limbs()
	var args := OS.get_cmdline_user_args()
	_verify_t014 = args.has("--verify-t014")
	_verify_t018 = args.has("--verify-t018")
	if camera != null:
		camera.current = true


func _bind_limbs() -> void:
	if visuals == null:
		return
	_limb_hips = visuals.find_child("Hips", true, false) as Node3D
	_limb_torso = visuals.find_child("Torso", true, false) as Node3D
	_limb_head = visuals.find_child("Head", true, false) as Node3D
	_limb_arm_l = visuals.find_child("Arm_L", true, false) as Node3D
	_limb_arm_r = visuals.find_child("Arm_R", true, false) as Node3D
	_limb_leg_l = visuals.find_child("Leg_L", true, false) as Node3D
	_limb_leg_r = visuals.find_child("Leg_R", true, false) as Node3D
	if _limb_hips != null:
		_hips_rest_y = _limb_hips.position.y


func _process(_delta: float) -> void:
	if (_verify_t014 and not _verify_t014_done) or (_verify_t018 and not _verify_t018_done):
		if is_physics_processing():
			if _verify_t014 and not _verify_t014_done:
				_verify_t014_frames += 1
				if _verify_t014_frames >= 12:
					_verify_t014_done = true
					_run_t014_verification()
			if _verify_t018 and not _verify_t018_done:
				_verify_t018_frames += 1
				if _verify_t018_frames >= 6:
					_verify_t018_done = true
					_run_t018_verification()


func active_gadget_name() -> String:
	return GADGETS[selected_gadget_index]


func _unhandled_input(event: InputEvent) -> void:
	if _active_vehicle != null:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - mm.relative.y * mouse_sensitivity, -1.05, 0.55)
		camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_1:
				selected_gadget_index = 0
			elif ke.keycode == KEY_2:
				selected_gadget_index = 1
			elif ke.keycode == KEY_3:
				selected_gadget_index = 2


func _physics_process(delta: float) -> void:
	if gadget_cooldown > 0.0:
		gadget_cooldown = maxf(0.0, gadget_cooldown - delta)
	if smoke_stealth_timer > 0.0:
		smoke_stealth_timer = maxf(0.0, smoke_stealth_timer - delta)
	if boost_ram_timer > 0.0:
		boost_ram_timer = maxf(0.0, boost_ram_timer - delta)
	if melee_combo_timer > 0.0:
		melee_combo_timer = maxf(0.0, melee_combo_timer - delta)
		if melee_combo_timer <= 0.0:
			melee_combo_step = 0

	if Input.is_action_just_pressed("interact_vehicle"):
		if _active_vehicle != null:
			exit_vehicle()
		else:
			var target := find_nearest_vehicle()
			if target != null:
				enter_vehicle(target)
		return

	if _active_vehicle != null:
		var seat := _active_vehicle.get_driver_seat()
		if seat != null:
			global_transform = seat.global_transform
			if visuals != null:
				visuals.position = Vector3(0.0, -0.86, 0.0)
				visuals.rotation = Vector3.ZERO
		_update_limb_animation(delta, 0.0, false, true)
		nearby_vehicle_prompt = ""
		return

	var nearest := find_nearest_vehicle()
	nearby_vehicle_prompt = "[F] Hijack %s" % nearest.display_name if nearest != null else ""

	if Input.is_action_just_pressed("gadget_use"):
		trigger_gadget()
	if Input.is_action_just_pressed("attack_primary"):
		perform_melee_combo()

	# Aim / Guard camera zoom
	if spring_arm != null:
		var target_len := 2.4 if Input.is_action_pressed("aim_secondary") else 4.2
		spring_arm.spring_length = lerpf(spring_arm.spring_length, target_len, clampf(delta * 10.0, 0.0, 1.0))

	if vault_timer > 0.0:
		vault_timer = maxf(0.0, vault_timer - delta)
		_update_limb_animation(delta, Vector2(velocity.x, velocity.z).length(), false, false)
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_dir := compute_camera_move_dir(input_vec)

	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	if boost_ram_timer > 0.0:
		speed *= 1.45

	if move_dir.length_squared() > 0.01:
		velocity.x = lerpf(velocity.x, move_dir.x * speed, clampf(delta * 12.0, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, move_dir.z * speed, clampf(delta * 12.0, 0.0, 1.0))
		var target_yaw := atan2(-move_dir.x, -move_dir.z)
		visuals.rotation.y = lerp_angle(visuals.rotation.y, target_yaw, clampf(delta * 12.0, 0.0, 1.0))
	else:
		velocity.x = move_toward(velocity.x, 0.0, delta * 24.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 24.0)

	if Input.is_action_just_pressed("jump_drift") and is_on_floor():
		if _can_vault():
			_start_vault()
		else:
			velocity.y = jump_velocity

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	_update_limb_animation(delta, horiz_speed, Input.is_action_pressed("sprint"), is_on_floor())
	move_and_slide()


func _update_limb_animation(delta: float, horiz_speed: float, sprinting: bool, on_floor: bool) -> void:
	_anim_time += delta
	var blend := clampf(delta * 14.0, 0.0, 1.0)
	var hips_y := _hips_rest_y
	var torso_rot := Vector3.ZERO
	var head_rot := Vector3.ZERO
	var arm_l_rot := Vector3.ZERO
	var arm_r_rot := Vector3.ZERO
	var leg_l_rot := Vector3.ZERO
	var leg_r_rot := Vector3.ZERO

	if _active_vehicle != null:
		_anim_state = "driving"
		var steer_twist := clampf(_active_vehicle._steer_angle, -0.6, 0.6) * 0.45
		torso_rot = Vector3(-0.10, 0.0, 0.0)
		head_rot = Vector3(0.05, steer_twist * 0.4, 0.0)
		arm_l_rot = Vector3(1.08 + steer_twist * 0.35, -0.22, -0.10)
		arm_r_rot = Vector3(1.08 - steer_twist * 0.35, 0.22, 0.10)
		leg_l_rot = Vector3(1.38, 0.06, 0.0)
		leg_r_rot = Vector3(1.38, -0.06, 0.0)
	elif melee_combo_timer > 0.35:
		_anim_state = "attack"
		var punch_pow := clampf((melee_combo_timer - 0.35) / 0.4, 0.0, 1.0)
		if melee_combo_step == 2:
			torso_rot = Vector3(-0.12, -0.35 * punch_pow, 0.0)
			arm_l_rot = Vector3(1.65 * punch_pow, 0.15, 0.0)
			arm_r_rot = Vector3(-0.45, 0.0, 0.15)
			leg_r_rot = Vector3(0.35, 0.0, 0.0)
			leg_l_rot = Vector3(-0.30, 0.0, 0.0)
		else:
			torso_rot = Vector3(-0.12, 0.38 * punch_pow, 0.0)
			arm_r_rot = Vector3(1.65 * punch_pow, -0.15, 0.0)
			arm_l_rot = Vector3(-0.45, 0.0, -0.15)
			leg_l_rot = Vector3(0.35, 0.0, 0.0)
			leg_r_rot = Vector3(-0.30, 0.0, 0.0)
	elif vault_timer > 0.0 or not on_floor:
		_anim_state = "vault" if vault_timer > 0.0 else "jump"
		torso_rot = Vector3(-0.26 if vault_timer > 0.0 else -0.08, 0.0, 0.0)
		arm_l_rot = Vector3(0.85, 0.0, -0.32)
		arm_r_rot = Vector3(0.65, 0.0, 0.32)
		leg_l_rot = Vector3(0.95, 0.0, 0.0)
		leg_r_rot = Vector3(-0.55, 0.0, 0.0)
	elif horiz_speed > 0.25:
		_anim_state = "sprint" if sprinting else "walk"
		var freq := 12.5 if sprinting else 7.6
		var amp := 0.85 if sprinting else 0.50
		var phase := _anim_time * freq
		var swing := sin(phase)
		hips_y = _hips_rest_y + absf(swing) * (0.05 if sprinting else 0.028)
		torso_rot = Vector3(-0.22 if sprinting else -0.07, -swing * 0.10, 0.0)
		head_rot = Vector3(0.10 if sprinting else 0.03, swing * 0.05, 0.0)
		leg_l_rot = Vector3(swing * amp, 0.0, 0.0)
		leg_r_rot = Vector3(-swing * amp, 0.0, 0.0)
		arm_l_rot = Vector3(-swing * amp * 0.90, 0.0, -0.08)
		arm_r_rot = Vector3(swing * amp * 0.90, 0.0, 0.08)
	else:
		_anim_state = "idle"
		var breath := sin(_anim_time * 2.1)
		torso_rot = Vector3(breath * 0.025, 0.0, 0.0)
		head_rot = Vector3(sin(_anim_time * 1.1) * 0.03, sin(_anim_time * 0.65) * 0.06, 0.0)
		arm_l_rot = Vector3(breath * 0.04, 0.0, -0.06)
		arm_r_rot = Vector3(-breath * 0.04, 0.0, 0.06)

	if _limb_hips != null:
		_limb_hips.position.y = lerpf(_limb_hips.position.y, hips_y, blend)
	if _limb_torso != null:
		_limb_torso.rotation = _limb_torso.rotation.lerp(torso_rot, blend)
	if _limb_head != null:
		_limb_head.rotation = _limb_head.rotation.lerp(head_rot, blend)
	if _limb_arm_l != null:
		_limb_arm_l.rotation = _limb_arm_l.rotation.lerp(arm_l_rot, blend)
	if _limb_arm_r != null:
		_limb_arm_r.rotation = _limb_arm_r.rotation.lerp(arm_r_rot, blend)
	if _limb_leg_l != null:
		_limb_leg_l.rotation = _limb_leg_l.rotation.lerp(leg_l_rot, blend)
	if _limb_leg_r != null:
		_limb_leg_r.rotation = _limb_leg_r.rotation.lerp(leg_r_rot, blend)


func compute_camera_move_dir(input_vec: Vector2) -> Vector3:
	if input_vec.length_squared() < 0.0001:
		return Vector3.ZERO
	var cam_basis := camera_pivot.global_transform.basis if camera_pivot != null else global_transform.basis
	var fwd := Vector3(-cam_basis.z.x, 0.0, -cam_basis.z.z)
	if fwd.length_squared() > 0.0001:
		fwd = fwd.normalized()
	else:
		fwd = Vector3(0.0, 0.0, -1.0)
	var right := Vector3(cam_basis.x.x, 0.0, cam_basis.x.z)
	if right.length_squared() > 0.0001:
		right = right.normalized()
	else:
		right = Vector3(1.0, 0.0, 0.0)
	var move_dir := right * input_vec.x - fwd * input_vec.y
	return move_dir.normalized() if move_dir.length_squared() > 0.0001 else Vector3.ZERO


func _can_vault() -> bool:
	return (
		vault_low_ray != null
		and vault_high_ray != null
		and vault_low_ray.is_colliding()
		and not vault_high_ray.is_colliding()
	)


func _start_vault() -> void:
	vault_timer = 0.34
	var fwd := -visuals.global_transform.basis.z
	velocity = fwd * 6.0 + Vector3(0.0, 4.8, 0.0)


func perform_melee_combo() -> void:
	melee_combo_step = (melee_combo_step % 3) + 1
	melee_combo_timer = 0.75
	var fwd := -visuals.global_transform.basis.z
	velocity.x += fwd.x * 3.5
	velocity.z += fwd.z * 3.5


func trigger_gadget() -> int:
	if gadget_cooldown > 0.0:
		return 0
	var gname := active_gadget_name()
	if gname == "EMP Pulse":
		gadget_cooldown = 8.0
		var affected := 0
		for node in get_tree().get_nodes_in_group("vehicles"):
			var v := node as DriftVehicleController
			if v != null and v != _active_vehicle and v.global_position.distance_to(global_position) <= 18.0:
				v.apply_emp_stall(4.0)
				affected += 1
		return affected
	elif gname == "Smoke Canister":
		gadget_cooldown = 10.0
		smoke_stealth_timer = 6.0
		return 1
	else:
		gadget_cooldown = 6.0
		boost_ram_timer = 3.0
		return 1


func find_nearest_vehicle() -> DriftVehicleController:
	var best: DriftVehicleController = null
	var best_dist := hijack_range_m
	for node in get_tree().get_nodes_in_group("vehicles"):
		var v := node as DriftVehicleController
		if v == null:
			continue
		var d := v.global_position.distance_to(global_position)
		if d < best_dist:
			best_dist = d
			best = v
	return best


func enter_vehicle(vehicle: DriftVehicleController) -> bool:
	if vehicle == null or _active_vehicle == vehicle:
		return false
	_active_vehicle = vehicle
	nearby_vehicle_prompt = ""
	if collision_shape != null:
		collision_shape.disabled = true
	visible = true
	velocity = Vector3.ZERO
	if camera != null:
		camera.current = false
	var seat := vehicle.get_driver_seat()
	if seat != null:
		global_transform = seat.global_transform
	if visuals != null:
		visuals.position = Vector3(0.0, -0.86, 0.0)
		visuals.rotation = Vector3.ZERO
	_update_limb_animation(0.2, 0.0, false, true)
	vehicle.set_driver(self)
	GameState.set_player_vehicle(vehicle)
	return true


func exit_vehicle() -> bool:
	if _active_vehicle == null:
		return false
	var vehicle := _active_vehicle
	var seat := vehicle.get_driver_seat()
	var exit_pos := vehicle.global_position + vehicle.global_transform.basis.x * 2.1 + Vector3(0.0, 0.3, 0.0)
	if seat != null:
		exit_pos = seat.global_position + vehicle.global_transform.basis.x * 1.45 + Vector3(0.0, 0.2, 0.0)

	var exit_yaw := vehicle.global_rotation.y
	vehicle.set_driver(null)
	_active_vehicle = null
	global_position = exit_pos
	global_rotation = Vector3.ZERO
	_yaw = exit_yaw
	if camera_pivot != null:
		camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	if visuals != null:
		visuals.position = Vector3.ZERO
		visuals.rotation = Vector3(0.0, _yaw, 0.0)
	visible = true
	if collision_shape != null:
		collision_shape.disabled = false
	if camera != null:
		camera.current = true
	GameState.set_player_vehicle(null)
	return true


func _has_primitive_capsule_or_sphere(node: Node) -> bool:
	if node is MeshInstance3D:
		var m := (node as MeshInstance3D).mesh
		if m is CapsuleMesh or m is SphereMesh:
			return true
	for child in node.get_children():
		if _has_primitive_capsule_or_sphere(child):
			return true
	return false


func _run_t014_verification() -> void:
	for char_path in [
		"res://assets/characters/hk_protagonist.glb",
		"res://assets/characters/hk_ped_suit.glb",
		"res://assets/characters/hk_ped_casual.glb",
		"res://assets/characters/hk_ped_streetwear.glb",
	]:
		var ps := load(char_path) as PackedScene
		assert(ps != null, "Missing Blender character GLB: " + char_path)

	assert(not _has_primitive_capsule_or_sphere(visuals), "Player Visuals must not contain CapsuleMesh/SphereMesh")
	var limbs := [_limb_hips, _limb_torso, _limb_head, _limb_arm_l, _limb_arm_r, _limb_leg_l, _limb_leg_r]
	for limb in limbs:
		assert(limb != null, "Missing articulated protagonist limb")

	# Exercise procedural animation poses
	_update_limb_animation(0.1, 0.0, false, true)
	assert(_anim_state == "idle", "Expected idle state")
	_update_limb_animation(0.15, 4.5, false, true)
	assert(_anim_state == "walk", "Expected walk state")
	_update_limb_animation(0.15, 9.0, true, true)
	assert(_anim_state == "sprint", "Expected sprint state")
	perform_melee_combo()
	_update_limb_animation(0.1, 0.0, false, true)
	assert(_anim_state == "attack", "Expected attack state")
	melee_combo_timer = 0.0

	# Verify PedestrianManager uses 3 GLB variants with animated limbs & rain umbrellas
	var ped_mgr := get_tree().get_first_node_in_group("pedestrian_manager") as PedestrianManager
	assert(ped_mgr != null, "Missing PedestrianManager")
	assert(ped_mgr._pool.size() > 0, "Pedestrian pool is empty")
	var variant_seen := {}
	for slot in ped_mgr._pool:
		var p_node := slot["node"] as Node3D
		assert(not _has_primitive_capsule_or_sphere(p_node), "Pedestrian still uses primitive capsule/sphere")
		assert(slot["leg_l"] != null and slot["leg_r"] != null and slot["umbrella"] != null, "Pedestrian missing limbs/umbrella")
		variant_seen[int(slot.get("variant", -1))] = true
	assert(variant_seen.size() == 3, "Expected 3 pedestrian variants, got %d" % variant_seen.size())

	var prev_rain := GameState.rain_intensity
	GameState.rain_intensity = 0.85
	ped_mgr._physics_process(0.05)
	assert((ped_mgr._pool[0]["umbrella"] as Node3D).visible, "Umbrella should be visible during rain")
	GameState.rain_intensity = 0.0
	ped_mgr._physics_process(0.05)
	assert(not (ped_mgr._pool[0]["umbrella"] as Node3D).visible, "Umbrella should hide in dry weather")
	GameState.rain_intensity = prev_rain

	# Verify all 4 vehicle presets have polished lighting, wheels, and smoke
	var vehicles := get_tree().get_nodes_in_group("vehicles")
	var presets_checked := {}
	var taxi_ref: DriftVehicleController = null
	for vnode in vehicles:
		var v := vnode as DriftVehicleController
		if v == null:
			continue
		if presets_checked.has(v.vehicle_preset):
			continue
		presets_checked[v.vehicle_preset] = true
		assert(v._headlight_spots.size() == 2, "Missing SpotLight3D headlights on " + v.vehicle_preset)
		assert(v._taillight_mats.size() == 2 and v._brake_glow_light != null, "Missing taillight/brake bloom on " + v.vehicle_preset)
		assert(v._wheels.size() == 4, "Missing 4 wheels on " + v.vehicle_preset)
		assert(v._smoke_particles.size() == 2, "Missing rear drift smoke GPUParticles3D on " + v.vehicle_preset)
		v.set_headlights(true)
		assert(v._headlight_spots[0].visible, "Headlight spot failed to activate")
		if v.vehicle_preset == "taxi":
			taxi_ref = v
			assert(v._taxi_roof_light != null, "Missing glowing HK Taxi roof sign")
		elif v.vehicle_preset == "police":
			assert(v._police_red_light != null and v._police_blue_light != null, "Missing Police OmniLight3D lightbar")
			v.set_siren_active(true)
			v._physics_process(0.08)
			assert(v._police_red_light.light_energy > 1.0 or v._police_blue_light.light_energy > 1.0, "Police lightbar did not flash")
			v.set_siren_active(false)

	assert(presets_checked.size() >= 4 and taxi_ref != null, "Expected all 4 HK vehicle presets")
	assert(enter_vehicle(taxi_ref), "Failed to seat protagonist in taxi")
	assert(_anim_state == "driving", "Expected driving pose inside DriverSeat")
	assert(exit_vehicle(), "Failed to exit taxi")

	print("T014_CHARACTERS_VEHICLES_OK protagonist_limbs=7 ped_variants=3 vehicles_polished=%d" % presets_checked.size())
	get_tree().quit(0)


func _run_t018_verification() -> void:
	# 1. Test 180-deg rotated car enter -> exit -> W forward movement
	var vehicles := get_tree().get_nodes_in_group("vehicles")
	assert(not vehicles.is_empty(), "Missing vehicles for T018 check")
	var taxi := vehicles[0] as DriftVehicleController
	assert(taxi != null, "Expected DriftVehicleController")
	var orig_rot := taxi.global_rotation
	taxi.global_rotation = Vector3(0.0, PI, 0.0)
	assert(enter_vehicle(taxi), "Failed to enter rotated vehicle")
	assert(exit_vehicle(), "Failed to exit rotated vehicle")
	assert(global_rotation.length() < 0.01, "Player global_rotation must stay zeroed after exit")
	assert(absf(angle_difference(_yaw, PI)) < 0.05, "Player _yaw should inherit car heading PI")
	assert(absf(angle_difference(camera_pivot.rotation.y, PI)) < 0.05, "CameraPivot yaw should match exit heading PI")
	assert(absf(angle_difference(visuals.rotation.y, PI)) < 0.05, "Visuals yaw should match exit heading PI")

	var cam_fwd_xz := Vector3(-camera_pivot.global_transform.basis.z.x, 0.0, -camera_pivot.global_transform.basis.z.z).normalized()
	var w_move_dir := compute_camera_move_dir(Vector2(0.0, -1.0))
	var forward_dot := w_move_dir.dot(cam_fwd_xz)
	assert(forward_dot > 0.95, "W moved wrong direction after 180-deg car exit (dot=%.3f)" % forward_dot)
	taxi.global_rotation = orig_rot

	# 2. Verify all 3 Poly Haven HDRIs & 15 PBR maps load cleanly
	var hdri_count := 0
	for hp in [
		"res://assets/hdri/hk_sky_day.hdr",
		"res://assets/hdri/hk_sky_sunset.hdr",
		"res://assets/hdri/hk_sky_night.hdr",
	]:
		var htex := load(hp) as Texture2D
		assert(htex != null, "Missing Poly Haven HDRI: " + hp)
		hdri_count += 1

	var pbr_count := 0
	for prefix in ["asphalt", "paving", "plaza", "cliff", "forest"]:
		for suffix in ["albedo", "normal", "roughness"]:
			var tp := "res://assets/textures/polyhaven/%s_%s.jpg" % [prefix, suffix]
			var ptex := load(tp) as Texture2D
			assert(ptex != null, "Missing Poly Haven PBR map: " + tp)
			pbr_count += 1

	# 3. Verify PanoramaSkyMaterial switches cleanly across Day/Sunset/Night
	var scene := get_tree().current_scene
	var we := scene.get_node_or_null("EnvironmentRoot/HKEnvironmentRig/WorldEnvironment") as WorldEnvironment
	var rig := scene.get_node_or_null("EnvironmentRoot/HKEnvironmentRig") as TimeOfDayController
	assert(we != null and we.environment != null and we.environment.sky != null, "Missing WorldEnvironment sky")
	var pano := we.environment.sky.sky_material as PanoramaSkyMaterial
	assert(pano != null, "Expected PanoramaSkyMaterial on WorldEnvironment")
	assert(rig != null, "Missing TimeOfDayController")
	rig.set_preset_day()
	var day_tex := pano.panorama
	rig.set_preset_sunset()
	var sunset_tex := pano.panorama
	rig.set_preset_rainy_midnight()
	var night_tex := pano.panorama
	assert(day_tex != sunset_tex and sunset_tex != night_tex, "HDRI panorama should switch across day/sunset/night")

	print("T018_CAR_EXIT_AND_PBR_OK dot=%.3f hdris=%d pbr_maps=%d" % [forward_dot, hdri_count, pbr_count])
	get_tree().quit(0)
