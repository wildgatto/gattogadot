class_name InteriorActivities
extends RefCounted

## Enterable Interior Micro-Activities (Phase 4).
## Populates walk-in shops, diners/bars, bunkers, and corporate offices across
## all 50 states with 4 interactive micro-activities:
##   a) Cyber-Hack Terminal         - 3-step timed reflex override -> +CR, +XP, -1 Heat star
##   b) Rebel Jukebox               - Plays music track + 20s Shield-Overcharge buff
##   c) Black-Market Vending Locker - Discounted Ammo / Grenade / Med-Stim dispenser
##   d) Corp Data Server Rack       - Smashable or [E]-hackable -> Market Insider Tip + CR

const OVERLAY_GROUP: String = "interior_activity_overlays"
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")

const JUKEBOX_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_jukebox.glb"
const SERVER_RACK_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_server_rack.glb"

const STYLE_TITLES: Dictionary = {
	"corp_office": "MEGACORP OFFICE",
	"diner_bar": "REBEL DINER & BAR",
	"bunker": "SUPPLY BUNKER",
	"black_market_shop": "BACK-ALLEY SHOP",
}

const INSIDER_TIPS: Array[Dictionary] = [
	{"dir": "UP", "detail": "Procurement orders spiked behind closed doors."},
	{"dir": "DOWN", "detail": "Audit leak flagged missing chassis invoices."},
	{"dir": "DOWN", "detail": "Internal memo warns of imminent supply shortfall."},
	{"dir": "UP", "detail": "Emergency buyback rumors circulating executive deck."},
]


static func get_sign_title(style: String) -> String:
	return str(STYLE_TITLES.get(style, "MEGACORP OUTPOST"))


static func is_any_overlay_open(tree: SceneTree) -> bool:
	if tree == null:
		return false
	for node in tree.get_nodes_in_group(OVERLAY_GROUP):
		if node != null and is_instance_valid(node) and node is CanvasLayer and (node as CanvasLayer).visible:
			return true
	return false


static func cleanup_overlays(tree: SceneTree) -> void:
	if tree == null:
		return
	for node in tree.get_nodes_in_group(OVERLAY_GROUP):
		if node != null and is_instance_valid(node):
			node.queue_free()


