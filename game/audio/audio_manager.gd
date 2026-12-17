extends Node
class_name AudioManager
## Procedural SFX, Hong Kong synth radio stations, ambience, and police dispatch voice manager.

const AUDIO_MANIFEST := {
	"engine": "res://assets/audio/sfx/engine_loop.wav",
	"drift": "res://assets/audio/sfx/tire_screech.wav",
	"nitro": "res://assets/audio/sfx/nitro_whoosh.wav",
	"impact": "res://assets/audio/sfx/collision_impact.wav",
	"siren": "res://assets/audio/sfx/hk_police_siren.wav",
	"cash": "res://assets/audio/sfx/ui_cash_chime.wav",
	"heist_alert": "res://assets/audio/sfx/ui_heist_alert.wav",
	"harbour": "res://assets/audio/ambience/harbour_night.wav",
	"rain": "res://assets/audio/ambience/rain_loop.wav",
	"radio_1": "res://assets/audio/radio/radio_victoria_synth.wav",
	"radio_2": "res://assets/audio/radio/radio_kowloon_midnight.wav",
	"radio_3": "res://assets/audio/radio/radio_peak_drift_fm.wav",
	"dispatch_1": "res://assets/audio/dispatch/dispatch_star_1.wav",
	"dispatch_2": "res://assets/audio/dispatch/dispatch_star_2.wav",
	"dispatch_3": "res://assets/audio/dispatch/dispatch_star_3.wav",
	"dispatch_4": "res://assets/audio/dispatch/dispatch_star_4.wav",
	"dispatch_5": "res://assets/audio/dispatch/dispatch_star_5.wav",
	"district_central": "res://assets/audio/dispatch/dispatch_district_central.wav",
	"district_wan_chai": "res://assets/audio/dispatch/dispatch_district_wan_chai.wav",
	"district_causeway_bay": "res://assets/audio/dispatch/dispatch_district_causeway_bay.wav",
	"district_victoria_peak": "res://assets/audio/dispatch/dispatch_district_victoria_peak.wav",
}

const LOOP_KEYS := ["engine", "drift", "siren", "harbour", "rain", "radio_1", "radio_2", "radio_3"]
const RADIO_STATIONS := [
	{"key": "", "label": "RADIO OFF"},
	{"key": "radio_1", "label": "Victoria Synth FM"},
	{"key": "radio_2", "label": "Kowloon Midnight"},
	{"key": "radio_3", "label": "Peak Drift FM"},
]

var streams: Dictionary = {}
var loaded_stream_count: int = 0
var radio_index: int = 0
var is_muted: bool = false
var dispatch_play_count: int = 0
var ui_play_count: int = 0

var engine_player: AudioStreamPlayer = null
var drift_player: AudioStreamPlayer = null
var nitro_player: AudioStreamPlayer = null
var siren_player: AudioStreamPlayer = null
var harbour_player: AudioStreamPlayer = null
var rain_player: AudioStreamPlayer = null
var radio_player: AudioStreamPlayer = null
var dispatch_player: AudioStreamPlayer = null
var ui_player: AudioStreamPlayer = null

var _prev_stars: int = 0
var _prev_banked: int = 0
var _was_boosting: bool = false
var _verify_t010: bool = false
var _verify_frames: int = 0
var _verify_done: bool = false
var _headless_dummy: bool = false


func _ready() -> void:
	add_to_group("audio_manager")
	_headless_dummy = DisplayServer.get_name() == "headless"
	_load_all_streams()
	_create_players()
	_connect_events()

	_prev_banked = GameState.banked_cash
	_prev_stars = GameState.wanted_stars
	_verify_t010 = OS.get_cmdline_user_args().has("--verify-t010")

	if streams.has("harbour") and not _headless_dummy:
		harbour_player.stream = streams["harbour"]
		harbour_player.play()
	_on_weather_changed(GameState.rain_intensity, GameState.road_wetness)


func _exit_tree() -> void:
	stop_all_players()
	streams.clear()


