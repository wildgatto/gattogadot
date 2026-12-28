class_name SafehouseManager
extends Node

## State Safehouses & Rebel Outpost Kiosks (Phase 3).
## Spawns a sleek Rebel Safehouse Terminal in every US state hub (and NYC plaza),
## marked on the TacticalMinimap. Press [E] to:
##   1. Heal & Refill Ammo
##   2. Transponder Respray (clear Corporate Heat)
##   3. Swap Active President Sidekick
##   4. Open Market Terminal
##   5. Open Heist Planning Board

signal market_requested()
signal heist_board_requested()
signal sidekick_selector_requested()
signal menu_state_changed(is_open: bool)

const RESPRAY_COST: int = 150
const FactionReputationScript = preload("res://core/rpg/faction_reputation.gd")
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")
const PlazaBuilderScript = preload("res://core/world/builders/state_road_and_plaza_builder.gd")
const TerrainBuilderScript = preload("res://core/world/builders/state_terrain_builder.gd")
const BuildingDoorTriggerScript = preload("res://core/world/building_door_trigger.gd")

const SAFEHOUSE_KIOSK_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_safehouse_kiosk.glb"
const CHOP_SHOP_EXTERIOR_GLB_PATH: String = "res://packs/base_campaign/assets/models/buildings/bldg_chop_shop_garage.glb"
const PROP_WEAPON_RACK_WALL_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_weapon_rack_wall.glb"
const PROP_HOLO_WAR_TABLE_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_holo_war_table.glb"
const PROP_BED_BUNK_POD_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_bed_bunk_pod.glb"
const PROP_HYDRAULIC_CAR_LIFT_GLB: String = "res://packs/base_campaign/assets/models/props_and_units/prop_hydraulic_car_lift.glb"

var _respray_btn: Button = null

var _active_terminal: Node3D = null
var _menu_layer: CanvasLayer = null
var _title_label: Label = null
var _status_label: Label = null
var _heat_manager: Node = null
var _current_hub_id: String = ""
var _current_is_liberated: bool = false


func _ready() -> void:
	add_to_group("safehouse_manager")
	_build_menu_ui()


func _exit_tree() -> void:
	clear_safehouse()
	if _menu_layer != null and is_instance_valid(_menu_layer):
		_menu_layer.queue_free()
	_menu_layer = null


func bind_heat_manager(heat_mgr: Node) -> void:
	_heat_manager = heat_mgr


func is_menu_open() -> bool:
	return _menu_layer != null and is_instance_valid(_menu_layer) and _menu_layer.visible


func close_menu() -> void:
	if _menu_layer != null and is_instance_valid(_menu_layer) and _menu_layer.visible:
		_menu_layer.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		menu_state_changed.emit(false)


func clear_safehouse() -> void:
	if _active_terminal != null and is_instance_valid(_active_terminal):
		_active_terminal.queue_free()
	_active_terminal = null
	close_menu()


func spawn_for_hub(parent: Node3D, hub_id: String, pos: Vector3, is_liberated: bool = false) -> Node3D:
	clear_safehouse()
	if parent == null:
		return null
	_current_hub_id = hub_id
	_current_is_liberated = is_liberated

	var spawn_pos := pos
	var clear_xz := PlazaBuilderScript.push_clear_of_roads(Vector2(pos.x, pos.z), PlazaBuilderScript.ROAD_CLEARANCE_BUILDING)
	if clear_xz != Vector2(pos.x, pos.z):
		spawn_pos = Vector3(clear_xz.x, pos.y, clear_xz.y)
		if not TerrainBuilderScript.active_geo.is_empty():
			spawn_pos.y = TerrainBuilderScript.sample_terrain_height(clear_xz.x, clear_xz.y, hub_id)

	var term := _SafehouseTerminal.new()
	term.name = "RebelSafehouseTerminal_%s" % hub_id
	term.setup(is_liberated, func() -> void: _open_menu())
	parent.add_child(term)
	term.position = spawn_pos
	_active_terminal = term
	return term


func _get_discounted_respray_cost() -> int:
	var mult := FactionReputationScript.get_perk_mult(get_tree(), "rebels")
	return maxi(0, int(round(float(RESPRAY_COST) * mult)))


func open_menu() -> void:
	_open_menu()