static func populate_interior(building: Node3D, style: String, hub_id: String, accent_color: Color) -> void:
	if building == null:
		return
	var width := float(building.get("width")) if building.get("width") != null else 11.0
	var depth := float(building.get("depth")) if building.get("depth") != null else 9.0
	var left_x := -width * 0.5 + 1.35
	var right_x := width * 0.5 - 1.35
	var rear_z := -depth * 0.5 + 1.75

	match style:
		"diner_bar":
			var juke := RebelJukebox.new()
			juke.name = "RebelJukebox"
			juke.accent_color = Color(1.0, 0.55, 0.22)
			juke.position = Vector3(left_x, 0.0, -0.5)
			juke.rotation_degrees.y = 90.0
			building.add_child(juke)

			var vend := BlackMarketVendingLocker.new()
			vend.name = "BlackMarketVendingLocker"
			vend.accent_color = Color(0.24, 0.96, 0.62)
			vend.position = Vector3(right_x, 0.0, -0.4)
			vend.rotation_degrees.y = -90.0
			building.add_child(vend)

			var rack_d := CorpDataServerRack.new()
			rack_d.name = "CorpDataServerRack"
			rack_d.hub_id = hub_id
			rack_d.accent_color = accent_color
			rack_d.position = Vector3(right_x - 0.1, 0.0, rear_z + 0.5)
			building.add_child(rack_d)

		"black_market_shop":
			var vend_s := BlackMarketVendingLocker.new()
			vend_s.name = "BlackMarketVendingLocker"
			vend_s.accent_color = Color(0.24, 0.96, 0.62)
			vend_s.position = Vector3(left_x, 0.0, -0.4)
			vend_s.rotation_degrees.y = 90.0
			building.add_child(vend_s)

			var term_s := CyberHackTerminal.new()
			term_s.name = "CyberHackTerminal"
			term_s.hub_id = hub_id
			term_s.accent_color = Color(0.20, 0.90, 1.0)
			term_s.position = Vector3(right_x, 0.0, -0.4)
			term_s.rotation_degrees.y = -90.0
			building.add_child(term_s)

			var juke_s := RebelJukebox.new()
			juke_s.name = "RebelJukebox"
			juke_s.accent_color = Color(1.0, 0.72, 0.24)
			juke_s.position = Vector3(left_x + 0.2, 0.0, rear_z + 0.4)
			building.add_child(juke_s)

		"bunker":
			var term_b := CyberHackTerminal.new()
			term_b.name = "CyberHackTerminal"
			term_b.hub_id = hub_id
			term_b.accent_color = accent_color
			term_b.position = Vector3(left_x, 0.0, -0.4)
			term_b.rotation_degrees.y = 90.0
			building.add_child(term_b)

			var vend_b := BlackMarketVendingLocker.new()
			vend_b.name = "BlackMarketVendingLocker"
			vend_b.accent_color = Color(0.24, 0.96, 0.62)
			vend_b.position = Vector3(right_x, 0.0, -0.4)
			vend_b.rotation_degrees.y = -90.0
			building.add_child(vend_b)

			var rack_b := CorpDataServerRack.new()
			rack_b.name = "CorpDataServerRack"
			rack_b.hub_id = hub_id
			rack_b.accent_color = Color(1.0, 0.45, 0.25)
			rack_b.position = Vector3(left_x + 0.2, 0.0, rear_z + 0.5)
			building.add_child(rack_b)

		_:
			# "corp_office" default
			var term_c := CyberHackTerminal.new()
			term_c.name = "CyberHackTerminal"
			term_c.hub_id = hub_id
			term_c.accent_color = accent_color
			term_c.position = Vector3(left_x, 0.0, -0.4)
			term_c.rotation_degrees.y = 90.0
			building.add_child(term_c)

			var rack_c := CorpDataServerRack.new()
			rack_c.name = "CorpDataServerRack"
			rack_c.hub_id = hub_id
			rack_c.accent_color = Color(1.0, 0.36, 0.28)
			rack_c.position = Vector3(right_x, 0.0, -0.4)
			rack_c.rotation_degrees.y = -90.0
			building.add_child(rack_c)

			var juke_c := RebelJukebox.new()
			juke_c.name = "RebelJukebox"
			juke_c.accent_color = Color(1.0, 0.68, 0.20)
			juke_c.position = Vector3(right_x - 0.2, 0.0, rear_z + 0.5)
			building.add_child(juke_c)


class ActivityProp extends StaticBody3D:
	func _make_mat(col: Color, metallic: float = 0.4, roughness: float = 0.5) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.metallic = metallic
		m.roughness = roughness
		return m

	func _make_emissive(col: Color, energy: float = 2.6) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = col
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = energy
		return m

	func _add_box(pos: Vector3, sz: Vector3, mat: Material, add_col: bool = true) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sz
		bm.material = mat
		mi.mesh = bm
		mi.position = pos
		add_child(mi)
		if add_col:
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = sz
			cs.shape = bs
			cs.position = pos
			add_child(cs)
		return mi

	func _toast(msg: String, duration: float = 3.8) -> void:
		var tree := get_tree()
		if tree == null:
			return
		var hud := tree.get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", msg, duration)
		var sb := tree.root.get_node_or_null("SignalBus")
		if sb != null and sb.has_signal("ai_log_message"):
			sb.ai_log_message.emit(msg)


# ---------------------------------------------------------------------------
# A) Cyber-Hack Terminal (3-step timed reflex override)
# ---------------------------------------------------------------------------