func stop_all_players() -> void:
	if is_muted:
		is_muted = false
		AudioServer.set_bus_mute(0, false)
	for p in [engine_player, drift_player, nitro_player, siren_player, harbour_player, rain_player, radio_player, dispatch_player, ui_player]:
		if is_instance_valid(p):
			p.stop()
			p.stream = null


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		if ke.keycode == KEY_B:
			cycle_radio_station()
		elif ke.keycode == KEY_M:
			toggle_mute()


func _process(delta: float) -> void:
	if _verify_t010 and not _verify_done:
		_verify_frames += 1
		if _verify_frames >= 10:
			_verify_done = true
			_run_t010_verification()
			return

	var v := GameState.current_vehicle as DriftVehicleController if (GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle)) else null
	if v != null:
		if not engine_player.playing and streams.has("engine"):
			_safe_play(engine_player, streams["engine"])
		var speed_ratio := clampf(v.get_speed_kph() / 160.0, 0.0, 1.0)
		engine_player.pitch_scale = lerpf(0.72, 2.15, speed_ratio)
		engine_player.volume_db = lerpf(-16.0, -7.0, speed_ratio)

		if v.is_drifting:
			if not drift_player.playing and streams.has("drift"):
				_safe_play(drift_player, streams["drift"])
			drift_player.volume_db = move_toward(drift_player.volume_db, -9.0, delta * 36.0)
		else:
			drift_player.volume_db = move_toward(drift_player.volume_db, -60.0, delta * 45.0)
			if drift_player.volume_db <= -55.0 and drift_player.playing:
				drift_player.stop()

		if v.is_boosting and not _was_boosting and streams.has("nitro"):
			_safe_play(nitro_player, streams["nitro"])
		_was_boosting = v.is_boosting
	else:
		if engine_player.playing:
			engine_player.stop()
		if drift_player.playing:
			drift_player.stop()
		_was_boosting = false

	var siren_needed := GameState.wanted_stars >= 1 or (v != null and v.siren_active)
	if siren_needed:
		if not siren_player.playing and streams.has("siren"):
			_safe_play(siren_player, streams["siren"])
	elif siren_player.playing:
		siren_player.stop()


func _safe_play(player: AudioStreamPlayer, stream: AudioStream) -> void:
	if player == null or stream == null:
		return
	player.stream = stream
	if not _headless_dummy:
		player.play()


func cycle_radio_station() -> String:
	radio_index = (radio_index + 1) % RADIO_STATIONS.size()
	var st: Dictionary = RADIO_STATIONS[radio_index]
	var key := str(st["key"])
	if key.is_empty():
		radio_player.stop()
	elif streams.has(key):
		_safe_play(radio_player, streams[key])
	return str(st["label"])


func toggle_mute() -> bool:
	is_muted = not is_muted
	AudioServer.set_bus_mute(0, is_muted)
	return is_muted


func current_radio_label() -> String:
	return str(RADIO_STATIONS[radio_index]["label"])


func _load_all_streams() -> void:
	streams.clear()
	for k in AUDIO_MANIFEST.keys():
		var path := str(AUDIO_MANIFEST[k])
		var wav: AudioStreamWAV = null
		if ResourceLoader.exists(path):
			wav = load(path) as AudioStreamWAV
		if wav == null:
			var abs_path := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(abs_path):
				wav = AudioStreamWAV.load_from_file(abs_path)
		if wav != null:
			if LOOP_KEYS.has(k):
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_end = int(wav.get_length() * wav.mix_rate)
			streams[k] = wav
	loaded_stream_count = streams.size()


func _create_players() -> void:
	engine_player = _make_player("EnginePlayer", -14.0)
	drift_player = _make_player("DriftPlayer", -60.0)
	nitro_player = _make_player("NitroPlayer", -8.0)
	siren_player = _make_player("SirenPlayer", -14.0)
	harbour_player = _make_player("HarbourAmbiencePlayer", -20.0)
	rain_player = _make_player("RainAmbiencePlayer", -60.0)
	radio_player = _make_player("RadioPlayer", -10.0)
	dispatch_player = _make_player("DispatchPlayer", -5.0)
	ui_player = _make_player("UIPlayer", -7.0)


