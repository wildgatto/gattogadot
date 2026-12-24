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

const ELEMENT_SHORT: Dictionary = {
	"KINETIC": "KIN",
	"INCENDIARY": "FIRE",
	"SHOCK": "SHOCK",
	"CORROSIVE": "CORR",
	"CRYO": "CRYO",
	"RADIATION": "RAD",
}

var _shield_break_flash: float = 0.0
var _last_shield: float = -1.0
var _main_objective_text: String = ""
var _side_objective_text: String = ""

@onready var _boss_backdrop: PanelContainer = get_node_or_null("%BossBackdrop") as PanelContainer
@onready var _boss_name_label: Label = get_node_or_null("%BossNameLabel") as Label
@onready var _boss_hp_bar: ProgressBar = get_node_or_null("%BossHpBar") as ProgressBar
@onready var _boss_shield_bar: ProgressBar = get_node_or_null("%BossShieldBar") as ProgressBar
@onready var _hp_bar: ProgressBar = get_node_or_null("%HpBar") as ProgressBar
@onready var _shield_bar: ProgressBar = get_node_or_null("%ShieldBar") as ProgressBar
@onready var _hp_text: Label = get_node_or_null("%HpText") as Label
@onready var _shield_text: Label = get_node_or_null("%ShieldText") as Label
@onready var _ammo_label: Label = get_node_or_null("%AmmoLabel") as Label
@onready var _mission_label: Label = get_node_or_null("%MissionLabel") as Label
@onready var _stock_label: Label = get_node_or_null("%StockLabel") as Label
@onready var _slot_labels: Array[Label] = [
	get_node_or_null("%Slot1") as Label,
	get_node_or_null("%Slot2") as Label,
	get_node_or_null("%Slot3") as Label,
	get_node_or_null("%Slot4") as Label,
]


func _ready() -> void:
	add_to_group("combat_hud")
	_apply_hud_styles()


func _make_panel_style(border_color: Color = Color(0.18, 0.85, 1.0, 0.65)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.14, 0.72)
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(10)
	return sb


func _make_bar_style(fill_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill_color
	sb.set_corner_radius_all(2)
	return sb


func _apply_hud_styles() -> void:
	for panel_name in ["MissionBackdrop", "VitalsBackdrop", "LoadoutBackdrop"]:
		var p := get_node_or_null(panel_name) as PanelContainer
		if p != null:
			p.add_theme_stylebox_override("panel", _make_panel_style())
	if _hp_bar != null:
		_hp_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.06, 0.14, 0.08, 0.85)))
		_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.18, 0.92, 0.42, 0.95)))
	if _shield_bar != null:
		_shield_bar.add_theme_stylebox_override("background", _make_bar_style(Color(0.05, 0.12, 0.18, 0.85)))
		_shield_bar.add_theme_stylebox_override("fill", _make_bar_style(Color(0.16, 0.86, 1.0, 0.95)))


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
	if _hp_text:
		_hp_text.text = "HP  %d / %d" % [int(round(hp)), int(round(max_hp))]
	if _shield_bar:
		_shield_bar.max_value = maxf(max_shield, 1.0)
		_shield_bar.value = clampf(shield, 0.0, _shield_bar.max_value)
	if _shield_text:
		_shield_text.text = "SHD  %d / %d" % [int(round(shield)), int(round(max_shield))]


func sync_loadout(slot_list: Array, current_index: int) -> void:
	active_slot = clampi(current_index, 0, 3)
	for i in range(4):
		if i < slot_list.size() and slot_list[i] is Dictionary:
			slots[i] = (slot_list[i] as Dictionary).duplicate()
		else:
			slots[i] = {"name": "EMPTY", "element": "KINETIC", "ammo": 0, "reserve": 0}
	_refresh_slot_ui()


func update_region_readout(hub_name: String, biome_label: String) -> void:
	if _mission_label:
		_mission_label.text = "SECTOR: %s // %s" % [hub_name.to_upper(), biome_label.to_upper()]


func update_mission_tracker(objective_text: String, relay_progress: String = "", stock_price: float = -1.0) -> void:
	_main_objective_text = objective_text
	if _mission_label:
		var text := objective_text
		if not relay_progress.is_empty():
			text += "\nRELAY CHAIN: %s" % relay_progress
		if not _side_objective_text.is_empty():
			text += "\n%s" % _side_objective_text
		_mission_label.text = text
	if _stock_label:
		if stock_price >= 0.0:
			_stock_label.visible = true
			_stock_label.text = "OMNI  $%.2f  ▼" % stock_price
		else:
			_stock_label.visible = false


func update_side_mission_tracker(side_text: String) -> void:
	_side_objective_text = side_text
	update_mission_tracker(_main_objective_text)


func _refresh_slot_ui() -> void:
	for i in range(4):
		var lbl := _slot_labels[i]
		if lbl == null:
			continue
		var s: Dictionary = slots[i]
		var elem := str(s.get("element", "KINETIC")).to_upper()
		var short_name: String = str(ELEMENT_SHORT.get(elem, elem.left(4)))
		var col: Color = ELEMENT_COLORS.get(elem, Color.WHITE)
		lbl.text = "[%d] %s" % [i + 1, short_name]
		var card := StyleBoxFlat.new()
		card.bg_color = Color(0.08, 0.13, 0.22, 0.92) if i == active_slot else Color(0.04, 0.06, 0.11, 0.65)
		card.border_color = col if i == active_slot else Color(col.r, col.g, col.b, 0.35)
		card.set_border_width_all(2 if i == active_slot else 1)
		card.set_corner_radius_all(3)
		card.set_content_margin_all(5)
		lbl.add_theme_stylebox_override("normal", card)
		lbl.modulate = col if i == active_slot else Color(col.r, col.g, col.b, 0.68)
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


func show_boss_bar(boss_name: String, hp: float, max_hp: float, shield: float = 0.0, max_shield: float = 0.0, accent: Color = Color(1.0, 0.35, 0.2)) -> void:
	if _boss_backdrop == null:
		return
	_boss_backdrop.visible = true
	_boss_backdrop.add_theme_stylebox_override("panel", _make_panel_style(accent))
	if _boss_name_label != null:
		_boss_name_label.text = boss_name.to_upper()
		_boss_name_label.modulate = accent
	if _boss_hp_bar != null:
		_boss_hp_bar.max_value = maxf(max_hp, 1.0)
		_boss_hp_bar.value = clampf(hp, 0.0, _boss_hp_bar.max_value)
		_boss_hp_bar.add_theme_stylebox_override("fill", _make_bar_style(accent))
	if _boss_shield_bar != null:
		_boss_shield_bar.visible = max_shield > 0.0
		_boss_shield_bar.max_value = maxf(max_shield, 1.0)
		_boss_shield_bar.value = clampf(shield, 0.0, _boss_shield_bar.max_value)


func hide_boss_bar() -> void:
	if _boss_backdrop != null:
		_boss_backdrop.visible = false