class CyberHackTerminal extends ActivityProp:
	var hub_id: String = "nyc_spire"
	var accent_color: Color = Color(0.20, 0.90, 1.0)
	var hacked: bool = false
	var _screen_mat: StandardMaterial3D = null
	var _overlay: CyberHackMinigameUI = null

	func _ready() -> void:
		add_to_group("interactables")
		var chassis := _make_mat(Color(0.12, 0.15, 0.20), 0.72, 0.38)
		_screen_mat = _make_emissive(accent_color, 2.4)
		_add_box(Vector3(0.0, 0.65, 0.0), Vector3(0.95, 1.3, 0.62), chassis, true)
		_add_box(Vector3(0.0, 1.48, -0.05), Vector3(0.86, 0.56, 0.18), chassis, false)
		_add_box(Vector3(0.0, 1.48, 0.06), Vector3(0.74, 0.44, 0.04), _screen_mat, false)

		var lbl := Label3D.new()
		lbl.text = "CYBER-HACK\nTERMINAL"
		lbl.position = Vector3(0.0, 2.05, 0.0)
		lbl.font_size = 20
		lbl.pixel_size = 0.0065
		lbl.modulate = accent_color
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.outline_size = 4
		add_child(lbl)

	func get_interaction_prompt() -> String:
		return "TERMINAL OVERRIDDEN" if hacked else "[E] HACK TERMINAL (-1 HEAT, +CR/XP)"

	func interact(_actor: Node = null) -> String:
		if hacked:
			return "Cyber-Hack Terminal already overridden."
		if _overlay != null and is_instance_valid(_overlay):
			return ""
		_overlay = CyberHackMinigameUI.new()
		_overlay.accent_color = accent_color
		get_tree().root.add_child(_overlay)
		_overlay.completed.connect(_on_hack_finished)
		_overlay.open_game()
		return "Initiating 3-step reflex override..."

	func _on_hack_finished(success: bool) -> void:
		if _overlay != null and is_instance_valid(_overlay):
			_overlay.queue_free()
		_overlay = null
		if not success:
			_toast("HACK ABORTED — Firewall reset.", 3.0)
			return
		hacked = true
		remove_from_group("interactables")
		if _screen_mat != null:
			_screen_mat.albedo_color = Color(0.24, 1.0, 0.56)
			_screen_mat.emission = Color(0.24, 1.0, 0.56)

		var credits := 140
		var xp := 90
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null:
			if sm.has_method("add_credits"):
				sm.call("add_credits", credits)
			if sm.has_method("add_xp"):
				sm.call("add_xp", xp)

		var heat_note := "Heat clear"
		var heat_mgr := get_tree().get_first_node_in_group("corporate_heat_manager")
		if heat_mgr != null and heat_mgr.has_method("get_heat_level"):
			var lvl := int(heat_mgr.call("get_heat_level"))
			if lvl > 0 and heat_mgr.has_method("reduce_heat"):
				heat_mgr.call("reduce_heat", 22.0)
				heat_note = "-1 HEAT STAR"
			elif lvl > 0 and heat_mgr.has_method("clear_heat"):
				heat_mgr.call("clear_heat")
				heat_note = "-1 HEAT STAR"

		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_codex_chime"):
			am.call("play_codex_chime")
		_toast("OVERRIDE COMPLETE: +%d CR | +%d XP | %s" % [credits, xp, heat_note], 4.2)


