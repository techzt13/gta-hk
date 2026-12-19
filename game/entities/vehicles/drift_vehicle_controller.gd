extends RigidBody3D
class_name DriftVehicleController
## Raycast-suspension arcade-sim drift vehicle controller compatible with T004 vehicle GLBs.

const PRESETS := {
	"taxi": {
		"model": "res://assets/vehicles/HK_Urban_Taxi.glb",
		"name": "HK Urban Taxi",
		"mass": 1420.0,
		"engine_force": 11500.0,
		"max_speed_mps": 44.0,
		"steer_max_deg": 31.0,
		"rear_grip_normal": 8.2,
		"rear_grip_drift": 2.3,
		"drift_yaw_assist": 4200.0,
		"nitro_force": 9500.0,
	},
	"minibus": {
		"model": "res://assets/vehicles/Green_Minibus.glb",
		"name": "Green Minibus",
		"mass": 2450.0,
		"engine_force": 14800.0,
		"max_speed_mps": 37.0,
		"steer_max_deg": 28.0,
		"rear_grip_normal": 7.6,
		"rear_grip_drift": 2.8,
		"drift_yaw_assist": 5200.0,
		"nitro_force": 11000.0,
	},
	"tuner": {
		"model": "res://assets/vehicles/JDM_Street_Tuner.glb",
		"name": "JDM Street Tuner",
		"mass": 1280.0,
		"engine_force": 14200.0,
		"max_speed_mps": 54.0,
		"steer_max_deg": 34.0,
		"rear_grip_normal": 9.0,
		"rear_grip_drift": 2.0,
		"drift_yaw_assist": 4800.0,
		"nitro_force": 12500.0,
	},
	"police": {
		"model": "res://assets/vehicles/HK_Police_Cruiser.glb",
		"name": "HK Police Cruiser",
		"mass": 1520.0,
		"engine_force": 13500.0,
		"max_speed_mps": 49.0,
		"steer_max_deg": 32.0,
		"rear_grip_normal": 8.8,
		"rear_grip_drift": 2.6,
		"drift_yaw_assist": 4300.0,
		"nitro_force": 10500.0,
	},
}

const MAX_SKID_SEGMENTS := 120

@export_enum("taxi", "minibus", "tuner", "police") var vehicle_preset: String = "taxi"
@export var model_scene_path: String = ""
@export var is_police: bool = false
@export var display_name: String = ""

@export var rest_length: float = 0.24
@export var stiffness: float = 28000.0
@export var damping: float = 3400.0
@export var engine_force: float = 11500.0
@export var max_speed_mps: float = 44.0
@export var steer_max_deg: float = 31.0
@export var front_grip: float = 9.5
@export var rear_grip_normal: float = 8.2
@export var rear_grip_drift: float = 2.3
@export var drift_yaw_assist: float = 4200.0
@export var nitro_force: float = 9500.0

var driver: Node3D = null
var headlights_on: bool = false
var siren_active: bool = false
var camera_mode: int = 0  # 0=close, 1=wide, 2=hood
var nitro_charge: float = 0.35
var is_drifting: bool = false
var is_boosting: bool = false
var emp_stall_timer: float = 0.0

var _ai_throttle: float = 0.0
var _ai_steer: float = 0.0
var _ai_handbrake: bool = false
var _use_ai_inputs: bool = false
var _input_override_active: bool = false

var _model_root: Node3D = null
var _chassis: MeshInstance3D = null
var _driver_seat: Node3D = null
var _wheels: Array[Dictionary] = []
var _headlight_spots: Array[SpotLight3D] = []
var _headlight_mats: Array[StandardMaterial3D] = []
var _taillight_mats: Array[StandardMaterial3D] = []
var _beacon_red: StandardMaterial3D = null
var _beacon_blue: StandardMaterial3D = null
var _light_effects: Node3D = null
var _brake_glow_light: OmniLight3D = null
var _taxi_roof_light: OmniLight3D = null
var _taxi_roof_mat: StandardMaterial3D = null
var _police_red_light: OmniLight3D = null
var _police_blue_light: OmniLight3D = null
var _headlights_manual_override: bool = false
var _chase_rig: Node3D = null
var _chase_camera: Camera3D = null
var _smoke_particles: Array[GPUParticles3D] = []
var _skid_mesh: ImmediateMesh = null
var _skid_segments: Array[Dictionary] = []
var _prev_rear_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _prev_rear_grounded: Array[bool] = [false, false]
var _steer_angle: float = 0.0
var _wheel_spin: float = 0.0
var _beacon_phase: float = 0.0


