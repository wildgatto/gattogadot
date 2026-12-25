class_name WorkbenchUI
extends CanvasLayer

const LegendaryDatabaseScript = preload("res://core/loot/legendary_database.gd")
const LegendaryPerkVFXScript = preload("res://core/loot/legendary_perk_vfx.gd")
const MegacorpMarketScript = preload("res://core/economy/megacorp_market.gd")
const ShieldSystemScript = preload("res://core/combat/shield_system.gd")
const WeaponPersonalityScript = preload("res://core/combat/weapon_personality.gd")

## M5/M11: Interactive weapon & Hover-Bike workbench UI (toggle with B).
## Includes live 3D weapon preview SubViewport, owned Legendary equip slots,
## resource-powered Barrel / Scope / Elemental Core mod crafting, and Hover-Bike upgrades.

const CRAFT_COSTS: Dictionary = {
	"barrel": {"resource": "alloy", "amount": 5, "damage_bonus": 14.0, "fire_rate_bonus": 0.4},
	"scope": {"resource": "flux", "amount": 4, "crit_bonus": 0.08, "range_bonus": 12.0},
	"core": {"resource": "plasma_cell", "amount": 6, "damage_bonus": 10.0, "element": DamageTypes.Element.SHOCK},
}

const SCRAP_MOD_COSTS: Dictionary = {
	"elemental_core": 20,
	"optic": 25,
	"magazine": 20,
}

const SCRAP_VALUES_BY_RARITY: Array[int] = [10, 20, 35, 55, 85]
const ELEMENTAL_CORE_CYCLE: Array[int] = [
	DamageTypes.Element.SHOCK,
	DamageTypes.Element.INCENDIARY,
	DamageTypes.Element.RADIATION,
	DamageTypes.Element.CORROSIVE,
]

const BIKE_UPGRADES: Array[Dictionary] = [
	{"id": "turbo_boost", "label": "Turbo Boost [Shift]", "credits": 250, "resource": "flux", "amount": 5},
	{"id": "jump_thrusters", "label": "Jump Thrusters [Space]", "credits": 250, "resource": "alloy", "amount": 6},
	{"id": "ramming_shield", "label": "Ramming Energy Shield", "credits": 300, "resource": "cryo_core", "amount": 4},
	{"id": "plasma_turret", "label": "Nose-Mounted Plasma Turret [LMB]", "credits": 350, "resource": "plasma_cell", "amount": 6},
]

signal mod_crafted(slot_id: String, weapon: ProceduralWeaponData)
signal bike_upgraded(module_id: String, new_tier: int)
signal legendary_equipped(weapon_id: String)

@onready var _panel: Control = get_node_or_null("%Panel") as Control
@onready var _summary_label: Label = get_node_or_null("%SummaryLabel") as Label
@onready var _parts_label: Label = get_node_or_null("%PartsLabel") as Label

var workbench: WeaponWorkbench = null
var active_weapon: ProceduralWeaponData = null
var market: Node = null
var handle_hotkey_internally: bool = true
var active_tab: String = "weapons"

var _preview_viewport: SubViewport = null
var _preview_pivot: Node3D = null
var _preview_mesh: MeshInstance3D = null
var _tabs_box: HBoxContainer = null
var _tab_content: VBoxContainer = null


func _ready() -> void:
	visible = false
	_build_m11_ui()


func _process(delta: float) -> void:
	if visible and _preview_pivot != null:
		_preview_pivot.rotate_y(delta * 0.85)


func _unhandled_input(event: InputEvent) -> void:
	if not handle_hotkey_internally:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_B:
		visible = not visible
		refresh()


func bind_workbench(wb: WeaponWorkbench, weapon: ProceduralWeaponData = null) -> void:
	workbench = wb
	if weapon != null:
		active_weapon = weapon
	refresh()


