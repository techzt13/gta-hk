extends Node
## Global event bus singleton connecting Map, World, Vehicles, Police, Heists, and UI.

@warning_ignore("unused_signal")
signal time_of_day_changed(hour: float, phase_name: String)

@warning_ignore("unused_signal")
signal weather_changed(rain_intensity: float, wetness: float)

@warning_ignore("unused_signal")
signal wanted_level_changed(stars: int, cooldown_progress: float)

@warning_ignore("unused_signal")
signal cash_changed(banked: int, unbanked: int)

@warning_ignore("unused_signal")
signal district_entered(district_name: String)

@warning_ignore("unused_signal")
signal heist_started(heist_id: String)

@warning_ignore("unused_signal")
signal heist_completed(heist_id: String, reward: int)

@warning_ignore("unused_signal")
signal player_entered_vehicle(vehicle: Node3D)

@warning_ignore("unused_signal")
signal player_exited_vehicle(vehicle: Node3D)
