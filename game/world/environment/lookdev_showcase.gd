extends Node3D
## Verification & look-dev showcase exercising TimeOfDayController, WorldEnvironment, and all 4 shaders.

@onready var env_rig: TimeOfDayController = $HKEnvironmentRig
@onready var world_env: WorldEnvironment = $HKEnvironmentRig/WorldEnvironment

var _verified: bool = false


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--verify-lookdev"):
		_run_verification()


func _run_verification() -> void:
	if _verified:
		return
	_verified = true

	var shader_paths := [
		"res://shaders/victoria_harbour_water.gdshader",
		"res://shaders/parallax_interior.gdshader",
		"res://shaders/wet_asphalt.gdshader",
		"res://shaders/hk_neon_sign.gdshader",
	]
	for sp in shader_paths:
		var sh := load(sp) as Shader
		assert(sh != null and not sh.code.is_empty(), "Missing/empty shader: " + sp)

	assert(world_env != null and world_env.environment != null, "WorldEnvironment missing")
	var env := world_env.environment
	assert(env.tonemap_mode == Environment.TONE_MAPPER_AGX, "Expected AgX tonemapping")
	assert(env.ssr_enabled, "Expected SSR enabled")
	assert(env.ssao_enabled, "Expected SSAO enabled")
	assert(env.sdfgi_enabled, "Expected SDFGI enabled")
	assert(env.glow_enabled, "Expected Bloom/Glow enabled")
	assert(env.volumetric_fog_enabled, "Expected Volumetric Fog enabled")

	var phases_seen: Array[String] = []
	var weather_updates := [0]
	var tod_cb := func(_h: float, phase: String) -> void: phases_seen.append(phase)
	var wx_cb := func(_r: float, _w: float) -> void: weather_updates[0] += 1
	EventBus.time_of_day_changed.connect(tod_cb)
	EventBus.weather_changed.connect(wx_cb)

	env_rig.set_preset_day()
	assert(GameState.time_phase == "day", "Expected day phase")
	env_rig.set_preset_sunset()
	assert(GameState.time_phase == "sunset", "Expected sunset phase")
	env_rig.set_preset_rainy_midnight()
	assert(GameState.time_phase == "night", "Expected night phase")
	assert(GameState.rain_intensity > 0.8 and GameState.road_wetness > 0.85, "Expected rainy midnight wetness")

	var water_mat := load("res://world/environment/materials/mat_victoria_harbour_water.tres") as ShaderMaterial
	assert(absf(float(water_mat.get_shader_parameter("night_factor")) - 1.0) < 0.05, "Water shader night_factor not updated")
	assert(float(water_mat.get_shader_parameter("wetness")) > 0.85, "Water shader wetness not updated")

	EventBus.time_of_day_changed.disconnect(tod_cb)
	EventBus.weather_changed.disconnect(wx_cb)

	assert(phases_seen.has("day") and phases_seen.has("sunset") and phases_seen.has("night"), "Missing EventBus time phases")
	assert(weather_updates[0] >= 3, "Expected EventBus weather updates")
	print("LOOKDEV_VERIFY_OK phases=", phases_seen, " weather_events=", weather_updates[0])