func _ready() -> void:
	_apply_preset()
	add_to_group("vehicles")
	if is_police:
		add_to_group("police_units")

	can_sleep = false
	continuous_cd = true
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.28, 0.0)

	collision_layer = GameState.LAYER_POLICE if is_police else GameState.LAYER_VEHICLES
	collision_mask = (
		GameState.LAYER_WORLD_TERRAIN
		| GameState.LAYER_WORLD_BUILDINGS
		| GameState.LAYER_WATER
		| GameState.LAYER_VEHICLES
		| GameState.LAYER_POLICE
		| GameState.LAYER_TRIGGERS
	)

	_setup_model_and_nodes()
	_setup_chase_camera()
	_setup_skid_trail()

	if EventBus != null:
		EventBus.time_of_day_changed.connect(_on_time_of_day_changed)
	_on_time_of_day_changed(GameState.time_of_day_hour, GameState.time_phase)

	if is_police:
		set_siren_active(false)


func _apply_preset() -> void:
	if not PRESETS.has(vehicle_preset):
		return
	var cfg: Dictionary = PRESETS[vehicle_preset]
	if model_scene_path.is_empty():
		model_scene_path = str(cfg["model"])
	if display_name.is_empty():
		display_name = str(cfg["name"])
	mass = float(cfg["mass"])
	engine_force = float(cfg["engine_force"])
	max_speed_mps = float(cfg["max_speed_mps"])
	steer_max_deg = float(cfg["steer_max_deg"])
	rear_grip_normal = float(cfg["rear_grip_normal"])
	rear_grip_drift = float(cfg["rear_grip_drift"])
	drift_yaw_assist = float(cfg["drift_yaw_assist"])
	nitro_force = float(cfg["nitro_force"])
	if vehicle_preset == "police":
		is_police = true


