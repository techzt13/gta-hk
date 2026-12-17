extends Node3D
class_name TimeOfDayController
## Dynamic Hong Kong Day / Sunset / Night cycle, weather wetness, and shader uniform controller.

const MAT_PATHS := [
	"res://world/environment/materials/mat_victoria_harbour_water.tres",
	"res://world/environment/materials/mat_parallax_skyscraper.tres",
	"res://world/environment/materials/mat_wet_asphalt.tres",
	"res://world/environment/materials/mat_hk_neon_sign.tres",
]

@export_range(0.0, 24.0, 0.05) var start_hour: float = 17.5
@export var cycle_enabled: bool = true
@export var day_length_minutes: float = 24.0
@export_range(0.0, 1.0, 0.01) var target_rain_intensity: float = 0.0
@export var wetness_wet_rate: float = 0.18
@export var wetness_dry_rate: float = 0.04
@export var sdfgi_enabled: bool = false

@export var world_environment_path: NodePath = NodePath("WorldEnvironment")
@export var sun_light_path: NodePath = NodePath("SunLight")
@export var moon_light_path: NodePath = NodePath("MoonLight")
@export var rain_particles_path: NodePath = NodePath("RainParticles")
@export var managed_shader_materials: Array[ShaderMaterial] = []

var current_hour: float = 17.5
var rain_intensity: float = 0.0
var road_wetness: float = 0.2
var night_factor: float = 0.0

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _moon_light: DirectionalLight3D = null
var _rain_particles: GPUParticles3D = null
var _night_emissive_materials: Array[StandardMaterial3D] = []
var _last_emitted_hour: float = -1.0
var _last_emitted_phase: String = ""
var _last_emitted_rain: float = -1.0
var _last_emitted_wetness: float = -1.0


func _ready() -> void:
	_world_env = get_node_or_null(world_environment_path) as WorldEnvironment
	_sun_light = get_node_or_null(sun_light_path) as DirectionalLight3D
	_moon_light = get_node_or_null(moon_light_path) as DirectionalLight3D
	_rain_particles = get_node_or_null(rain_particles_path) as GPUParticles3D

	if managed_shader_materials.is_empty():
		for mat_path in MAT_PATHS:
			var mat := load(mat_path) as ShaderMaterial
			if mat != null:
				managed_shader_materials.append(mat)

	if _world_env != null and _world_env.environment != null:
		_world_env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
		_world_env.environment.sdfgi_enabled = sdfgi_enabled

	current_hour = fposmod(start_hour, 24.0)
	rain_intensity = clampf(target_rain_intensity, 0.0, 1.0)
	road_wetness = clampf(maxf(GameState.road_wetness, rain_intensity * 0.8), 0.0, 1.0)
	_apply_atmosphere(true)


func _process(delta: float) -> void:
	var dirty := false
	if cycle_enabled and day_length_minutes > 0.0:
		var hours_per_sec := 24.0 / (day_length_minutes * 60.0)
		current_hour = fposmod(current_hour + delta * hours_per_sec, 24.0)
		dirty = true

	var prev_rain := rain_intensity
	var prev_wet := road_wetness
	rain_intensity = move_toward(rain_intensity, clampf(target_rain_intensity, 0.0, 1.0), delta * 0.35)
	if rain_intensity > 0.05:
		road_wetness = move_toward(road_wetness, clampf(0.35 + rain_intensity * 0.65, 0.0, 1.0), delta * wetness_wet_rate)
	else:
		road_wetness = move_toward(road_wetness, 0.0, delta * wetness_dry_rate)

	if absf(rain_intensity - prev_rain) > 0.0001 or absf(road_wetness - prev_wet) > 0.0001:
		dirty = true

	if dirty:
		_apply_atmosphere(false)


func set_time_hour(hour: float) -> void:
	current_hour = fposmod(hour, 24.0)
	_apply_atmosphere(true)


