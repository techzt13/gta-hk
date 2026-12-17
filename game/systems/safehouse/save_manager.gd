extends RefCounted
class_name SaveManager
## Persistent JSON save/load helper for GTA HK banked cash, completed heists, districts, and garage upgrades.

const SAVE_PATH := "user://gta_hk_save.json"


static func save_game(upgrades: Dictionary, active_paint: String, path: String = SAVE_PATH) -> bool:
	var completed: Array[String] = []
	for hid in GameState.completed_heists:
		completed.append(str(hid))

	var payload := {
		"version": 1,
		"banked_cash": GameState.banked_cash,
		"completed_heists": completed,
		"district_control": GameState.district_control.duplicate(true),
		"upgrades": upgrades.duplicate(true),
		"active_paint": active_paint,
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("SaveManager: failed to open %s for writing" % path)
		return false
	f.store_string(JSON.stringify(payload, "\t") + "\n")
	f.close()
	return true


static func load_game(path: String = SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"loaded": false}
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"loaded": false}
	var data: Dictionary = parsed

	GameState.banked_cash = int(data.get("banked_cash", 0))
	var restored_heists := PackedStringArray()
	for hid in data.get("completed_heists", []):
		restored_heists.append(str(hid))
	GameState.completed_heists = restored_heists

	var saved_dc: Variant = data.get("district_control", {})
	if typeof(saved_dc) == TYPE_DICTIONARY:
		for dname in (saved_dc as Dictionary).keys():
			GameState.district_control[str(dname)] = clampf(float(saved_dc[dname]), 0.0, 1.0)

	EventBus.cash_changed.emit(GameState.banked_cash, GameState.unbanked_cash)
	return {
		"loaded": true,
		"upgrades": data.get("upgrades", {}),
		"active_paint": str(data.get("active_paint", "")),
	}
