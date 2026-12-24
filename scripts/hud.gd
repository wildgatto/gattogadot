extends CanvasLayer

@onready var sector_label: Label = $SectorLabel
@onready var prompt_label: Label = $PromptLabel
@onready var ability_bar: Label = $AbilityBar
@onready var weapon_label: Label = $WeaponLabel
@onready var log_label: Label = $LogLabel
@onready var clear_timer: Timer = $ClearTimer

@onready var nexus_panel: PanelContainer = $NexusPanel
@onready var map_option: OptionButton = $NexusPanel/Margin/VBox/MapOption
@onready var travel_map_btn: Button = $NexusPanel/Margin/VBox/TravelMapBtn
@onready var biome_option: OptionButton = $NexusPanel/Margin/VBox/BiomeOption
@onready var seed_input: LineEdit = $NexusPanel/Margin/VBox/SeedRow/SeedInput
@onready var random_seed_btn: Button = $NexusPanel/Margin/VBox/SeedRow/RandomSeedBtn
@onready var travel_proc_btn: Button = $NexusPanel/Margin/VBox/TravelProcBtn
@onready var travel_dungeon_btn: Button = $NexusPanel/Margin/VBox/TravelDungeonBtn
@onready var close_btn: Button = $NexusPanel/Margin/VBox/CloseBtn

var _map_ids: Array[String] = []
var _biome_ids: Array[String] = []


func _ready() -> void:
	prompt_label.text = ""
	log_label.text = "WASD: Move | Shift: Sprint | Space x2/Hold: Double-Jump & Glide | Q: Dash | F: Grapple | E: Interact | LMB: Fire | R: Reload | Tab: Cycle Weapon"
	weapon_label.text = "NO WEAPON EQUIPPED"
	clear_timer.timeout.connect(_on_clear_timer_timeout)

	SignalBus.ai_log_message.connect(show_log)
	SignalBus.sector_loaded.connect(_on_sector_loaded)
	SignalBus.player_ability_cooldowns_changed.connect(_on_cooldowns_changed)
	SignalBus.nexus_terminal_opened.connect(_on_nexus_terminal_opened)
	SignalBus.weapon_loadout_changed.connect(_on_weapon_loadout_changed)

	travel_map_btn.pressed.connect(_on_travel_map_pressed)
	random_seed_btn.pressed.connect(_on_random_seed_pressed)
	travel_proc_btn.pressed.connect(_on_travel_proc_pressed)
	travel_dungeon_btn.pressed.connect(_on_travel_dungeon_pressed)
	close_btn.pressed.connect(_close_nexus)


func _unhandled_input(event: InputEvent) -> void:
	if nexus_panel.visible and event.is_action_pressed("ui_cancel"):
		_close_nexus()
		get_viewport().set_input_as_handled()


func set_prompt(text: String) -> void:
	prompt_label.text = text


func show_log(message: String) -> void:
	log_label.text = message
	clear_timer.start(4.5)


func _on_clear_timer_timeout() -> void:
	log_label.text = ""


func _on_sector_loaded(sector_name: String, sector_id: String, seed_value: int, biome_id: String) -> void:
	if sector_id == "procedural":
		sector_label.text = "SECTOR: %s  |  SEED: %d  |  %s" % [sector_name, seed_value, biome_id]
	else:
		sector_label.text = "SECTOR: %s  |  MAP: %s" % [sector_name, sector_id]


func _on_cooldowns_changed(
	dash_cd: float, _dash_max: float,
	grapple_cd: float, _grapple_max: float,
	ordnance_cd: float, _ordnance_max: float,
	repkit_cd: float, _repkit_max: float
) -> void:
	ability_bar.text = "[Q] DASH: %s | [F] GRAPPLE: %s | [G] ORDNANCE: %s | [H] REPKIT: %s" % [
		_fmt_cd(dash_cd),
		_fmt_cd(grapple_cd),
		_fmt_cd(ordnance_cd),
		_fmt_cd(repkit_cd),
	]


func _fmt_cd(val: float) -> String:
	return "RDY" if val <= 0.05 else "%.1fs" % val


func _on_weapon_loadout_changed(
	_slots: Array, _active_slot: int, _ammo_in_mag: int, _magazine_size: int,
	_reloading: bool, weapon_name: String, rarity_name: String, element_name: String
) -> void:
	if weapon_label == null:
		return
	var rarity_idx := WeaponData.Rarity.keys().find(rarity_name.to_upper())
	var rarity_color: Color = WeaponData.get_rarity_color(rarity_idx if rarity_idx >= 0 else 0)
	var ammo_text := "RELOADING..." if _reloading else "%d/%d" % [_ammo_in_mag, _magazine_size]
	weapon_label.modulate = rarity_color
	weapon_label.text = "%s [%s | %s] | AMMO %s | SLOT %d/%d" % [
		weapon_name, rarity_name, element_name, ammo_text, _active_slot + 1, max(_slots.size(), 1)
	]


func _on_nexus_terminal_opened(_terminal: Node) -> void:
	_populate_nexus_lists()
	nexus_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_nexus() -> void:
	nexus_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _populate_nexus_lists() -> void:
	map_option.clear()
	_map_ids.clear()
	for m in ContentRegistry.get_all_maps():
		_map_ids.append(m.map_id)
		map_option.add_item("%s (%s)" % [m.display_name, m.map_id])

	biome_option.clear()
	_biome_ids.clear()
	for b in ContentRegistry.get_all_biomes():
		_biome_ids.append(b.biome_id)
		biome_option.add_item(b.display_name)


func _on_travel_map_pressed() -> void:
	var idx := map_option.selected
	if idx >= 0 and idx < _map_ids.size():
		_close_nexus()
		SignalBus.sector_travel_requested.emit(_map_ids[idx], 0, "")


func _on_random_seed_pressed() -> void:
	seed_input.text = str(randi() % 999999 + 1)


func _on_travel_proc_pressed() -> void:
	var biome_idx := biome_option.selected
	var biome_id: String = _biome_ids[biome_idx] if (biome_idx >= 0 and biome_idx < _biome_ids.size()) else "base:corp_wasteland"
	var raw_seed := seed_input.text.strip_edges()
	var seed_val: int = 0
	if raw_seed.is_empty():
		seed_val = randi() % 999999 + 1
	elif raw_seed.is_valid_int():
		seed_val = raw_seed.to_int()
	else:
		seed_val = absi(raw_seed.hash())
	_close_nexus()
	SignalBus.sector_travel_requested.emit("procedural", seed_val, biome_id)


func _on_travel_dungeon_pressed() -> void:
	var raw_seed := seed_input.text.strip_edges()
	var seed_val: int = randi() % 999999 + 1 if raw_seed.is_empty() else (raw_seed.to_int() if raw_seed.is_valid_int() else absi(raw_seed.hash()))
	_close_nexus()
	SignalBus.sector_travel_requested.emit("dungeon", seed_val, "vault")
