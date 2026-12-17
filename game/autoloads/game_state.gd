extends Node
## Global game state singleton holding world constants, player progression, and runtime state.

const WORLD_ORIGIN_LAT := 22.2810
const WORLD_ORIGIN_LON := 114.1580
const CHUNK_SIZE_M := 500.0
const OCEAN_LEVEL_Y := 0.0

const LAYER_WORLD_TERRAIN := 1 << 0
const LAYER_WORLD_BUILDINGS := 1 << 1
const LAYER_WATER := 1 << 2
const LAYER_PLAYER := 1 << 3
const LAYER_VEHICLES := 1 << 4
const LAYER_POLICE := 1 << 5
const LAYER_PEDESTRIANS := 1 << 6
const LAYER_TRIGGERS := 1 << 7

var time_of_day_hour: float = 17.5
var time_phase: String = "sunset"

var rain_intensity: float = 0.0
var road_wetness: float = 0.2

var wanted_stars: int = 0
var wanted_cooldown_progress: float = 0.0

var banked_cash: int = 0
var unbanked_cash: int = 0
var payout_multiplier: float = 1.0

var current_district: String = "Central"
var active_heist_id: String = ""
var completed_heists: PackedStringArray = PackedStringArray()

var district_control: Dictionary = {
	"Central": 0.0,
	"Wan Chai": 0.0,
	"Causeway Bay": 0.0,
	"Victoria Peak": 0.0,
	"Aberdeen": 0.0,
	"Stanley": 0.0,
}

var player_node: Node3D = null
var current_vehicle: Node3D = null
var is_in_vehicle: bool = false


func _ready() -> void:
	EventBus.player_entered_vehicle.connect(_on_player_entered_vehicle)
	EventBus.player_exited_vehicle.connect(_on_player_exited_vehicle)


func _on_player_entered_vehicle(vehicle: Node3D) -> void:
	current_vehicle = vehicle
	is_in_vehicle = vehicle != null


func _on_player_exited_vehicle(vehicle: Node3D) -> void:
	if current_vehicle == vehicle or vehicle == null:
		current_vehicle = null
	is_in_vehicle = false


func set_time_of_day(hour: float, phase_name: String = "") -> void:
	var wrapped_hour := fposmod(hour, 24.0)
	var resolved_phase := phase_name
	if resolved_phase.is_empty():
		if wrapped_hour >= 6.0 and wrapped_hour < 17.0:
			resolved_phase = "day"
		elif (wrapped_hour >= 17.0 and wrapped_hour < 19.5) or (wrapped_hour >= 5.0 and wrapped_hour < 6.0):
			resolved_phase = "sunset"
		else:
			resolved_phase = "night"
	time_of_day_hour = wrapped_hour
	time_phase = resolved_phase
	EventBus.time_of_day_changed.emit(time_of_day_hour, time_phase)


func set_weather(new_rain_intensity: float, new_wetness: float) -> void:
	rain_intensity = clampf(new_rain_intensity, 0.0, 1.0)
	road_wetness = clampf(new_wetness, 0.0, 1.0)
	EventBus.weather_changed.emit(rain_intensity, road_wetness)


func set_wanted_level(stars: int, cooldown_progress: float = 0.0) -> void:
	wanted_stars = clampi(stars, 0, 5)
	wanted_cooldown_progress = clampf(cooldown_progress, 0.0, 1.0)
	EventBus.wanted_level_changed.emit(wanted_stars, wanted_cooldown_progress)


func add_unbanked_cash(amount: int) -> void:
	if amount <= 0:
		return
	unbanked_cash += amount
	EventBus.cash_changed.emit(banked_cash, unbanked_cash)


func bank_all_cash() -> int:
	var banked_amount := unbanked_cash
	if banked_amount <= 0:
		return 0
	banked_cash += banked_amount
	unbanked_cash = 0
	payout_multiplier = 1.0
	EventBus.cash_changed.emit(banked_cash, unbanked_cash)
	return banked_amount


func forfeit_unbanked_cash() -> int:
	var lost_amount := unbanked_cash
	unbanked_cash = 0
	payout_multiplier = 1.0
	if lost_amount > 0:
		EventBus.cash_changed.emit(banked_cash, unbanked_cash)
	return lost_amount


func spend_banked_cash(amount: int) -> bool:
	if amount < 0 or banked_cash < amount:
		return false
	banked_cash -= amount
	EventBus.cash_changed.emit(banked_cash, unbanked_cash)
	return true


func set_district(district_name: String) -> void:
	if district_name.is_empty() or district_name == current_district:
		return
	current_district = district_name
	EventBus.district_entered.emit(current_district)


func start_heist(heist_id: String) -> void:
	if heist_id.is_empty():
		return
	active_heist_id = heist_id
	EventBus.heist_started.emit(heist_id)


func complete_heist(heist_id: String, reward: int) -> void:
	if heist_id.is_empty():
		return
	if active_heist_id == heist_id:
		active_heist_id = ""
	if not completed_heists.has(heist_id):
		completed_heists.append(heist_id)
	var scaled_reward := int(round(maxf(0.0, float(reward)) * payout_multiplier))
	if scaled_reward > 0:
		unbanked_cash += scaled_reward
		EventBus.cash_changed.emit(banked_cash, unbanked_cash)
	EventBus.heist_completed.emit(heist_id, scaled_reward)


func set_player_vehicle(vehicle: Node3D) -> void:
	var prev_vehicle := current_vehicle
	if vehicle == prev_vehicle and is_in_vehicle == (vehicle != null):
		return
	if prev_vehicle != null and vehicle != prev_vehicle:
		EventBus.player_exited_vehicle.emit(prev_vehicle)
	if vehicle != null:
		EventBus.player_entered_vehicle.emit(vehicle)


func world_pos_to_chunk(pos: Vector3) -> Vector2i:
	return Vector2i(
		int(floor(pos.x / CHUNK_SIZE_M)),
		int(floor(pos.z / CHUNK_SIZE_M))
	)