class CyberHackMinigameUI extends CanvasLayer:
	signal completed(success: bool)

	var accent_color: Color = Color(0.20, 0.90, 1.0)
	var _step: int = 0
	var _faults: int = 0
	var _cursor_pos: float = 0.0
	var _cursor_dir: float = 1.0
	var _zone_start: float = 0.35
	var _zone_width: float = 0.24
	var _speed: float = 1.15
	var _active: bool = false

	var _status_lbl: Label = null
	var _track: Control = null
	var _zone_rect: ColorRect = null
	var _cursor_rect: ColorRect = null

	func _ready() -> void:
		layer = 38
		add_to_group(OVERLAY_GROUP)
		_build_ui()

	func open_game() -> void:
		_step = 0
		_faults = 0
		_active = true
		_roll_zone()
		visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	func _build_ui() -> void:
		var root := Control.new()
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(root)

		var dim := ColorRect.new()
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		dim.color = Color(0.01, 0.03, 0.06, 0.72)
		root.add_child(dim)

		var panel := PanelContainer.new()
		panel.set_anchors_preset(Control.PRESET_CENTER)
		panel.offset_left = -260.0
		panel.offset_right = 260.0
		panel.offset_top = -125.0
		panel.offset_bottom = 125.0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.04, 0.08, 0.14, 0.97)
		sb.border_color = accent_color
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		sb.set_content_margin_all(18)
		panel.add_theme_stylebox_override("panel", sb)
		root.add_child(panel)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 12)
		panel.add_child(vb)

		var title := Label.new()
		title.text = "CYBER-HACK REFLEX OVERRIDE"
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", 18)
		title.modulate = accent_color
		vb.add_child(title)

		_status_lbl = Label.new()
		_status_lbl.text = "Step 1 / 3  —  Press [SPACE] or click LOCK inside the target zone"
		_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status_lbl.add_theme_font_size_override("font_size", 12)
		vb.add_child(_status_lbl)

		_track = Control.new()
		_track.custom_minimum_size = Vector2(460, 34)
		vb.add_child(_track)

		var bg := ColorRect.new()
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.color = Color(0.08, 0.12, 0.18, 1.0)
		_track.add_child(bg)

		_zone_rect = ColorRect.new()
		_zone_rect.color = Color(0.18, 0.96, 0.68, 0.75)
		_zone_rect.size = Vector2(100, 34)
		_track.add_child(_zone_rect)

		_cursor_rect = ColorRect.new()
		_cursor_rect.color = Color(1.0, 0.90, 0.25, 1.0)
		_cursor_rect.size = Vector2(10, 34)
		_track.add_child(_cursor_rect)

		var btn_row := HBoxContainer.new()
		btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
		btn_row.add_theme_constant_override("separation", 14)
		vb.add_child(btn_row)

		var lock_btn := Button.new()
		lock_btn.text = "LOCK [SPACE]"
		lock_btn.custom_minimum_size = Vector2(140, 32)
		lock_btn.pressed.connect(_attempt_lock)
		btn_row.add_child(lock_btn)

		var abort_btn := Button.new()
		abort_btn.text = "Abort [Esc]"
		abort_btn.custom_minimum_size = Vector2(110, 32)
		abort_btn.pressed.connect(func() -> void: _finish(false))
		btn_row.add_child(abort_btn)

	func _roll_zone() -> void:
		_zone_width = maxf(0.15, 0.25 - float(_step) * 0.04)
		_zone_start = randf_range(0.10, 0.90 - _zone_width)
		_speed = 1.15 + float(_step) * 0.35
		_update_bar_visuals()

	func _process(delta: float) -> void:
		if not _active:
			return
		_cursor_pos += _cursor_dir * _speed * delta
		if _cursor_pos >= 1.0:
			_cursor_pos = 1.0
			_cursor_dir = -1.0
		elif _cursor_pos <= 0.0:
			_cursor_pos = 0.0
			_cursor_dir = 1.0
		_update_bar_visuals()

	func _update_bar_visuals() -> void:
		if _track == null:
			return
		var w := maxf(_track.size.x, 460.0)
		if _zone_rect != null:
			_zone_rect.position = Vector2(_zone_start * w, 0.0)
			_zone_rect.size = Vector2(_zone_width * w, 34.0)
		if _cursor_rect != null:
			_cursor_rect.position = Vector2(clampf(_cursor_pos * w - 5.0, 0.0, w - 10.0), 0.0)

	func _unhandled_input(event: InputEvent) -> void:
		if not _active:
			return
		if event is InputEventKey:
			var ke := event as InputEventKey
			if ke.pressed and not ke.echo:
				var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
				if code == KEY_SPACE or code == KEY_E:
					_attempt_lock()
					if get_viewport() != null:
						get_viewport().set_input_as_handled()
				elif code == KEY_ESCAPE:
					_finish(false)
					if get_viewport() != null:
						get_viewport().set_input_as_handled()

	func _attempt_lock() -> void:
		if not _active:
			return
		if _cursor_pos >= _zone_start and _cursor_pos <= (_zone_start + _zone_width):
			_step += 1
			if _step >= 3:
				_finish(true)
				return
			if _status_lbl != null:
				_status_lbl.text = "LOCKED! Step %d / 3 — Faster cycle!" % (_step + 1)
			_roll_zone()
		else:
			_faults += 1
			if _faults >= 2:
				_finish(false)
				return
			if _status_lbl != null:
				_status_lbl.text = "MISS! Firewall warning (%d/2) — Step %d / 3" % [_faults, _step + 1]

	func _finish(success: bool) -> void:
		_active = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		completed.emit(success)


# ---------------------------------------------------------------------------
# B) Rebel Jukebox (plays music track + Shield-Overcharge buff)
# ---------------------------------------------------------------------------

