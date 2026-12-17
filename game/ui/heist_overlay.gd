extends CanvasLayer
class_name HeistOverlay
## Compact progression HUD overlay showing push-your-luck chain multiplier, active heist GPS distance,
## and contextual [J] Start Heist / [G] Safehouse Garage prompts.

var heist_manager: HeistManager = null
var safehouse_manager: SafehouseManager = null

var _panel: PanelContainer = null
var _mult_label: Label = null
var _job_label: Label = null
var _hint_label: Label = null


func _ready() -> void:
	layer = 5
	_build_ui()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.anchors_preset = Control.PRESET_TOP_LEFT
	_panel.offset_left = 20.0
	_panel.offset_top = 18.0
	_panel.offset_right = 430.0
	_panel.offset_bottom = 114.0
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	margin.add_child(vbox)

	_mult_label = Label.new()
	_mult_label.text = "CHAIN x1.00  •  HK$0 UNBANKED"
	vbox.add_child(_mult_label)

	_job_label = Label.new()
	_job_label.text = "FREE ROAM • PRESS [J] FOR NEAREST HEIST"
	vbox.add_child(_job_label)

	_hint_label = Label.new()
	_hint_label.text = ""
	vbox.add_child(_hint_label)


func _process(_delta: float) -> void:
	if _mult_label == null:
		return
	_mult_label.text = "CHAIN x%.2f  •  LOOT HK$%d" % [GameState.payout_multiplier, GameState.unbanked_cash]

	var focus := _get_focus_position()
	if heist_manager != null and not heist_manager.active_job.is_empty():
		var job := heist_manager.active_job
		var dist := Vector2(focus.x - float(job["target_pos"].x), focus.z - float(job["target_pos"].z)).length()
		_job_label.text = "%s • %dm TO OBJECTIVE" % [str(job["title"]).to_upper(), int(round(dist))]
	elif GameState.unbanked_cash > 0 and safehouse_manager != null:
		var sh_pos := safehouse_manager.get_nearest_safehouse_pos(focus)
		var dist := Vector2(focus.x - sh_pos.x, focus.z - sh_pos.z).length()
		if GameState.wanted_stars > 0:
			_job_label.text = "EVADE POLICE TO BANK • SAFEHOUSE %dm" % int(round(dist))
		else:
			_job_label.text = "SAFEHOUSE %dm • PRESS [G] AT GARAGE" % int(round(dist))
	elif heist_manager != null:
		var nearest := heist_manager.find_nearest_job(focus)
		if not nearest.is_empty():
			var d := Vector2(focus.x - float(nearest["start_pos"].x), focus.z - float(nearest["start_pos"].z)).length()
			_job_label.text = "[J] %s (%dm)" % [str(nearest["title"]).to_upper(), int(round(d))]

	var hint := ""
	if safehouse_manager != null:
		var near_sh := safehouse_manager.is_near_safehouse(focus, 22.0)
		if not near_sh.is_empty():
			hint = "[G] Open %s" % str(near_sh["name"]) if safehouse_manager.can_enter_safehouse() else "Clear Wanted Stars to Enter Safehouse!"
		elif not safehouse_manager.status_message.is_empty():
			hint = safehouse_manager.status_message
	if hint.is_empty() and heist_manager != null:
		hint = heist_manager.last_event_text
	_hint_label.text = hint


func _get_focus_position() -> Vector3:
	if GameState.is_in_vehicle and is_instance_valid(GameState.current_vehicle):
		return GameState.current_vehicle.global_position
	if is_instance_valid(GameState.player_node):
		return GameState.player_node.global_position
	return Vector3.ZERO
