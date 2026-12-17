extends Node3D
class_name HKTram
## North Shore Hong Kong Double-Decker Tram gliding along Des Voeux / Hennessy / Causeway Bay corridor.

const FALLBACK_WAYPOINTS := [
	Vector3(-420.0, 12.0, -340.0),
	Vector3(-120.0, 12.0, -210.0),
	Vector3(240.0, 12.0, 40.0),
	Vector3(720.0, 12.0, 290.0),
	Vector3(1420.0, 12.0, 420.0),
	Vector3(2200.0, 12.0, 310.0),
]

@export var corridor_path: String = "res://world/traffic/tram_corridor.json"
@export var speed_mps: float = 7.8
@export_range(0.0, 1.0, 0.01) var start_progress: float = 0.25
@export var reverse_direction: bool = false
@export var livery_color: Color = Color(0.07, 0.34, 0.19)

var distance_traveled: float = 0.0
var bell_stream: AudioStreamWAV = null

var _waypoints: PackedVector3Array = PackedVector3Array()
var _seg_lengths: Array[float] = []
var _total_length: float = 1.0
var _progress_m: float = 0.0
var _bell_player: AudioStreamPlayer3D = null
var _bell_cooldown: float = 0.0
var _window_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("hk_trams")
	_build_tram_mesh()
	_synthesize_tram_bell()
	_load_corridor()
	_progress_m = clampf(start_progress, 0.0, 0.99) * _total_length
	EventBus.time_of_day_changed.connect(_on_time_of_day_changed)
	_on_time_of_day_changed(GameState.time_of_day_hour, GameState.time_phase)
	_update_transform(0.0)


func _physics_process(delta: float) -> void:
	if _waypoints.size() < 2:
		return
	var step := speed_mps * delta
	distance_traveled += step
	if reverse_direction:
		_progress_m -= step
		if _progress_m < 0.0:
			_progress_m += _total_length
	else:
		_progress_m += step
		if _progress_m >= _total_length:
			_progress_m -= _total_length

	_update_transform(delta)

	if _bell_cooldown > 0.0:
		_bell_cooldown = maxf(0.0, _bell_cooldown - delta)
	else:
		var focus := _get_focus_position()
		if global_position.distance_to(focus) <= 18.0:
			ring_bell()


func ring_bell() -> void:
	if _bell_player != null and bell_stream != null:
		_bell_player.play()
		_bell_cooldown = 5.0


func _load_corridor() -> void:
	_waypoints.clear()
	_seg_lengths.clear()
	_total_length = 0.0
	if FileAccess.file_exists(corridor_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(corridor_path))
		if typeof(parsed) == TYPE_DICTIONARY:
			for wp in (parsed as Dictionary).get("waypoints", []):
				_waypoints.append(Vector3(float(wp[0]), float(wp[1]), float(wp[2])))
	if _waypoints.size() < 2:
		for fb in FALLBACK_WAYPOINTS:
			_waypoints.append(fb)

	for i in range(_waypoints.size() - 1):
		var d := _waypoints[i].distance_to(_waypoints[i + 1])
		_seg_lengths.append(d)
		_total_length += d
	_total_length = maxf(1.0, _total_length)


func _update_transform(_delta: float) -> void:
	var accum := 0.0
	var seg_idx := 0
	var local_t := 0.0
	for i in range(_seg_lengths.size()):
		var sl := _seg_lengths[i]
		if accum + sl >= _progress_m or i == _seg_lengths.size() - 1:
			seg_idx = i
			local_t = clampf((_progress_m - accum) / maxf(0.01, sl), 0.0, 1.0)
			break
		accum += sl

	var a := _waypoints[seg_idx]
	var b := _waypoints[seg_idx + 1]
	var pos := a.lerp(b, local_t)
	var fwd := (a - b) if reverse_direction else (b - a)
	fwd.y = 0.0
	if fwd.length() < 0.05:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()

	var lane_shift := Vector3.UP.cross(fwd).normalized() * 1.45
	pos += lane_shift

	var focus := _get_focus_position()
	if pos.distance_to(focus) < 260.0:
		var space := get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(
				Vector3(pos.x, pos.y + 16.0, pos.z),
				Vector3(pos.x, pos.y - 22.0, pos.z),
				GameState.LAYER_WORLD_TERRAIN
			)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				pos.y = float(hit["position"].y) + 0.05

	global_position = pos
	look_at(pos + fwd * 6.0, Vector3.UP)


