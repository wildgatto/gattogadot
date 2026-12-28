class_name SidekickSelectorUI
extends CanvasLayer

## Searchable, filterable, scrollable selector UI for all 48 Combat Sidekicks
## (3 Core + 45 US President cyber-sidekicks).
## Shows unlock counter, era/state filters, Random Unlocked button, portraits
## (with colored number badge fallback), perk details, and [3D Ready]/[Procedural] tags.

signal sidekick_selected(sidekick_id: String)
signal player_skin_selected(skin_id: String)
signal closed()

const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const PlayerBodyVisualScript = preload("res://core/player/player_body_visual.gd")

const LOCKED_TOOLTIP: String = "Defend a Landmark from Evil AI to unlock"

var _active_filter: String = "All"
var _search_query: String = ""

var _counter_label: Label = null
var _sandbox_label: Label = null
var _search_edit: LineEdit = null
var _filter_buttons: Dictionary = {}
var _starter_skin_buttons: Dictionary = {}
var _grid: GridContainer = null
var _status_label: Label = null
var _scroll: ScrollContainer = null


func _ready() -> void:
	layer = 42
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false


func open_panel() -> void:
	SidekickCatalogScript.invalidate_asset_cache()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _status_label != null:
		_status_label.text = ""
	refresh()
	GamepadInputManagerScript.focus_first_visible_control(self)
	GamepadInputManagerScript.focus_first_visible_control(self)