func set_rain(intensity: float, immediate_wetness: float = -1.0) -> void:
	target_rain_intensity = clampf(intensity, 0.0, 1.0)
	rain_intensity = target_rain_intensity
	if immediate_wetness >= 0.0:
		road_wetness = clampf(immediate_wetness, 0.0, 1.0)
	_apply_atmosphere(true)


func set_preset_day() -> void:
	target_rain_intensity = 0.0
	rain_intensity = 0.0
	road_wetness = 0.05
	set_time_hour(12.5)


func set_preset_sunset() -> void:
	target_rain_intensity = 0.0
	rain_intensity = 0.0
	road_wetness = 0.15
	set_time_hour(17.75)


func set_preset_rainy_midnight() -> void:
	target_rain_intensity = 0.85
	rain_intensity = 0.85
	road_wetness = 0.92
	set_time_hour(0.0)


func register_night_emissive_materials(root: Node) -> int:
	var added := 0
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for idx in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(idx) as StandardMaterial3D
				if mat != null and (mat.resource_name == "Mat_NightWindows" or mat.resource_name == "Mat_NeonAccent"):
					if not _night_emissive_materials.has(mat):
						_night_emissive_materials.append(mat)
						added += 1
	for child in root.get_children():
		added += register_night_emissive_materials(child)
	return added


func apply_lookdev_materials(root: Node) -> int:
	if root == null:
		return 0
	var root_name_l := root.name.to_lower()
	var scene_path_l := root.scene_file_path.to_lower()
	if root_name_l.ends_with("_lod2") or scene_path_l.contains("_lod2"):
		return 0
	var upgraded := 0
	if managed_shader_materials.size() >= 3 and root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			var parallax_mat := managed_shader_materials[1]
			var asphalt_mat := managed_shader_materials[2]
			for idx in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(idx)
				if mat == null:
					continue
				if mat.resource_name == "Mat_Building_GlassTower" or mi.name == "Buildings_GlassTower":
					mi.set_surface_override_material(idx, parallax_mat)
					upgraded += 1
				elif mat.resource_name == "Mat_Road_Asphalt" or mi.name == "Roads":
					mi.set_surface_override_material(idx, asphalt_mat)
					upgraded += 1
	for child in root.get_children():
		upgraded += apply_lookdev_materials(child)
	return upgraded


func _phase_for_hour(hour: float) -> String:
	if hour >= 6.0 and hour < 17.0:
		return "day"
	if (hour >= 17.0 and hour < 19.5) or (hour >= 5.0 and hour < 6.0):
		return "sunset"
	return "night"