func _build_tram_mesh() -> void:
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = livery_color
	body_mat.roughness = 0.35
	body_mat.metallic = 0.15

	var cream_mat := StandardMaterial3D.new()
	cream_mat.albedo_color = Color(0.95, 0.93, 0.84)
	cream_mat.roughness = 0.4

	_window_mat = StandardMaterial3D.new()
	_window_mat.resource_name = "Mat_NightWindows"
	_window_mat.albedo_color = Color(0.22, 0.30, 0.38)
	_window_mat.roughness = 0.12
	_window_mat.emission_enabled = true
	_window_mat.emission = Color(1.0, 0.86, 0.62)
	_window_mat.emission_energy_multiplier = 1.2

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.12, 0.13, 0.15)
	dark_mat.roughness = 0.7

	var collider_body := AnimatableBody3D.new()
	collider_body.collision_layer = GameState.LAYER_VEHICLES
	collider_body.collision_mask = 0
	var col_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.05, 4.3, 8.8)
	col_shape.shape = box
	col_shape.position = Vector3(0.0, 2.2, 0.0)
	collider_body.add_child(col_shape)
	add_child(collider_body)

	var parts := [
		["Chassis", Vector3(2.0, 0.42, 8.7), Vector3(0.0, 0.35, 0.0), dark_mat],
		["LowerDeck", Vector3(2.02, 1.75, 8.6), Vector3(0.0, 1.42, 0.0), body_mat],
		["UpperDeck", Vector3(2.0, 1.72, 8.6), Vector3(0.0, 3.16, 0.0), cream_mat],
		["Roof", Vector3(1.94, 0.25, 8.4), Vector3(0.0, 4.14, 0.0), body_mat],
		["LowerWindows", Vector3(2.06, 0.82, 7.7), Vector3(0.0, 1.56, 0.0), _window_mat],
		["UpperWindows", Vector3(2.04, 0.82, 7.7), Vector3(0.0, 3.24, 0.0), _window_mat],
		["TrolleyPole", Vector3(0.08, 1.4, 0.08), Vector3(0.0, 4.9, 0.6), dark_mat],
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		mi.name = p[0]
		var bm := BoxMesh.new()
		bm.size = p[1]
		bm.material = p[3]
		mi.mesh = bm
		mi.position = p[2]
		add_child(mi)


func _synthesize_tram_bell() -> void:
	# Synthesize authentic HK "Ding Ding!" twin-strike metallic tram bell (16-bit mono PCM @ 22050 Hz)
	var sample_rate := 22050
	var duration := 0.55
	var sample_count := int(sample_rate * duration)
	var pcm := PackedByteArray()
	pcm.resize(sample_count * 2)

	for i in range(sample_count):
		var t := float(i) / float(sample_rate)
		var strike1 := exp(-t * 14.0)
		var t2 := maxf(0.0, t - 0.19)
		var strike2 := exp(-t2 * 13.0) if t >= 0.19 else 0.0
		var env := strike1 + strike2 * 0.92
		var wave := (
			sin(TAU * 1180.0 * t) * 0.55
			+ sin(TAU * 2360.0 * t) * 0.30
			+ sin(TAU * 3510.0 * t) * 0.15
		)
		var sample := clampi(int(wave * env * 14000.0), -32767, 32767)
		pcm.encode_s16(i * 2, sample)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = pcm
	bell_stream = wav

	_bell_player = AudioStreamPlayer3D.new()
	_bell_player.stream = bell_stream
	_bell_player.max_distance = 55.0
	add_child(_bell_player)


func _on_time_of_day_changed(_hour: float, phase_name: String) -> void:
	if _window_mat == null:
		return
	if phase_name == "night":
		_window_mat.emission_energy_multiplier = 2.6
	elif phase_name == "sunset":
		_window_mat.emission_energy_multiplier = 1.6
	else:
		_window_mat.emission_energy_multiplier = 0.25


func _get_focus_position() -> Vector3:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		return GameState.current_vehicle.global_position
	if is_instance_valid(GameState.player_node):
		return GameState.player_node.global_position
	return Vector3.ZERO