func close_panel() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_panel()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.01, 0.03, 0.06, 0.84)
	root.add_child(dimmer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 48.0
	panel.offset_right = -48.0
	panel.offset_top = 36.0
	panel.offset_bottom = -36.0
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.05, 0.08, 0.14, 0.97)
	psb.border_color = Color(0.18, 0.86, 1.0, 0.85)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(10)
	psb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", psb)
	root.add_child(panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	panel.add_child(main_vbox)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main_vbox.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var title := Label.new()
	title.text = "COMBAT SIDEKICK ROSTER"
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = Color(0.24, 0.92, 1.0)
	title_box.add_child(title)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	title_box.add_child(sub_row)

	_counter_label = Label.new()
	_counter_label.text = "Presidents Unlocked: 0 / 45"
	_counter_label.add_theme_font_size_override("font_size", 14)
	_counter_label.modulate = Color(1.0, 0.84, 0.28)
	sub_row.add_child(_counter_label)

	_sandbox_label = Label.new()
	_sandbox_label.text = "[SANDBOX UNLOCK ACTIVE]"
	_sandbox_label.add_theme_font_size_override("font_size", 12)
	_sandbox_label.modulate = Color(0.35, 1.0, 0.62)
	_sandbox_label.visible = false
	sub_row.add_child(_sandbox_label)

	var reset_skin_btn := Button.new()
	reset_skin_btn.text = "Reset to Default Chassis"
	reset_skin_btn.custom_minimum_size = Vector2(180, 38)
	reset_skin_btn.pressed.connect(func() -> void: _equip_skin("default_chassis", "Rogue AI Chassis"))
	header.add_child(reset_skin_btn)

	var random_btn := Button.new()
	random_btn.text = "Random Unlocked"
	random_btn.custom_minimum_size = Vector2(150, 38)
	random_btn.pressed.connect(_on_random_unlocked)
	header.add_child(random_btn)

	var close_btn := Button.new()
	close_btn.text = "Close [Esc]"
	close_btn.custom_minimum_size = Vector2(110, 38)
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	# Starter skins quick-equip bar
	var starter_bar := HBoxContainer.new()
	starter_bar.add_theme_constant_override("separation", 8)
	main_vbox.add_child(starter_bar)

	var starter_lbl := Label.new()
	starter_lbl.text = "Starter Skins:"
	starter_lbl.add_theme_font_size_override("font_size", 12)
	starter_lbl.modulate = Color(0.35, 1.0, 0.62)
	starter_bar.add_child(starter_lbl)

	for s_spec in PlayerBodyVisualScript.get_starter_skins():
		var sid := str(s_spec.get("id", ""))
		var sname := str(s_spec.get("name", sid))
		var sbtn := Button.new()
		sbtn.text = sname
		sbtn.custom_minimum_size = Vector2(0, 28)
		var cap_sid := sid
		var cap_sname := sname
		sbtn.pressed.connect(func() -> void: _equip_skin(cap_sid, cap_sname))
		starter_bar.add_child(sbtn)
		_starter_skin_buttons[sid] = sbtn

	# Search bar
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search by name, #number, state (VA, IL, NY...), era, role, or perk..."
	_search_edit.clear_button_enabled = true
	_search_edit.custom_minimum_size = Vector2(0, 34)
	_search_edit.text_changed.connect(func(new_text: String) -> void:
		_search_query = new_text.strip_edges().to_lower()
		_rebuild_cards()
	)
	main_vbox.add_child(_search_edit)

	# Filter tabs (wrapped row for clean fit on any resolution)
	var tab_flow := HFlowContainer.new()
	tab_flow.add_theme_constant_override("h_separation", 6)
	tab_flow.add_theme_constant_override("v_separation", 6)
	main_vbox.add_child(tab_flow)

	for tab_name in SidekickCatalogScript.FILTER_TABS:
		var tname := str(tab_name)
		var btn := Button.new()
		btn.text = tname
		btn.custom_minimum_size = Vector2(0, 30)
		btn.pressed.connect(func() -> void:
			_active_filter = tname
			_refresh_filter_buttons()
			_rebuild_cards()
			if _scroll != null:
				_scroll.scroll_vertical = 0
		)
		tab_flow.add_child(btn)
		_filter_buttons[tname] = btn

	# Scrollable card grid
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_vbox.add_child(_scroll)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_scroll.add_child(_grid)

	# Footer status
	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.modulate = Color(0.35, 1.0, 0.62)
	main_vbox.add_child(_status_label)


func refresh() -> void:
	_update_header_counts()
	_refresh_filter_buttons()
	_refresh_starter_skin_buttons()
	_rebuild_cards()


func _refresh_starter_skin_buttons() -> void:
	var active_skin := _get_equipped_skin_id()
	for sid_v in _starter_skin_buttons.keys():
		var sid := str(sid_v)
		var btn := _starter_skin_buttons[sid] as Button
		if btn != null:
			var is_active := (sid == active_skin)
			btn.modulate = Color(1.0, 0.84, 0.28) if is_active else Color(0.84, 0.90, 0.96)
			btn.disabled = is_active


func _update_header_counts() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	var unlocked_pres := 0
	var sandbox := false
	if sm != null:
		if sm.has_method("get_unlocked_president_count"):
			unlocked_pres = int(sm.call("get_unlocked_president_count"))
		if sm.has_method("is_sandbox_unlock_all_enabled"):
			sandbox = bool(sm.call("is_sandbox_unlock_all_enabled"))
	var total_pres := SidekickCatalogScript.get_president_count()
	if _counter_label != null:
		_counter_label.text = "Presidents Unlocked: %d / %d" % [unlocked_pres, total_pres]
	if _sandbox_label != null:
		_sandbox_label.visible = sandbox


func _refresh_filter_buttons() -> void:
	for k in _filter_buttons.keys():
		var btn := _filter_buttons[k] as Button
		if btn != null:
			var is_active := str(k) == _active_filter
			btn.modulate = Color(0.24, 0.96, 1.0) if is_active else Color(0.76, 0.82, 0.90)


func _is_unlocked(sidekick_id: String) -> bool:
	if SidekickCatalogScript.is_core(sidekick_id):
		return true
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("is_sidekick_unlocked"):
		return bool(sm.call("is_sidekick_unlocked", sidekick_id))
	return false


func _get_equipped_id() -> String:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_selected_sidekick"):
		return str(sm.call("get_selected_sidekick"))
	return "scrapjaw"


func _matches_filter(spec: Dictionary, unlocked: bool) -> bool:
	match _active_filter:
		"All":
			pass
		"Unlocked":
			if not unlocked:
				return false
		"Core":
			if not bool(spec.get("is_core", false)):
				return false
		_:
			if str(spec.get("era", "")) != _active_filter:
				return false

	if _search_query.is_empty():
		return true

	var haystack := " ".join([
		str(spec.get("id", "")),
		str(spec.get("number_label", "")),
		str(spec.get("name", "")),
		str(spec.get("full_name", "")),
		str(spec.get("home_state", "")),
		str(spec.get("era", "")),
		str(spec.get("role", "")),
		str(spec.get("weapon_type", "")),
		str(spec.get("perk_name", "")),
		str(spec.get("perk_description", "")),
	]).to_lower()
	return haystack.contains(_search_query)


func _get_equipped_skin_id() -> String:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_equipped_player_skin"):
		return str(sm.call("get_equipped_player_skin"))
	return "default_chassis"


func _rebuild_cards() -> void:
	if _grid == null:
		return
	for ch in _grid.get_children():
		ch.queue_free()

	var equipped_id := _get_equipped_id()
	var equipped_skin_id := _get_equipped_skin_id()
	var all_list: Array[Dictionary] = SidekickCatalogScript.get_all_sidekicks()
	var shown_count := 0

	for spec in all_list:
		var sid := str(spec.get("id", ""))
		var unlocked := _is_unlocked(sid)
		if not _matches_filter(spec, unlocked):
			continue
		shown_count += 1
		var card := _build_card(spec, unlocked, sid == equipped_id, sid == equipped_skin_id)
		_grid.add_child(card)

	if shown_count == 0:
		var empty := Label.new()
		empty.text = "No sidekicks match your current filter/search."
		empty.modulate = Color(0.70, 0.76, 0.84)
		_grid.add_child(empty)


func _build_card(spec: Dictionary, unlocked: bool, is_equipped: bool, is_worn_skin: bool = false) -> PanelContainer:
	var sid := str(spec.get("id", ""))
	var accent: Color = spec.get("accent", Color(0.24, 0.86, 1.0)) as Color
	var is_pres := bool(spec.get("is_president", false))
	var num_lbl := str(spec.get("number_label", "CORE"))
	var has_glb := SidekickCatalogScript.has_glb_model(sid)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(280, 128)
	var csb := StyleBoxFlat.new()
	if not unlocked:
		csb.bg_color = Color(0.06, 0.07, 0.10, 0.82)
		csb.border_color = Color(0.28, 0.32, 0.38, 0.65)
		card.tooltip_text = LOCKED_TOOLTIP
	elif is_equipped:
		csb.bg_color = Color(0.07, 0.16, 0.22, 0.96)
		csb.border_color = Color(0.28, 1.0, 0.66, 1.0)
	else:
		csb.bg_color = Color(0.07, 0.11, 0.17, 0.92)
		csb.border_color = Color(accent.r, accent.g, accent.b, 0.78)
	csb.set_border_width_all(2 if is_equipped else 1)
	csb.set_corner_radius_all(6)
	csb.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", csb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	card.add_child(hbox)

	# Portrait or colored badge frame
	var art_frame := PanelContainer.new()
	art_frame.custom_minimum_size = Vector2(78, 102)
	var afsb := StyleBoxFlat.new()
	afsb.bg_color = Color(accent.r * 0.18, accent.g * 0.18, accent.b * 0.18, 1.0) if unlocked else Color(0.05, 0.06, 0.08, 1.0)
	afsb.border_color = accent if unlocked else Color(0.25, 0.28, 0.34, 0.6)
	afsb.set_border_width_all(1)
	afsb.set_corner_radius_all(4)
	art_frame.add_theme_stylebox_override("panel", afsb)
	hbox.add_child(art_frame)

	var portrait_tex: Texture2D = SidekickCatalogScript.load_portrait_texture(sid) if is_pres else null
	if portrait_tex != null:
		var tex_rect := TextureRect.new()
		tex_rect.texture = portrait_tex
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		if not unlocked:
			tex_rect.modulate = Color(0.16, 0.18, 0.22, 0.78)
		art_frame.add_child(tex_rect)
	else:
		var badge := Label.new()
		badge.text = num_lbl if is_pres else str(spec.get("name", "CORE")).left(5)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_theme_font_size_override("font_size", 15 if is_pres else 13)
		badge.modulate = accent if unlocked else Color(0.42, 0.45, 0.50)
		badge.set_anchors_preset(Control.PRESET_FULL_RECT)
		art_frame.add_child(badge)

	if not unlocked:
		var lock_overlay := Label.new()
		lock_overlay.text = "LOCKED"
		lock_overlay.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock_overlay.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lock_overlay.add_theme_font_size_override("font_size", 11)
		lock_overlay.add_theme_constant_override("outline_size", 4)
		lock_overlay.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
		lock_overlay.modulate = Color(0.95, 0.72, 0.32)
		lock_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		art_frame.add_child(lock_overlay)

	# Details column
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 2)
	hbox.add_child(vbox)

	var top_row := HBoxContainer.new()
	vbox.add_child(top_row)

	var name_lbl := Label.new()
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text = SidekickCatalogScript.get_display_label(spec)
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.modulate = accent if unlocked else Color(0.54, 0.58, 0.65)
	name_lbl.clip_text = true
	top_row.add_child(name_lbl)

	var model_tag := Label.new()
	model_tag.text = "[3D Ready]" if has_glb else "[Procedural]"
	model_tag.add_theme_font_size_override("font_size", 10)
	model_tag.modulate = Color(0.28, 0.96, 0.58) if has_glb else Color(0.98, 0.76, 0.32)
	if not unlocked:
		model_tag.modulate = Color(0.45, 0.48, 0.54)
	top_row.add_child(model_tag)

	var meta_lbl := Label.new()
	var state_str := str(spec.get("home_state", "US"))
	var era_str := str(spec.get("era", "Core"))
	var role_str := str(spec.get("role", "Vanguard"))
	var wtype_str := str(spec.get("weapon_type", "pulse_rifle")).replace("_", " ").capitalize()
	meta_lbl.text = "%s • %s • %s • %s" % [state_str, era_str, role_str, wtype_str]
	meta_lbl.add_theme_font_size_override("font_size", 11)
	meta_lbl.modulate = Color(0.74, 0.86, 0.96) if unlocked else Color(0.46, 0.50, 0.56)
	meta_lbl.clip_text = true
	vbox.add_child(meta_lbl)

	var perk_lbl := Label.new()
	if unlocked:
		perk_lbl.text = "%s: %s" % [str(spec.get("perk_name", "")), str(spec.get("perk_description", ""))]
	else:
		perk_lbl.text = LOCKED_TOOLTIP
	perk_lbl.add_theme_font_size_override("font_size", 11)
	perk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	perk_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	perk_lbl.modulate = Color(0.88, 0.93, 0.98) if unlocked else Color(0.56, 0.58, 0.62)
	vbox.add_child(perk_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	vbox.add_child(btn_row)

	var equip_btn := Button.new()
	equip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equip_btn.custom_minimum_size = Vector2(0, 26)
	if not unlocked:
		equip_btn.text = "Locked"
		equip_btn.disabled = true
		equip_btn.tooltip_text = LOCKED_TOOLTIP
	elif is_equipped:
		equip_btn.text = "EQUIPPED"
		equip_btn.disabled = true
		equip_btn.modulate = Color(0.32, 1.0, 0.66)
	else:
		equip_btn.text = "Equip"
		equip_btn.pressed.connect(func() -> void: _select_sidekick(sid))
	btn_row.add_child(equip_btn)

	if is_pres:
		var skin_btn := Button.new()
		skin_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		skin_btn.custom_minimum_size = Vector2(0, 26)
		if not unlocked:
			skin_btn.text = "Locked"
			skin_btn.disabled = true
			skin_btn.tooltip_text = LOCKED_TOOLTIP
		elif is_worn_skin:
			skin_btn.text = "Wearing Skin"
			skin_btn.disabled = true
			skin_btn.modulate = Color(1.0, 0.84, 0.28)
		else:
			skin_btn.text = "Wear as Skin"
			var cap_label := SidekickCatalogScript.get_display_label(spec)
			skin_btn.pressed.connect(func() -> void: _equip_skin(sid, cap_label))
		btn_row.add_child(skin_btn)

	return card


func _equip_skin(skin_id: String, display_name: String) -> void:
	if not PlayerBodyVisualScript.is_starter_skin(skin_id) and not _is_unlocked(skin_id):
		if _status_label != null:
			_status_label.text = LOCKED_TOOLTIP
		return
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("set_equipped_player_skin"):
			sm.call("set_equipped_player_skin", skin_id)
		if sm.has_method("save_profile"):
			sm.call("save_profile")
	if get_tree() != null:
		var player := get_tree().get_first_node_in_group("player")
		if player != null and player.has_method("notify_skin_equipped"):
			player.call("notify_skin_equipped", display_name)
		else:
			var hud := get_tree().get_first_node_in_group("combat_hud")
			if hud != null and hud.has_method("show_toast"):
				var is_fp := player == null or (player.has_method("get_camera_mode") and int(player.call("get_camera_mode")) == 0)
				var msg := ("Skin Equipped: %s (Press F4 for 3rd-Person)" % display_name) if is_fp else ("Skin Equipped: %s" % display_name)
				hud.call("show_toast", msg, 2.8)
	player_skin_selected.emit(skin_id)
	if _status_label != null:
		_status_label.text = "Wearing Skin: %s" % display_name
	refresh()


func _select_sidekick(sidekick_id: String) -> void:
	if not _is_unlocked(sidekick_id):
		if _status_label != null:
			_status_label.text = LOCKED_TOOLTIP
		return
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("set_selected_sidekick"):
			sm.call("set_selected_sidekick", sidekick_id)
		if sm.has_method("save_profile"):
			sm.call("save_profile")
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("set_active_sidekick"):
		scene.call("set_active_sidekick", sidekick_id)
	sidekick_selected.emit(sidekick_id)
	var spec := SidekickCatalogScript.get_sidekick(sidekick_id)
	if _status_label != null:
		_status_label.text = "Equipped: %s" % SidekickCatalogScript.get_display_label(spec)
	refresh()


func _on_random_unlocked() -> void:
	var pool: Array[String] = []
	for spec in SidekickCatalogScript.get_all_sidekicks():
		var sid := str(spec.get("id", ""))
		if _is_unlocked(sid):
			pool.append(sid)
	if pool.is_empty():
		return
	var cur := _get_equipped_id()
	if pool.size() > 1:
		pool.erase(cur)
	var pick := pool[randi() % pool.size()]
	_select_sidekick(pick)
