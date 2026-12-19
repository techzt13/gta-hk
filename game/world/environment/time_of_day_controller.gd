extends Node3D
class_name TimeOfDayController
## Dynamic Hong Kong Day / Sunset / Night cycle, weather wetness, and shader uniform controller.

const MAT_PATHS := [
	"res://world/environment/materials/mat_victoria_harbour_water.tres",
	"res://world/environment/materials/mat_parallax_skyscraper.tres",
	"res://world/environment/materials/mat_wet_asphalt.tres",
	"res://world/environment/materials/mat_hk_neon_sign.tres",
	"res://world/environment/materials/mat_building_highrise.tres",
	"res://world/environment/materials/mat_building_podium.tres",
	"res://world/environment/materials/mat_building_lowrise.tres",
	"res://world/environment/materials/mat_hk_terrain.tres",
	"res://world/environment/materials/mat_hk_sidewalk.tres",
	"res://world/environment/materials/mat_hk_seawall.tres",
]

const HDRI_BY_PHASE := {
	"day": "res://assets/hdri/hk_sky_day.hdr",
	"sunset": "res://assets/hdri/hk_sky_sunset.hdr",
	"night": "res://assets/hdri/hk_sky_night.hdr",
}

const TEXTURE_FAMILIES := [
	"hk_mosaic",
	"hk_glass",
	"hk_shopfront",
	"hk_roof",
	"hk_paving",
	"hk_plaza",
	"hk_jungle",
	"hk_cliff",
	"hk_seawall",
]

@export_range(0.0, 24.0, 0.05) var start_hour: float = 18.4
@export var cycle_enabled: bool = true
@export var day_length_minutes: float = 24.0
@export_range(0.0, 1.0, 0.01) var target_rain_intensity: float = 0.0
@export var wetness_wet_rate: float = 0.18
@export var wetness_dry_rate: float = 0.04
@export var sdfgi_enabled: bool = false
@export var reflection_move_threshold_m: float = 50.0
@export var reflection_hour_threshold: float = 0.35

@export var world_environment_path: NodePath = NodePath("WorldEnvironment")
@export var sun_light_path: NodePath = NodePath("SunLight")
@export var moon_light_path: NodePath = NodePath("MoonLight")
@export var rain_particles_path: NodePath = NodePath("RainParticles")
@export var reflection_probe_path: NodePath = NodePath("CityReflectionProbe")
@export var managed_shader_materials: Array[ShaderMaterial] = []

var current_hour: float = 18.4
var rain_intensity: float = 0.0
var road_wetness: float = 0.35
var night_factor: float = 0.0
var reflection_probe_updates: int = 0

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _moon_light: DirectionalLight3D = null
var _rain_particles: GPUParticles3D = null
var _reflection_probe: ReflectionProbe = null
var _last_probe_pos: Vector3 = Vector3(123.54, 14.0, -179.84)
var _last_probe_hour: float = -10.0
var _night_emissive_materials: Array[StandardMaterial3D] = []
var _last_emitted_hour: float = -1.0
var _last_emitted_phase: String = ""
var _last_emitted_rain: float = -1.0
var _last_emitted_wetness: float = -1.0

var _mat_parallax: ShaderMaterial = null
var _mat_asphalt: ShaderMaterial = null
var _mat_highrise: ShaderMaterial = null
var _mat_podium: ShaderMaterial = null
var _mat_lowrise: ShaderMaterial = null
var _mat_terrain: ShaderMaterial = null
var _mat_sidewalk: ShaderMaterial = null
var _mat_seawall: ShaderMaterial = null
var _lod2_mats: Dictionary = {}
var _hdri_textures: Dictionary = {}
var _active_hdri_phase: String = ""
var _verify_t013: bool = false
var _verify_t013_done: bool = false


