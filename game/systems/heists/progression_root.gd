extends Node3D
class_name ProgressionRoot
## Integrates HeistManager, SafehouseManager, HeistOverlay, and SafehouseMenu into Main.

@onready var heist_manager: HeistManager = $HeistManager
@onready var safehouse_manager: SafehouseManager = $SafehouseManager
@onready var heist_overlay: HeistOverlay = $HeistOverlay
@onready var safehouse_menu: SafehouseMenu = $SafehouseMenu

var _verify_t009: bool = false
var _frames: int = 0
var _verified: bool = false


func _ready() -> void:
	heist_overlay.heist_manager = heist_manager
	heist_overlay.safehouse_manager = safehouse_manager
	safehouse_menu.safehouse_manager = safehouse_manager
	_verify_t009 = OS.get_cmdline_user_args().has("--verify-t009")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		if ke.keycode == KEY_J and heist_manager.active_job.is_empty():
			var focus := _get_focus_position()
			var job := heist_manager.find_nearest_job(focus)
			if not job.is_empty():
				heist_manager.start_heist(str(job["id"]))
		elif ke.keycode == KEY_G:
			if safehouse_menu.visible:
				safehouse_menu.close_menu()
			else:
				var near_sh := safehouse_manager.is_near_safehouse(_get_focus_position(), 24.0)
				if not near_sh.is_empty():
					if safehouse_manager.can_enter_safehouse():
						safehouse_menu.open_menu()
					else:
						safehouse_manager.status_message = "SHAKE POLICE FIRST (0★ REQUIRED)"
		elif ke.keycode == KEY_ESCAPE and safehouse_menu.visible:
			safehouse_menu.close_menu()


func _physics_process(_delta: float) -> void:
	if not _verify_t009 or _verified:
		return
	_frames += 1
	if _frames >= 18:
		_verified = true
		_run_t009_verification()


func _run_t009_verification() -> void:
	# Reset state for deterministic progression verification
	GameState.banked_cash = 0
	GameState.unbanked_cash = 0
	GameState.payout_multiplier = 1.0
	GameState.completed_heists = PackedStringArray()
	for dk in GameState.district_control.keys():
		GameState.district_control[dk] = 0.0
	safehouse_manager.upgrades = {"engine": 0, "drift_grip": 0, "nitro": 0, "armor": 0}
	safehouse_manager.active_paint = ""

	# 1. Start Central Armored Convoy -> verify GPS route & wanted stars
	assert(heist_manager.start_heist("central_armored_convoy"), "Failed starting central_armored_convoy")
	assert(GameState.active_heist_id == "central_armored_convoy", "active_heist_id mismatch")
	assert(GameState.wanted_stars >= 1, "Heist start did not trigger wanted stars")

	var hud := get_tree().current_scene.get_node_or_null("GameHUD") as GameHUD
	assert(hud != null and hud.minimap.has_gps_target and hud.minimap.gps_route_points.size() >= 2, "Heist GPS route missing")

	# 2. Complete heist -> earn unbanked cash + chain multiplier + safehouse GPS route
	var earned := heist_manager.complete_active_heist()
	assert(earned >= 12000 and GameState.unbanked_cash >= 12000, "Unbanked heist reward missing")
	assert(GameState.payout_multiplier > 1.0, "Chain multiplier did not increase")
	assert(not safehouse_manager.can_enter_safehouse(), "Should block safehouse entry while wanted")

	# 3. Clear heat, bank at safehouse, upgrade engine + paint
	var police := get_tree().current_scene.get_node_or_null("EntitiesRoot/Police") as PolicePursuitManager
	if police != null:
		police.clear_wanted()
	else:
		GameState.set_wanted_level(0, 0.0)
	assert(safehouse_manager.can_enter_safehouse(), "Should allow safehouse entry at 0 stars")

	var bank_res := safehouse_manager.bank_and_repair("Central")
	assert(bool(bank_res["ok"]) and int(bank_res["banked"]) >= 12000, "Safehouse banking failed")
	assert(GameState.unbanked_cash == 0 and GameState.banked_cash >= 12000, "Cash banking state mismatch")
	assert(float(GameState.district_control["Central"]) > 0.35, "District control did not increase")

	safehouse_menu.open_menu()
	assert(safehouse_menu.visible, "SafehouseMenu did not open")
	safehouse_menu.close_menu()

	assert(safehouse_manager.purchase_upgrade("engine"), "Failed purchasing engine upgrade")
	assert(int(safehouse_manager.upgrades["engine"]) == 1, "Engine upgrade level mismatch")
	assert(safehouse_manager.purchase_paint("Neon Magenta"), "Failed purchasing Neon Magenta paint")
	assert(safehouse_manager.active_paint == "Neon Magenta", "Paint mismatch")

	# 4. Verify busted/wrecked unbanked loot forfeiture
	GameState.add_unbanked_cash(500)
	var lost := heist_manager.trigger_busted_or_wrecked("busted")
	assert(lost == 500 and GameState.unbanked_cash == 0, "Busted forfeiture failed")

	# 5. Save and reload user://gta_hk_save.json
	var expected_banked := GameState.banked_cash
	var expected_ctrl := float(GameState.district_control["Central"])
	assert(safehouse_manager.save_progress(), "Save failed")
	assert(FileAccess.file_exists(SaveManager.SAVE_PATH), "Save file missing at user://gta_hk_save.json")

	GameState.banked_cash = 0
	GameState.completed_heists = PackedStringArray()
	GameState.district_control["Central"] = 0.0
	safehouse_manager.upgrades = {"engine": 0, "drift_grip": 0, "nitro": 0, "armor": 0}
	safehouse_manager.active_paint = ""

	assert(safehouse_manager.load_progress(), "Reload failed")
	assert(GameState.banked_cash == expected_banked, "Reloaded banked cash mismatch")
	assert(int(safehouse_manager.upgrades["engine"]) == 1, "Reloaded upgrade mismatch")
	assert(safehouse_manager.active_paint == "Neon Magenta", "Reloaded paint mismatch")
	assert(GameState.completed_heists.has("central_armored_convoy"), "Reloaded completed_heists mismatch")
	assert(is_equal_approx(float(GameState.district_control["Central"]), expected_ctrl), "Reloaded district control mismatch")

	print(
		"T009_HEIST_LOOP_OK banked=%d engine_lv=%d paint=%s central_ctrl=%.2f jobs=%d"
		% [
			GameState.banked_cash,
			int(safehouse_manager.upgrades["engine"]),
			safehouse_manager.active_paint,
			float(GameState.district_control["Central"]),
			HeistManager.JOBS.size(),
		]
	)
	get_tree().quit(0)


func _get_focus_position() -> Vector3:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		return GameState.current_vehicle.global_position
	if is_instance_valid(GameState.player_node):
		return GameState.player_node.global_position
	return Vector3.ZERO