class RebelJukebox extends ActivityProp:
	const TRACK_KEYS: Array[String] = ["exploration", "combat", "victory"]
	const TRACK_LABELS: Array[String] = ["Neon Asphalt Drift", "Breaker Circuit", "Afterglow Protocol"]
	var accent_color: Color = Color(1.0, 0.58, 0.22)
	var _track_idx: int = 0
	var _buff_cooldown: float = 0.0
	var _glow_mat: StandardMaterial3D = null

	func _ready() -> void:
		add_to_group("interactables")
		var jukebox_glb := GLBModelLoaderScript.load_glb_if_exists(JUKEBOX_GLB_PATH)
		if jukebox_glb != null:
			var col := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(1.0, 1.8, 0.65)
			col.shape = bs
			col.position = Vector3(0.0, 0.90, 0.0)
			add_child(col)
			jukebox_glb.name = "RebelJukeboxGLB"
			add_child(jukebox_glb)
			GLBModelLoaderScript.auto_scale_and_ground_footprint(jukebox_glb, 1.8, 1.15, true)
			AssetResolver.apply_cel_style(jukebox_glb, accent_color)
			StylizedMaterialLibScript.apply_ink_outline_recursive(jukebox_glb, 0.016)
		else:
			var wood := _make_mat(Color(0.24, 0.14, 0.10), 0.35, 0.55)
			var chrome := _make_mat(Color(0.75, 0.78, 0.84), 0.85, 0.28)
			_glow_mat = _make_emissive(accent_color, 2.8)
			_add_box(Vector3(0.0, 0.90, 0.0), Vector3(1.0, 1.8, 0.65), wood, true)
			_add_box(Vector3(0.0, 1.35, 0.34), Vector3(0.72, 0.52, 0.05), _glow_mat, false)
			_add_box(Vector3(0.0, 0.58, 0.34), Vector3(0.80, 0.68, 0.05), chrome, false)

		var lbl := Label3D.new()
		lbl.text = "REBEL\nJUKEBOX"
		lbl.position = Vector3(0.0, 2.15, 0.0)
		lbl.font_size = 20
		lbl.pixel_size = 0.0065
		lbl.modulate = accent_color
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.outline_size = 4
		add_child(lbl)

	func _process(delta: float) -> void:
		if _buff_cooldown > 0.0:
			_buff_cooldown = maxf(0.0, _buff_cooldown - delta)

	func get_interaction_prompt() -> String:
		if _buff_cooldown > 0.0:
			return "[E] JUKEBOX: NEXT TRACK"
		return "[E] JUKEBOX: PLAY & SHIELD OVERCHARGE"

	func interact(actor: Node = null) -> String:
		var t_key := TRACK_KEYS[_track_idx % TRACK_KEYS.size()]
		var t_name := TRACK_LABELS[_track_idx % TRACK_LABELS.size()]
		_track_idx = (_track_idx + 1) % TRACK_KEYS.size()

		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("crossfade_to_track"):
			am.call("crossfade_to_track", t_key, 0.7)
		if am != null and am.has_method("play_recharge_chime"):
			am.call("play_recharge_chime")

		if _buff_cooldown <= 0.0:
			_buff_cooldown = 25.0
			_apply_shield_overcharge(actor)
			var msg := "JUKEBOX: '%s' — SHIELD OVERCHARGE (+25%% Max Shield, 20s)!" % t_name
			_toast(msg, 4.0)
			return msg

		var msg_track := "JUKEBOX: Now spinning '%s'" % t_name
		_toast(msg_track, 2.8)
		return msg_track

	func _apply_shield_overcharge(actor: Node) -> void:
		var player := actor
		if player == null and get_tree() != null:
			player = get_tree().get_first_node_in_group("player")
		if player == null:
			return
		var hc: Variant = player.get("health_component")
		if hc == null:
			return
		if not player.has_meta("base_max_shield_saved"):
			player.set_meta("base_max_shield_saved", float(hc.get("max_shield")))
		var base_max := float(player.get_meta("base_max_shield_saved"))
		var boosted_max := base_max * 1.25
		hc.set("max_shield", boosted_max)
		hc.set("current_shield", boosted_max)
		if player.has_method("_on_vitals_changed"):
			player.call("_on_vitals_changed", 0.0, 0.0)

		var tree := get_tree()
		if tree != null:
			var player_ref: WeakRef = weakref(player)
			var t := tree.create_timer(20.0)
			t.timeout.connect(func() -> void:
				var p := player_ref.get_ref() as Node
				if p != null and is_instance_valid(p):
					var hc_end: Variant = p.get("health_component")
					if hc_end != null:
						hc_end.set("max_shield", base_max)
						hc_end.set("current_shield", minf(float(hc_end.get("current_shield")), base_max))
						if p.has_method("_on_vitals_changed"):
							p.call("_on_vitals_changed", 0.0, 0.0)
			)