func _ready() -> void:
	_world_env = get_node_or_null(world_environment_path) as WorldEnvironment
	_sun_light = get_node_or_null(sun_light_path) as DirectionalLight3D
	_moon_light = get_node_or_null(moon_light_path) as DirectionalLight3D
	_rain_particles = get_node_or_null(rain_particles_path) as GPUParticles3D
	_reflection_probe = get_node_or_null(reflection_probe_path) as ReflectionProbe
	_verify_t013 = OS.get_cmdline_user_args().has("--verify-t013")

	_ensure_materials_loaded()

	if _world_env != null and _world_env.environment != null:
		_world_env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
		_world_env.environment.sdfgi_enabled = sdfgi_enabled

	current_hour = fposmod(start_hour, 24.0)
	rain_intensity = clampf(target_rain_intensity, 0.0, 1.0)
	road_wetness = clampf(maxf(maxf(GameState.road_wetness, 0.35), rain_intensity * 0.8), 0.0, 1.0)
	_apply_atmosphere(true)
	update_reflection_probe(_last_probe_pos, true)


func _ensure_materials_loaded() -> void:
	if managed_shader_materials.size() < MAT_PATHS.size():
		managed_shader_materials.clear()
		for mat_path in MAT_PATHS:
			var mat := load(mat_path) as ShaderMaterial
			if mat != null:
				managed_shader_materials.append(mat)
	if _mat_parallax == null and managed_shader_materials.size() >= MAT_PATHS.size():
		_mat_parallax = managed_shader_materials[1]
		_mat_asphalt = managed_shader_materials[2]
		_mat_highrise = managed_shader_materials[4]
		_mat_podium = managed_shader_materials[5]
		_mat_lowrise = managed_shader_materials[6]
		_mat_terrain = managed_shader_materials[7]
		_mat_sidewalk = managed_shader_materials[8]
		_mat_seawall = managed_shader_materials[9]
	if _lod2_mats.is_empty():
		_lod2_mats["glass"] = _make_lod2_pbr("res://assets/textures/hk_glass_albedo.png", Color(0.45, 0.56, 0.66), 0.32, 0.25)
		_lod2_mats["highrise"] = _make_lod2_pbr("res://assets/textures/hk_mosaic_albedo.png", Color(0.76, 0.75, 0.72), 0.72, 0.05)
		_lod2_mats["podium"] = _make_lod2_pbr("res://assets/textures/hk_plaza_albedo.png", Color(0.74, 0.70, 0.66), 0.78, 0.04)
		_lod2_mats["lowrise"] = _make_lod2_pbr("res://assets/textures/hk_mosaic_albedo.png", Color(0.82, 0.74, 0.64), 0.82, 0.02)
		_lod2_mats["terrain"] = _make_lod2_pbr("res://assets/textures/polyhaven/forest_albedo.jpg", Color(0.75, 0.9, 0.64), 0.90, 0.0)
		_lod2_mats["terrain"].uv1_world_triplanar = true
		_lod2_mats["terrain"].uv1_scale = Vector3.ONE * 0.09
	if _hdri_textures.is_empty():
		for phase_k in HDRI_BY_PHASE.keys():
			var tex := load(str(HDRI_BY_PHASE[phase_k])) as Texture2D
			if tex != null:
				_hdri_textures[phase_k] = tex


func _make_lod2_pbr(tex_path: String, tint: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = load(tex_path) as Texture2D
	m.roughness = rough
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.06, 0.06, 0.06)
	return m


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

	if _verify_t013 and not _verify_t013_done:
		var root := get_tree().current_scene
		var chunks_node := root.get_node_or_null("WorldRoot/Chunks") if root != null else null
		if chunks_node != null and chunks_node.has_method("get_loaded_chunk_counts"):
			var counts: Dictionary = chunks_node.get_loaded_chunk_counts()
			if int(counts.get("lod0", 0)) >= 1:
				_verify_t013_done = true
				_run_t013_verification(chunks_node)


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
	road_wetness = 0.35
	set_time_hour(18.4)


func update_reflection_probe(focus_pos: Vector3, force: bool = false) -> bool:
	if _reflection_probe == null:
		return false
	var moved := focus_pos.distance_to(_last_probe_pos) > reflection_move_threshold_m
	var hour_shifted := absf(current_hour - _last_probe_hour) >= reflection_hour_threshold
	if not (force or _last_probe_hour < -1.0 or moved or hour_shifted):
		return false
	_reflection_probe.global_position = Vector3(focus_pos.x, focus_pos.y + 18.0, focus_pos.z)
	_reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_last_probe_pos = focus_pos
	_last_probe_hour = current_hour
	reflection_probe_updates += 1
	return true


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


