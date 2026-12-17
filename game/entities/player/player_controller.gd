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
	if camera != null:
		camera.current = true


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
			global_position = seat.global_position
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
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam_basis := Basis(Vector3.UP, _yaw)
	var move_dir := (cam_basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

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

	move_and_slide()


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
	visible = false
	velocity = Vector3.ZERO
	if camera != null:
		camera.current = false
	var seat := vehicle.get_driver_seat()
	if seat != null:
		global_position = seat.global_position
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

	vehicle.set_driver(null)
	_active_vehicle = null
	global_position = exit_pos
	visible = true
	if collision_shape != null:
		collision_shape.disabled = false
	if camera != null:
		camera.current = true
	GameState.set_player_vehicle(null)
	return true