func _setup_model_and_nodes() -> void:
	_model_root = get_node_or_null("ModelRoot") as Node3D
	if _model_root == null:
		_model_root = Node3D.new()
		_model_root.name = "ModelRoot"
		add_child(_model_root)

	if _model_root.get_child_count() == 0 and not model_scene_path.is_empty():
		var inst := _instantiate_model(model_scene_path)
		if inst != null:
			_model_root.add_child(inst)

	var model_root_node: Node = _model_root.get_child(0) if _model_root.get_child_count() > 0 else _model_root
	_chassis = model_root_node.get_node_or_null("Chassis") as MeshInstance3D
	_driver_seat = model_root_node.get_node_or_null("DriverSeat") as Node3D

	if _driver_seat == null:
		_driver_seat = Node3D.new()
		_driver_seat.name = "DriverSeat"
		_driver_seat.position = Vector3(0.4, 0.55, -0.25)
		_model_root.add_child(_driver_seat)

	_ensure_collision_shape()

	_light_effects = get_node_or_null("LightEffects") as Node3D
	if _light_effects == null:
		_light_effects = Node3D.new()
		_light_effects.name = "LightEffects"
		add_child(_light_effects)

	# Discover light materials
	if _chassis != null and _chassis.mesh != null:
		for i in range(_chassis.mesh.get_surface_count()):
			var mat := _chassis.get_active_material(i) as StandardMaterial3D
			if mat == null:
				continue
			if mat.resource_name == "BeaconRed":
				_beacon_red = mat.duplicate() as StandardMaterial3D
				_beacon_red.emission_enabled = true
				_beacon_red.emission = Color(1.0, 0.03, 0.04)
				_chassis.set_surface_override_material(i, _beacon_red)
			elif mat.resource_name == "BeaconBlue":
				_beacon_blue = mat.duplicate() as StandardMaterial3D
				_beacon_blue.emission_enabled = true
				_beacon_blue.emission = Color(0.04, 0.19, 1.0)
				_chassis.set_surface_override_material(i, _beacon_blue)
			elif mat.resource_name == "TaxiSign":
				_taxi_roof_mat = mat.duplicate() as StandardMaterial3D
				_taxi_roof_mat.emission_enabled = true
				_taxi_roof_mat.emission = Color(1.0, 0.72, 0.35)
				_taxi_roof_mat.emission_texture = mat.albedo_texture
				_chassis.set_surface_override_material(i, _taxi_roof_mat)

	for lname in ["Headlight_L", "Headlight_R"]:
		var hl := model_root_node.get_node_or_null(lname) as MeshInstance3D
		if hl != null:
			if hl.mesh != null and hl.mesh.get_surface_count() > 0:
				var m := hl.get_active_material(0)
				if m is StandardMaterial3D:
					var dup := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.emission_enabled = true
					dup.emission = Color(1.0, 0.96, 0.86)
					hl.set_surface_override_material(0, dup)
					_headlight_mats.append(dup)
			var spot := SpotLight3D.new()
			spot.name = "%s_Spot" % lname
			spot.position = hl.position + Vector3(0.0, 0.04, -0.18)
			spot.rotation_degrees = Vector3(-6.0, 0.0, 0.0)
			spot.spot_range = 48.0
			spot.spot_angle = 40.0
			spot.spot_attenuation = 1.15
			spot.light_energy = 5.5
			spot.light_color = Color(1.0, 0.96, 0.86)
			spot.visible = false
			_light_effects.add_child(spot)
			_headlight_spots.append(spot)

	for tname in ["Taillight_L", "Taillight_R"]:
		var tl := model_root_node.get_node_or_null(tname) as MeshInstance3D
		if tl != null and tl.mesh != null and tl.mesh.get_surface_count() > 0:
			var m := tl.get_active_material(0)
			if m is StandardMaterial3D:
				var dup := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				dup.emission_enabled = true
				dup.emission = Color(1.0, 0.08, 0.06)
				tl.set_surface_override_material(0, dup)
				_taillight_mats.append(dup)

	_brake_glow_light = OmniLight3D.new()
	_brake_glow_light.name = "BrakeGlowLight"
	var tail := model_root_node.get_node_or_null("Taillight_L") as Node3D
	if tail:
		_brake_glow_light.position = Vector3(0.0, tail.position.y, tail.position.z + 0.28)
	var roof_y := _chassis.get_aabb().end.y if _chassis else 1.65
	_brake_glow_light.light_color = Color(1.0, 0.10, 0.08)
	_brake_glow_light.omni_range = 4.2
	_brake_glow_light.light_energy = 0.0
	_light_effects.add_child(_brake_glow_light)

	if vehicle_preset == "taxi":
		_taxi_roof_light = OmniLight3D.new()
		_taxi_roof_light.name = "TaxiRoofLight"
		_taxi_roof_light.position = Vector3(0.0, roof_y + 0.12, -0.03)
		_taxi_roof_light.light_color = Color(1.0, 0.72, 0.28)
		_taxi_roof_light.omni_range = 4.8
		_taxi_roof_light.light_energy = 1.6
		_light_effects.add_child(_taxi_roof_light)

	if is_police:
		_police_red_light = OmniLight3D.new()
		_police_red_light.name = "PoliceBeaconRedLight"
		_police_red_light.position = Vector3(-0.38, roof_y + 0.06, 0.20)
		_police_red_light.light_color = Color(1.0, 0.06, 0.12)
		_police_red_light.omni_range = 16.0
		_police_red_light.light_energy = 0.0
		_light_effects.add_child(_police_red_light)

		_police_blue_light = OmniLight3D.new()
		_police_blue_light.name = "PoliceBeaconBlueLight"
		_police_blue_light.position = Vector3(0.38, roof_y + 0.06, 0.20)
		_police_blue_light.light_color = Color(0.10, 0.48, 1.0)
		_police_blue_light.omni_range = 16.0
		_police_blue_light.light_energy = 0.0
		_light_effects.add_child(_police_blue_light)

	set_headlights(false)

	# Setup 4 wheel raycasts + rear tire smoke particles
	var wheel_specs := [
		["Wheel_FL", true, true],
		["Wheel_FR", true, false],
		["Wheel_RL", false, false],
		["Wheel_RR", false, false],
	]
	for ws in wheel_specs:
		var wname: String = ws[0]
		var is_front: bool = ws[1]
		var wnode := model_root_node.get_node_or_null(wname) as MeshInstance3D
		if wnode != null:
			wnode.rotation_order = EULER_ORDER_YXZ
		var wpos := wnode.position if wnode != null else Vector3(0.85 if wname.ends_with("R") else -0.85, 0.34, -1.35 if is_front else 1.35)
		var wradius := wnode.position.y if (wnode != null and wnode.position.y > 0.1) else 0.34

		var ray := RayCast3D.new()
		ray.name = "%s_Ray" % wname
		ray.position = Vector3(wpos.x, wpos.y + 0.18, wpos.z)
		ray.target_position = Vector3(0.0, -(wradius + rest_length + 0.18), 0.0)
		ray.enabled = true
		ray.collision_mask = GameState.LAYER_WORLD_TERRAIN | GameState.LAYER_WORLD_BUILDINGS
		add_child(ray)

		_wheels.append({
			"name": wname,
			"node": wnode,
			"ray": ray,
			"rest_pos": wpos,
			"radius": wradius,
			"is_front": is_front,
			"prev_comp": 0.0,
			"spin": 0.0,
		})

		if not is_front:
			var smoke := _create_tire_smoke_emitter(wname)
			smoke.position = Vector3(wpos.x, 0.08, wpos.z)
			add_child(smoke)
			_smoke_particles.append(smoke)


