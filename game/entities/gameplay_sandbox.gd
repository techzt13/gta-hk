extends Node3D
## Playable verification sandbox for T006 (Player, Drift Vehicles, HK Police, HUD & GPS Minimap).

@onready var player: PlayerController = $Player
@onready var taxi: DriftVehicleController = $Taxi
@onready var tuner: DriftVehicleController = $Tuner
@onready var police: PolicePursuitManager = $PolicePursuitManager
@onready var hud: GameHUD = $GameHUD

var _verify_mode: bool = false
var _step: int = 0
var _frame_counter: int = 0
var _saw_drift: bool = false
var _entered_events: int = 0
var _exited_events: int = 0
var _wanted_events: int = 0


func _ready() -> void:
	_verify_mode = OS.get_cmdline_user_args().has("--verify-t006")
	if _verify_mode:
		EventBus.player_entered_vehicle.connect(func(_v: Node3D) -> void: _entered_events += 1)
		EventBus.player_exited_vehicle.connect(func(_v: Node3D) -> void: _exited_events += 1)
		EventBus.wanted_level_changed.connect(func(_s: int, _c: float) -> void: _wanted_events += 1)


func _physics_process(_delta: float) -> void:
	if not _verify_mode:
		return
	_frame_counter += 1

	match _step:
		0:
			if _frame_counter >= 4:
				assert(GameState.player_node == player, "GameState.player_node mismatch")
				assert(taxi.get_driver_seat() != null, "Taxi DriverSeat missing")
				assert(hud.minimap.loaded_edge_count > 1000, "Minimap failed to load traffic_graph.json")
				assert(hud.minimap.loaded_landmark_count == 6, "Minimap failed to load 6 landmarks")
				var route_ok := hud.minimap.set_gps_target(Vector3(360.0, 0.0, 188.0))
				assert(route_ok and hud.minimap.gps_route_points.size() >= 2, "GPS A* routing failed")

				assert(player.enter_vehicle(taxi), "Failed entering taxi")
				assert(GameState.is_in_vehicle and GameState.current_vehicle == taxi, "GameState vehicle state mismatch")
				assert(hud.vehicle_panel.visible, "HUD vehicle panel not visible")
				_step = 1
				_frame_counter = 0
		1:
			# Accelerate, then kick out rear axle with handbrake drift
			var hb := _frame_counter > 18
			var st := 0.85 if hb else 0.0
			taxi.set_input_override(true, 1.0, st, hb)
			if taxi.is_drifting:
				_saw_drift = true
			if _frame_counter >= 48:
				taxi.set_input_override(false)
				assert(taxi.get_speed_kph() > 15.0, "Taxi did not accelerate: %f" % taxi.get_speed_kph())
				assert(_saw_drift, "Handbrake drift state never triggered")
				assert(taxi.nitro_charge > 0.35, "Drift did not charge nitro: %f" % taxi.nitro_charge)
				assert(player.exit_vehicle(), "Failed exiting taxi")
				assert(not GameState.is_in_vehicle and player.visible, "Player did not restore on-foot state")
				police.set_wanted_stars(4)
				_step = 2
				_frame_counter = 0
		2:
			if _frame_counter >= 5:
				var markers := police.get_active_unit_markers()
				assert(markers.size() == 5, "Expected 4 cruisers + 1 chopper at 4 stars, got %d" % markers.size())
				assert(hud.stars_label.text == "★★★★☆", "HUD stars mismatch: " + hud.stars_label.text)

				# Move player next to first cruiser and test EMP Pulse gadget
				var cruiser_pos: Vector3 = markers[0]["pos"]
				player.global_position = cruiser_pos + Vector3(2.5, 0.2, 0.0)
				var emp_hits := player.trigger_gadget()
				assert(emp_hits >= 1, "EMP Pulse should stall nearby police cruiser")

				GameState.add_unbanked_cash(2500)
				assert(GameState.bank_all_cash() == 2500, "Banking failed")
				GameState.set_district("Wan Chai")
				assert(hud.district_label.text == "WAN CHAI", "HUD district banner mismatch")
				assert(hud.cash_label.text.contains("HK$2500"), "HUD cash label mismatch")
				assert(_entered_events >= 1 and _exited_events >= 1 and _wanted_events >= 1, "Missing EventBus signals")

				police.clear_wanted()
				print(
					"T006_GAMEPLAY_VERIFY_OK speed_kph=%.1f nitro=%.2f edges=%d landmarks=%d"
					% [taxi.get_speed_kph(), taxi.nitro_charge, hud.minimap.loaded_edge_count, hud.minimap.loaded_landmark_count]
				)
				_verify_mode = false
				get_tree().quit(0)
