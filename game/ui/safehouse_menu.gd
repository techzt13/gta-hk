extends CanvasLayer
class_name SafehouseMenu
## Interactive Safehouse Garage UI for banking cash, repairing vehicles, buying upgrades/paints, and viewing district control.

var safehouse_manager: SafehouseManager = null

@onready var cash_label: Label = $Panel/Margin/VBox/CashLabel
@onready var status_label: Label = $Panel/Margin/VBox/StatusLabel
@onready var upgrades_box: VBoxContainer = $Panel/Margin/VBox/UpgradesBox
@onready var paints_box: HFlowContainer = $Panel/Margin/VBox/PaintsBox
@onready var districts_label: Label = $Panel/Margin/VBox/DistrictsLabel
@onready var bank_button: Button = $Panel/Margin/VBox/ActionsRow/BankButton
@onready var close_button: Button = $Panel/Margin/VBox/ActionsRow/CloseButton

var _upgrade_buttons: Dictionary = {}
var _paint_buttons: Dictionary = {}


func _ready() -> void:
	visible = false
	bank_button.pressed.connect(_on_bank_pressed)
	close_button.pressed.connect(close_menu)
	_build_dynamic_buttons()


func open_menu() -> void:
	if safehouse_manager == null:
		return
	safehouse_manager.bank_and_repair()
	refresh()
	visible = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func close_menu() -> void:
	visible = false


func refresh() -> void:
	if safehouse_manager == null:
		return
	cash_label.text = "BANKED: HK$%d   |   ACTIVE PAINT: %s" % [
		GameState.banked_cash,
		safehouse_manager.active_paint if not safehouse_manager.active_paint.is_empty() else "Factory",
	]
	status_label.text = safehouse_manager.status_message

	for uid in _upgrade_buttons.keys():
		var btn: Button = _upgrade_buttons[uid]
		var cfg: Dictionary = SafehouseManager.UPGRADES[uid]
		var lvl := int(safehouse_manager.upgrades.get(uid, 0))
		var cost := safehouse_manager.get_upgrade_cost(uid)
		if cost < 0:
			btn.text = "%s (Lv %d/%d — MAX)" % [cfg["label"], lvl, int(cfg["max_level"])]
			btn.disabled = true
		else:
			btn.text = "%s (Lv %d/%d) — HK$%d" % [cfg["label"], lvl, int(cfg["max_level"]), cost]
			btn.disabled = GameState.banked_cash < cost

	for pname in _paint_buttons.keys():
		var pbtn: Button = _paint_buttons[pname]
		pbtn.disabled = (safehouse_manager.active_paint == pname) or (GameState.banked_cash < SafehouseManager.PAINT_COST)

	var dc_parts: PackedStringArray = PackedStringArray()
	for dname in GameState.district_control.keys():
		var pct := int(round(float(GameState.district_control[dname]) * 100.0))
		dc_parts.append("%s: %d%%" % [str(dname), pct])
	districts_label.text = "DISTRICT CONTROL — " + "  |  ".join(dc_parts)


func _build_dynamic_buttons() -> void:
	for uid in SafehouseManager.UPGRADES.keys():
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func() -> void:
			if safehouse_manager != null:
				safehouse_manager.purchase_upgrade(uid)
				refresh()
		)
		upgrades_box.add_child(btn)
		_upgrade_buttons[uid] = btn

	for pname in SafehouseManager.PAINT_PRESETS.keys():
		var pbtn := Button.new()
		pbtn.text = "%s (HK$%d)" % [pname, SafehouseManager.PAINT_COST]
		pbtn.pressed.connect(func() -> void:
			if safehouse_manager != null:
				safehouse_manager.purchase_paint(pname)
				refresh()
		)
		paints_box.add_child(pbtn)
		_paint_buttons[pname] = pbtn


func _on_bank_pressed() -> void:
	if safehouse_manager != null:
		safehouse_manager.bank_and_repair()
		refresh()