func _instantiate_model(res_path: String) -> Node3D:
	if ResourceLoader.exists(res_path, "PackedScene"):
		var packed := load(res_path) as PackedScene
		if packed != null:
			return packed.instantiate() as Node3D
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path) or FileAccess.file_exists(res_path):
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		if gltf.append_from_file(abs_path, state) == OK:
			return gltf.generate_scene(state) as Node3D
	return null


func _ensure_collision_shape() -> void:
	var existing := get_node_or_null("CollisionShape3D") as CollisionShape3D
	var shape_size := Vector3(1.85, 1.15, 4.65)
	var shape_center := Vector3(0.0, 0.78, 0.0)
	if _chassis != null and _chassis.mesh != null:
		var aabb := _chassis.get_aabb()
		if aabb.has_volume():
			shape_size = Vector3(maxf(1.5, aabb.size.x * 0.94), maxf(0.85, aabb.size.y * 0.86), maxf(3.2, aabb.size.z * 0.95))
			shape_center = Vector3(aabb.get_center().x, maxf(0.65, aabb.get_center().y + 0.08), aabb.get_center().z)
	if existing == null:
		existing = CollisionShape3D.new()
		existing.name = "CollisionShape3D"
		add_child(existing)
	# Each preset needs its own bounds, not the shared scene subresource.
	var box := BoxShape3D.new()
	existing.shape = box
	box.size = shape_size
	existing.position = shape_center


func _create_tire_smoke_emitter(wname: String) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.name = "%s_Smoke" % wname
	gp.emitting = false
	gp.amount = 36
	gp.lifetime = 0.75
	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0.0, 1.0, 0.65)
	pmat.spread = 32.0
	pmat.initial_velocity_min = 0.9
	pmat.initial_velocity_max = 2.6
	pmat.gravity = Vector3(0.0, 1.3, 0.0)
	pmat.scale_min = 0.42
	pmat.scale_max = 1.25
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.88, 0.90, 0.94, 0.45), Color(0.84, 0.86, 0.90, 0.0)])
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	pmat.color_ramp = grad_tex
	gp.process_material = pmat
	var quad := QuadMesh.new()
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smat.vertex_color_use_as_albedo = true
	smat.albedo_color = Color(0.88, 0.90, 0.94, 0.45)
	quad.material = smat
	quad.size = Vector2(0.55, 0.55)
	gp.draw_pass_1 = quad
	return gp