func _build_m11_ui() -> void:
	if _panel == null:
		return
	var host := VBoxContainer.new()
	host.name = "M11Host"
	host.add_theme_constant_override("separation", 8)
	_panel.add_child(host)

	# 3D Weapon Preview SubViewport
	var vpc := SubViewportContainer.new()
	vpc.custom_minimum_size = Vector2(360, 140)
	vpc.stretch = true
	host.add_child(vpc)

	_preview_viewport = SubViewport.new()
	_preview_viewport.size = Vector2i(360, 140)
	_preview_viewport.transparent_bg = true
	_preview_viewport.own_world_3d = true
	vpc.add_child(_preview_viewport)

	var cam := Camera3D.new()
	cam.look_at_from_position(Vector3(0.0, 0.3, 2.4), Vector3.ZERO, Vector3.UP)
	_preview_viewport.add_child(cam)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, 40.0, 0.0)
	_preview_viewport.add_child(light)

	_preview_pivot = Node3D.new()
	_preview_viewport.add_child(_preview_pivot)

	_preview_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.2, 0.28, 0.22)
	_preview_mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.24, 0.32)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.90, 1.0)
	mat.emission_energy_multiplier = 1.4
	_preview_mesh.material_override = mat
	_preview_pivot.add_child(_preview_mesh)

	_tabs_box = HBoxContainer.new()
	_tabs_box.add_theme_constant_override("separation", 8)
	host.add_child(_tabs_box)

	var btn_w := Button.new()
	btn_w.text = "LEGENDARIES & MODS"
	btn_w.pressed.connect(func() -> void:
		active_tab = "weapons"
		refresh()
	)
	_tabs_box.add_child(btn_w)

	var btn_b := Button.new()
	btn_b.text = "HOVER-BIKE UPGRADES"
	btn_b.pressed.connect(func() -> void:
		active_tab = "vehicle"
		refresh()
	)
	_tabs_box.add_child(btn_b)

	var btn_m := Button.new()
	btn_m.text = "MARKET TERMINAL"
	btn_m.pressed.connect(func() -> void:
		active_tab = "market"
		refresh()
	)
	_tabs_box.add_child(btn_m)

	var btn_s := Button.new()
	btn_s.text = "SHIELD CORES"
	btn_s.pressed.connect(func() -> void:
		active_tab = "shields"
		refresh()
	)
	_tabs_box.add_child(btn_s)

	_tab_content = VBoxContainer.new()
	_tab_content.add_theme_constant_override("separation", 6)
	host.add_child(_tab_content)


func craft_mod(weapon: ProceduralWeaponData, slot_id: String, save_mgr: Node = null) -> bool:
	if weapon == null or not CRAFT_COSTS.has(slot_id):
		return false
	var cfg: Dictionary = CRAFT_COSTS[slot_id]
	var res_id := str(cfg.get("resource", "alloy"))
	var cost := int(cfg.get("amount", 5))
	var sm: Node = save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("spend_resource"):
		if not bool(sm.call("spend_resource", res_id, cost)):
			return false
	var mod_part: Dictionary = {
		"id": "crafted_%s_%d" % [slot_id, Time.get_ticks_msec()],
		"name": "Crafted %s Mod" % slot_id.capitalize(),
		"slot": slot_id,
		"damage_bonus": float(cfg.get("damage_bonus", 0.0)),
		"fire_rate_bonus": float(cfg.get("fire_rate_bonus", 0.0)),
		"crit_bonus": float(cfg.get("crit_bonus", 0.0)),
		"range_bonus": float(cfg.get("range_bonus", 0.0)),
		"rarity": int(weapon.rarity),
	}
	if cfg.has("element"):
		mod_part["element"] = int(cfg["element"])
	weapon.parts[slot_id] = mod_part
	WeaponWorkbench.recalculate_stats(weapon)
	if sm != null:
		var cm: Variant = sm.get("crafted_weapon_mods")
		if cm is Dictionary:
			(cm as Dictionary)["%s:%s" % [weapon.weapon_id, slot_id]] = mod_part.duplicate(true)
	mod_crafted.emit(slot_id, weapon)
	refresh()
	return true


