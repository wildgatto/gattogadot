class_name CodexPanel
extends Control

## Reusable tabbed Codex / Achievements / Cosmetics UI panel.
## Mounted inside both WarRoomMap (top tabs) and PauseMenu.

signal cosmetic_selected(cosmetic_id: String)
signal player_skin_selected(skin_id: String)

const CodexAchievementsScript = preload("res://core/progression/codex_achievements.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const PlayerBodyVisualScript = preload("res://core/player/player_body_visual.gd")

const COL_BG := Color(0.043, 0.075, 0.125, 0.96)
const COL_CARD := Color(0.068, 0.11, 0.18, 0.96)
const COL_BORDER := Color(0.22, 0.56, 0.78, 0.72)
const COL_GOLD := Color(1.0, 0.84, 0.28)
const COL_CYAN := Color(0.18, 0.88, 1.0)
const COL_GREEN := Color(0.26, 0.96, 0.54)
const COL_MUTED := Color(0.58, 0.68, 0.80)

var _active_subtab: String = "codex"
var _subtab_buttons: Dictionary = {}
var _codex_scroll: ScrollContainer = null
var _ach_scroll: ScrollContainer = null
var _cos_scroll: ScrollContainer = null
var _codex_grid: GridContainer = null
var _ach_list: VBoxContainer = null
var _cos_content: VBoxContainer = null
var _starter_skin_grid: GridContainer = null
var _skin_grid: GridContainer = null
var _skin_default_host: VBoxContainer = null
var _skin_header_label: Label = null
var _cos_grid: GridContainer = null
var _summary_label: Label = null
var _show_internal_tabs: bool = true
var _tab_bar: HBoxContainer = null
var _codex_dirty: bool = true
var _ach_dirty: bool = true
var _cos_dirty: bool = true

static var _portrait_texture_cache: Dictionary = {}
static var _starter_portrait_cache: Dictionary = {}


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	visibility_changed.connect(func() -> void:
		if visible:
			refresh()
	)
	if visible:
		refresh()


func set_show_internal_tabs(show_tabs: bool) -> void:
	_show_internal_tabs = show_tabs
	if _tab_bar != null:
		_tab_bar.visible = show_tabs


const SUBTABS: Array[String] = ["codex", "achievements", "cosmetics"]


func show_subtab(tab_id: String) -> void:
	var clean := tab_id.to_lower().strip_edges()
	if clean not in SUBTABS:
		clean = "codex"
	_active_subtab = clean
	if _codex_scroll != null:
		_codex_scroll.visible = (_active_subtab == "codex")
	if _ach_scroll != null:
		_ach_scroll.visible = (_active_subtab == "achievements")
	if _cos_scroll != null:
		_cos_scroll.visible = (_active_subtab == "cosmetics")
	for tid in _subtab_buttons.keys():
		var btn := _subtab_buttons[tid] as Button
		if btn != null:
			btn.modulate = COL_CYAN if str(tid) == _active_subtab else Color(0.75, 0.82, 0.90)
	if _is_subtab_dirty(_active_subtab):
		refresh()
	if visible and is_inside_tree():
		GamepadInputManagerScript.focus_first_visible_control(self)


func _is_subtab_dirty(tab_id: String) -> bool:
	match tab_id:
		"codex":
			return _codex_dirty
		"achievements":
			return _ach_dirty
		"cosmetics":
			return _cos_dirty
	return true


func mark_all_dirty() -> void:
	_codex_dirty = true
	_ach_dirty = true
	_cos_dirty = true


static func _get_cached_president_portrait(pid: String) -> Texture2D:
	if _portrait_texture_cache.has(pid):
		return _portrait_texture_cache[pid] as Texture2D
	var tex: Texture2D = SidekickCatalogScript.load_portrait_texture(pid)
	_portrait_texture_cache[pid] = tex
	return tex


static func _get_cached_starter_portrait(sid: String) -> Texture2D:
	if _starter_portrait_cache.has(sid):
		return _starter_portrait_cache[sid] as Texture2D
	var tex: Texture2D = PlayerBodyVisualScript.load_starter_portrait(sid)
	_starter_portrait_cache[sid] = tex
	return tex


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _show_internal_tabs:
		return
	if event.is_action_pressed("ui_tab_prev") or event.is_action_pressed("ui_tab_next"):
		var step := -1 if event.is_action_pressed("ui_tab_prev") else 1
		var idx := SUBTABS.find(_active_subtab)
		if idx < 0:
			idx = 0
		show_subtab(SUBTABS[posmod(idx + step, SUBTABS.size())])
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func _get_manager() -> CodexAchievementsScript:
	var inst := CodexAchievementsScript.get_instance()
	if inst != null:
		return inst
	if get_tree() != null:
		return get_tree().get_first_node_in_group("codex_achievements") as CodexAchievementsScript
	return null


func _build_ui() -> void:
	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 12)
	add_child(root_vbox)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	root_vbox.add_child(top_bar)

	_tab_bar = HBoxContainer.new()
	_tab_bar.visible = _show_internal_tabs
	_tab_bar.add_theme_constant_override("separation", 8)
	top_bar.add_child(_tab_bar)

	for spec in [
		{"id": "codex", "label": "LIFETIME CODEX"},
		{"id": "achievements", "label": "ACHIEVEMENTS"},
		{"id": "cosmetics", "label": "CHASSIS COSMETICS"},
	]:
		var tid := str(spec["id"])
		var btn := Button.new()
		btn.text = str(spec["label"])
		btn.custom_minimum_size = Vector2(160.0, 34.0)
		btn.pressed.connect(func() -> void: show_subtab(tid))
		_tab_bar.add_child(btn)
		_subtab_buttons[tid] = btn

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	_summary_label = Label.new()
	_summary_label.add_theme_font_size_override("font_size", 14)
	_summary_label.add_theme_color_override("font_color", COL_GOLD)
	top_bar.add_child(_summary_label)

	# 1) Codex Stats Grid
	_codex_scroll = ScrollContainer.new()
	_codex_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_codex_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_codex_scroll)

	_codex_grid = GridContainer.new()
	_codex_grid.columns = 3
	_codex_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_codex_grid.add_theme_constant_override("h_separation", 12)
	_codex_grid.add_theme_constant_override("v_separation", 12)
	_codex_scroll.add_child(_codex_grid)

	# 2) Achievements List
	_ach_scroll = ScrollContainer.new()
	_ach_scroll.visible = false
	_ach_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ach_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_ach_scroll)

	_ach_list = VBoxContainer.new()
	_ach_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ach_list.add_theme_constant_override("separation", 8)
	_ach_scroll.add_child(_ach_list)

	# 3) Cosmetics Tab (Player Character Skin + Visor & Paint Cosmetics)
	_cos_scroll = ScrollContainer.new()
	_cos_scroll.visible = false
	_cos_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cos_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cos_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(_cos_scroll)

	_cos_content = VBoxContainer.new()
	_cos_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cos_content.add_theme_constant_override("separation", 14)
	_cos_scroll.add_child(_cos_content)

	_skin_header_label = Label.new()
	_skin_header_label.text = "PLAYER CHARACTER SKIN"
	_skin_header_label.add_theme_font_size_override("font_size", 16)
	_skin_header_label.add_theme_color_override("font_color", COL_CYAN)
	_cos_content.add_child(_skin_header_label)

	_skin_default_host = VBoxContainer.new()
	_skin_default_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skin_default_host.add_theme_constant_override("separation", 6)
	_cos_content.add_child(_skin_default_host)

	var starter_lbl := Label.new()
	starter_lbl.text = "STARTER SKINS (ALWAYS UNLOCKED)"
	starter_lbl.add_theme_font_size_override("font_size", 12)
	starter_lbl.add_theme_color_override("font_color", COL_GREEN)
	_skin_default_host.add_child(starter_lbl)

	_starter_skin_grid = GridContainer.new()
	_starter_skin_grid.columns = 4
	_starter_skin_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_starter_skin_grid.add_theme_constant_override("h_separation", 10)
	_starter_skin_grid.add_theme_constant_override("v_separation", 10)
	_skin_default_host.add_child(_starter_skin_grid)

	var pres_lbl := Label.new()
	pres_lbl.text = "US PRESIDENT SKINS"
	pres_lbl.add_theme_font_size_override("font_size", 12)
	pres_lbl.add_theme_color_override("font_color", COL_GOLD)
	_cos_content.add_child(pres_lbl)

	var pres_grid_scroll := ScrollContainer.new()
	pres_grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pres_grid_scroll.custom_minimum_size = Vector2(0.0, 320.0)
	pres_grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cos_content.add_child(pres_grid_scroll)

	_skin_grid = GridContainer.new()
	_skin_grid.columns = 3
	_skin_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skin_grid.add_theme_constant_override("h_separation", 10)
	_skin_grid.add_theme_constant_override("v_separation", 10)
	pres_grid_scroll.add_child(_skin_grid)

	var paint_header := Label.new()
	paint_header.text = "VISOR & CHASSIS COSMETICS"
	paint_header.add_theme_font_size_override("font_size", 16)
	paint_header.add_theme_color_override("font_color", COL_GOLD)
	_cos_content.add_child(paint_header)

	_cos_grid = GridContainer.new()
	_cos_grid.columns = 3
	_cos_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cos_grid.add_theme_constant_override("h_separation", 14)
	_cos_grid.add_theme_constant_override("v_separation", 14)
	_cos_content.add_child(_cos_grid)