# ---------------------------------------------------------------------------
# C) Black-Market Vending Locker (ammo / grenade / med-stim for credits)
# ---------------------------------------------------------------------------

class BlackMarketVendingLocker extends ActivityProp:
	var accent_color: Color = Color(0.24, 0.96, 0.62)
	var _overlay: VendingLockerUI = null

	func _ready() -> void:
		add_to_group("interactables")
		var body_mat := _make_mat(Color(0.14, 0.16, 0.19), 0.65, 0.42)
		var glow := _make_emissive(accent_color, 2.5)
		_add_box(Vector3(0.0, 1.05, 0.0), Vector3(1.25, 2.1, 0.72), body_mat, true)
		_add_box(Vector3(0.0, 1.25, 0.38), Vector3(0.92, 1.15, 0.04), glow, false)

		var lbl := Label3D.new()
		lbl.text = "BLACK-MARKET\nLOCKER"
		lbl.position = Vector3(0.0, 2.38, 0.0)
		lbl.font_size = 20
		lbl.pixel_size = 0.0065
		lbl.modulate = accent_color
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.outline_size = 4
		add_child(lbl)

	func get_interaction_prompt() -> String:
		return "[E] BLACK-MARKET VENDING LOCKER"

	func interact(actor: Node = null) -> String:
		if _overlay != null and is_instance_valid(_overlay):
			return ""
		_overlay = VendingLockerUI.new()
		_overlay.accent_color = accent_color
		_overlay.actor_ref = actor
		get_tree().root.add_child(_overlay)
		_overlay.closed.connect(func() -> void:
			if _overlay != null and is_instance_valid(_overlay):
				_overlay.queue_free()
			_overlay = null
		)
		_overlay.open_locker()
		return "Opening Black-Market Vending Locker..."