func equip_legendary(weapon_id: String, save_mgr: Node = null) -> bool:
	var entry: Dictionary = LegendaryDatabaseScript.get_by_id(weapon_id)
	if entry.is_empty():
		return false
	var sm: Node = save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm != null:
		sm.set("equipped_legendary_id", weapon_id)
	active_weapon = LegendaryDatabaseScript.to_weapon_data(entry)
	legendary_equipped.emit(weapon_id)
	refresh()
	return true


func purchase_bike_upgrade(module_id: String, save_mgr: Node = null) -> bool:
	var sm: Node = save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm == null or not sm.has_method("upgrade_hover_bike_module"):
		return false
	for u in BIKE_UPGRADES:
		if str(u["id"]) == module_id:
			var ok := bool(sm.call("upgrade_hover_bike_module", module_id, int(u["credits"]), str(u["resource"]), int(u["amount"])))
			if ok:
				bike_upgraded.emit(module_id, int(sm.call("get_hover_bike_tier", module_id)))
				refresh()
			return ok
	return false


func scrap_weapon_for_parts(weapon: ProceduralWeaponData, save_mgr: Node = null) -> int:
	if weapon == null:
		return 0
	var sm: Node = save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	var r_idx := clampi(int(weapon.rarity), 0, SCRAP_VALUES_BY_RARITY.size() - 1)
	var gained := SCRAP_VALUES_BY_RARITY[r_idx]
	if workbench != null:
		workbench.salvage_weapon(weapon)
	if sm != null and sm.has_method("add_scrap_parts"):
		sm.call("add_scrap_parts", gained)
	refresh()
	return gained


func upgrade_mod_with_scrap(weapon: ProceduralWeaponData, mod_slot: String, save_mgr: Node = null) -> bool:
	if weapon == null or not SCRAP_MOD_COSTS.has(mod_slot):
		return false
	var sm: Node = save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	var cost := int(SCRAP_MOD_COSTS[mod_slot])
	if sm != null and sm.has_method("spend_scrap_parts"):
		if not bool(sm.call("spend_scrap_parts", cost)):
			return false
	var mod_part: Dictionary = {"slot": mod_slot, "rarity": int(weapon.rarity)}
	match mod_slot:
		"elemental_core":
			var cur_pos := ELEMENTAL_CORE_CYCLE.find(int(weapon.element))
			var next_elem := ELEMENTAL_CORE_CYCLE[(cur_pos + 1) % ELEMENTAL_CORE_CYCLE.size()]
			weapon.element = next_elem as DamageTypes.Element
			mod_part["element"] = next_elem
			mod_part["damage_bonus"] = 6.0
			mod_part["name"] = "Elemental Core (%s)" % ProceduralWeaponData.ELEMENT_NAMES[clampi(next_elem, 0, ProceduralWeaponData.ELEMENT_NAMES.size() - 1)]
			weapon.parts["core"] = mod_part
		"optic":
			weapon.crit_chance = clampf(weapon.crit_chance + 0.06, 0.0, 0.85)
			mod_part["crit_bonus"] = 0.06
			mod_part["crit_mult_bonus"] = 0.25
			mod_part["name"] = "Precision Optic (+Crit)"
			weapon.parts["scope"] = mod_part
		"magazine":
			weapon.magazine_size = weapon.magazine_size + 6
			weapon.reload_time = maxf(0.45, weapon.reload_time * 0.90)
			mod_part["magazine_bonus"] = 6
			mod_part["reload_bonus"] = -0.15
			mod_part["name"] = "Extended Mag (+6 / Fast Reload)"
			weapon.parts["magazine"] = mod_part
	if sm != null:
		var cm: Variant = sm.get("crafted_weapon_mods")
		if cm is Dictionary:
			(cm as Dictionary)["%s:%s" % [weapon.weapon_id, mod_slot]] = mod_part.duplicate(true)
	mod_crafted.emit(mod_slot, weapon)
	refresh()
	return true