func _open_menu() -> void:
	if _menu_layer == null:
		return
	if _title_label != null:
		_title_label.text = "REBEL SAFEHOUSE TERMINAL" if _current_is_liberated else "REBEL OUTPOST KIOSK"
		_title_label.modulate = Color(1.0, 0.84, 0.26) if _current_is_liberated else Color(0.22, 0.94, 0.72)
	if _respray_btn != null:
		var disc_cost := _get_discounted_respray_cost()
		var disc_tag := " (REBELS DISC)" if disc_cost < RESPRAY_COST else ""
		_respray_btn.text = "Transponder Respray — Clear Heat  (%d CR%s)" % [disc_cost, disc_tag]
	_refresh_status()
	_menu_layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_state_changed.emit(true)


func _refresh_status() -> void:
	if _status_label == null:
		return
	var sm := get_node_or_null("/root/SaveManager")
	var cr := int(sm.get("mission_credits")) if sm != null else 0
	var heat_lvl := 0
	if _heat_manager != null and _heat_manager.has_method("get_heat_level"):
		heat_lvl = int(_heat_manager.call("get_heat_level"))
	_status_label.text = "CREDITS: %d CR   |   COMPLIANCE HEAT: %d★   |   %s" % [
		cr,
		heat_lvl,
		"LIBERATED SAFEHOUSE" if _current_is_liberated else "CONTESTED OUTPOST",
	]


func _build_menu_ui() -> void:
	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "SafehouseMenu"
	_menu_layer.layer = 31
	_menu_layer.visible = false
	add_child(_menu_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_layer.add_child(root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.02, 0.04, 0.62)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_menu()
	)
	root.add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -245.0
	panel.offset_right = 245.0
	panel.offset_top = -225.0
	panel.offset_bottom = 225.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.075, 0.13, 0.97)
	sb.border_color = Color(0.24, 0.96, 0.62, 0.90)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 9)
	panel.add_child(vb)

	_title_label = Label.new()
	_title_label.text = "REBEL SAFEHOUSE TERMINAL"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 19)
	_title_label.modulate = Color(0.24, 0.96, 0.62)
	vb.add_child(_title_label)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.modulate = Color(0.84, 0.92, 0.98)
	vb.add_child(_status_label)

	var btn_heal := Button.new()
	btn_heal.text = "Heal & Refill Ammo  (FREE)"
	btn_heal.custom_minimum_size = Vector2(0, 40)
	btn_heal.pressed.connect(_on_heal_and_refill)
	vb.add_child(btn_heal)

	var btn_respray := Button.new()
	_respray_btn = btn_respray
	btn_respray.text = "Transponder Respray — Clear Heat  (%d CR)" % RESPRAY_COST
	btn_respray.custom_minimum_size = Vector2(0, 40)
	btn_respray.pressed.connect(_on_respray)
	vb.add_child(btn_respray)

	var btn_sidekick := Button.new()
	btn_sidekick.text = "Swap Active President Sidekick"
	btn_sidekick.custom_minimum_size = Vector2(0, 40)
	btn_sidekick.pressed.connect(func() -> void:
		close_menu()
		sidekick_selector_requested.emit()
	)
	vb.add_child(btn_sidekick)

	var btn_market := Button.new()
	btn_market.text = "Open Megacorp Market Terminal"
	btn_market.custom_minimum_size = Vector2(0, 40)
	btn_market.pressed.connect(func() -> void:
		close_menu()
		market_requested.emit()
	)
	vb.add_child(btn_market)

	var btn_heist := Button.new()
	btn_heist.text = "Open Heist Planning Board"
	btn_heist.custom_minimum_size = Vector2(0, 40)
	btn_heist.pressed.connect(func() -> void:
		close_menu()
		heist_board_requested.emit()
	)
	vb.add_child(btn_heist)

	var btn_close := Button.new()
	btn_close.text = "Close [ESC]"
	btn_close.custom_minimum_size = Vector2(0, 34)
	btn_close.pressed.connect(close_menu)
	vb.add_child(btn_close)


