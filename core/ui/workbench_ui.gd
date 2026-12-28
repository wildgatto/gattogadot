class_name WorkbenchUI
extends CanvasLayer

const LegendaryDatabaseScript = preload("res://core/loot/legendary_database.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const LegendaryPerkVFXScript = preload("res://core/loot/legendary_perk_vfx.gd")
const MegacorpMarketScript = preload("res://core/economy/megacorp_market.gd")
const ShieldSystemScript = preload("res://core/combat/shield_system.gd")
const WeaponPersonalityScript = preload("res://core/combat/weapon_personality.gd")
const WeaponModCatalogScript = preload("res://core/combat/weapon_mod_catalog.gd")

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
var _selected_weapon_slot_idx: int = 0
var _selected_mod_slot: String = "barrel"
var _selected_mod_id: String = ""
var _selected_paint_id: String = ""
var _delta_preview_label: Label = null
var _mod_status_label: Label = null


func _ready() -> void:
	visible = false
	_build_m11_ui()


func _process(delta: float) -> void:
	if visible and _preview_pivot != null:
		_preview_pivot.rotate_y(delta * 0.85)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	if not handle_hotkey_internally:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_B:
		visible = not visible
		refresh()
		if visible:
			GamepadInputManagerScript.focus_first_visible_control(self)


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

	var btn_mp := Button.new()
	btn_mp.text = "MOD & PAINT"
	btn_mp.pressed.connect(func() -> void:
		active_tab = "mod_paint"
		refresh()
	)
	_tabs_box.add_child(btn_mp)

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
	var syn_script := load("res://core/rpg/faction_reputation.gd") as Script
	var tree := get_tree() if is_inside_tree() else null
	var disc := float(syn_script.call("get_perk_mult", tree, "syndicate")) if (tree != null and syn_script != null and syn_script.has_method("get_perk_mult")) else 1.0
	var cost := maxi(1, int(round(float(cfg.get("amount", 5)) * disc)))
	var sm: Node = save_mgr if save_mgr != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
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
	var sm: Node = save_mgr if save_mgr != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	if sm != null:
		sm.set("equipped_legendary_id", weapon_id)
	active_weapon = LegendaryDatabaseScript.to_weapon_data(entry)
	legendary_equipped.emit(weapon_id)
	refresh()
	return true


func purchase_bike_upgrade(module_id: String, save_mgr: Node = null) -> bool:
	var sm: Node = save_mgr if save_mgr != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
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
	var sm: Node = save_mgr if save_mgr != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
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
	var sm: Node = save_mgr if save_mgr != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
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
	var sm_hdr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var scrap_count := int(sm_hdr.get("scrap_parts")) if (sm_hdr != null and sm_hdr.get("scrap_parts") != null) else 0
	var salvage_count := int(sm_hdr.get("salvage_parts")) if (sm_hdr != null and sm_hdr.get("salvage_parts") != null) else 0
	var credits_count := int(sm_hdr.get("mission_credits")) if (sm_hdr != null and sm_hdr.get("mission_credits") != null) else 0
	if _summary_label != null:
		var part_count := workbench.get_total_part_count() if workbench != null else 0
		var extra_tag := ""
		if active_weapon != null:
			if not active_weapon.personality_chip.is_empty():
				extra_tag += "  |  CHIP: %s" % WeaponPersonalityScript.get_chip_display_name(active_weapon.personality_chip)
			if not active_weapon.mutator_id.is_empty():
				extra_tag += "  |  MOD: %s" % active_weapon.mutator_id.replace("_", " ").capitalize()
		_summary_label.text = "WORKBENCH  |  CR: %d  |  SALVAGE: %d  |  SCRAP: %d  |  PARTS: %d  |  TAB: %s%s" % [credits_count, salvage_count, scrap_count, part_count, active_tab.to_upper(), extra_tag]
	if _parts_label != null and workbench != null:
		var lines: Array[String] = []
		for slot_id in WeaponWorkbench.PART_SLOTS:
			var count: int = (workbench.salvaged_parts.get(slot_id, []) as Array).size()
			lines.append("• %s: %d" % [slot_id.to_upper(), count])
		_parts_label.text = "\n".join(lines)
	if _preview_mesh != null and active_weapon != null and _preview_mesh.material_override is StandardMaterial3D:
		var mat := _preview_mesh.material_override as StandardMaterial3D
		var paint_key := _selected_paint_id if (active_tab == "mod_paint" and _selected_mod_slot == "paint" and not _selected_paint_id.is_empty()) else active_weapon.paint_id
		if not paint_key.is_empty() and WeaponModCatalogScript.has_paint(paint_key):
			var pdef: Dictionary = WeaponModCatalogScript.get_paint(paint_key)
			mat.albedo_color = pdef.get("primary_color", Color(0.18, 0.24, 0.32)) as Color
			mat.metallic = float(pdef.get("metallic", 0.6))
			mat.roughness = float(pdef.get("roughness", 0.35))
			mat.emission = pdef.get("accent_color", Color(0.18, 0.90, 1.0)) as Color
		else:
			var perk := active_weapon.quirk_ids[0] if not active_weapon.quirk_ids.is_empty() else ""
			mat.emission = LegendaryPerkVFXScript.get_perk_color(perk)
	if _tab_content == null:
		return
	for c in _tab_content.get_children():
		c.queue_free()
	var sm: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if active_tab == "mod_paint":
		_build_mod_paint_tab(sm)
	elif active_tab == "weapons":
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
	var sm: Node = save_mgr if save_mgr != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	if sm != null and sm.has_method("equip_shield_core"):
		sm.call("equip_shield_core", core_id)
	if is_inside_tree():
		var player := get_tree().get_first_node_in_group("player")
		if player != null and player.has_method("equip_shield_core"):
			player.call("equip_shield_core", core_id)
	refresh()


func _get_equipped_weapons_list() -> Array:
	if is_inside_tree() and get_tree() != null:
		var player := get_tree().get_first_node_in_group("player")
		if player != null and player.has_method("get_equipped_weapons"):
			var list: Variant = player.call("get_equipped_weapons")
			if list is Array and not (list as Array).is_empty():
				return list as Array
	if active_weapon != null:
		return [active_weapon]
	return []


func _build_mod_paint_tab(sm: Node) -> void:
	if workbench != null and workbench.has_method("ensure_starter_spare_weapons"):
		workbench.ensure_starter_spare_weapons()
	var weapons := _get_equipped_weapons_list()
	if not weapons.is_empty():
		_selected_weapon_slot_idx = clampi(_selected_weapon_slot_idx, 0, weapons.size() - 1)
		active_weapon = weapons[_selected_weapon_slot_idx] as ProceduralWeaponData

	var cr := int(sm.get("mission_credits")) if (sm != null and sm.get("mission_credits") != null) else 0
	var sal := int(sm.get("salvage_parts")) if (sm != null and sm.get("salvage_parts") != null) else 0

	var header := Label.new()
	header.text = "CREDITS: %d CR   |   SALVAGE PARTS: %d" % [cr, sal]
	header.modulate = Color(1.0, 0.86, 0.30)
	_tab_content.add_child(header)

	# 4 Equipped Weapon Slots selector
	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 6)
	_tab_content.add_child(slot_row)
	for i in range(mini(weapons.size(), 4)):
		var w := weapons[i] as ProceduralWeaponData
		var wbtn := Button.new()
		wbtn.text = "[%d] %s" % [i + 1, w.display_name.left(14) if w != null else "Empty"]
		wbtn.disabled = (i == _selected_weapon_slot_idx)
		var idx_copy := i
		wbtn.pressed.connect(func() -> void:
			_selected_weapon_slot_idx = idx_copy
			active_weapon = weapons[idx_copy] as ProceduralWeaponData
			refresh()
		)
		slot_row.add_child(wbtn)

	# 4 Mod Slots + Paint Finish selector
	var mod_slot_row := HBoxContainer.new()
	mod_slot_row.add_theme_constant_override("separation", 6)
	_tab_content.add_child(mod_slot_row)
	for ms in ["barrel", "core", "magazine", "optic", "paint"]:
		var sbtn := Button.new()
		sbtn.text = str(WeaponModCatalogScript.SLOT_LABELS.get(ms, ms.capitalize()))
		sbtn.disabled = (_selected_mod_slot == ms)
		var ms_copy := str(ms)
		sbtn.pressed.connect(func() -> void:
			_selected_mod_slot = ms_copy
			if ms_copy == "paint":
				_selected_mod_id = ""
				var paints := WeaponModCatalogScript.get_all_paints()
				if _selected_paint_id.is_empty() and not paints.is_empty():
					_selected_paint_id = str(paints[0]["id"])
			else:
				_selected_paint_id = ""
				var mods := WeaponModCatalogScript.get_mods_for_slot(ms_copy)
				if not mods.is_empty():
					_selected_mod_id = str(mods[0]["id"])
			refresh()
		)
		mod_slot_row.add_child(sbtn)

	# Option buttons for selected slot
	if _selected_mod_slot == "paint":
		var paints := WeaponModCatalogScript.get_all_paints()
		if _selected_paint_id.is_empty() and not paints.is_empty():
			_selected_paint_id = str(paints[0]["id"])
		for pdef in paints:
			var pid := str(pdef["id"])
			var is_installed := active_weapon != null and active_weapon.paint_id == pid
			var pbtn := Button.new()
			pbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			pbtn.text = "%s%s — %s  (%d CR / %d Salvage)" % [
				"[ACTIVE] " if is_installed else "",
				str(pdef["name"]),
				str(pdef["desc"]),
				int(pdef["credits_cost"]),
				int(pdef["salvage_cost"]),
			]
			var pid_copy := pid
			pbtn.mouse_entered.connect(func() -> void:
				_selected_paint_id = pid_copy
				_update_mod_delta_preview()
			)
			pbtn.pressed.connect(func() -> void:
				_selected_paint_id = pid_copy
				refresh()
			)
			_tab_content.add_child(pbtn)
	else:
		var mods := WeaponModCatalogScript.get_mods_for_slot(_selected_mod_slot)
		if (not WeaponModCatalogScript.has_mod(_selected_mod_id) or str(WeaponModCatalogScript.get_mod(_selected_mod_id).get("slot", "")) != _selected_mod_slot) and not mods.is_empty():
			_selected_mod_id = str(mods[0]["id"])
		for mdef in mods:
			var mid := str(mdef["id"])
			var is_installed := active_weapon != null and str(active_weapon.installed_mods.get(_selected_mod_slot, "")) == mid
			var mbtn := Button.new()
			mbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			mbtn.text = "%s%s — %s  (%d CR / %d Salvage)" % [
				"[INSTALLED] " if is_installed else "",
				str(mdef["name"]),
				str(mdef["desc"]),
				int(mdef["credits_cost"]),
				int(mdef["salvage_cost"]),
			]
			var mid_copy := mid
			mbtn.mouse_entered.connect(func() -> void:
				_selected_mod_id = mid_copy
				_update_mod_delta_preview()
			)
			mbtn.pressed.connect(func() -> void:
				_selected_mod_id = mid_copy
				refresh()
			)
			_tab_content.add_child(mbtn)

	# Before -> After live stat delta readout
	_delta_preview_label = Label.new()
	_delta_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_delta_preview_label.modulate = Color(0.56, 0.96, 1.0)
	_tab_content.add_child(_delta_preview_label)
	_update_mod_delta_preview()

	# Action buttons: Craft & Install + Dismantle Spare Weapon
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	_tab_content.add_child(action_row)

	var craft_btn := Button.new()
	craft_btn.text = "Craft & Install"
	craft_btn.pressed.connect(func() -> void: _on_craft_and_install_pressed(sm))
	action_row.add_child(craft_btn)

	var spare_count := workbench.spare_weapons.size() if workbench != null else 0
	var dismantle_btn := Button.new()
	if spare_count > 0:
		var next_spare: ProceduralWeaponData = workbench.spare_weapons[0]
		var yield_amt := WeaponModCatalogScript.get_dismantle_salvage_value(int(next_spare.rarity))
		dismantle_btn.text = "Dismantle Spare (%s +%d Salvage) [%d]" % [ProceduralWeaponData.rarity_name(next_spare.rarity), yield_amt, spare_count]
	else:
		dismantle_btn.text = "No Spare Weapons"
		dismantle_btn.disabled = true
	dismantle_btn.pressed.connect(func() -> void:
		if workbench == null:
			return
		var gained := workbench.dismantle_spare_weapon(0, sm)
		if gained > 0:
			_play_upgrade_sfx()
			if _mod_status_label != null:
				_mod_status_label.text = "Dismantled spare weapon for +%d Salvage Parts!" % gained
		refresh()
	)
	action_row.add_child(dismantle_btn)

	_mod_status_label = Label.new()
	_mod_status_label.text = ""
	_mod_status_label.modulate = Color(0.32, 1.0, 0.62)
	_tab_content.add_child(_mod_status_label)


