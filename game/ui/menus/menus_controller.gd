extends CanvasLayer
class_name MenusController
## Title Screen, Pause Menu (Esc), Graphics Quality Presets, and Photo-Mode Time/Weather controls.

const PRESETS := ["Low", "Medium", "High"]
const MEDIUM_REFLECTION_STEPS := 48
const HIGH_REFLECTION_STEPS := 96

@onready var title_panel: PanelContainer = $TitleScreen
@onready var play_button: Button = $TitleScreen/Margin/VBox/PlayButton
@onready var continue_button: Button = $TitleScreen/Margin/VBox/ContinueButton
@onready var title_graphics_button: Button = $TitleScreen/Margin/VBox/GraphicsButton
@onready var title_quit_button: Button = $TitleScreen/Margin/VBox/QuitButton

@onready var pause_panel: PanelContainer = $PauseMenu
@onready var resume_button: Button = $PauseMenu/Margin/VBox/ResumeButton
@onready var gfx_low_btn: Button = $PauseMenu/Margin/VBox/GraphicsRow/LowButton
@onready var gfx_med_btn: Button = $PauseMenu/Margin/VBox/GraphicsRow/MedButton
@onready var gfx_high_btn: Button = $PauseMenu/Margin/VBox/GraphicsRow/HighButton
@onready var photo_day_btn: Button = $PauseMenu/Margin/VBox/PhotoRow/DayButton
@onready var photo_sunset_btn: Button = $PauseMenu/Margin/VBox/PhotoRow/SunsetButton
@onready var photo_night_btn: Button = $PauseMenu/Margin/VBox/PhotoRow/MidnightButton
@onready var photo_rain_btn: Button = $PauseMenu/Margin/VBox/PhotoRow/RainButton
@onready var pause_quit_button: Button = $PauseMenu/Margin/VBox/QuitButton

var current_preset: String = "Medium"
var in_game: bool = false

var _verify_t011: bool = false
var _frames: int = 0
var _verified: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20

	play_button.pressed.connect(start_new_game)
	continue_button.pressed.connect(continue_saved_game)
	title_graphics_button.pressed.connect(cycle_graphics_preset)
	title_quit_button.pressed.connect(quit_game)

	resume_button.pressed.connect(func() -> void: set_paused(false))
	gfx_low_btn.pressed.connect(func() -> void: apply_graphics_preset("Low"))
	gfx_med_btn.pressed.connect(func() -> void: apply_graphics_preset("Medium"))
	gfx_high_btn.pressed.connect(func() -> void: apply_graphics_preset("High"))

	photo_day_btn.pressed.connect(func() -> void: _apply_photo_preset("day"))
	photo_sunset_btn.pressed.connect(func() -> void: _apply_photo_preset("sunset"))
	photo_night_btn.pressed.connect(func() -> void: _apply_photo_preset("night"))
	photo_rain_btn.pressed.connect(func() -> void: _apply_photo_preset("rain"))
	pause_quit_button.pressed.connect(quit_game)

	continue_button.disabled = not FileAccess.file_exists(SaveManager.SAVE_PATH)

	var args := OS.get_cmdline_user_args()
	_verify_t011 = args.has("--verify-t011")
	var any_verify := (
		args.has("--verify-t007")
		or args.has("--verify-t008")
		or args.has("--verify-t009")
		or args.has("--verify-t010")
		or args.has("--verify-t013")
		or args.has("--verify-t014")
		or args.has("--verify-t015")
		or args.has("--verify-t016")
	)

	if any_verify:
		title_panel.visible = false
		pause_panel.visible = false
		in_game = true
	else:
		title_panel.visible = true
		pause_panel.visible = false
		in_game = false
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	apply_graphics_preset(current_preset)
	_refresh_graphics_labels()


func _unhandled_input(event: InputEvent) -> void:
	if not in_game:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			var sh_menu := _find_safehouse_menu()
			if sh_menu != null and sh_menu.visible:
				return
			toggle_pause()
			get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if not _verify_t011 or _verified:
		return
	_frames += 1
	if _frames >= 16:
		_verified = true
		_run_t011_verification()


func start_new_game() -> void:
	in_game = true
	title_panel.visible = false
	set_paused(false)


func continue_saved_game() -> void:
	var sh_mgr := _find_safehouse_manager()
	if sh_mgr != null:
		sh_mgr.load_progress()
	start_new_game()


func toggle_pause() -> void:
	set_paused(not pause_panel.visible)


func set_paused(paused: bool) -> void:
	pause_panel.visible = paused
	get_tree().paused = paused
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED)


func cycle_graphics_preset() -> String:
	var idx := (PRESETS.find(current_preset) + 1) % PRESETS.size()
	apply_graphics_preset(PRESETS[idx])
	return current_preset