func _setup_chase_camera() -> void:
	_chase_rig = get_node_or_null("ChaseCameraRig") as Node3D
	if _chase_rig == null:
		_chase_rig = Node3D.new()
		_chase_rig.name = "ChaseCameraRig"
		add_child(_chase_rig)
	_chase_camera = _chase_rig.get_node_or_null("Camera3D") as Camera3D
	if _chase_camera == null:
		_chase_camera = Camera3D.new()
		_chase_camera.name = "Camera3D"
		_chase_rig.add_child(_chase_camera)
	_chase_camera.far = 4000.0
	_chase_camera.current = false


func _setup_skid_trail() -> void:
	var skid_mi := MeshInstance3D.new()
	skid_mi.name = "SkidTrail"
	skid_mi.top_level = true
	_skid_mesh = ImmediateMesh.new()
	skid_mi.mesh = _skid_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.06, 0.06, 0.07, 0.65)
	skid_mi.material_override = mat
	add_child(skid_mi)


func _on_time_of_day_changed(_hour: float, phase_name: String) -> void:
	var is_dark := phase_name != "day"
	if not _headlights_manual_override and driver != null:
		set_headlights(is_dark)
	if _taxi_roof_light != null:
		_taxi_roof_light.light_energy = 1.9 if is_dark else 0.45
	if _taxi_roof_mat != null:
		_taxi_roof_mat.emission_energy_multiplier = 3.8 if is_dark else 0.8


func set_driver(driver_node: Node3D) -> void:
	driver = driver_node
	_use_ai_inputs = false
	_input_override_active = false
	_headlights_manual_override = false
	if driver != null:
		set_headlights(GameState.time_phase != "day" or driver != null)
		if _chase_camera != null:
			_chase_camera.current = true
	else:
		_ai_throttle = 0.0
		_ai_steer = 0.0
		_ai_handbrake = false
		if _chase_camera != null:
			_chase_camera.current = false


func get_driver_seat() -> Node3D:
	return _driver_seat


func get_speed_kph() -> float:
	return linear_velocity.length() * 3.6


func apply_emp_stall(duration_sec: float) -> void:
	emp_stall_timer = maxf(emp_stall_timer, duration_sec)
	set_siren_active(false)


func set_ai_inputs(throttle: float, steer: float, handbrake: bool) -> void:
	_use_ai_inputs = true
	_ai_throttle = clampf(throttle, -1.0, 1.0)
	_ai_steer = clampf(steer, -1.0, 1.0)
	_ai_handbrake = handbrake


func set_input_override(active: bool, throttle: float = 0.0, steer: float = 0.0, handbrake: bool = false) -> void:
	_input_override_active = active
	_ai_throttle = clampf(throttle, -1.0, 1.0)
	_ai_steer = clampf(steer, -1.0, 1.0)
	_ai_handbrake = handbrake


func set_headlights(enabled: bool) -> void:
	headlights_on = enabled
	for spot in _headlight_spots:
		spot.visible = enabled
	for hmat in _headlight_mats:
		hmat.emission_energy_multiplier = 4.6 if enabled else 0.25


func set_siren_active(active: bool) -> void:
	siren_active = active
	if not active:
		if _beacon_red != null:
			_beacon_red.emission_energy_multiplier = 0.2
		if _beacon_blue != null:
			_beacon_blue.emission_energy_multiplier = 0.2
		if _police_red_light != null:
			_police_red_light.light_energy = 0.0
		if _police_blue_light != null:
			_police_blue_light.light_energy = 0.0


