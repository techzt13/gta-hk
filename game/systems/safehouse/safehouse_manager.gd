extends Node3D
class_name SafehouseManager
## Manages Hong Kong Island Safehouse Garages, cash banking, vehicle repair/tuning, paints, and save persistence.

const SAFEHOUSES := [
	{"id": "central_garage", "name": "Central Safehouse Garage", "district": "Central", "pos": Vector3(95.0, 14.5, -162.0)},
	{"id": "wanchai_garage", "name": "Wan Chai Hideout Garage", "district": "Wan Chai", "pos": Vector3(1640.0, 11.0, 260.0)},
	{"id": "peak_garage", "name": "Victoria Peak Lookout Garage", "district": "Victoria Peak", "pos": Vector3(-760.0, 394.0, 1020.0)},
]

const UPGRADES := {
	"engine": {"label": "Engine / Top Speed", "base_cost": 3000, "step_cost": 2000, "max_level": 5},
	"drift_grip": {"label": "Drift Grip & Tires", "base_cost": 2500, "step_cost": 1500, "max_level": 5},
	"nitro": {"label": "Nitro Capacity", "base_cost": 2500, "step_cost": 1500, "max_level": 5},
	"armor": {"label": "Armor Plating", "base_cost": 3500, "step_cost": 2000, "max_level": 5},
}

const PAINT_PRESETS := {
	"HK Taxi Red": Color(0.85, 0.11, 0.19),
	"Midnight Indigo": Color(0.09, 0.14, 0.34),
	"Jade Metallic": Color(0.05, 0.52, 0.35),
	"Neon Magenta": Color(0.92, 0.14, 0.55),
	"Cyber Gold": Color(0.95, 0.72, 0.14),
	"Stealth Matte": Color(0.14, 0.15, 0.18),
}
const PAINT_COST := 1500

var upgrades: Dictionary = {"engine": 0, "drift_grip": 0, "nitro": 0, "armor": 0}
var active_paint: String = ""
var status_message: String = ""

var _base_vehicle_stats: Dictionary = {}
var _beacon_beams: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("safehouse_manager")
	_spawn_beacons()
	EventBus.player_entered_vehicle.connect(_on_player_entered_vehicle)

	var args := OS.get_cmdline_user_args()
	var is_verify := args.has("--verify-t007") or args.has("--verify-t008") or args.has("--verify-t009")
	if not is_verify:
		load_progress()


func _process(_delta: float) -> void:
	_update_beacon_beams()


func _spawn_beacons() -> void:
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.12, 0.92, 0.52, 1.0)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.12, 0.92, 0.52)
	ring_mat.emission_energy_multiplier = 2.0

	for sh in SAFEHOUSES:
		var anchor := Node3D.new()
		anchor.name = str(sh["id"])
		anchor.position = sh["pos"]

		var ring := MeshInstance3D.new()
		ring.name = "GroundRing"
		var tm := TorusMesh.new()
		tm.inner_radius = 2.46
		tm.outer_radius = 2.74
		tm.rings = 32
		tm.ring_segments = 12
		tm.material = ring_mat
		ring.mesh = tm
		ring.position = Vector3(0.0, 0.16, 0.0)
		anchor.add_child(ring)

		var beam := MeshInstance3D.new()
		beam.name = "MarkerBeam"
		var bm := CylinderMesh.new()
		bm.top_radius = 0.125
		bm.bottom_radius = 0.125
		bm.height = 14.0
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.albedo_color = Color(0.12, 0.92, 0.52, 0.26)
		bm.material = bmat
		beam.mesh = bm
		beam.position = Vector3(0.0, 7.0, 0.0)
		anchor.add_child(beam)
		_beacon_beams.append({"root": anchor, "beam": beam, "mat": bmat, "base_alpha": 0.26})

		var area := Area3D.new()
		area.collision_layer = GameState.LAYER_TRIGGERS
		area.collision_mask = GameState.LAYER_PLAYER | GameState.LAYER_VEHICLES
		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 14.0
		col.shape = sph
		area.add_child(col)
		anchor.add_child(area)

		add_child(anchor)


