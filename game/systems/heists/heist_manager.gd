extends Node3D
class_name HeistManager
## Manages the 5 Hong Kong Island heist & street contract jobs, GPS routing, chain multipliers,
## police escalation, and busted/wrecked unbanked loot forfeiture.

const JOBS := [
	{
		"id": "central_armored_convoy",
		"title": "Central Armored Convoy",
		"district": "Central",
		"start_pos": Vector3(185.0, 14.0, -140.0),
		"target_pos": Vector3(355.0, 6.0, 145.0),
		"reward": 12000,
		"start_stars": 2,
		"peak_stars": 3,
		"control_gain": 0.35,
	},
	{
		"id": "causeway_bay_smash_grab",
		"title": "Causeway Bay Smash & Grab",
		"district": "Causeway Bay",
		"start_pos": Vector3(2585.0, 11.0, 155.0),
		"target_pos": Vector3(1760.0, 11.0, 290.0),
		"reward": 9500,
		"start_stars": 1,
		"peak_stars": 2,
		"control_gain": 0.35,
	},
	{
		"id": "victoria_peak_midnight_drift",
		"title": "Victoria Peak Midnight Drift",
		"district": "Victoria Peak",
		"start_pos": Vector3(-320.0, 185.0, 520.0),
		"target_pos": Vector3(-810.0, 396.0, 1055.0),
		"reward": 16000,
		"start_stars": 2,
		"peak_stars": 3,
		"control_gain": 0.40,
	},
	{
		"id": "aberdeen_dock_smuggling",
		"title": "Aberdeen Dock Smuggling",
		"district": "Aberdeen",
		"start_pos": Vector3(-310.0, 4.0, 3620.0),
		"target_pos": Vector3(180.0, 4.0, 3450.0),
		"reward": 14000,
		"start_stars": 2,
		"peak_stars": 3,
		"control_gain": 0.40,
	},
	{
		"id": "repulse_bay_villa_heist",
		"title": "Repulse Bay Villa Heist",
		"district": "Stanley",
		"start_pos": Vector3(4050.0, 18.0, 4920.0),
		"target_pos": Vector3(5450.0, 12.0, 6520.0),
		"reward": 22000,
		"start_stars": 2,
		"peak_stars": 4,
		"control_gain": 0.45,
	},
]

var active_job: Dictionary = {}
var last_event_text: String = ""

var _start_beacons: Dictionary = {}
var _objective_beacon: Node3D = null
var _beacon_beams: Array[Dictionary] = []
var _busted_timer: float = 0.0
var _water_wreck_timer: float = 0.0


func _ready() -> void:
	add_to_group("heist_manager")
	_spawn_job_beacons()


func _process(_delta: float) -> void:
	_update_beacon_beams()


func _spawn_job_beacons() -> void:
	var start_mat := StandardMaterial3D.new()
	start_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	start_mat.albedo_color = Color(1.0, 0.78, 0.16, 1.0)
	start_mat.emission_enabled = true
	start_mat.emission = Color(1.0, 0.75, 0.14)
	start_mat.emission_energy_multiplier = 2.0

	for job in JOBS:
		var node := _create_beacon_node(str(job["id"]), job["start_pos"], Color(1.0, 0.78, 0.16), start_mat)
		add_child(node)
		_start_beacons[str(job["id"])] = node

	var obj_mat := StandardMaterial3D.new()
	obj_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	obj_mat.albedo_color = Color(0.16, 0.94, 1.0, 1.0)
	obj_mat.emission_enabled = true
	obj_mat.emission = Color(0.16, 0.94, 1.0)
	obj_mat.emission_energy_multiplier = 2.2
	_objective_beacon = _create_beacon_node("ActiveObjectiveBeacon", Vector3.ZERO, Color(0.16, 0.94, 1.0), obj_mat)
	_objective_beacon.visible = false
	add_child(_objective_beacon)


func _create_beacon_node(bname: String, pos: Vector3, beam_col: Color, ring_mat: Material) -> Node3D:
	var root := Node3D.new()
	root.name = bname
	root.position = pos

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
	root.add_child(ring)

	var beam := MeshInstance3D.new()
	beam.name = "MarkerBeam"
	var bm := CylinderMesh.new()
	bm.top_radius = 0.125
	bm.bottom_radius = 0.125
	bm.height = 14.0
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(beam_col.r, beam_col.g, beam_col.b, 0.28)
	bm.material = bmat
	beam.mesh = bm
	beam.position = Vector3(0.0, 7.0, 0.0)
	root.add_child(beam)
	_beacon_beams.append({"root": root, "beam": beam, "mat": bmat, "base_alpha": 0.28})

	var area := Area3D.new()
	area.collision_layer = GameState.LAYER_TRIGGERS
	area.collision_mask = GameState.LAYER_PLAYER | GameState.LAYER_VEHICLES
	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 12.0
	col.shape = sph
	area.add_child(col)
	root.add_child(area)
	return root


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
		if not root.visible:
			beam.visible = false
			continue
		var dist := cam_pos.distance_to(root.global_position)
		var fade := smoothstep(25.0, 55.0, dist)
		beam.visible = fade > 0.01
		var c := bmat.albedo_color
		c.a = base_a * fade
		bmat.albedo_color = c


func get_job_by_id(heist_id: String) -> Dictionary:
	for job in JOBS:
		if str(job["id"]) == heist_id:
			return job
	return {}


