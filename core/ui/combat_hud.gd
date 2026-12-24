class_name CombatHUD
extends CanvasLayer

## M5 Phase 5B: Polished sci-fi combat HUD with:
## - Top-Left TacticalMinimap
## - Bottom-Left AI-UNIT // ROGUE HP & Shield bars with shield-break flash
## - Bottom-Right 4-slot elemental loadout strip ([1]-[4]) + ammo/reserve
## - Top-Right mission objective tracker + OMNI stock ticker

const ELEMENT_COLORS: Dictionary = {
	"KINETIC": Color(0.92, 0.92, 0.96),
	"INCENDIARY": Color(1.0, 0.45, 0.12),
	"SHOCK": Color(0.18, 0.90, 1.0),
	"CORROSIVE": Color(0.55, 1.0, 0.2),
	"CRYO": Color(0.70, 0.95, 1.0),
	"RADIATION": Color(0.95, 0.25, 0.85),
}

var active_slot: int = 0
var slots: Array[Dictionary] = [
	{"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0},
	{"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0},
	{"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0},
	{"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0},
]

var _shield_break_flash: float = 0.0
var _last_shield: float = -1.0

@onready var _hp_bar: ProgressBar = get_node_or_null("%HpBar") as ProgressBar
@onready var _shield_bar: ProgressBar = get_node_or_null("%ShieldBar") as ProgressBar
@onready var _ammo_label: Label = get_node_or_null("%AmmoLabel") as Label
@onready var _mission_label: Label = get_node_or_null("%MissionLabel") as Label
@onready var _stock_label: Label = get_node_or_null("%StockLabel") as Label
@onready var _slot_labels: Array[Label] = [
	get_node_or_null("%Slot1") as Label,
	get_node_or_null("%Slot2") as Label,
	get_node_or_null("%Slot3") as Label,
	get_node_or_null("%Slot4") as Label,
]


func _process(delta: float) -> void:
	if _shield_break_flash > 0.0:
		_shield_break_flash = maxf(_shield_break_flash - delta * 2.5, 0.0)
		if _shield_bar:
			_shield_bar.modulate = Color(1.0, 0.25, 0.25).lerp(Color.WHITE, 1.0 - _shield_break_flash)


func update_vitals(hp: float, max_hp: float, shield: float, max_shield: float) -> void:
	if _last_shield > 0.0 and shield <= 0.0:
		_shield_break_flash = 1.0
	_last_shield = shield
	if _hp_bar:
		_hp_bar.max_value = maxf(max_hp, 1.0)
		_hp_bar.value = clampf(hp, 0.0, _hp_bar.max_value)
	if _shield_bar:
		_shield_bar.max_value = maxf(max_shield, 1.0)
		_shield_bar.value = clampf(shield, 0.0, _shield_bar.max_value)


func sync_loadout(slot_list: Array, current_index: int) -> void:
	active_slot = clampi(current_index, 0, 3)
	for i in range(4):
		if i < slot_list.size() and slot_list[i] is Dictionary:
			slots[i] = (slot_list[i] as Dictionary).duplicate()
		else:
			slots[i] = {"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0}
	_refresh_slot_ui()


func update_mission_tracker(objective_text: String, relay_progress: String = "", stock_price: float = -1.0) -> void:
	if _mission_label:
		var text := objective_text
		if not relay_progress.is_empty():
			text += "\nRELAY CHAIN: %s" % relay_progress
		_mission_label.text = text
	if _stock_label:
		if stock_price >= 0.0:
			_stock_label.visible = true
			_stock_label.text = "OMNI  $%.2f  ▼" % stock_price
		else:
			_stock_label.visible = false


func _refresh_slot_ui() -> void:
	for i in range(4):
		var lbl := _slot_labels[i]
		if lbl == null:
			continue
		var s: Dictionary = slots[i]
		var elem := str(s.get("element", "KINETIC")).to_upper()
		var col: Color = ELEMENT_COLORS.get(elem, Color.WHITE)
		var prefix := "▶ " if i == active_slot else "  "
		lbl.text = "%s[%d] %s" % [prefix, i + 1, elem.left(4)]
		lbl.modulate = col if i == active_slot else Color(col.r, col.g, col.b, 0.55)
	if _ammo_label:
		var cur: Dictionary = slots[active_slot]
		_ammo_label.text = "%d / %d" % [int(cur.get("ammo", 0)), int(cur.get("reserve", 0))]


func set_prompt(_prompt_text: String) -> void:
	pass


func show_log(_message: String) -> void:
	pass


func set_mission(mission_title: String, objective_text: String) -> void:
	update_mission_tracker("%s — %s" % [mission_title, objective_text])


func get_minimap() -> TacticalMinimap:
	return get_node_or_null("TacticalMinimap") as TacticalMinimap