func refresh() -> void:
	if _codex_grid == null or not visible:
		return
	var mgr := _get_manager()
	if mgr != null:
		mgr.sync_from_save(false)
	var stats: Dictionary = mgr.get_stats_snapshot() if mgr != null else CodexAchievementsScript.default_stats_dict()
	var ach_defs: Array[Dictionary] = CodexAchievementsScript.get_achievement_defs()
	var unlocked_ach := mgr.get_unlocked_achievement_count() if mgr != null else 0
	var equipped_cos := mgr.get_equipped_cosmetic_id() if mgr != null else CodexAchievementsScript.DEFAULT_COSMETIC_ID

	if _summary_label != null:
		_summary_label.text = "Achievements: %d / %d  |  Active Paint: %s" % [
			unlocked_ach,
			ach_defs.size(),
			str(CodexAchievementsScript.get_cosmetic(equipped_cos).get("name", "Default Cyan")),
		]

	match _active_subtab:
		"codex":
			if _codex_dirty:
				_rebuild_codex(stats)
				_codex_dirty = false
		"achievements":
			if _ach_dirty:
				_rebuild_achievements(mgr, stats, ach_defs)
				_ach_dirty = false
		"cosmetics":
			if _cos_dirty:
				_rebuild_player_skins()
				_rebuild_cosmetics(mgr, equipped_cos)
				_cos_dirty = false