func _steer_player(input_axis: float, speed: float, handbrake: bool, delta: float) -> float:
	# Preserve parking lock. Above 18 km/h taper lock and key response together.
	var excess := maxf(speed - 5.0, 0.0)
	var taper := 0.01 + 0.006 * smoothstep(25.0, 40.0, speed)
	var lock_fraction := (1.35 if handbrake else 1.0) / (1.0 + taper * excess * excess)
	var limit := deg_to_rad(steer_max_deg) * minf(1.0, lock_fraction)
	var target := input_axis * limit
	if target * _steer_angle < 0.0:
		target = 0.0  # Centre first instead of applying the faster return rate across zero.
	var unwind := absf(target) < absf(_steer_angle)
	var rate := maxf(1.2, limit * 6.0) if unwind else limit * 2.8
	_steer_angle = move_toward(_steer_angle, target, delta * rate)
	return clampf(_steer_angle / maxf(limit, 0.001), -1.0, 1.0)


func _stabilize_yaw(up: Vector3, neutral: bool, handbrake: bool, speed: float) -> void:
	# Damp only yaw, in proportion to this chassis's inertia. Leave pitch and roll alone.
	var inverse_inertia := up.dot(get_inverse_inertia_tensor() * up)
	if inverse_inertia <= 0.0:
		return
	var yaw := angular_velocity.dot(up)
	var ceiling := 1.55 if handbrake else lerpf(1.65, 0.65, smoothstep(5.0, 25.0, speed))
	var excess := yaw - clampf(yaw, -ceiling, ceiling)
	var correction := excess * 24.0
	if neutral:
		correction += (yaw - excess) * 6.0
	apply_torque(-up * correction / inverse_inertia)