func refresh() -> void:
	var sm_hdr: Node = get_node_or_null("/root/SaveManager")
	var scrap_count := int(sm_hdr.get("scrap_parts")) if (sm_hdr != null and sm_hdr.get("scrap_parts") != null) else 0
	if _summary_label != null:
		var part_count := workbench.get_total_part_count() if workbench != null else 0
		var extra_tag := ""
		if active_weapon != null:
			if not active_weapon.personality_chip.is_empty():
				extra_tag += "  |  CHIP: %s" % WeaponPersonalityScript.get_chip_display_name(active_weapon.personality_chip)
			if not active_weapon.mutator_id.is_empty():
				extra_tag += "  |  MOD: %s" % active_weapon.mutator_id.replace("_", " ").capitalize()
		_summary_label.text = "WORKBENCH  |  SCRAP: %d  |  PARTS: %d  |  TAB: %s%s" % [scrap_count, part_count, active_tab.to_upper(), extra_tag]
	if _parts_label != null and workbench != null:
		var lines: Array[String] = []
		for slot_id in WeaponWorkbench.PART_SLOTS:
			var count: int = (workbench.salvaged_parts.get(slot_id, []) as Array).size()
			lines.append("• %s: %d" % [slot_id.to_upper(), count])
		_parts_label.text = "\n".join(lines)
	if _preview_mesh != null and active_weapon != null and _preview_mesh.material_override is StandardMaterial3D:
		var mat := _preview_mesh.material_override as StandardMaterial3D
		var perk := active_weapon.quirk_ids[0] if not active_weapon.quirk_ids.is_empty() else ""
		mat.emission = LegendaryPerkVFXScript.get_perk_color(perk)
	if _tab_content == null:
		return
	for c in _tab_content.get_children():
		c.queue_free()
	var sm: Node = get_node_or_null("/root/SaveManager")
	if active_tab == "weapons":
		var scrap_btn := Button.new()
		scrap_btn.text = "Scrap Active Weapon (+Scrap Parts)"
		scrap_btn.pressed.connect(func() -> void: scrap_weapon_for_parts(active_weapon, sm))
		_tab_content.add_child(scrap_btn)

		for mod_spec in [
			{"slot": "elemental_core", "label": "Swap Elemental Core (Shock/Fire/Rad/Corr)"},
			{"slot": "optic", "label": "Upgrade Optic (+Crit Multiplier)"},
			{"slot": "magazine", "label": "Upgrade Magazine (+6 Cap / Fast Reload)"},
		]:
			var mslot := str(mod_spec["slot"])
			var mcost := int(SCRAP_MOD_COSTS[mslot])
			var mb := Button.new()
			mb.text = "%s — %d Scrap" % [str(mod_spec["label"]), mcost]
			mb.pressed.connect(func() -> void: upgrade_mod_with_scrap(active_weapon, mslot, sm))
			_tab_content.add_child(mb)

		for slot_id in ["barrel", "scope", "core"]:
			var cfg: Dictionary = CRAFT_COSTS[slot_id]
			var btn := Button.new()
			btn.text = "Craft %s Mod (%d %s)" % [slot_id.capitalize(), int(cfg["amount"]), str(cfg["resource"])]
			btn.pressed.connect(func() -> void: craft_mod(active_weapon, slot_id, sm))
			_tab_content.add_child(btn)
		if sm != null:
			var owned: Variant = sm.get("owned_legendaries")
			if owned is Array:
				for wid in (owned as Array):
					var entry: Dictionary = LegendaryDatabaseScript.get_by_id(str(wid))
					if entry.is_empty():
						continue
					var lb := Button.new()
					lb.text = "Equip [%s] %s" % [str(entry.get("state_code", "")), str(entry.get("display_name", wid))]
					var id_copy := str(wid)
					lb.pressed.connect(func() -> void: equip_legendary(id_copy, sm))
					_tab_content.add_child(lb)
	elif active_tab == "market":
		if market == null:
			market = MegacorpMarketScript.new()
			add_child(market)
		var disc_lbl := Label.new()
		disc_lbl.text = "Black-Market Discount: %.0f%% (max 30%%)" % [market.get_best_workbench_discount() * 100.0]
		_tab_content.add_child(disc_lbl)
		for snap in market.get_all_snapshots():
			var ticker := str(snap.get("ticker", "OMNI"))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			var lbl := Label.new()
			lbl.text = "%s $%.2f | Retaliation: %.0f%% | Shorts: %d" % [
				ticker,
				float(snap.get("price", 0.0)),
				float(snap.get("retaliation", 0.0)),
				int(snap.get("open_shorts", 0)),
			]
			row.add_child(lbl)
			var short_btn := Button.new()
			short_btn.text = "Short 5"
			short_btn.pressed.connect(func() -> void:
				market.open_short(ticker, 5, sm)
				refresh()
			)
			row.add_child(short_btn)
			var close_btn := Button.new()
			close_btn.text = "Close Shorts"
			close_btn.pressed.connect(func() -> void:
				market.close_short(ticker, sm)
				refresh()
			)
			row.add_child(close_btn)
			_tab_content.add_child(row)
	elif active_tab == "shields":
		var owned_v: Variant = sm.get("owned_shield_cores") if sm != null else []
		var owned_list: Array = owned_v as Array if owned_v is Array else []
		var eq_id: String = str(sm.call("get_equipped_shield_core")) if (sm != null and sm.has_method("get_equipped_shield_core")) else ""
		for cid in ShieldSystemScript.VALID_CORES:
			var spec: Dictionary = ShieldSystemScript.CORE_SPECS[cid]
			var is_owned := owned_list.has(cid)
			var is_eq := eq_id == cid
			var cost := int(spec.get("scrap_cost", 25))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var lbl := Label.new()
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.text = "%s — %s" % [str(spec.get("name", cid)), str(spec.get("desc", ""))]
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.modulate = spec.get("color", Color.WHITE) as Color
			row.add_child(lbl)
			var btn := Button.new()
			var cid_copy := str(cid)
			if is_eq:
				btn.text = "EQUIPPED"
				btn.disabled = true
			elif is_owned:
				btn.text = "EQUIP"
				btn.pressed.connect(func() -> void: _equip_shield_core_from_ui(cid_copy, sm))
			else:
				btn.text = "CRAFT (%d Scrap)" % cost
				btn.pressed.connect(func() -> void:
					if sm != null and sm.has_method("spend_scrap_parts") and bool(sm.call("spend_scrap_parts", cost)):
						_equip_shield_core_from_ui(cid_copy, sm)
				)
			row.add_child(btn)
			_tab_content.add_child(row)
	else:
		for u in BIKE_UPGRADES:
			var mod_id := str(u["id"])
			var tier := int(sm.call("get_hover_bike_tier", mod_id)) if sm != null and sm.has_method("get_hover_bike_tier") else 0
			var btn := Button.new()
			btn.text = "%s (T%d/5) — %d cr + %d %s" % [str(u["label"]), tier, int(u["credits"]), int(u["amount"]), str(u["resource"])]
			btn.pressed.connect(func() -> void: purchase_bike_upgrade(mod_id, sm))
			_tab_content.add_child(btn)


func _equip_shield_core_from_ui(core_id: String, save_mgr: Node = null) -> void:
	var sm: Node = save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("equip_shield_core"):
		sm.call("equip_shield_core", core_id)
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("equip_shield_core"):
		player.call("equip_shield_core", core_id)
	refresh()
