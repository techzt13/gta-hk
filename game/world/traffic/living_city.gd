extends Node3D
class_name LivingCityRoot
## Container coordinating OSM civilian traffic, North Shore double-decker trams, and sidewalk pedestrians.

@onready var traffic_manager: TrafficManager = $TrafficManager
@onready var tram_east: HKTram = $HKTram_Eastbound
@onready var tram_west: HKTram = $HKTram_Westbound
@onready var pedestrian_manager: PedestrianManager = $PedestrianManager

var _verify_t008: bool = false
var _frames: int = 0
var _stage: int = 0


func _ready() -> void:
	_verify_t008 = OS.get_cmdline_user_args().has("--verify-t008")


func _physics_process(_delta: float) -> void:
	if not _verify_t008:
		return
	_frames += 1

	match _stage:
		0:
			if _frames >= 35:
				assert(traffic_manager.active_vehicle_count >= 15, "Expected >= 15 traffic cars, got %d" % traffic_manager.active_vehicle_count)
				assert(traffic_manager.total_distance_traveled > 10.0, "Traffic vehicles did not advance")
				assert(tram_east.distance_traveled > 1.0 and tram_west.distance_traveled > 1.0, "Trams did not advance along corridor")
				assert(tram_east.bell_stream != null and tram_west.bell_stream != null, "Tram bell AudioStreamWAV missing")
				assert(pedestrian_manager.active_pedestrian_count >= 12, "Expected >= 12 pedestrians, got %d" % pedestrian_manager.active_pedestrian_count)

				var player := GameState.player_node as PlayerController
				assert(player != null, "Player missing in Main")
				var hijacked := traffic_manager.hijack_nearest_traffic(player, 400.0)
				assert(hijacked != null and GameState.is_in_vehicle and GameState.current_vehicle == hijacked, "Failed hijacking traffic vehicle")
				assert(player.exit_vehicle(), "Failed exiting hijacked traffic vehicle")

				GameState.set_wanted_level(1, 0.0)
				_stage = 1
				_frames = 0
		1:
			if _frames >= 3:
				assert(pedestrian_manager.fleeing_count > 0, "Pedestrians did not flee at 1+ wanted star")
				GameState.set_wanted_level(0, 0.0)
				print(
					"T008_LIVING_CITY_OK traffic=%d dist=%.1f trams=2 peds=%d fleeing=%d"
					% [
						traffic_manager.active_vehicle_count,
						traffic_manager.total_distance_traveled,
						pedestrian_manager.active_pedestrian_count,
						pedestrian_manager.fleeing_count,
					]
				)
				_verify_t008 = false
				get_tree().quit(0)