func _physics_process(delta: float) -> void:
	if emp_stall_timer > 0.0:
		emp_stall_timer = maxf(0.0, emp_stall_timer - delta)

	var throttle := 0.0
	var steer_in := 0.0
	var handbrake := false
	var boost_req := false

	var automated := _input_override_active or (_use_ai_inputs and driver == null)
	if automated:
		throttle = _ai_throttle
		steer_in = _ai_steer
		handbrake = _ai_handbrake
	elif driver != null:
		throttle = Input.get_axis("move_back", "move_forward")
		steer_in = Input.get_axis("move_right", "move_left")
		handbrake = Input.is_action_pressed("jump_drift")
		boost_req = Input.is_action_pressed("sprint")
		if Input.is_action_just_pressed("headlights"):
			_headlights_manual_override = true
			set_headlights(not headlights_on)
		if Input.is_action_just_pressed("siren") and is_police:
			set_siren_active(not siren_active)
		if Input.is_action_just_pressed("camera_toggle"):
			camera_mode = (camera_mode + 1) % 3

	if emp_stall_timer > 0.0:
		throttle = 0.0
		boost_req = false
		handbrake = true

	var fwd := -global_transform.basis.z
	var up := global_transform.basis.y
	var right := global_transform.basis.x
	var forward_speed := linear_velocity.dot(fwd)
	var lateral_speed := linear_velocity.dot(right)
	var speed_mps := linear_velocity.length()
	var player_controlled := driver != null and not automated
	var assist_input := steer_in
	if player_controlled:
		assist_input = _steer_player(steer_in, speed_mps, handbrake, delta)
	else:
		_steer_angle = move_toward(_steer_angle, steer_in * deg_to_rad(steer_max_deg), delta * 5.2)

	is_boosting = boost_req and nitro_charge > 0.03 and throttle > 0.05 and emp_stall_timer <= 0.0
	if is_boosting:
		nitro_charge = maxf(0.0, nitro_charge - delta * 0.42)

	var grounded_count := 0
	var rear_idx := 0
	for w in _wheels:
		var ray: RayCast3D = w["ray"]
		var wnode: MeshInstance3D = w["node"]
		var rest_pos: Vector3 = w["rest_pos"]
		var wradius: float = w["radius"]
		var is_front: bool = w["is_front"]
		var ray_len: float = wradius + rest_length + 0.18

		var w_fwd := fwd.rotated(up, _steer_angle) if is_front else fwd
		var w_right := right.rotated(up, _steer_angle) if is_front else right

		var grounded := ray.is_colliding()
		var comp := 0.0
		if grounded:
			grounded_count += 1
			var hit_pt := ray.get_collision_point()
			var ray_origin := ray.global_position
			var dist := ray_origin.distance_to(hit_pt)
			comp = clampf(ray_len - dist, 0.0, rest_length * 1.4)
			var comp_vel := (comp - float(w["prev_comp"])) / maxf(delta, 0.001)
			var spring_f := maxf(0.0, comp * stiffness + comp_vel * damping)
			var offset := ray_origin - global_position
			# Unequal axle loads pitch the body even at rest. A tilted spring
			# must not push the vehicle along a flat road.
			var normal := ray.get_collision_normal()
			var support := normal if not automated and normal.dot(up) > 0.7 else up
			apply_force(support * spring_f, offset)

			var v_wheel := linear_velocity + angular_velocity.cross(offset)
			var v_lat := v_wheel.dot(w_right)
			var v_long := v_wheel.dot(w_fwd)
			var grip := front_grip if is_front else (rear_grip_drift if handbrake else rear_grip_normal)
			var lat_force := -w_right * v_lat * grip * (mass * 0.25)
			apply_force(lat_force, offset)

			if absf(throttle) > 0.05:
				var same_dir := (throttle > 0.0 and forward_speed >= -1.0) or (throttle < 0.0 and forward_speed <= 1.0)
				if same_dir:
					if speed_mps < max_speed_mps or is_boosting:
						var drive_mag := engine_force * throttle * 0.25
						if is_boosting:
							drive_mag += nitro_force * 0.25
						apply_force(w_fwd * drive_mag, offset)
				else:
					# Braking force
					apply_force(-w_fwd * signf(v_long) * engine_force * 0.32, offset)
			elif handbrake and not is_front:
				apply_force(-w_fwd * signf(v_long) * engine_force * 0.18, offset)
			else:
				# Gentle rolling resistance
				apply_force(-w_fwd * v_long * mass * 0.08, offset)

		w["prev_comp"] = comp
		w["spin"] = fmod(float(w["spin"]) - (forward_speed / maxf(wradius, 0.2)) * delta, TAU)
		if wnode != null:
			wnode.position.y = rest_pos.y + comp * 0.55
			if is_front:
				wnode.rotation.y = _steer_angle
			wnode.rotation.x = float(w["spin"])

		if not is_front:
			var emit_smoke := grounded and (handbrake or absf(lateral_speed) > 2.4 or is_boosting) and speed_mps > 3.0
			if rear_idx < _smoke_particles.size():
				_smoke_particles[rear_idx].emitting = emit_smoke
			var wheel_world := global_transform * Vector3(rest_pos.x, 0.04, rest_pos.z)
			if emit_smoke and _prev_rear_grounded[rear_idx]:
				_add_skid_segment(_prev_rear_pos[rear_idx], wheel_world, right * 0.13)
			_prev_rear_pos[rear_idx] = wheel_world
			_prev_rear_grounded[rear_idx] = emit_smoke
			rear_idx += 1

	_wheel_spin -= (forward_speed / 0.34) * delta

	# Handbrake drift yaw assist + nitro recharge
	is_drifting = grounded_count >= 2 and speed_mps > 4.5 and (handbrake or absf(lateral_speed) > 2.2)
	if player_controlled and grounded_count >= 2:
		_stabilize_yaw(up, is_zero_approx(steer_in), handbrake, speed_mps)
	if is_drifting and handbrake and absf(steer_in) > 0.08:
		apply_torque(up * assist_input * drift_yaw_assist)
	if is_drifting:
		nitro_charge = minf(1.0, nitro_charge + delta * 0.28)

	# Keep chassis aerodynamic downforce & upright stability
	if grounded_count >= 2:
		apply_central_force(-up * speed_mps * mass * 0.18)

	# Brake lights & Police beacons
	var braking := (throttle < -0.05 and forward_speed > 0.5) or handbrake
	var running_tail := 1.8 if (headlights_on or GameState.time_phase != "day") else 0.45
	for tmat in _taillight_mats:
		tmat.emission_energy_multiplier = 6.2 if braking else running_tail
	if _brake_glow_light != null:
		_brake_glow_light.light_energy = 2.6 if braking else (0.55 if headlights_on else 0.0)

	if is_police and siren_active:
		_beacon_phase += delta * 10.0
		var red_on := sin(_beacon_phase) > 0.0
		if _beacon_red != null:
			_beacon_red.emission_energy_multiplier = 7.0 if red_on else 0.25
		if _beacon_blue != null:
			_beacon_blue.emission_energy_multiplier = 0.25 if red_on else 7.0
		if _police_red_light != null:
			_police_red_light.light_energy = 7.5 if red_on else 0.0
		if _police_blue_light != null:
			_police_blue_light.light_energy = 0.0 if red_on else 7.5

	_update_chase_camera(delta, speed_mps)
	_rebuild_skid_mesh()