func _make_card_style(border_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_CARD
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	return sb


func _rebuild_codex(stats: Dictionary) -> void:
	for c in _codex_grid.get_children():
		_codex_grid.remove_child(c)
		c.queue_free()

	for def in CodexAchievementsScript.get_stat_definitions():
		var key := str(def["key"])
		var label := str(def["label"])
		var fmt := str(def["format"])
		var max_val := int(def.get("max", 0))
		var category := str(def.get("category", "General"))
		var raw_val := float(stats.get(key, 0.0))

		var val_text := ""
		match fmt:
			"sec":
				val_text = "%.2f s" % raw_val
			"float1":
				val_text = "%.1f" % raw_val
			_:
				val_text = ("%d / %d" % [int(raw_val), max_val]) if max_val > 0 else str(int(raw_val))

		var accent := COL_CYAN
		if category == "Chaos":
			accent = Color("#E879F9")
		elif category == "Combat":
			accent = Color("#FB7185")
		elif category == "Mobility":
			accent = COL_GREEN

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(200.0, 96.0)
		card.add_theme_stylebox_override("panel", _make_card_style(Color(accent.r, accent.g, accent.b, 0.55)))
		_codex_grid.add_child(card)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		card.add_child(vbox)

		var cat_lbl := Label.new()
		cat_lbl.text = category.to_upper()
		cat_lbl.add_theme_font_size_override("font_size", 10)
		cat_lbl.add_theme_color_override("font_color", accent)
		vbox.add_child(cat_lbl)

		var val_lbl := Label.new()
		val_lbl.text = val_text
		val_lbl.add_theme_font_size_override("font_size", 24)
		val_lbl.add_theme_color_override("font_color", Color.WHITE)
		vbox.add_child(val_lbl)

		var name_lbl := Label.new()
		name_lbl.text = label
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override("font_color", COL_MUTED)
		vbox.add_child(name_lbl)

		if max_val > 0:
			var bar := ProgressBar.new()
			bar.max_value = float(max_val)
			bar.value = clampf(raw_val, 0.0, float(max_val))
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(0.0, 6.0)
			vbox.add_child(bar)


func _rebuild_achievements(mgr: CodexAchievementsScript, stats: Dictionary, ach_defs: Array[Dictionary]) -> void:
	for c in _ach_list.get_children():
		_ach_list.remove_child(c)
		c.queue_free()

	for ach in ach_defs:
		var aid := str(ach["id"])
		var unlocked := mgr != null and mgr.is_achievement_unlocked(aid)
		var stat_key := str(ach["stat"])
		var target := float(ach["target"])
		var cur := minf(float(stats.get(stat_key, 0.0)), target)
		var reward_id := str(ach.get("reward_cosmetic", ""))
		var badge_col := Color.from_string(str(ach.get("badge_color", "#22D3EE")), COL_CYAN)

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_card_style(COL_GOLD if unlocked else Color(0.28, 0.36, 0.48, 0.6)))
		_ach_list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var icon := Label.new()
		icon.text = "★" if unlocked else "○"
		icon.custom_minimum_size = Vector2(30.0, 0.0)
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon.add_theme_font_size_override("font_size", 22)
		icon.add_theme_color_override("font_color", COL_GOLD if unlocked else COL_MUTED)
		row.add_child(icon)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.add_theme_constant_override("separation", 3)
		row.add_child(info_col)

		var title_line := Label.new()
		var reward_tag := ""
		if not reward_id.is_empty():
			reward_tag = "  [Unlocks: %s]" % str(CodexAchievementsScript.get_cosmetic(reward_id).get("name", reward_id))
		title_line.text = "%s%s" % [str(ach["title"]), reward_tag]
		title_line.add_theme_font_size_override("font_size", 15)
		title_line.add_theme_color_override("font_color", Color.WHITE if unlocked else Color(0.80, 0.86, 0.94))
		info_col.add_child(title_line)

		var desc_lbl := Label.new()
		desc_lbl.text = str(ach["desc"])
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 12)
		desc_lbl.add_theme_color_override("font_color", COL_MUTED)
		info_col.add_child(desc_lbl)

		var bar := ProgressBar.new()
		bar.max_value = maxf(target, 1.0)
		bar.value = target if unlocked else cur
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 6.0)
		info_col.add_child(bar)

		var prog_col := VBoxContainer.new()
		prog_col.custom_minimum_size = Vector2(108.0, 0.0)
		prog_col.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(prog_col)

		var status_lbl := Label.new()
		status_lbl.text = "UNLOCKED" if unlocked else ("%.1f / %.1f" % [cur, target] if stat_key == "longest_vehicle_airtime_sec" else "%d / %d" % [int(cur), int(target)])
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		status_lbl.add_theme_font_size_override("font_size", 13)
		status_lbl.add_theme_color_override("font_color", COL_GREEN if unlocked else badge_col)
		prog_col.add_child(status_lbl)