func _update_mod_delta_preview() -> void:
	if _delta_preview_label == null or active_weapon == null:
		return
	if _selected_mod_slot == "paint":
		var pdef := WeaponModCatalogScript.get_paint(_selected_paint_id)
		var pname := str(pdef.get("name", "Default"))
		var cur_p := WeaponModCatalogScript.get_paint(active_weapon.paint_id)
		var cur_name := str(cur_p.get("name", "Factory"))
		_delta_preview_label.text = "PAINT: %s  ->  %s" % [cur_name, pname]
		return
	var before := WeaponModCatalogScript.compute_effective_stats(active_weapon, active_weapon.installed_mods)
	var after_mods := active_weapon.installed_mods.duplicate(true)
	if not _selected_mod_id.is_empty():
		after_mods[_selected_mod_slot] = _selected_mod_id
	var after := WeaponModCatalogScript.compute_effective_stats(active_weapon, after_mods)
	if before.is_empty() or after.is_empty():
		return
	_delta_preview_label.text = "BEFORE -> AFTER  |  DMG: %.1f -> %.1f  |  MAG: %d -> %d  |  RELOAD: %.2fs -> %.2fs  |  CRIT: %d%% -> %d%%  |  RECOIL: %.0f%% -> %.0f%%  |  ELEMENT: %s -> %s" % [
		float(before["damage"]), float(after["damage"]),
		int(before["magazine_size"]), int(after["magazine_size"]),
		float(before["reload_time"]), float(after["reload_time"]),
		int(round(float(before["crit_chance"]) * 100.0)), int(round(float(after["crit_chance"]) * 100.0)),
		float(before["recoil_mult"]) * 100.0, float(after["recoil_mult"]) * 100.0,
		str(before["element_name"]), str(after["element_name"]),
	]