func apply_graphics_preset(preset: String) -> void:
	if not PRESETS.has(preset):
		return
	current_preset = preset
	var world_env := _find_world_environment()
	if world_env != null and world_env.environment != null:
		var env := world_env.environment
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		# Stay on the existing Forward+ passes: changing GI/fog pipelines during
		# a menu switch stalls rendering on Metal, even when gameplay is paused.
		env.sdfgi_enabled = false
		env.volumetric_fog_enabled = false
		env.glow_enabled = true
		env.ssr_enabled = preset != "Low"
		env.ssao_enabled = preset != "Low"
		env.ssr_max_steps = HIGH_REFLECTION_STEPS if preset == "High" else MEDIUM_REFLECTION_STEPS
		env.ssao_detail = 0.8 if preset == "High" else 0.5
	_refresh_graphics_labels()


func quit_game() -> void:
	get_tree().paused = false
	get_tree().quit(0)


func _refresh_graphics_labels() -> void:
	title_graphics_button.text = "Graphics Preset: %s" % current_preset
	gfx_high_btn.tooltip_text = "Longer screen-space reflections and finer contact shading. No SDFGI or volumetric fog."
	title_graphics_button.tooltip_text = gfx_high_btn.tooltip_text if current_preset == "High" else "Cycle graphics quality"


func _apply_photo_preset(mode: String) -> void:
	var rig := _find_env_rig()
	if rig == null:
		return
	match mode:
		"day":
			rig.set_preset_day()
		"sunset":
			rig.set_preset_sunset()
		"night":
			rig.set_preset_rainy_midnight()
		"rain":
			var next_r := 0.0 if rig.target_rain_intensity > 0.2 else 0.85
			rig.set_rain(next_r, 0.9 if next_r > 0.2 else 0.08)


func _find_world_environment() -> WorldEnvironment:
	var root := get_tree().current_scene
	return root.get_node_or_null("EnvironmentRoot/HKEnvironmentRig/WorldEnvironment") as WorldEnvironment if root != null else null


func _find_env_rig() -> TimeOfDayController:
	var root := get_tree().current_scene
	return root.get_node_or_null("EnvironmentRoot/HKEnvironmentRig") as TimeOfDayController if root != null else null


func _find_safehouse_manager() -> SafehouseManager:
	var mgrs := get_tree().get_nodes_in_group("safehouse_manager")
	return mgrs[0] as SafehouseManager if not mgrs.is_empty() else null


func _find_safehouse_menu() -> SafehouseMenu:
	var root := get_tree().current_scene
	return root.get_node_or_null("ProgressionRoot/SafehouseMenu") as SafehouseMenu if root != null else null


func _run_t011_verification() -> void:
	var root := get_tree().current_scene
	var skyline := root.get_node_or_null("WorldRoot/KowloonSkyline") as KowloonSkyline
	assert(skyline != null and skyline.position.z < -1200.0, "KowloonSkyline must sit at Z < -1200m")
	assert(skyline.get_mesh_count() >= 1, "KowloonSkyline has no meshes")

	assert(title_panel.visible, "TitleScreen should be visible on launch")
	var we := _find_world_environment()
	assert(current_preset == "Medium" and we.environment.ssr_enabled and not we.environment.sdfgi_enabled, "Default Medium preset mismatch")
	apply_graphics_preset("Low")
	assert(not we.environment.ssr_enabled and not we.environment.sdfgi_enabled, "Low preset mismatch")
	cycle_graphics_preset()
	assert(current_preset == "Medium")
	assert(we.environment.ssr_enabled and not we.environment.sdfgi_enabled, "Medium preset mismatch")
	cycle_graphics_preset()
	assert(current_preset == "High")
	assert(we.environment.ssr_enabled and we.environment.ssao_enabled
		and we.environment.ssr_max_steps > MEDIUM_REFLECTION_STEPS
		and not we.environment.sdfgi_enabled and not we.environment.volumetric_fog_enabled, "High preset mismatch")
	cycle_graphics_preset()
	assert(current_preset == "Low")
	cycle_graphics_preset()
	assert(current_preset == "Medium")
	assert(we.environment.ssr_max_steps == MEDIUM_REFLECTION_STEPS and is_equal_approx(we.environment.ssao_detail, 0.5), "Medium settings not restored")

	start_new_game()
	assert(in_game and not title_panel.visible, "Play did not enter gameplay")
	toggle_pause()
	assert(pause_panel.visible and get_tree().paused, "Pause menu did not open")
	_apply_photo_preset("night")
	assert(GameState.time_phase == "night", "Photo mode night preset failed")
	toggle_pause()
	assert(not pause_panel.visible and not get_tree().paused, "Pause menu did not resume")

	var has_icon := (
		FileAccess.file_exists("res://assets/icon/GTA_HK.icns")
		or FileAccess.file_exists(OS.get_executable_path().get_base_dir().path_join("../Resources/icon.icns"))
	)
	assert(has_icon, "GTA_HK.icns missing")

	print("T011_RELEASE_OK skyline_z=%.1f meshes=%d preset=%s" % [skyline.position.z, skyline.get_mesh_count(), current_preset])
	print("T012_STARTUP_FIX_OK preset=%s sdfgi=%s" % [current_preset, str(we.environment.sdfgi_enabled)])
	get_tree().quit(0)