func _get_save_manager() -> Node:
	return get_node_or_null("/root/SaveManager")


func _get_active_skin_id() -> String:
	var sm := _get_save_manager()
	if sm != null and sm.has_method("get_equipped_player_skin"):
		return str(sm.call("get_equipped_player_skin"))
	return "default_chassis"


func _is_president_skin_unlocked(pres_id: String) -> bool:
	if PlayerBodyVisualScript.is_starter_skin(pres_id):
		return true
	var sm := _get_save_manager()
	if sm != null:
		if sm.has_method("is_player_skin_unlocked"):
			return bool(sm.call("is_player_skin_unlocked", pres_id))
		if sm.has_method("is_sidekick_unlocked"):
			return bool(sm.call("is_sidekick_unlocked", pres_id))
	return false


func _equip_player_skin(skin_id: String, display_name: String) -> void:
	if not PlayerBodyVisualScript.is_starter_skin(skin_id) and not _is_president_skin_unlocked(skin_id):
		return
	var sm := _get_save_manager()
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
	_cos_dirty = true
	refresh()


func _rebuild_player_skins() -> void:
	if _skin_grid == null or _starter_skin_grid == null:
		return
	if _active_subtab != "cosmetics" or not visible:
		return
	for c in _starter_skin_grid.get_children():
		_starter_skin_grid.remove_child(c)
		c.queue_free()
	for c in _skin_grid.get_children():
		_skin_grid.remove_child(c)
		c.queue_free()

	var active_skin := _get_active_skin_id()
	var sm := _get_save_manager()
	var sandbox := sm != null and sm.has_method("is_sandbox_unlock_all_enabled") and bool(sm.call("is_sandbox_unlock_all_enabled"))
	var presidents: Array[Dictionary] = SidekickCatalogScript.get_presidents()
	var unlocked_count := 0
	for p in presidents:
		if _is_president_skin_unlocked(str(p.get("id", ""))):
			unlocked_count += 1
	if _skin_header_label != null:
		var sandbox_tag := "  [SANDBOX UNLOCK ACTIVE]" if sandbox else ""
		_skin_header_label.text = "PLAYER CHARACTER SKIN  (4 Starter + %d / %d Presidents)%s" % [unlocked_count, presidents.size(), sandbox_tag]

	# 4 Always-Unlocked Starter Skins row
	for s_spec in PlayerBodyVisualScript.get_starter_skins():
		var sid := str(s_spec.get("id", ""))
		var sname := str(s_spec.get("name", sid))
		var sdesc := str(s_spec.get("desc", ""))
		var primary_col: Color = s_spec.get("primary_color", Color(0.92, 0.94, 0.97)) as Color
		var accent_col: Color = s_spec.get("accent_color", COL_CYAN) as Color
		var visor_col: Color = s_spec.get("visor_color", COL_CYAN) as Color
		var is_eq := (sid == active_skin)
		var has_glb := PlayerBodyVisualScript.has_starter_glb(sid)

		var scard := PanelContainer.new()
		scard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scard.custom_minimum_size = Vector2(180.0, 148.0)
		scard.add_theme_stylebox_override("panel", _make_card_style(COL_GOLD if is_eq else accent_col))
		_starter_skin_grid.add_child(scard)

		var svbox := VBoxContainer.new()
		svbox.add_theme_constant_override("separation", 5)
		scard.add_child(svbox)

		var art_box := PanelContainer.new()
		art_box.custom_minimum_size = Vector2(0.0, 74.0)
		var asb := StyleBoxFlat.new()
		asb.bg_color = Color(primary_col.r * 0.25, primary_col.g * 0.25, primary_col.b * 0.25, 1.0)
		asb.border_color = visor_col
		asb.set_border_width_all(1)
		asb.set_corner_radius_all(4)
		art_box.add_theme_stylebox_override("panel", asb)
		svbox.add_child(art_box)

		var ptex: Texture2D = _get_cached_starter_portrait(sid)
		if ptex != null:
			var tr := TextureRect.new()
			tr.texture = ptex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.set_anchors_preset(Control.PRESET_FULL_RECT)
			art_box.add_child(tr)
		else:
			var sw := HBoxContainer.new()
			sw.set_anchors_preset(Control.PRESET_FULL_RECT)
			sw.add_theme_constant_override("separation", 2)
			art_box.add_child(sw)
			var c1 := ColorRect.new()
			c1.color = primary_col
			c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c1.size_flags_stretch_ratio = 2.0
			sw.add_child(c1)
			var c2 := ColorRect.new()
			c2.color = accent_col
			c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sw.add_child(c2)
			var c3 := ColorRect.new()
			c3.color = visor_col
			c3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c3.size_flags_stretch_ratio = 0.6
			sw.add_child(c3)

		var stitle := Label.new()
		stitle.text = sname
		stitle.clip_text = true
		stitle.add_theme_font_size_override("font_size", 13)
		stitle.add_theme_color_override("font_color", COL_GOLD if is_eq else Color.WHITE)
		svbox.add_child(stitle)

		var smeta := Label.new()
		smeta.text = "Starter • %s" % ("[3D]" if has_glb else "[Proc]")
		smeta.add_theme_font_size_override("font_size", 10)
		smeta.add_theme_color_override("font_color", COL_GREEN if is_eq else visor_col)
		svbox.add_child(smeta)

		var sdesc_lbl := Label.new()
		sdesc_lbl.text = sdesc
		sdesc_lbl.clip_text = true
		sdesc_lbl.add_theme_font_size_override("font_size", 10)
		sdesc_lbl.add_theme_color_override("font_color", COL_MUTED)
		svbox.add_child(sdesc_lbl)

		var sbtn := Button.new()
		sbtn.custom_minimum_size = Vector2(0.0, 26.0)
		sbtn.disabled = is_eq
		sbtn.text = "EQUIPPED ★" if is_eq else "EQUIP SKIN"
		var cap_sid := sid
		var cap_sname := sname
		sbtn.pressed.connect(func() -> void: _equip_player_skin(cap_sid, cap_sname))
		svbox.add_child(sbtn)

	# All 45 US President skin cards
	for spec in presidents:
		var pid := str(spec.get("id", ""))
		var num_lbl := str(spec.get("number_label", ""))
		var pname := str(spec.get("name", pid))
		var display_name := SidekickCatalogScript.get_display_label(spec)
		var era_str := str(spec.get("era", "Modern"))
		var accent: Color = spec.get("accent", COL_CYAN) as Color
		var unlocked := _is_president_skin_unlocked(pid)
		var is_eq := (pid == active_skin)
		var has_glb := SidekickCatalogScript.has_glb_model(pid)

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(210.0, 96.0)
		var bcol := COL_GOLD if is_eq else (Color(accent.r, accent.g, accent.b, 0.8) if unlocked else Color(0.24, 0.28, 0.36, 0.55))
		card.add_theme_stylebox_override("panel", _make_card_style(bcol))
		if not unlocked:
			card.tooltip_text = "Defend landmarks to unlock"
		_skin_grid.add_child(card)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		card.add_child(hbox)

		var art := PanelContainer.new()
		art.custom_minimum_size = Vector2(56.0, 72.0)
		var afsb := StyleBoxFlat.new()
		afsb.bg_color = Color(accent.r * 0.16, accent.g * 0.16, accent.b * 0.16, 1.0) if unlocked else Color(0.05, 0.06, 0.08, 1.0)
		afsb.border_color = accent if unlocked else Color(0.24, 0.28, 0.34, 0.6)
		afsb.set_border_width_all(1)
		afsb.set_corner_radius_all(4)
		art.add_theme_stylebox_override("panel", afsb)
		hbox.add_child(art)

		var tex: Texture2D = _get_cached_president_portrait(pid)
		if tex != null:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.set_anchors_preset(Control.PRESET_FULL_RECT)
			if not unlocked:
				tr.modulate = Color(0.18, 0.20, 0.24, 0.72)
			art.add_child(tr)
		else:
			var badge := Label.new()
			badge.text = num_lbl
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			badge.add_theme_font_size_override("font_size", 13)
			badge.add_theme_color_override("font_color", accent if unlocked else COL_MUTED)
			badge.set_anchors_preset(Control.PRESET_FULL_RECT)
			art.add_child(badge)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		hbox.add_child(info)

		var n_lbl := Label.new()
		n_lbl.text = "%s %s" % [num_lbl, pname]
		n_lbl.clip_text = true
		n_lbl.add_theme_font_size_override("font_size", 13)
		n_lbl.add_theme_color_override("font_color", COL_GOLD if is_eq else (Color.WHITE if unlocked else COL_MUTED))
		info.add_child(n_lbl)

		var meta := Label.new()
		meta.text = "%s • %s" % [era_str, "[3D]" if has_glb else "[Proc]"]
		meta.clip_text = true
		meta.add_theme_font_size_override("font_size", 10)
		meta.add_theme_color_override("font_color", accent if unlocked else Color(0.45, 0.48, 0.56))
		info.add_child(meta)

		var hint := Label.new()
		hint.text = "Equipped" if is_eq else ("Ready" if unlocked else "Defend landmarks to unlock")
		hint.clip_text = true
		hint.add_theme_font_size_override("font_size", 10)
		hint.add_theme_color_override("font_color", COL_GREEN if is_eq else (COL_MUTED if unlocked else Color("#F59E0B")))
		info.add_child(hint)

		var eq_btn := Button.new()
		eq_btn.custom_minimum_size = Vector2(0.0, 24.0)
		eq_btn.disabled = (not unlocked) or is_eq
		eq_btn.text = "Equipped" if is_eq else ("Equip Skin" if unlocked else "Locked")
		var cap_id := pid
		var cap_name := display_name
		eq_btn.pressed.connect(func() -> void: _equip_player_skin(cap_id, cap_name))
		info.add_child(eq_btn)