func apply_lookdev_materials(root: Node, is_lod2_hint: bool = false) -> int:
	if root == null:
		return 0
	_ensure_materials_loaded()
	var root_name_l := root.name.to_lower()
	var scene_path_l := root.scene_file_path.to_lower()
	var is_lod2 := is_lod2_hint or root_name_l.ends_with("_lod2") or scene_path_l.contains("_lod2")
	var upgraded := 0
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.name == "Terrain":
			# Prebuilt levels share an exact rim; do not simplify that edge again.
			mi.lod_bias = 128.0
		if mi.mesh != null:
			for idx in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(idx)
				var mat_name := mat.resource_name if mat != null else ""
				var target_mat: Material = null
				if is_lod2:
					if mat_name == "Mat_Building_GlassTower" or mi.name == "Buildings_GlassTower":
						target_mat = _lod2_mats.get("glass")
					elif mat_name == "Mat_Building_Highrise" or mi.name == "Buildings_Highrise":
						target_mat = _lod2_mats.get("highrise")
					elif mat_name == "Mat_Building_Podium" or mi.name == "Buildings_Podium":
						target_mat = _lod2_mats.get("podium")
					elif mat_name == "Mat_Building_Lowrise" or mi.name == "Buildings_Lowrise":
						target_mat = _lod2_mats.get("lowrise")
					elif mat_name == "Mat_Terrain_Land" or mi.name == "Terrain":
						target_mat = _lod2_mats.get("terrain")
				else:
					if mat_name == "Mat_Building_GlassTower" or mi.name == "Buildings_GlassTower":
						target_mat = _mat_parallax
					elif mat_name == "Mat_Building_Highrise" or mi.name == "Buildings_Highrise":
						target_mat = _mat_highrise
					elif mat_name == "Mat_Building_Podium" or mi.name == "Buildings_Podium":
						target_mat = _mat_podium
					elif mat_name == "Mat_Building_Lowrise" or mi.name == "Buildings_Lowrise":
						target_mat = _mat_lowrise
					elif mat_name == "Mat_Road_Asphalt" or mi.name == "Roads":
						target_mat = _mat_asphalt
					elif mat_name == "Mat_Terrain_Land" or mi.name == "Terrain":
						target_mat = _mat_terrain
					elif mat_name == "Mat_Sidewalk" or mi.name == "Sidewalks":
						target_mat = _mat_sidewalk
					elif mat_name == "Mat_Seawall" or mi.name == "Coastline":
						target_mat = _mat_seawall
				if target_mat != null:
					mi.set_surface_override_material(idx, target_mat)
					upgraded += 1
	for child in root.get_children():
		upgraded += apply_lookdev_materials(child, is_lod2)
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
	var sun_dir_world := Vector3(0.45, 0.15, -0.88).normalized()
	if _sun_light != null:
		_sun_light.rotation_degrees = Vector3(sun_pitch, sun_yaw, 0.0)
		sun_dir_world = _sun_light.transform.basis.z.normalized()
		var sun_vis := sun_elev > -0.14
		_sun_light.visible = sun_vis
		_sun_light.shadow_enabled = sun_vis
		var day_sun := Color(1.0, 0.96, 0.90)
		var sunset_sun := Color(1.0, 0.54, 0.28)
		var sunset_blend := clampf(1.0 - absf(sun_elev) * 3.5, 0.0, 1.0)
		_sun_light.light_color = day_sun.lerp(sunset_sun, sunset_blend)
		_sun_light.light_energy = clampf(maxf(sun_elev * 2.2, 0.45 * sunset_blend), 0.0, 1.8) * (1.0 - rain_intensity * 0.45)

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
		var sky_pano_mat := env.sky.sky_material as PanoramaSkyMaterial if env.sky != null else null
		var sky_shader_mat := env.sky.sky_material as ShaderMaterial if env.sky != null else null
		var sky_proc_mat := env.sky.sky_material as ProceduralSkyMaterial if env.sky != null else null
		var day_blend := clampf(smoothstep(0.05, 0.65, sun_elev), 0.0, 1.0)
		var dusk_blend := clampf(1.0 - absf(sun_elev) * 3.2, 0.0, 1.0) * (1.0 - night_factor * 0.45)

		var top_col := Color(0.03, 0.05, 0.11).lerp(Color(0.16, 0.42, 0.78), day_blend).lerp(Color(0.14, 0.16, 0.34), dusk_blend * 0.70)
		var hor_col := Color(0.08, 0.11, 0.20).lerp(Color(0.62, 0.78, 0.92), day_blend).lerp(Color(0.92, 0.46, 0.28), dusk_blend)
		var gnd_col := Color(0.03, 0.04, 0.07).lerp(Color(0.24, 0.26, 0.30), day_blend)
		var cloud_lit := Color(0.16, 0.19, 0.28).lerp(Color(0.98, 0.97, 0.95), day_blend).lerp(Color(1.0, 0.66, 0.46), dusk_blend)
		var cloud_shadow := Color(0.05, 0.07, 0.12).lerp(Color(0.56, 0.66, 0.78), day_blend).lerp(Color(0.24, 0.20, 0.34), dusk_blend)

		# Overcast rain tinting
		top_col = top_col.lerp(Color(0.12, 0.14, 0.18), rain_intensity * 0.55)
		hor_col = hor_col.lerp(Color(0.22, 0.25, 0.30), rain_intensity * 0.55)

		if sky_pano_mat != null:
			var target_phase := _phase_for_hour(current_hour)
			if target_phase != _active_hdri_phase or sky_pano_mat.panorama == null:
				_active_hdri_phase = target_phase
				var ptex := _hdri_textures.get(target_phase) as Texture2D
				if ptex != null:
					sky_pano_mat.panorama = ptex
				if _reflection_probe != null:
					update_reflection_probe(_last_probe_pos, true)
			sky_pano_mat.energy_multiplier = lerpf(0.85, 1.18, day_blend) * (1.0 - rain_intensity * 0.25)
		elif sky_shader_mat != null:
			sky_shader_mat.set_shader_parameter("sky_top_color", top_col)
			sky_shader_mat.set_shader_parameter("sky_horizon_color", hor_col)
			sky_shader_mat.set_shader_parameter("ground_horizon_color", hor_col * 0.65)
			sky_shader_mat.set_shader_parameter("ground_bottom_color", gnd_col)
			sky_shader_mat.set_shader_parameter("cloud_lit_color", cloud_lit)
			sky_shader_mat.set_shader_parameter("cloud_shadow_color", cloud_shadow)
			sky_shader_mat.set_shader_parameter("sun_direction", sun_dir_world)
			sky_shader_mat.set_shader_parameter("day_blend", day_blend)
			sky_shader_mat.set_shader_parameter("dusk_blend", dusk_blend)
			sky_shader_mat.set_shader_parameter("night_factor", night_factor)
			sky_shader_mat.set_shader_parameter("rain_intensity", rain_intensity)
		elif sky_proc_mat != null:
			sky_proc_mat.sky_top_color = top_col
			sky_proc_mat.sky_horizon_color = hor_col
			sky_proc_mat.ground_horizon_color = hor_col * 0.75
			sky_proc_mat.ground_bottom_color = gnd_col

		env.ambient_light_energy = lerpf(0.36, 0.95, day_blend)
		env.glow_intensity = lerpf(0.84, 0.52, day_blend) + rain_intensity * 0.15
		env.fog_light_color = hor_col
		env.fog_density = 0.00018 + rain_intensity * 0.00035 + dusk_blend * 0.00008
		env.volumetric_fog_albedo = hor_col
		env.volumetric_fog_density = 0.0018 + rain_intensity * 0.0032

	if _reflection_probe != null and absf(current_hour - _last_probe_hour) >= reflection_hour_threshold:
		update_reflection_probe(_last_probe_pos, false)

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