func _on_heal_and_refill() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var player := tree.get_first_node_in_group("player")
	if player != null:
		var hc = player.get("health_component")
		if hc != null:
			hc.current_health = hc.max_health
			hc.current_shield = hc.max_shield
		var slots_v: Variant = player.get("_loadout")
		var mags_v: Variant = player.get("_ammo_in_mag")
		if slots_v is Array and mags_v is Array:
			var slots := slots_v as Array
			var mags := mags_v as Array
			for i in range(mini(slots.size(), mags.size())):
				if slots[i] != null and slots[i].get("magazine_size") != null:
					mags[i] = int(slots[i].get("magazine_size"))
			player.set("_ammo_in_mag", mags)
			if player.has_method("_emit_loadout"):
				player.call("_emit_loadout")
		var hud := tree.get_first_node_in_group("combat_hud")
		if hud != null:
			if hud.has_method("update_vitals") and hc != null:
				hud.call("update_vitals", hc.current_health, hc.max_health, hc.current_shield, hc.max_shield)
			if hud.has_method("show_toast"):
				hud.call("show_toast", "SAFEHOUSE: FULL HP, SHIELD & AMMO RESTORED", 3.0)
	_refresh_status()


func _on_respray() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	var tree := get_tree()
	var hud := tree.get_first_node_in_group("combat_hud") if tree != null else null
	if _heat_manager != null and _heat_manager.has_method("get_heat_level") and int(_heat_manager.call("get_heat_level")) <= 0:
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "Transponder already clean — 0★ Heat.", 2.5)
		return
	var final_cost := _get_discounted_respray_cost()
	if sm != null:
		var cr := int(sm.get("mission_credits"))
		if cr < final_cost:
			if hud != null and hud.has_method("show_toast"):
				hud.call("show_toast", "Need %d CR for Transponder Respray!" % final_cost, 3.0)
			return
		sm.set("mission_credits", cr - final_cost)
	if _heat_manager != null and _heat_manager.has_method("clear_heat_instant"):
		_heat_manager.call("clear_heat_instant", "SAFEHOUSE RESPRAY")
	_refresh_status()