func _rebuild_cosmetics(mgr: CodexAchievementsScript, equipped_id: String) -> void:
	for c in _cos_grid.get_children():
		_cos_grid.remove_child(c)
		c.queue_free()

	for spec in CodexAchievementsScript.get_cosmetic_defs():
		var cid := str(spec["id"])
		var cname := str(spec["name"])
		var unlocked := mgr.is_cosmetic_unlocked(cid) if mgr != null else (cid == CodexAchievementsScript.DEFAULT_COSMETIC_ID)
		var is_equipped := (cid == equipped_id)
		var chassis_col: Color = spec["chassis_color"] as Color
		var secondary_col: Color = spec["secondary_color"] as Color
		var visor_col: Color = spec["visor_color"] as Color

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var border_col := COL_GOLD if is_equipped else (visor_col if unlocked else Color(0.28, 0.34, 0.42, 0.55))
		card.add_theme_stylebox_override("panel", _make_card_style(border_col))
		_cos_grid.add_child(card)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 8)
		card.add_child(vbox)

		# Live color swatch preview (Chassis + Secondary + Visor Glow strip)
		var swatch := HBoxContainer.new()
		swatch.custom_minimum_size = Vector2(0.0, 44.0)
		swatch.add_theme_constant_override("separation", 4)
		vbox.add_child(swatch)

		var chassis_rect := ColorRect.new()
		chassis_rect.color = chassis_col
		chassis_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chassis_rect.size_flags_stretch_ratio = 2.0
		swatch.add_child(chassis_rect)

		var sec_rect := ColorRect.new()
		sec_rect.color = secondary_col
		sec_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swatch.add_child(sec_rect)

		var visor_rect := ColorRect.new()
		visor_rect.color = visor_col
		visor_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swatch.add_child(visor_rect)

		var title := Label.new()
		title.text = cname
		title.add_theme_font_size_override("font_size", 16)
		title.add_theme_color_override("font_color", COL_GOLD if is_equipped else (Color.WHITE if unlocked else COL_MUTED))
		vbox.add_child(title)

		var desc := Label.new()
		desc.text = str(spec["desc"])
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", COL_MUTED)
		vbox.add_child(desc)

		var req_lbl := Label.new()
		req_lbl.text = "Equipped" if is_equipped else ("Ready to equip" if unlocked else str(spec["unlock_hint"]))
		req_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		req_lbl.add_theme_font_size_override("font_size", 11)
		req_lbl.add_theme_color_override("font_color", COL_GREEN if is_equipped else (visor_col if unlocked else Color("#F59E0B")))
		vbox.add_child(req_lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0.0, 32.0)
		btn.disabled = (not unlocked) or is_equipped
		if is_equipped:
			btn.text = "EQUIPPED ★"
		elif unlocked:
			btn.text = "EQUIP PAINT"
		else:
			btn.text = "LOCKED"
		var captured_id := cid
		btn.pressed.connect(func() -> void:
			var m := _get_manager()
			if m != null and m.equip_cosmetic(captured_id):
				cosmetic_selected.emit(captured_id)
				_cos_dirty = true
				refresh()
		)
		vbox.add_child(btn)