func _apply_atmosphere(force_emit: bool) -> void:
	# Compute solar angle (06:00 sunrise -> 12:00 zenith -> 18:00 sunset)
	var sun_angle := ((current_hour - 6.0) / 24.0) * TAU
	var sun_elev := sin(sun_angle)
	night_factor = clampf(1.0 - smoothstep(-0.18, 0.24, sun_elev), 0.0, 1.0)

	var sun_pitch := -rad_to_deg(asin(clampf(sun_elev, -0.98, 0.98)))
	var sun_yaw := -35.0 + (current_hour / 24.0) * 180.0
	if _sun_light != null:
		_sun_light.rotation_degrees = Vector3(sun_pitch, sun_yaw, 0.0)
		var sun_vis := sun_elev > -0.08
		_sun_light.visible = sun_vis
		_sun_light.shadow_enabled = sun_vis
		var day_sun := Color(1.0, 0.96, 0.90)
		var sunset_sun := Color(1.0, 0.56, 0.28)
		var sunset_blend := clampf(1.0 - absf(sun_elev) * 3.5, 0.0, 1.0)
		_sun_light.light_color = day_sun.lerp(sunset_sun, sunset_blend)
		_sun_light.light_energy = clampf(sun_elev * 2.2, 0.0, 1.8) * (1.0 - rain_intensity * 0.45)

	if _moon_light != null:
		var moon_elev := -sun_elev
		_moon_light.rotation_degrees = Vector3(-rad_to_deg(asin(clampf(moon_elev, -0.98, 0.98))), sun_yaw + 180.0, 0.0)
		var moon_vis := not (_sun_light != null and _sun_light.visible)
		_moon_light.visible = moon_vis
		_moon_light.shadow_enabled = moon_vis
		_moon_light.light_color = Color(0.55, 0.70, 0.98)
		_moon_light.light_energy = clampf(night_factor * 0.42, 0.0, 0.45) * (1.0 - rain_intensity * 0.3)

	if _world_env != null and _world_env.environment != null:
		var env := _world_env.environment
		var sky_mat := env.sky.sky_material as ProceduralSkyMaterial if env.sky != null else null
		var day_blend := clampf(smoothstep(0.05, 0.65, sun_elev), 0.0, 1.0)
		var dusk_blend := clampf(1.0 - absf(sun_elev) * 3.2, 0.0, 1.0) * (1.0 - night_factor * 0.5)

		var top_col := Color(0.03, 0.05, 0.11).lerp(Color(0.16, 0.42, 0.78), day_blend).lerp(Color(0.16, 0.17, 0.34), dusk_blend * 0.65)
		var hor_col := Color(0.08, 0.11, 0.20).lerp(Color(0.62, 0.78, 0.92), day_blend).lerp(Color(0.92, 0.48, 0.28), dusk_blend)
		var gnd_col := Color(0.03, 0.04, 0.07).lerp(Color(0.24, 0.26, 0.30), day_blend)

		# Overcast rain tinting
		top_col = top_col.lerp(Color(0.12, 0.14, 0.18), rain_intensity * 0.55)
		hor_col = hor_col.lerp(Color(0.22, 0.25, 0.30), rain_intensity * 0.55)

		if sky_mat != null:
			sky_mat.sky_top_color = top_col
			sky_mat.sky_horizon_color = hor_col
			sky_mat.ground_horizon_color = hor_col * 0.75
			sky_mat.ground_bottom_color = gnd_col

		env.ambient_light_energy = lerpf(0.32, 0.95, day_blend)
		env.glow_intensity = lerpf(0.82, 0.50, day_blend) + rain_intensity * 0.15
		env.fog_light_color = hor_col
		env.fog_density = 0.00018 + rain_intensity * 0.00035 + dusk_blend * 0.00008
		env.volumetric_fog_albedo = hor_col
		env.volumetric_fog_density = 0.0018 + rain_intensity * 0.0032

	for smat in managed_shader_materials:
		if smat == null:
			continue
		smat.set_shader_parameter("night_factor", night_factor)
		smat.set_shader_parameter("rain_intensity", rain_intensity)
		smat.set_shader_parameter("wetness", road_wetness)

	for nmat in _night_emissive_materials:
		if nmat != null:
			nmat.emission_energy_multiplier = lerpf(0.15, 2.4, night_factor)

	if _rain_particles != null:
		_rain_particles.emitting = rain_intensity > 0.05
		_rain_particles.visible = rain_intensity > 0.05
		_rain_particles.amount_ratio = clampf(rain_intensity, 0.05, 1.0)

	var phase := _phase_for_hour(current_hour)
	if force_emit or phase != _last_emitted_phase or absf(current_hour - _last_emitted_hour) >= 0.1:
		_last_emitted_hour = current_hour
		_last_emitted_phase = phase
		GameState.set_time_of_day(current_hour, phase)

	if force_emit or absf(rain_intensity - _last_emitted_rain) >= 0.02 or absf(road_wetness - _last_emitted_wetness) >= 0.02:
		_last_emitted_rain = rain_intensity
		_last_emitted_wetness = road_wetness
		GameState.set_weather(rain_intensity, road_wetness)