func _update_beacon_beams() -> void:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var cam_pos := cam.global_position if cam != null else (
		GameState.player_node.global_position if is_instance_valid(GameState.player_node) else Vector3(123.54, 15.0, -179.84)
	)
	for entry in _beacon_beams:
		var root := entry["root"] as Node3D
		var beam := entry["beam"] as MeshInstance3D
		var bmat := entry["mat"] as StandardMaterial3D
		var base_a := float(entry["base_alpha"])
		if root == null or beam == null or bmat == null:
			continue
		var dist := cam_pos.distance_to(root.global_position)
		var fade := smoothstep(25.0, 55.0, dist)
		beam.visible = fade > 0.01
		var c := bmat.albedo_color
		c.a = base_a * fade
		bmat.albedo_color = c


func can_enter_safehouse() -> bool:
	return GameState.wanted_stars == 0


func get_nearest_safehouse_pos(from_pos: Vector3) -> Vector3:
	var best_pos: Vector3 = SAFEHOUSES[0]["pos"]
	var best_dist := INF
	for sh in SAFEHOUSES:
		var p: Vector3 = sh["pos"]
		var d := p.distance_to(from_pos)
		if d < best_dist:
			best_dist = d
			best_pos = p
	return best_pos


func is_near_safehouse(from_pos: Vector3, radius: float = 20.0) -> Dictionary:
	for sh in SAFEHOUSES:
		var p: Vector3 = sh["pos"]
		if Vector2(p.x - from_pos.x, p.z - from_pos.z).length() <= radius:
			return sh
	return {}


func bank_and_repair(district_override: String = "") -> Dictionary:
	if not can_enter_safehouse():
		status_message = "SHAKE POLICE FIRST (0★ REQUIRED)"
		return {"ok": false, "reason": "wanted", "banked": 0}

	var banked_now := GameState.bank_all_cash()
	var district := district_override if not district_override.is_empty() else GameState.current_district
	if banked_now > 0:
		var cur_ctrl := float(GameState.district_control.get(district, 0.0))
		GameState.district_control[district] = clampf(cur_ctrl + 0.15, 0.0, 1.0)

	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		var v := GameState.current_vehicle as DriftVehicleController
		if v != null:
			v.emp_stall_timer = 0.0
			v.nitro_charge = 1.0
			v.rotation = Vector3(0.0, v.rotation.y, 0.0)
			apply_upgrades_to_vehicle(v)

	save_progress()
	status_message = "BANKED HK$%d • GARAGE READY" % banked_now if banked_now > 0 else "VEHICLE REPAIRED • GARAGE READY"
	return {"ok": true, "banked": banked_now, "district": district}


func get_upgrade_cost(upgrade_id: String) -> int:
	if not UPGRADES.has(upgrade_id):
		return 0
	var cfg: Dictionary = UPGRADES[upgrade_id]
	var lvl := int(upgrades.get(upgrade_id, 0))
	if lvl >= int(cfg["max_level"]):
		return -1
	return int(cfg["base_cost"]) + lvl * int(cfg["step_cost"])


func purchase_upgrade(upgrade_id: String) -> bool:
	if not UPGRADES.has(upgrade_id):
		return false
	var cost := get_upgrade_cost(upgrade_id)
	if cost <= 0:
		status_message = "%s MAXED" % UPGRADES[upgrade_id]["label"]
		return false
	if not GameState.spend_banked_cash(cost):
		status_message = "NEED HK$%d" % cost
		return false
	upgrades[upgrade_id] = int(upgrades.get(upgrade_id, 0)) + 1
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		var v := GameState.current_vehicle as DriftVehicleController
		if v != null:
			apply_upgrades_to_vehicle(v)
	save_progress()
	status_message = "%s LV %d INSTALLED" % [UPGRADES[upgrade_id]["label"], int(upgrades[upgrade_id])]
	return true