func _update_chase_camera(delta: float, speed_mps: float) -> void:
	if _chase_camera == null or not _chase_camera.current:
		return
	var offset := Vector3(0.0, 2.35, 5.8)
	var look_ahead := Vector3(0.0, 1.15, -6.0)
	if camera_mode == 1:
		offset = Vector3(0.0, 3.2, 8.2)
		look_ahead = Vector3(0.0, 1.2, -9.0)
	elif camera_mode == 2:
		offset = Vector3(0.0, 1.25, -0.55)
		look_ahead = Vector3(0.0, 1.15, -18.0)

	if _chassis:
		var bounds := _chassis.get_aabb()
		if camera_mode == 2:
			# The sculpted glass is opaque. Put the RHD view ahead of it.
			offset = Vector3(_driver_seat.position.x, _driver_seat.position.y + 0.67, bounds.position.z + 0.35)
			look_ahead.y = offset.y - 0.35
		else:
			# Clear the minibus roof and maintain the same rear framing.
			offset.y += maxf(0.0, bounds.end.y - 1.75)
			offset.z += maxf(0.0, bounds.end.z - 2.35)
	var target_pos := global_transform * offset
	var look_pos := global_transform * look_ahead
	var blend := 1.0 if camera_mode == 2 else clampf(delta * 10.0, 0.0, 1.0)
	_chase_camera.global_position = _chase_camera.global_position.lerp(target_pos, blend)
	if _chase_camera.global_position.distance_to(look_pos) > 0.1:
		_chase_camera.look_at(look_pos, Vector3.UP)
	var target_fov := 74.0 + clampf(speed_mps * 0.35, 0.0, 14.0) + (8.0 if is_boosting else 0.0)
	_chase_camera.fov = lerpf(_chase_camera.fov, target_fov, clampf(delta * 6.0, 0.0, 1.0))


func _add_skid_segment(p0: Vector3, p1: Vector3, half_w: Vector3) -> void:
	if p0.distance_to(p1) < 0.08:
		return
	_skid_segments.append({"p0": p0, "p1": p1, "hw": half_w})
	if _skid_segments.size() > MAX_SKID_SEGMENTS:
		_skid_segments.pop_front()


func _rebuild_skid_mesh() -> void:
	if _skid_mesh == null:
		return
	_skid_mesh.clear_surfaces()
	if _skid_segments.is_empty():
		return
	_skid_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for seg in _skid_segments:
		var p0: Vector3 = seg["p0"]
		var p1: Vector3 = seg["p1"]
		var hw: Vector3 = seg["hw"]
		var a := p0 - hw
		var b := p0 + hw
		var c := p1 + hw
		var d := p1 - hw
		_skid_mesh.surface_add_vertex(a)
		_skid_mesh.surface_add_vertex(b)
		_skid_mesh.surface_add_vertex(c)
		_skid_mesh.surface_add_vertex(a)
		_skid_mesh.surface_add_vertex(c)
		_skid_mesh.surface_add_vertex(d)
	_skid_mesh.surface_end()