class _SafehouseTerminal extends StaticBody3D:
	var _is_liberated: bool = false
	var _callback: Callable = Callable()
	var _beacon_ring: MeshInstance3D = null
	var _t: float = 0.0

	func setup(is_lib: bool, cb: Callable) -> void:
		_is_liberated = is_lib
		_callback = cb

	func _ready() -> void:
		add_to_group("interactables")
		add_to_group("safehouses")

		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.5, 2.2, 1.2)
		col.shape = bs
		col.position = Vector3(0.0, 1.1, 0.0)
		add_child(col)

		var accent := Color(1.0, 0.84, 0.26) if _is_liberated else Color(0.22, 0.96, 0.62)

		var hull_mat := StandardMaterial3D.new()
		hull_mat.albedo_color = Color(0.11, 0.14, 0.20)
		hull_mat.metallic = 0.78
		hull_mat.roughness = 0.30

		var glow_mat := StandardMaterial3D.new()
		glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow_mat.albedo_color = accent
		glow_mat.emission_enabled = true
		glow_mat.emission = accent
		glow_mat.emission_energy_multiplier = 2.8

		var exterior_glb := GLBModelLoaderScript.load_glb_if_exists(CHOP_SHOP_EXTERIOR_GLB_PATH)
		if exterior_glb == null:
			var fallback_ext := GLBModelLoaderScript.pick_building_glb("industrial" if _is_liberated else "commercial", null, name)
			if not fallback_ext.is_empty():
				exterior_glb = GLBModelLoaderScript.load_glb(fallback_ext)
		if exterior_glb != null:
			exterior_glb.name = "SafehouseExteriorGLB"
			add_child(exterior_glb)
			GLBModelLoaderScript.auto_scale_and_ground_footprint(exterior_glb, 7.2, 12.0, true)
			# Seat exterior GLB cleanly behind the kiosk so it never overlaps the front door trigger.
			exterior_glb.position.z = -7.8
			StylizedMaterialLibScript.apply_ink_outline_recursive(exterior_glb, 0.02)

		_try_attach_safehouse_prop(PROP_WEAPON_RACK_WALL_GLB, Vector3(-2.6, 0.0, -1.8), 2.2, 2.4, 25.0, accent, "WeaponRackWallGLB")
		_try_attach_safehouse_prop(PROP_HOLO_WAR_TABLE_GLB, Vector3(2.8, 0.0, -1.2), 1.05, 2.4, -20.0, accent, "HoloWarTableGLB")
		_try_attach_safehouse_prop(PROP_BED_BUNK_POD_GLB, Vector3(3.4, 0.0, -4.0), 2.1, 2.3, -90.0, accent, "BedBunkPodGLB")
		_try_attach_safehouse_prop(PROP_HYDRAULIC_CAR_LIFT_GLB, Vector3(-3.2, 0.0, -4.6), 2.6, 4.2, 0.0, accent, "HydraulicCarLiftGLB")

		var kiosk_glb := GLBModelLoaderScript.load_glb_if_exists(SAFEHOUSE_KIOSK_GLB_PATH)
		if kiosk_glb == null:
			var fallback_kiosk := GLBModelLoaderScript.pick_building_glb("commercial", null, name + "_kiosk")
			if not fallback_kiosk.is_empty():
				kiosk_glb = GLBModelLoaderScript.load_glb(fallback_kiosk)
		if kiosk_glb != null:
			kiosk_glb.name = "SafehouseKioskGLB"
			add_child(kiosk_glb)
			GLBModelLoaderScript.auto_scale_and_ground_footprint(kiosk_glb, 2.35, 2.1, true)
			AssetResolver.apply_cel_style(kiosk_glb, accent)
			StylizedMaterialLibScript.apply_ink_outline_recursive(kiosk_glb, 0.018)
		else:
			var base := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 1.0
			bm.bottom_radius = 1.15
			bm.height = 0.22
			bm.radial_segments = 8
			bm.material = hull_mat
			base.mesh = bm
			base.position = Vector3(0.0, 0.11, 0.0)
			add_child(base)

			var body := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(1.1, 1.65, 0.75)
			pm.material = hull_mat
			body.mesh = pm
			body.position = Vector3(0.0, 1.05, 0.0)
			add_child(body)

			var screen := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.92, 0.62, 0.08)
			sm.material = glow_mat
			screen.mesh = sm
			screen.position = Vector3(0.0, 1.38, 0.38)
			add_child(screen)

		_beacon_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.12
		tm.outer_radius = 1.30
		tm.material = glow_mat
		_beacon_ring.mesh = tm
		_beacon_ring.position = Vector3(0.0, 0.28, 0.0)
		add_child(_beacon_ring)

		var lbl := Label3D.new()
		lbl.text = "REBEL SAFEHOUSE\n[E] Resupply • Respray • Trade" if _is_liberated else "REBEL OUTPOST KIOSK\n[E] Safehouse Terminal"
		lbl.font_size = 24
		lbl.pixel_size = 0.0072
		lbl.shaded = false
		lbl.outline_size = 8
		lbl.outline_modulate = Color(0.02, 0.05, 0.08)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = accent
		lbl.position = Vector3(0.0, 2.75, 0.0)
		add_child(lbl)

		var safehouse_name := "Rebel Safehouse" if _is_liberated else "Rebel Outpost"
		BuildingDoorTriggerScript.attach_doorway_and_trigger(
			self,
			safehouse_name,
			"[E] Enter %s" % safehouse_name,
			accent,
			func(_actor: Node) -> String: return interact(_actor),
			{
				"fallback_front_z": 0.6,
				"trigger_offset": 1.4,
				"trigger_radius": 3.6,
				"frame_width": 2.4,
				"frame_height": 2.6,
				"label_y": 3.35,
				"add_frame": true,
				"add_label": true,
				"node_name": "SafehouseDoorTrigger",
			}
		)

	func _try_attach_safehouse_prop(
		res_path: String,
		pos: Vector3,
		target_h: float,
		max_footprint: float,
		yaw_deg: float,
		accent: Color,
		node_name: String
	) -> void:
		if not ResourceLoader.exists(res_path):
			return
		var prop_glb := GLBModelLoaderScript.load_glb(res_path)
		if prop_glb == null:
			return
		prop_glb.name = node_name
		prop_glb.position = pos
		prop_glb.rotation_degrees.y = yaw_deg
		add_child(prop_glb)
		GLBModelLoaderScript.auto_scale_and_ground_footprint(prop_glb, target_h, max_footprint, true)
		AssetResolver.apply_cel_style(prop_glb, accent)
		StylizedMaterialLibScript.apply_ink_outline_recursive(prop_glb, 0.016)

	func _process(delta: float) -> void:
		_t += delta
		if _beacon_ring != null and is_instance_valid(_beacon_ring):
			_beacon_ring.position.y = 0.28 + sin(_t * 2.6) * 0.09

	func get_interaction_prompt() -> String:
		return "[E] Open Rebel Safehouse Terminal" if _is_liberated else "[E] Open Rebel Outpost Kiosk"

	func set_highlighted(_enabled: bool) -> void:
		pass

	func interact(_actor: Node = null) -> String:
		if _callback.is_valid():
			_callback.call()
		return "Opened Rebel Safehouse Terminal."