func purchase_paint(paint_name: String) -> bool:
	if not PAINT_PRESETS.has(paint_name):
		return false
	if active_paint == paint_name:
		return true
	if not GameState.spend_banked_cash(PAINT_COST):
		status_message = "PAINT REQUIRES HK$%d" % PAINT_COST
		return false
	active_paint = paint_name
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		var v := GameState.current_vehicle as DriftVehicleController
		if v != null:
			apply_upgrades_to_vehicle(v)
	save_progress()
	status_message = "PAINT APPLIED: %s" % paint_name
	return true


func apply_upgrades_to_vehicle(vehicle: DriftVehicleController) -> void:
	if vehicle == null:
		return
	var vid := vehicle.get_instance_id()
	if not _base_vehicle_stats.has(vid):
		_base_vehicle_stats[vid] = {
			"engine_force": vehicle.engine_force,
			"max_speed_mps": vehicle.max_speed_mps,
			"rear_grip_drift": vehicle.rear_grip_drift,
			"drift_yaw_assist": vehicle.drift_yaw_assist,
			"nitro_force": vehicle.nitro_force,
			"mass": vehicle.mass,
		}
	var base: Dictionary = _base_vehicle_stats[vid]
	var eng_lvl := int(upgrades.get("engine", 0))
	var grip_lvl := int(upgrades.get("drift_grip", 0))
	var nitro_lvl := int(upgrades.get("nitro", 0))
	var armor_lvl := int(upgrades.get("armor", 0))

	vehicle.engine_force = float(base["engine_force"]) * (1.0 + eng_lvl * 0.12)
	vehicle.max_speed_mps = float(base["max_speed_mps"]) + eng_lvl * 3.5
	vehicle.rear_grip_drift = maxf(1.4, float(base["rear_grip_drift"]) - grip_lvl * 0.12)
	vehicle.drift_yaw_assist = float(base["drift_yaw_assist"]) * (1.0 + grip_lvl * 0.10)
	vehicle.nitro_force = float(base["nitro_force"]) * (1.0 + nitro_lvl * 0.15)
	vehicle.mass = float(base["mass"]) * (1.0 + armor_lvl * 0.08)

	if not active_paint.is_empty() and PAINT_PRESETS.has(active_paint):
		_apply_paint_color(vehicle, PAINT_PRESETS[active_paint])


func save_progress(path: String = SaveManager.SAVE_PATH) -> bool:
	return SaveManager.save_game(upgrades, active_paint, path)


func load_progress(path: String = SaveManager.SAVE_PATH) -> bool:
	var res := SaveManager.load_game(path)
	if not bool(res.get("loaded", false)):
		return false
	var saved_up: Variant = res.get("upgrades", {})
	if typeof(saved_up) == TYPE_DICTIONARY:
		for k in upgrades.keys():
			upgrades[k] = int((saved_up as Dictionary).get(k, 0))
	active_paint = str(res.get("active_paint", ""))
	return true


func _on_player_entered_vehicle(vehicle: Node3D) -> void:
	var dv := vehicle as DriftVehicleController
	if dv != null:
		apply_upgrades_to_vehicle(dv)


func _apply_paint_color(vehicle: DriftVehicleController, col: Color) -> void:
	var chassis := _find_chassis(vehicle)
	if chassis == null or chassis.mesh == null:
		return
	for idx in range(chassis.mesh.get_surface_count()):
		var mat := chassis.get_active_material(idx) as StandardMaterial3D
		if mat != null and mat.resource_name == "Clearcoat":
			var dup := mat.duplicate() as StandardMaterial3D
			dup.albedo_color = col
			chassis.set_surface_override_material(idx, dup)


func _find_chassis(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and node.name == "Chassis":
		return node as MeshInstance3D
	for c in node.get_children():
		var found := _find_chassis(c)
		if found != null:
			return found
	return null