class VendingLockerUI extends CanvasLayer:
	signal closed()

	var accent_color: Color = Color(0.24, 0.96, 0.62)
	var actor_ref: Node = null
	var _credits_lbl: Label = null
	var _status_lbl: Label = null

	func _ready() -> void:
		layer = 38
		add_to_group(OVERLAY_GROUP)
		_build_ui()

	func open_locker() -> void:
		_refresh_credits()
		visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	func _build_ui() -> void:
		var root := Control.new()
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(root)

		var dim := ColorRect.new()
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		dim.color = Color(0.01, 0.03, 0.05, 0.70)
		root.add_child(dim)

		var panel := PanelContainer.new()
		panel.set_anchors_preset(Control.PRESET_CENTER)
		panel.offset_left = -240.0
		panel.offset_right = 240.0
		panel.offset_top = -155.0
		panel.offset_bottom = 155.0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.045, 0.08, 0.12, 0.97)
		sb.border_color = accent_color
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		sb.set_content_margin_all(18)
		panel.add_theme_stylebox_override("panel", sb)
		root.add_child(panel)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 10)
		panel.add_child(vb)

		var title := Label.new()
		title.text = "BLACK-MARKET VENDING LOCKER"
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", 18)
		title.modulate = accent_color
		vb.add_child(title)

		_credits_lbl = Label.new()
		_credits_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_credits_lbl.modulate = Color(1.0, 0.84, 0.28)
		vb.add_child(_credits_lbl)

		_add_item_btn(vb, "Discounted Ammo Refill  —  25 CR", 25, _buy_ammo)
		_add_item_btn(vb, "Grenade / Ordnance Restock  —  35 CR", 35, _buy_grenades)
		_add_item_btn(vb, "Med-Stim (Full HP + Repkit)  —  30 CR", 30, _buy_medstim)

		_status_lbl = Label.new()
		_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status_lbl.add_theme_font_size_override("font_size", 12)
		_status_lbl.modulate = Color(0.84, 0.94, 0.98)
		vb.add_child(_status_lbl)

		var close_btn := Button.new()
		close_btn.text = "Close [Esc]"
		close_btn.custom_minimum_size = Vector2(0, 32)
		close_btn.pressed.connect(_close)
		vb.add_child(close_btn)

	func _add_item_btn(parent: Node, label: String, cost: int, action: Callable) -> void:
		var btn := Button.new()
		btn.text = label
		btn.custom_minimum_size = Vector2(0, 36)
		btn.pressed.connect(func() -> void: _try_purchase(cost, action))
		parent.add_child(btn)

	func _refresh_credits() -> void:
		var sm := get_node_or_null("/root/SaveManager")
		var cr := int(sm.get("mission_credits")) if (sm != null and sm.get("mission_credits") != null) else 0
		if _credits_lbl != null:
			_credits_lbl.text = "CREDITS: %d CR" % cr

	func _try_purchase(cost: int, action: Callable) -> void:
		var sm := get_node_or_null("/root/SaveManager")
		var cr := int(sm.get("mission_credits")) if (sm != null and sm.get("mission_credits") != null) else 0
		if cr < cost:
			if _status_lbl != null:
				_status_lbl.text = "Not enough credits (%d CR needed)." % cost
			return
		if sm != null:
			sm.set("mission_credits", cr - cost)
		var msg := str(action.call())
		if _status_lbl != null:
			_status_lbl.text = msg
		_refresh_credits()
		var tree := get_tree()
		if tree != null:
			var hud := tree.get_first_node_in_group("combat_hud")
			if hud != null and hud.has_method("show_toast"):
				hud.call("show_toast", msg, 3.0)

	func _get_player() -> Node:
		if actor_ref != null and is_instance_valid(actor_ref):
			return actor_ref
		return get_tree().get_first_node_in_group("player") if get_tree() != null else null

	func _buy_ammo() -> String:
		var p := _get_player()
		if p != null:
			if p.has_method("add_ammo_to_active_weapon"):
				p.call("add_ammo_to_active_weapon", 120)
			var ammo_arr: Variant = p.get("_ammo_in_mag")
			var loadout_arr: Variant = p.get("_loadout")
			if ammo_arr is Array and loadout_arr is Array:
				for i in range(mini((ammo_arr as Array).size(), (loadout_arr as Array).size())):
					var w: Variant = (loadout_arr as Array)[i]
					if w != null:
						(ammo_arr as Array)[i] = int(w.get("magazine_size"))
			if p.has_method("_emit_loadout"):
				p.call("_emit_loadout")
		return "Ammo lockers topped up!"

	func _buy_grenades() -> String:
		var p := _get_player()
		if p != null:
			if p.get("_ordnance_cd_timer") != null:
				p.set("_ordnance_cd_timer", 0.0)
			p.set_meta("cooldown_speed_mult", 1.35)
		return "Ordnance restocked & launcher primed!"

	func _buy_medstim() -> String:
		var p := _get_player()
		if p != null:
			if p.get("_repkit_cd_timer") != null:
				p.set("_repkit_cd_timer", 0.0)
			var hc: Variant = p.get("health_component")
			if hc != null:
				hc.set("current_health", float(hc.get("max_health")))
				hc.set("current_shield", float(hc.get("max_shield")))
				if p.has_method("_on_vitals_changed"):
					p.call("_on_vitals_changed", 0.0, 0.0)
		return "Med-Stim injected — HP & Shield full!"

	func _unhandled_input(event: InputEvent) -> void:
		if not visible:
			return
		if event is InputEventKey:
			var ke := event as InputEventKey
			if ke.pressed and not ke.echo and (ke.keycode == KEY_ESCAPE or ke.physical_keycode == KEY_ESCAPE):
				_close()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()

	func _close() -> void:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		closed.emit()


# ---------------------------------------------------------------------------
# D) Corp Data Server Rack (smashable OR [E]-hackable -> Market Insider Tip)
# ---------------------------------------------------------------------------