func find_nearest_job(from_pos: Vector3, max_dist_m: float = INF) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := max_dist_m
	for job in JOBS:
		var d := (job["start_pos"] as Vector3).distance_to(from_pos)
		if d < best_dist:
			best_dist = d
			best = job
	return best


func start_heist(heist_id: String) -> bool:
	var job := get_job_by_id(heist_id)
	if job.is_empty():
		return false
	active_job = job
	GameState.start_heist(heist_id)
	last_event_text = "JOB ACTIVE: %s -> DRIVE TO OBJECTIVE" % str(job["title"]).to_upper()

	if _objective_beacon != null:
		_objective_beacon.global_position = job["target_pos"]
		_objective_beacon.visible = true

	_route_gps(job["target_pos"])
	_escalate_police(int(job["start_stars"]))
	return true


func complete_active_heist() -> int:
	if active_job.is_empty():
		return 0
	var hid := str(active_job["id"])
	var reward := int(active_job["reward"])
	var district := str(active_job["district"])
	var peak_stars := int(active_job["peak_stars"])
	var gain := float(active_job["control_gain"])

	var before_unbanked := GameState.unbanked_cash
	GameState.complete_heist(hid, reward)
	var earned := GameState.unbanked_cash - before_unbanked

	GameState.payout_multiplier = minf(3.0, GameState.payout_multiplier + 0.25)
	var cur_ctrl := float(GameState.district_control.get(district, 0.0))
	GameState.district_control[district] = clampf(cur_ctrl + gain, 0.0, 1.0)

	if _objective_beacon != null:
		_objective_beacon.visible = false
	active_job = {}

	_escalate_police(peak_stars)
	var sh_mgr := _get_safehouse_manager()
	if sh_mgr != null:
		_route_gps(sh_mgr.get_nearest_safehouse_pos(_get_focus_position()))

	last_event_text = "SECURED +HK$%d! SHAKE POLICE TO BANK AT SAFEHOUSE" % earned
	return earned


func trigger_busted_or_wrecked(reason: String = "busted") -> int:
	var lost := GameState.forfeit_unbanked_cash()
	active_job = {}
	GameState.active_heist_id = ""
	if _objective_beacon != null:
		_objective_beacon.visible = false
	_busted_timer = 0.0
	_water_wreck_timer = 0.0

	var police := _get_police_manager()
	if police != null:
		police.clear_wanted()
	else:
		GameState.set_wanted_level(0, 0.0)

	var minimap := _get_minimap()
	if minimap != null:
		minimap.clear_gps_target()

	last_event_text = "%s! LOST HK$%d UNBANKED LOOT" % [reason.to_upper(), lost]
	return lost


func _physics_process(delta: float) -> void:
	var focus := _get_focus_position()

	if not active_job.is_empty():
		var target_pos: Vector3 = active_job["target_pos"]
		if Vector2(focus.x - target_pos.x, focus.z - target_pos.z).length() <= 16.0:
			complete_active_heist()
			return

	# Check busted condition: police close while player stopped with wanted stars >= 1
	if GameState.wanted_stars >= 1:
		var speed := _get_focus_speed()
		var police_close := false
		for u in get_tree().get_nodes_in_group("police_units"):
			var n := u as Node3D
			if n != null and n.global_position.distance_to(focus) <= 6.8:
				police_close = true
				break
		if police_close and speed < 1.8:
			_busted_timer += delta
			if _busted_timer >= 3.5:
				trigger_busted_or_wrecked("busted")
				return
		else:
			_busted_timer = maxf(0.0, _busted_timer - delta * 2.0)
	else:
		_busted_timer = 0.0

	# Check vehicle submerged/wrecked in Victoria Harbour
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle) and GameState.current_vehicle.global_position.y < -1.8:
		_water_wreck_timer += delta
		if _water_wreck_timer >= 1.5:
			trigger_busted_or_wrecked("wrecked")
	else:
		_water_wreck_timer = 0.0


func _escalate_police(min_stars: int) -> void:
	var police := _get_police_manager()
	if police != null:
		police.report_crime(float(min_stars) * 25.0, min_stars)
	else:
		GameState.set_wanted_level(maxi(GameState.wanted_stars, min_stars), 0.0)


func _route_gps(world_pos: Vector3) -> void:
	var minimap := _get_minimap()
	if minimap != null:
		minimap.set_gps_target(world_pos)


func _get_minimap() -> HKMinimapWidget:
	var huds := get_tree().get_nodes_in_group("game_hud")
	if not huds.is_empty():
		var hud := huds[0] as GameHUD
		if hud != null:
			return hud.minimap
	var root := get_tree().current_scene
	if root != null:
		var hud_node := root.get_node_or_null("GameHUD") as GameHUD
		if hud_node != null:
			return hud_node.minimap
	return null


func _get_police_manager() -> PolicePursuitManager:
	var mgrs := get_tree().get_nodes_in_group("police_manager")
	return mgrs[0] as PolicePursuitManager if not mgrs.is_empty() else null


func _get_safehouse_manager() -> SafehouseManager:
	var mgrs := get_tree().get_nodes_in_group("safehouse_manager")
	return mgrs[0] as SafehouseManager if not mgrs.is_empty() else null


func _get_focus_position() -> Vector3:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		return GameState.current_vehicle.global_position
	if is_instance_valid(GameState.player_node):
		return GameState.player_node.global_position
	return Vector3.ZERO


func _get_focus_speed() -> float:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		return (GameState.current_vehicle as RigidBody3D).linear_velocity.length()
	if is_instance_valid(GameState.player_node):
		return (GameState.player_node as CharacterBody3D).velocity.length()
	return 0.0