func _collect_upgraded_names(node: Node, out_map: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var ov := mi.get_surface_override_material(0)
			if ov != null:
				out_map[mi.name] = ov
	for child in node.get_children():
		_collect_upgraded_names(child, out_map)


func _load_glb_scene(res_path: String) -> Node3D:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	if gltf.append_from_file(abs_path, state) != OK:
		return null
	return gltf.generate_scene(state) as Node3D


func _run_t013_verification(chunks_node: Node) -> void:
	var tex_count := 0
	for fam in TEXTURE_FAMILIES:
		for suffix in ["albedo", "normal", "roughness"]:
			var tex_path := "res://assets/textures/%s_%s.png" % [fam, suffix]
			var tex := load(tex_path) as Texture2D
			assert(tex != null, "Missing PBR texture: " + tex_path)
			assert(tex.get_size() == Vector2(1024, 1024), "Unexpected texture size: " + tex_path)
			tex_count += 1

	var shader_paths := [
		"res://shaders/parallax_interior.gdshader",
		"res://shaders/hk_building_facade.gdshader",
		"res://shaders/hk_terrain.gdshader",
		"res://shaders/hk_sidewalk.gdshader",
	]
	for sp in shader_paths:
		var sh := load(sp) as Shader
		assert(sh != null, "Failed to load shader: " + sp)
		var code := sh.code
		assert(not code.contains("TANGENT") and not code.contains("BINORMAL") and not code.contains("NORMAL_MAP"),
			"Shader must not reference TANGENT/BINORMAL/NORMAL_MAP: " + sp)
		if sp.contains("parallax_interior") or sp.contains("hk_building_facade"):
			assert(code.contains("is_roof") and code.contains("v_world_normal.y"),
				"Building shader missing roof mask: " + sp)

	var lod0_upgraded := 0
	var upgraded_nodes := {}
	for child in chunks_node.get_children():
		lod0_upgraded += apply_lookdev_materials(child)
		_collect_upgraded_names(child, upgraded_nodes)

	# Also inspect harbourside real chunk (0, -2) and Central LOD2 chunk (0, -1) if not yet streamed
	for extra_path in ["res://world/chunks/chunk_0_-1_lod0.glb", "res://world/chunks/chunk_0_-2_lod0.glb"]:
		var probe := _load_glb_scene(extra_path)
		if probe != null:
			probe.name = "Probe_LOD0"
			lod0_upgraded += apply_lookdev_materials(probe, false)
			_collect_upgraded_names(probe, upgraded_nodes)
			probe.queue_free()

	for req_name in [
		"Buildings_GlassTower",
		"Buildings_Highrise",
		"Buildings_Podium",
		"Buildings_Lowrise",
		"Terrain",
		"Roads",
		"Sidewalks",
		"Coastline",
	]:
		assert(upgraded_nodes.has(req_name), "Missing upgraded LOD0 surface override for " + req_name)
		assert(upgraded_nodes[req_name] is ShaderMaterial, "Expected ShaderMaterial for " + req_name)

	var lod2_probe := _load_glb_scene("res://world/chunks/chunk_0_-1_lod2.glb")
	assert(lod2_probe != null, "Missing Central LOD2 chunk for verification")
	lod2_probe.name = "chunk_0_-1_LOD2"
	var lod2_upgraded := apply_lookdev_materials(lod2_probe, true)
	var lod2_map := {}
	_collect_upgraded_names(lod2_probe, lod2_map)
	assert(lod2_upgraded > 0, "Expected LOD2 surfaces upgraded to clean PBR StandardMaterial3D")
	for k in lod2_map.keys():
		assert(lod2_map[k] is StandardMaterial3D, "LOD2 should use lightweight StandardMaterial3D, not custom shader: " + str(k))
	lod2_probe.queue_free()

	set_preset_day()
	for smat in managed_shader_materials:
		assert(float(smat.get_shader_parameter("night_factor")) < 0.05, "Day night_factor mismatch")
	set_preset_rainy_midnight()
	for smat in managed_shader_materials:
		assert(float(smat.get_shader_parameter("night_factor")) > 0.90, "Night night_factor mismatch")
		assert(float(smat.get_shader_parameter("wetness")) > 0.85, "Rain wetness mismatch")

	print("T013_PBR_WORLD_OK textures=%d archetypes=4 terrain=1 sidewalk=1 seawall=1 lod0_upgraded=%d lod2_upgraded=%d" % [
		tex_count,
		lod0_upgraded,
		lod2_upgraded,
	])
	get_tree().quit(0)
