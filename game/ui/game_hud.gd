extends CanvasLayer
class_name GameHUD
## Main GTA HK gameplay HUD wired to EventBus signals, GameState, PlayerController, and DriftVehicleController.

@onready var stars_label: Label = $TopRightPanel/Margin/VBox/StarsRow/StarsLabel
@onready var cooldown_bar: ProgressBar = $TopRightPanel/Margin/VBox/CooldownBar
@onready var cash_label: Label = $TopRightPanel/Margin/VBox/CashLabel
@onready var time_weather_label: Label = $TopRightPanel/Margin/VBox/TimeWeatherLabel
@onready var district_label: Label = $DistrictBanner/DistrictLabel
@onready var heist_label: Label = $HeistBanner/HeistLabel
@onready var vehicle_panel: PanelContainer = $BottomRightPanel
@onready var vehicle_name_label: Label = %VehicleName
@onready var speed_label: Label = %SpeedLabel
@onready var nitro_bar: ProgressBar = %NitroBar
@onready var nitro_percent: Label = %NitroPercent
@onready var boost_indicator: Label = %Boost
@onready var drift_indicator: Label = %Drift
@onready var siren_indicator: Label = %Siren
@onready var gadget_panel: PanelContainer = $GadgetPanel
@onready var gadget_label: Label = $GadgetPanel/Margin/GadgetLabel
@onready var prompt_label: Label = $PromptLabel
@onready var minimap: HKMinimapWidget = $MinimapFrame/MinimapWidget


func _ready() -> void:
	EventBus.wanted_level_changed.connect(_on_wanted_level_changed)
	EventBus.cash_changed.connect(_on_cash_changed)
	EventBus.district_entered.connect(_on_district_entered)
	EventBus.time_of_day_changed.connect(_on_time_of_day_changed)
	EventBus.weather_changed.connect(_on_weather_changed)
	EventBus.heist_started.connect(_on_heist_started)
	EventBus.heist_completed.connect(_on_heist_completed)
	EventBus.player_entered_vehicle.connect(_refresh_dashboard)
	EventBus.player_exited_vehicle.connect(_refresh_dashboard)

	_on_wanted_level_changed(GameState.wanted_stars, GameState.wanted_cooldown_progress)
	_on_cash_changed(GameState.banked_cash, GameState.unbanked_cash)
	_on_district_entered(GameState.current_district)
	_on_time_of_day_changed(GameState.time_of_day_hour, GameState.time_phase)
	_on_weather_changed(GameState.rain_intensity, GameState.road_wetness)
	_refresh_dashboard()


func _process(_delta: float) -> void:
	_refresh_dashboard()


func _refresh_dashboard(_changed_vehicle: Node3D = null) -> void:
	var vehicle: DriftVehicleController
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		vehicle = GameState.current_vehicle as DriftVehicleController
	vehicle_panel.visible = vehicle != null
	gadget_panel.visible = vehicle == null
	if vehicle != null:
		vehicle_name_label.text = vehicle.display_name
		speed_label.text = "%03d" % roundi(vehicle.get_speed_kph())
		nitro_bar.value = clampf(vehicle.nitro_charge, 0.0, 1.0) * 100.0
		nitro_percent.text = "%d%%" % roundi(nitro_bar.value)
		_set_indicator(boost_indicator, vehicle.is_boosting, Color("55f1df"))
		_set_indicator(drift_indicator, vehicle.is_drifting, Color("ffbe62"))
		_set_indicator(siren_indicator, vehicle.siren_active, Color("ff728d"))
		prompt_label.text = "[F] Exit Vehicle"
		prompt_label.visible = true
	else:
		var p := GameState.player_node as PlayerController
		if p != null:
			gadget_label.text = "GADGET [Q / 1-3]: %s" % p.active_gadget_name()
			prompt_label.text = p.nearby_vehicle_prompt
			prompt_label.visible = not p.nearby_vehicle_prompt.is_empty()
		else:
			prompt_label.visible = false


func _on_wanted_level_changed(stars: int, cooldown_progress: float) -> void:
	var filled := ""
	for i in range(5):
		filled += "★" if i < stars else "☆"
	stars_label.text = filled
	stars_label.modulate = Color(1.0, 0.28, 0.30) if stars > 0 else Color(0.65, 0.70, 0.78)
	cooldown_bar.visible = stars > 0
	cooldown_bar.value = clampf(cooldown_progress * 100.0, 0.0, 100.0)


func _on_cash_changed(banked: int, unbanked: int) -> void:
	cash_label.text = "BANK HK$%d   |   LOOT HK$%d" % [banked, unbanked]


func _on_district_entered(district_name: String) -> void:
	district_label.text = district_name.to_upper()


func _on_time_of_day_changed(hour: float, phase_name: String) -> void:
	var h := int(floor(hour)) % 24
	var m := int(round((hour - floor(hour)) * 60.0)) % 60
	var wx := "RAIN" if GameState.rain_intensity > 0.2 else "CLEAR"
	time_weather_label.text = "%02d:%02d  •  %s  •  %s" % [h, m, phase_name.to_upper(), wx]


func _on_weather_changed(_rain_intensity: float, _wetness: float) -> void:
	_on_time_of_day_changed(GameState.time_of_day_hour, GameState.time_phase)


func _on_heist_started(heist_id: String) -> void:
	heist_label.text = "ACTIVE CONTRACT: %s" % heist_id.to_upper()
	heist_label.get_parent().visible = true


func _on_heist_completed(heist_id: String, reward: int) -> void:
	heist_label.text = "SECURED %s (+HK$%d) — REACH SAFEHOUSE" % [heist_id.to_upper(), reward]
	heist_label.get_parent().visible = true


func _set_indicator(label: Label, active: bool, accent: Color) -> void:
	label.text = ("● " if active else "○ ") + String(label.name).to_upper()
	label.self_modulate = accent if active else Color("99aabb")
