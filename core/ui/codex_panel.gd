class_name CodexPanel
extends Control

## Reusable tabbed Codex / Achievements / Cosmetics UI panel.
## Mounted inside both WarRoomMap (top tabs) and PauseMenu.

signal cosmetic_selected(cosmetic_id: String)

const CodexAchievementsScript = preload("res://core/progression/codex_achievements.gd")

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
var _cos_grid: GridContainer = null
var _summary_label: Label = null
var _show_internal_tabs: bool = true
var _tab_bar: HBoxContainer = null


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	refresh()


func set_show_internal_tabs(show_tabs: bool) -> void:
	_show_internal_tabs = show_tabs
	if _tab_bar != null:
		_tab_bar.visible = show_tabs


func show_subtab(tab_id: String) -> void:
	var clean := tab_id.to_lower().strip_edges()
	if clean not in ["codex", "achievements", "cosmetics"]:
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
	refresh()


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

	# 3) Cosmetics Grid
	_cos_scroll = ScrollContainer.new()
	_cos_scroll.visible = false
	_cos_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cos_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_cos_scroll)

	_cos_grid = GridContainer.new()
	_cos_grid.columns = 3
	_cos_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cos_grid.add_theme_constant_override("h_separation", 14)
	_cos_grid.add_theme_constant_override("v_separation", 14)
	_cos_scroll.add_child(_cos_grid)


func refresh() -> void:
	if _codex_grid == null:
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

	_rebuild_codex(stats)
	_rebuild_achievements(mgr, stats, ach_defs)
	_rebuild_cosmetics(mgr, equipped_cos)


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
				refresh()
		)
		vbox.add_child(btn)