func _make_player(pname: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = pname
	p.volume_db = vol_db
	add_child(p)
	return p


func _connect_events() -> void:
	EventBus.wanted_level_changed.connect(_on_wanted_level_changed)
	EventBus.district_entered.connect(_on_district_entered)
	EventBus.cash_changed.connect(_on_cash_changed)
	EventBus.heist_started.connect(_on_heist_started)
	EventBus.heist_completed.connect(_on_heist_completed)
	EventBus.weather_changed.connect(_on_weather_changed)
	EventBus.player_entered_vehicle.connect(_on_player_entered_vehicle)
	EventBus.player_exited_vehicle.connect(_on_player_exited_vehicle)


func _on_wanted_level_changed(stars: int, _cooldown: float) -> void:
	if stars > _prev_stars and stars >= 1 and stars <= 5:
		var dkey := "dispatch_%d" % stars
		if streams.has(dkey):
			_safe_play(dispatch_player, streams[dkey])
			dispatch_play_count += 1
	_prev_stars = stars


func _on_district_entered(district_name: String) -> void:
	if GameState.wanted_stars < 1:
		return
	var slug := "district_" + district_name.to_lower().replace(" ", "_")
	if streams.has(slug):
		_safe_play(dispatch_player, streams[slug])
		dispatch_play_count += 1


func _on_cash_changed(banked: int, _unbanked: int) -> void:
	if banked > _prev_banked and streams.has("cash"):
		_safe_play(ui_player, streams["cash"])
		ui_play_count += 1
	_prev_banked = banked


func _on_heist_started(_heist_id: String) -> void:
	if streams.has("heist_alert"):
		_safe_play(ui_player, streams["heist_alert"])
		ui_play_count += 1


func _on_heist_completed(_heist_id: String, _reward: int) -> void:
	if streams.has("cash"):
		_safe_play(ui_player, streams["cash"])
		ui_play_count += 1


func _on_weather_changed(rain_intensity: float, _wetness: float) -> void:
	if rain_intensity > 0.05 and streams.has("rain"):
		if not rain_player.playing:
			_safe_play(rain_player, streams["rain"])
		rain_player.volume_db = lerpf(-28.0, -10.0, clampf(rain_intensity, 0.0, 1.0))
	elif rain_player.playing:
		rain_player.stop()


func _on_player_entered_vehicle(_vehicle: Node3D) -> void:
	if radio_index == 0:
		cycle_radio_station()


func _on_player_exited_vehicle(_vehicle: Node3D) -> void:
	if radio_player.playing:
		radio_player.stop()


func _run_t010_verification() -> void:
	assert(loaded_stream_count == AUDIO_MANIFEST.size(), "Expected %d audio WAVs, loaded %d" % [AUDIO_MANIFEST.size(), loaded_stream_count])

	# Test radio cycling across all 3 stations and back to OFF
	assert(cycle_radio_station() == "Victoria Synth FM")
	assert(cycle_radio_station() == "Kowloon Midnight")
	assert(cycle_radio_station() == "Peak Drift FM")
	assert(cycle_radio_station() == "RADIO OFF")

	# Test mute toggle
	assert(toggle_mute() == true)
	assert(toggle_mute() == false)

	# Test EventBus hooks (dispatch star, district callout, heist alert, cash chime, rain)
	_prev_stars = 0
	GameState.set_wanted_level(2, 0.0)
	EventBus.district_entered.emit("Wan Chai")
	EventBus.heist_started.emit("central_armored_convoy")
	EventBus.heist_completed.emit("central_armored_convoy", 12000)
	EventBus.cash_changed.emit(_prev_banked + 1000, 0)
	EventBus.weather_changed.emit(0.85, 0.9)
	assert(rain_player.stream == streams["rain"], "Rain ambience stream not assigned on weather_changed")
	assert(dispatch_play_count >= 2, "Expected >= 2 dispatch plays, got %d" % dispatch_play_count)
	assert(ui_play_count >= 2, "Expected >= 2 UI chime plays, got %d" % ui_play_count)

	GameState.set_wanted_level(0, 0.0)
	EventBus.weather_changed.emit(0.0, 0.1)
	stop_all_players()

	print(
		"T010_AUDIO_OK streams=%d dispatch_plays=%d ui_plays=%d stations=%d"
		% [loaded_stream_count, dispatch_play_count, ui_play_count, RADIO_STATIONS.size() - 1]
	)
	get_tree().quit(0)