func _on_craft_and_install_pressed(sm: Node) -> void:
	if active_weapon == null or workbench == null:
		return
	var ok := false
	if _selected_mod_slot == "paint":
		ok = workbench.apply_paint_finish(active_weapon, _selected_paint_id, sm)
	else:
		ok = workbench.craft_and_install_mod(active_weapon, _selected_mod_slot, _selected_mod_id, sm)
	if ok:
		_play_upgrade_sfx()
		if is_inside_tree() and get_tree() != null:
			var player := get_tree().get_first_node_in_group("player")
			if player != null and player.has_method("refresh_active_weapon_visuals"):
				player.call("refresh_active_weapon_visuals")
		mod_crafted.emit(_selected_mod_slot, active_weapon)
		refresh()
		if _mod_status_label != null:
			_mod_status_label.text = "Installed successfully & saved!"
	elif _mod_status_label != null:
		_mod_status_label.modulate = Color(1.0, 0.42, 0.32)
		_mod_status_label.text = "Insufficient Credits or Salvage Parts."


func _play_upgrade_sfx() -> void:
	var am := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
	if am != null and am.has_method("play_recharge_chime"):
		am.call("play_recharge_chime")
	elif am != null and am.has_method("play_sfx"):
		am.call("play_sfx", "loot_open")