class CorpDataServerRack extends ActivityProp:
	var hub_id: String = "nyc_spire"
	var accent_color: Color = Color(1.0, 0.36, 0.28)
	var hp: float = 55.0
	var breached: bool = false
	var _strip_mat: StandardMaterial3D = null

	func _ready() -> void:
		add_to_group("interactables")
		add_to_group("destructibles")
		_strip_mat = _make_emissive(accent_color, 2.8)
		var used_glb := false
		if ResourceLoader.exists(SERVER_RACK_GLB_PATH):
			var rack_glb := GLBModelLoaderScript.load_glb(SERVER_RACK_GLB_PATH)
			if rack_glb != null:
				used_glb = true
				var col := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(1.05, 2.3, 0.74)
				col.shape = bs
				col.position = Vector3(0.0, 1.15, 0.0)
				add_child(col)
				rack_glb.name = "CorpDataServerRackGLB"
				add_child(rack_glb)
				GLBModelLoaderScript.auto_scale_and_ground_footprint(rack_glb, 2.3, 1.15, true)
				AssetResolver.apply_cel_style(rack_glb, accent_color)
				StylizedMaterialLibScript.apply_ink_outline_recursive(rack_glb, 0.014)
				_add_box(Vector3(0.0, 1.55, 0.39), Vector3(0.76, 0.14, 0.04), _strip_mat, false)
		if not used_glb:
			var rack_mat := _make_mat(Color(0.08, 0.10, 0.15), 0.78, 0.34)
			_add_box(Vector3(0.0, 1.15, 0.0), Vector3(1.05, 2.3, 0.74), rack_mat, true)
			_add_box(Vector3(0.0, 1.55, 0.39), Vector3(0.76, 0.14, 0.04), _strip_mat, false)
			_add_box(Vector3(0.0, 1.10, 0.39), Vector3(0.76, 0.14, 0.04), _strip_mat, false)

		var lbl := Label3D.new()
		lbl.text = "CORP DATA RACK\n[E] HACK / SHOOT"
		lbl.position = Vector3(0.0, 2.58, 0.0)
		lbl.font_size = 18
		lbl.pixel_size = 0.0065
		lbl.modulate = accent_color
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.outline_size = 4
		add_child(lbl)

	func get_interaction_prompt() -> String:
		return "" if breached else "[E] SIPHON DATA RACK (INSIDER TIP + CR)"

	func interact(_actor: Node = null) -> String:
		if breached:
			return ""
		return _trigger_breach("SIPHONED")

	func receive_hit(amount: float, _element: int = 0, _is_crit: bool = false, _hit_pos: Vector3 = Vector3.ZERO) -> bool:
		if breached:
			return false
		hp -= maxf(amount, 10.0)
		if hp <= 0.0:
			_trigger_breach("SMASHED")
		return true

	func _trigger_breach(method_label: String) -> String:
		breached = true
		remove_from_group("interactables")
		remove_from_group("destructibles")
		if _strip_mat != null:
			_strip_mat.albedo_color = Color(0.25, 0.25, 0.28)
			_strip_mat.emission = Color(0.18, 0.18, 0.22)
			_strip_mat.emission_energy_multiplier = 0.5

		var tickers: Array[String] = ["OMNI", "VKTR", "NLFG"]
		var ticker := tickers[absi((hub_id + name).hash()) % tickers.size()]
		var tip: Dictionary = INSIDER_TIPS[randi() % INSIDER_TIPS.size()]
		var direction := str(tip["dir"])
		var detail := str(tip["detail"])

		var bonus_cr := 110
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null:
			if sm.has_method("add_credits"):
				sm.call("add_credits", bonus_cr)
			if sm.has_method("add_xp"):
				sm.call("add_xp", 60)

		var tree := get_tree()
		if tree != null:
			var feed := tree.get_first_node_in_group("gatto_feed_ui")
			if feed != null and feed.has_method("post_insider_tip"):
				feed.call("post_insider_tip", ticker, direction, detail)
			var market := tree.get_first_node_in_group("megacorp_market")
			if market != null and market.has_method("crash_corp") and direction == "DOWN":
				market.call("crash_corp", ticker, 12.0, "INSIDER RACK LEAK", sm)

		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_explosion"):
			if method_label == "SMASHED":
				am.call("play_explosion")
			elif am.has_method("play_codex_chime"):
				am.call("play_codex_chime")

		var msg := "DATA RACK %s: +%d CR | INSIDER TIP: $%s %s — %s" % [method_label, bonus_cr, ticker, direction, detail]
		_toast(msg, 4.8)
		return msg
