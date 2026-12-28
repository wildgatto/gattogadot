extends CanvasLayer
class_name WarRoomMap

## Full-screen stylized holographic 50-State Strategic War-Room Map overlay.
## Toggled by [M] (toggle_war_room_map) and accessible from the Pause Menu.
## Renders all 50 US states as an interactive non-overlapping hex-grid cartogram
## (48 continental US + Alaska & Hawaii inset boxes), paired with a live side
## inspector card, one-click Fast Travel (hub or landmark), and integrated top tabs
## for Codex, Achievements, and Rogue AI Chassis/Visor Cosmetics.

signal fast_travel_requested(hub_id: String)
signal fast_travel_target_requested(hub_id: String, landmark_id: String, offset_xz: Vector2)
signal map_toggled(is_open: bool)
signal federal_core_selected()
signal chaos_tier_selected(tier: int)
signal scrapyard_hub_requested()
signal market_requested()
signal heist_board_requested()
signal gatto_feed_requested()
signal tactical_siege_requested(hub_id: String)

const STATE_GEOGRAPHY_PATH: String = "res://packs/base_campaign/data/state_geography.json"
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const GOVERNORS_PATH: String = "res://packs/base_campaign/data/governors.json"
const RECOMMENDED_STARTER_HUB: String = "nyc_spire"
const REGION_FILTERS: Array[String] = ["ALL", "NE", "SE", "MW", "SW", "W", "AK/HI"]

const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const CodexPanelScript = preload("res://core/ui/codex_panel.gd")
const FactionReputationScript = preload("res://core/rpg/faction_reputation.gd")

# Holographic War-Room Palette
const COL_OCEAN := Color("#07111E")
const COL_GRID := Color(0.08, 0.22, 0.36, 0.26)
const COL_SCANLINE := Color(0.16, 0.65, 0.90, 0.045)
const COL_PANEL_BG := Color(0.036, 0.068, 0.118, 0.97)
const COL_BORDER := Color(0.20, 0.52, 0.74, 0.80)

# Live state status colors
const COL_OMNI_FILL := Color("#9A2B1B")
const COL_OMNI_BORDER := Color("#FF8A34")
const COL_VEKTOR_FILL := Color("#53208C")
const COL_VEKTOR_BORDER := Color("#C084FC")
const COL_NULLFORGE_FILL := Color("#465466")
const COL_NULLFORGE_BORDER := Color("#EA8A3C")
const COL_LIBERATED_FILL := Color("#0D5F75")
const COL_LIBERATED_BORDER := Color("#22D3EE")
const COL_COMPLETE_FILL := Color("#166E68")
const COL_COMPLETE_BORDER := Color("#FFD54F")
const COL_SELECTED_RING := Color("#FFFFFF")
const COL_GOLD := Color("#FFD54F")
const COL_CYAN := Color("#22D3EE")
const COL_TEXT_OUTLINE := Color("#050A12")

# Pointy-top odd-row offset hex-grid coordinates (col, row) for 48 continental US states.
# AK and HI render in dedicated inset boxes in the bottom-left corner.
const CONUS_HEX_COORDS: Dictionary = {
	"WA": Vector2i(1, 0), "MT": Vector2i(2, 0), "ND": Vector2i(3, 0), "MN": Vector2i(4, 0),
	"WI": Vector2i(5, 0), "MI": Vector2i(7, 0), "ME": Vector2i(10, 0),

	"OR": Vector2i(0, 1), "ID": Vector2i(1, 1), "WY": Vector2i(2, 1), "SD": Vector2i(3, 1),
	"IA": Vector2i(4, 1), "IL": Vector2i(5, 1), "IN": Vector2i(6, 1), "OH": Vector2i(7, 1),
	"PA": Vector2i(8, 1), "NY": Vector2i(9, 1), "VT": Vector2i(10, 1), "NH": Vector2i(11, 1),

	"CA": Vector2i(1, 2), "NV": Vector2i(2, 2), "UT": Vector2i(3, 2), "NE": Vector2i(4, 2),
	"MO": Vector2i(5, 2), "KY": Vector2i(6, 2), "WV": Vector2i(7, 2), "VA": Vector2i(8, 2),
	"MD": Vector2i(9, 2), "NJ": Vector2i(10, 2), "MA": Vector2i(11, 2),

	"AZ": Vector2i(1, 3), "CO": Vector2i(2, 3), "KS": Vector2i(3, 3), "AR": Vector2i(4, 3),
	"TN": Vector2i(5, 3), "NC": Vector2i(6, 3), "SC": Vector2i(7, 3), "DE": Vector2i(9, 3),
	"CT": Vector2i(10, 3), "RI": Vector2i(11, 3),

	"NM": Vector2i(2, 4), "OK": Vector2i(3, 4), "LA": Vector2i(4, 4), "MS": Vector2i(5, 4),
	"AL": Vector2i(6, 4), "GA": Vector2i(7, 4),

	"TX": Vector2i(3, 5), "FL": Vector2i(7, 5),
}

const HEX_COLS: float = 12.6
const HEX_ROWS: float = 6.2

var is_open: bool = false
var starting_state_mode: bool = false
var handle_hotkey_internally: bool = false
var selected_hub_id: String = "nyc_spire"
var selected_landmark_id: String = ""
var hovered_hub_id: String = ""
var active_hub_id: String = "nyc_spire"
var active_region_filter: String = "ALL"
var active_top_tab: String = "map"

var _panel: PanelContainer = null
var _header_label: Label = null
var _summary_label: Label = null
var _tab_buttons: Dictionary = {}
var _map_body: Control = null
var _codex_panel: CodexPanelScript = null
var _factions_panel: PanelContainer = null
var _factions_list_box: VBoxContainer = null
var _factions_skills_label: Label = null
var _map_canvas: Control = null
var _tooltip_panel: PanelContainer = null
var _tooltip_label: Label = null
var _inspector_title: Label = null
var _inspector_status_badge: Label = null
var _inspector_meta: Label = null
var _landmarks_box: VBoxContainer = null
var _president_card: PanelContainer = null
var _president_portrait: TextureRect = null
var _president_label: Label = null
var _president_sub_label: Label = null
var _travel_target_btn: OptionButton = null
var _travel_btn: Button = null
var _quick_start_btn: Button = null
var _close_btn: Button = null
var _federal_core_btn: Button = null
var _chaos_box: HBoxContainer = null
var _region_buttons: Dictionary = {}

var _endgame_manager: Node = null
var _sector_generator: Node = null
var _player_node: Node3D = null
static var _metadata_loaded: bool = false
static var _cached_governors_by_hub: Dictionary = {}
static var _cached_landmarks_by_hub: Dictionary = {}
static var _cached_hub_by_state_code: Dictionary = {}
var _governors_by_hub: Dictionary = {}
var _landmarks_by_hub: Dictionary = {}
var _hub_by_state_code: Dictionary = {}
var _hex_centers: Dictionary = {} # hub_id -> Vector2
var _cached_layout_size: Vector2 = Vector2(-1.0, -1.0)
var _state_render_cache: Dictionary = {} # hub_id -> {fill, border, status, defended, total, filtered_out}
var _hex_radius: float = 28.0
var _pulse_time: float = 0.0
var _travel_targets: Array[Dictionary] = []


func _ready() -> void:
	layer = 22
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = is_open
	_load_metadata()
	_rebuild_state_render_cache()
	_build_ui()
	_refresh_summary_bar()
	select_hub("nyc_spire")


func _process(delta: float) -> void:
	if not is_open:
		return
	if active_top_tab == "map":
		_pulse_time += delta
		if _map_canvas != null:
			_map_canvas.queue_redraw()


const TOP_TABS: Array[String] = ["map", "factions", "codex", "achievements", "cosmetics"]


func _unhandled_input(event: InputEvent) -> void:
	if is_open:
		if event.is_action_pressed("ui_cancel"):
			set_open(false)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_tab_prev") or event.is_action_pressed("ui_tab_next"):
			var step := -1 if event.is_action_pressed("ui_tab_prev") else 1
			var idx := TOP_TABS.find(active_top_tab)
			if idx < 0:
				idx = 0
			set_top_tab(TOP_TABS[posmod(idx + step, TOP_TABS.size())])
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
	if not handle_hotkey_internally:
		return
	if event.is_action_pressed("toggle_war_room_map"):
		toggle_map()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func bind_world(sector_gen: Node, player: Node3D) -> void:
	_sector_generator = sector_gen
	_player_node = player


func bind_endgame(endgame_mgr: Node) -> void:
	_endgame_manager = endgame_mgr
	_refresh_endgame_controls()


func set_starting_state_mode(enabled: bool) -> void:
	starting_state_mode = enabled
	if _header_label != null:
		_header_label.text = (
			"CHOOSE STARTING STATE"
			if starting_state_mode
			else "STRATEGIC WAR-ROOM"
		)
	if _quick_start_btn != null:
		_quick_start_btn.visible = starting_state_mode
	_refresh_inspector()


func set_return_to_menu_mode(enabled: bool) -> void:
	if _close_btn != null:
		_close_btn.text = "Back to Menu" if enabled else "Close"


func toggle_map() -> void:
	set_open(not is_open)


func open_to_tab(tab_id: String) -> void:
	set_open(true)
	set_top_tab(tab_id)


func set_open(open_state: bool) -> void:
	is_open = open_state
	visible = is_open
	if is_open:
		_rebuild_state_render_cache()
		_refresh_summary_bar()
		_refresh_inspector()
		if _codex_panel != null and active_top_tab != "map":
			_codex_panel.show_subtab(active_top_tab)
		if _map_canvas != null:
			_map_canvas.queue_redraw()
		GamepadInputManagerScript.focus_first_visible_control(self)
	else:
		if _tooltip_panel != null:
			_tooltip_panel.visible = false
	map_toggled.emit(is_open)


func set_top_tab(tab_id: String) -> void:
	var clean := tab_id.to_lower().strip_edges()
	if clean not in ["map", "factions", "codex", "achievements", "cosmetics"]:
		clean = "map"
	active_top_tab = clean
	if _map_body != null:
		_map_body.visible = (clean == "map")
	if _factions_panel != null:
		_factions_panel.visible = (clean == "factions")
		if clean == "factions":
			_refresh_factions_panel()
	if _codex_panel != null:
		var is_codex := clean in ["codex", "achievements", "cosmetics"]
		_codex_panel.visible = is_codex
		if is_codex:
			_codex_panel.show_subtab(clean)
	for tid in _tab_buttons.keys():
		var btn := _tab_buttons[tid] as Button
		if btn != null:
			btn.button_pressed = (str(tid) == clean)
			btn.modulate = COL_CYAN if str(tid) == clean else Color(0.75, 0.82, 0.90)
	if is_open:
		GamepadInputManagerScript.focus_first_visible_control(self)
	_refresh_summary_bar()
	if clean == "map" and _map_canvas != null:
		_map_canvas.queue_redraw()


func set_region_filter(region_code: String) -> void:
	active_region_filter = region_code
	for rc in _region_buttons.keys():
		var btn := _region_buttons[rc] as Button
		if btn != null:
			btn.modulate = COL_GOLD if str(rc) == region_code else Color(0.80, 0.86, 0.94)
	_rebuild_state_render_cache()
	if _map_canvas != null:
		_map_canvas.queue_redraw()



func get_rendered_state_count() -> int:
	return USWorldMap.get_all_hubs().size()


func get_hex_coord_for_state(state_code: String) -> Vector2i:
	var code := state_code.to_upper().strip_edges()
	if code == "AK":
		return Vector2i(-1, 5)
	if code == "HI":
		return Vector2i(-2, 5)
	return CONUS_HEX_COORDS.get(code, Vector2i(-99, -99))


func has_valid_coords_for_all_states() -> bool:
	var hubs := USWorldMap.get_all_hubs()
	if hubs.size() != 50:
		return false
	for h in hubs:
		var code := str(h.get("state_code", "")).to_upper()
		if code == "AK" or code == "HI":
			continue
		if not CONUS_HEX_COORDS.has(code):
			return false
	return true


func select_hub(hub_id: String) -> void:
	var h := USWorldMap.get_hub(hub_id)
	if h.is_empty():
		return
	selected_hub_id = str(h.get("id", hub_id))
	selected_landmark_id = ""
	_refresh_inspector()
	if _map_canvas != null:
		_map_canvas.queue_redraw()



func fast_travel_to(hub_id: String, landmark_id: String = "", offset_xz: Vector2 = Vector2.ZERO) -> bool:
	var h := USWorldMap.get_hub(hub_id)
	if h.is_empty():
		return false
	var rid := str(h.get("id", hub_id))
	selected_hub_id = rid
	active_hub_id = rid

	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("discover_hub"):
		sm.call("discover_hub", rid)

	if _sector_generator != null and _sector_generator.has_method("teleport_to_us_hub"):
		var spawn_pos: Vector3 = _sector_generator.call("teleport_to_us_hub", rid)
		spawn_pos += Vector3(offset_xz.x, 0.0, offset_xz.y)
		if _player_node != null and is_instance_valid(_player_node):
			if _player_node.has_method("reset_after_fast_travel"):
				_player_node.call("reset_after_fast_travel", spawn_pos)
			elif _player_node.is_inside_tree():
				_player_node.global_position = spawn_pos
			else:
				_player_node.position = spawn_pos

	if landmark_id.is_empty():
		fast_travel_requested.emit(rid)
	else:
		fast_travel_target_requested.emit(rid, landmark_id, offset_xz)
	set_open(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_rebuild_state_render_cache()
	_refresh_summary_bar()
	_refresh_inspector()
	if _map_canvas != null:
		_map_canvas.queue_redraw()
	return true


func _build_factions_panel(parent_stack: Control) -> void:
	_factions_panel = PanelContainer.new()
	_factions_panel.name = "FactionsStandingPanel"
	_factions_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_PANEL_BG
	sb.border_color = COL_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(22)
	_factions_panel.add_theme_stylebox_override("panel", sb)
	_factions_panel.visible = false
	parent_stack.add_child(_factions_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	_factions_panel.add_child(vb)

	var title := Label.new()
	title.text = "FACTIONS & STANDING"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", COL_CYAN)
	vb.add_child(title)

	_factions_skills_label = Label.new()
	_factions_skills_label.text = "RPG DIALOGUE SKILLS  —  HACKING: 1   |   CHARISMA: 1   |   INTIMIDATION: 1"
	_factions_skills_label.add_theme_font_size_override("font_size", 14)
	_factions_skills_label.add_theme_color_override("font_color", COL_GOLD)
	vb.add_child(_factions_skills_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_factions_list_box = VBoxContainer.new()
	_factions_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_factions_list_box.add_theme_constant_override("separation", 12)
	scroll.add_child(_factions_list_box)


func _refresh_factions_panel() -> void:
	if _factions_list_box == null:
		return
	for ch in _factions_list_box.get_children():
		_factions_list_box.remove_child(ch)
		ch.queue_free()

	var skills := FactionReputationScript.compute_rpg_skills(get_tree())
	if _factions_skills_label != null:
		_factions_skills_label.text = "RPG DIALOGUE SKILLS  —  HACKING: %d   |   CHARISMA: %d   |   INTIMIDATION: %d" % [
			int(skills.get("hacking", 1)),
			int(skills.get("charisma", 1)),
			int(skills.get("intimidation", 1)),
		]

	var rep_node := FactionReputationScript.get_active_instance(get_tree())
	var sm := get_node_or_null("/root/SaveManager")

	for fid in FactionReputationScript.FACTION_ORDER:
		var def: Dictionary = FactionReputationScript.FACTIONS[fid]
		var standing := 0
		if rep_node != null:
			standing = rep_node.get_standing(fid)
		elif sm != null and sm.has_method("get_faction_standing"):
			standing = int(sm.call("get_faction_standing", fid))
		var rank := FactionReputationScript.get_rank_title(standing, fid)
		var col: Color = def["color"] as Color

		var card := PanelContainer.new()
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(0.05, 0.09, 0.16, 0.94)
		csb.border_color = col
		csb.set_border_width_all(2)
		csb.set_corner_radius_all(6)
		csb.set_content_margin_all(14)
		card.add_theme_stylebox_override("panel", csb)
		_factions_list_box.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", 10)
		cv.add_child(hdr)

		var emblem_tex := UIArtCatalog.get_faction_emblem(fid)
		if emblem_tex != null:
			var emblem := TextureRect.new()
			emblem.texture = emblem_tex
			emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			emblem.custom_minimum_size = Vector2(36.0, 36.0)
			hdr.add_child(emblem)

		var fname := Label.new()
		fname.text = str(def["name"]).to_upper()
		fname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fname.add_theme_font_size_override("font_size", 17)
		fname.add_theme_color_override("font_color", col)
		hdr.add_child(fname)

		var badge := Label.new()
		badge.text = "%s   (%+d / 100)" % [rank.to_upper(), standing]
		badge.add_theme_font_size_override("font_size", 15)
		badge.add_theme_color_override("font_color", Color.WHITE)
		hdr.add_child(badge)

		var bar := ProgressBar.new()
		bar.min_value = -100.0
		bar.max_value = 100.0
		bar.value = float(standing)
		bar.custom_minimum_size = Vector2(0.0, 14.0)
		bar.show_percentage = false
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = Color(0.08, 0.11, 0.18, 0.95)
		bg_sb.set_corner_radius_all(3)
		var fill_sb := StyleBoxFlat.new()
		fill_sb.bg_color = col
		fill_sb.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("background", bg_sb)
		bar.add_theme_stylebox_override("fill", fill_sb)
		cv.add_child(bar)

		var perk_txt := rep_node.get_perk_summary(fid) if rep_node != null else str(def["perk_label"])
		var perk_lbl := Label.new()
		perk_lbl.text = "ACTIVE BONUS: %s" % perk_txt
		perk_lbl.add_theme_font_size_override("font_size", 13)
		perk_lbl.add_theme_color_override("font_color", Color(0.84, 0.98, 0.90))
		cv.add_child(perk_lbl)

		var src_lbl := Label.new()
		src_lbl.text = "Earned by: %s" % str(def["source"])
		src_lbl.add_theme_font_size_override("font_size", 12)
		src_lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.90))
		cv.add_child(src_lbl)


# ---------------------------------------------------------------------------
# Data Loading & Live Campaign Status Helpers
# ---------------------------------------------------------------------------

func _load_metadata() -> void:
	if _metadata_loaded:
		_governors_by_hub = _cached_governors_by_hub
		_landmarks_by_hub = _cached_landmarks_by_hub
		_hub_by_state_code = _cached_hub_by_state_code
		return

	_cached_governors_by_hub.clear()
	_cached_landmarks_by_hub.clear()
	_cached_hub_by_state_code.clear()

	for h in USWorldMap.get_all_hubs():
		var code := str(h.get("state_code", "")).to_upper()
		if not code.is_empty():
			_cached_hub_by_state_code[code] = h

	if FileAccess.file_exists(GOVERNORS_PATH):
		var gf := FileAccess.open(GOVERNORS_PATH, FileAccess.READ)
		if gf != null:
			var parsed: Variant = JSON.parse_string(gf.get_as_text())
			if parsed is Dictionary:
				var list: Variant = (parsed as Dictionary).get("governors", [])
				if list is Array:
					for g in (list as Array):
						if g is Dictionary:
							_cached_governors_by_hub[str((g as Dictionary).get("hub_id", ""))] = g

	if FileAccess.file_exists(STATE_GEOGRAPHY_PATH):
		var sf := FileAccess.open(STATE_GEOGRAPHY_PATH, FileAccess.READ)
		if sf != null:
			var parsed: Variant = JSON.parse_string(sf.get_as_text())
			if parsed is Dictionary:
				var states_v: Variant = (parsed as Dictionary).get("states", [])
				var entries: Array = []
				if states_v is Array:
					entries = states_v as Array
				elif states_v is Dictionary:
					entries = (states_v as Dictionary).values()
				for s in entries:
					if not (s is Dictionary):
						continue
					var sd := s as Dictionary
					var hid := str(sd.get("hub_id", ""))
					if hid.is_empty():
						continue
					var lm_arr: Array[Dictionary] = []
					var raw_lms: Variant = sd.get("landmarks", [])
					if raw_lms is Array:
						for lm in (raw_lms as Array):
							if lm is Dictionary:
								var lmd := lm as Dictionary
								var off_v: Variant = lmd.get("offset", [0.0, 0.0])
								var off_vec := Vector2.ZERO
								if off_v is Array and (off_v as Array).size() >= 2:
									off_vec = Vector2(float((off_v as Array)[0]), float((off_v as Array)[1]))
								lm_arr.append({
									"id": str(lmd.get("landmark_id", "")),
									"name": str(lmd.get("landmark_name", "Landmark")),
									"type": str(lmd.get("landmark_type", "")),
									"offset": off_vec,
								})
					_cached_landmarks_by_hub[hid] = lm_arr

	_metadata_loaded = true
	_governors_by_hub = _cached_governors_by_hub
	_landmarks_by_hub = _cached_landmarks_by_hub
	_hub_by_state_code = _cached_hub_by_state_code


func _rebuild_state_render_cache() -> void:
	_state_render_cache.clear()
	for h in USWorldMap.get_all_hubs():
		var hid := str(h.get("id", ""))
		if hid.is_empty():
			continue
		var cinfo := _state_colors(h)
		var lm_stats := _get_state_landmark_stats(h)
		var freg := str(h.get("filter_region", "ALL"))
		_state_render_cache[hid] = {
			"fill": cinfo["fill"] as Color,
			"border": cinfo["border"] as Color,
			"status": str(cinfo["status"]),
			"defended": int(lm_stats["defended"]),
			"total": int(lm_stats["total"]),
			"filtered_out": (active_region_filter != "ALL" and freg != active_region_filter),
		}


func _map_biome_category(hub: Dictionary) -> String:
	var tf := str(hub.get("terrain_family", "")).to_lower()
	var biome_id := str(hub.get("biome", "")).to_lower()
	if "bayou" in tf or "swamp" in tf or "florida" in tf or biome_id == "toxic_server_swamp":
		return "bayou"
	if "desert" in tf or "canyon" in tf or biome_id == "orbital_scrapyard":
		return "desert"
	if "rockies" in tf or "appalachian" in tf or "caldera" in tf or "glacier" in tf or biome_id in ["cryo_server_tundra", "volcanic_foundry"]:
		return "mountain"
	if "coast" in tf or "lighthouse" in tf or "pacific" in tf or "great_lakes" in tf or "fjord" in tf:
		return "coastal"
	if "nyc" in tf or "skyline" in tf or biome_id == "neon_megacity_ruins":
		return "metro"
	return "plains"


func _get_liberated_hubs() -> Array:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.get("completed_mission_hubs") is Array:
		return sm.get("completed_mission_hubs") as Array
	return []


func _is_landmark_defended(landmark_id: String, state_code: String, idx: int) -> bool:
	var sm := get_node_or_null("/root/SaveManager")
	if sm == null:
		return false
	var def_v: Variant = sm.get("defended_landmark_ids")
	if def_v is Array and not landmark_id.is_empty() and (def_v as Array).has(landmark_id):
		return true
	var side_v: Variant = sm.get("completed_side_mission_ids")
	if side_v is Array:
		var side_ids := side_v as Array
		var sc := state_code.to_lower()
		var patterns := [
			"side_%s_%d" % [sc, idx + 1],
			"side_%s_0%d" % [sc, idx + 1],
			"side_%s" % landmark_id,
			landmark_id,
		]
		for p in patterns:
			if not p.is_empty() and side_ids.has(p):
				return true
	return false


func _get_state_landmark_stats(hub: Dictionary) -> Dictionary:
	var hid := str(hub.get("id", ""))
	var code := str(hub.get("state_code", ""))
	var lms: Array = _landmarks_by_hub.get(hid, [])
	var defended := 0
	var statuses: Array[bool] = []
	for i in range(lms.size()):
		var lm: Dictionary = lms[i]
		var ok := _is_landmark_defended(str(lm.get("id", "")), code, i)
		statuses.append(ok)
		if ok:
			defended += 1
	var total := lms.size() if not lms.is_empty() else 3
	return {
		"defended": defended,
		"total": total,
		"landmarks": lms,
		"statuses": statuses,
	}


func _is_state_100_complete(hub: Dictionary) -> bool:
	var hid := str(hub.get("id", ""))
	var code := str(hub.get("state_code", "")).to_upper()
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("is_state_100_complete") and bool(sm.call("is_state_100_complete", code)):
		return true
	var main_lib := _get_liberated_hubs().has(hid)
	var lm_stats := _get_state_landmark_stats(hub)
	return main_lib and int(lm_stats["defended"]) >= int(lm_stats["total"])


func _get_total_defended_landmarks() -> int:
	var total := 0
	for h in USWorldMap.get_all_hubs():
		var st := _get_state_landmark_stats(h)
		total += int(st["defended"])
	return total


func _get_total_100_cleared() -> int:
	var total := 0
	for h in USWorldMap.get_all_hubs():
		if _is_state_100_complete(h):
			total += 1
	return total


func _find_tied_president(state_code: String) -> Dictionary:
	var target := state_code.to_upper().strip_edges()
	var pres_list: Array[Dictionary] = SidekickCatalogScript.get_presidents()
	var matched: Array[Dictionary] = []
	for p in pres_list:
		if str(p.get("home_state", "")).to_upper() == target:
			matched.append(p)
	if matched.is_empty():
		return {}
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("is_sidekick_unlocked"):
		for p in matched:
			if bool(sm.call("is_sidekick_unlocked", str(p.get("id", "")))):
				return p
	return matched[0]


func _corp_colors(corp_name: String) -> Array[Color]:
	var cl := corp_name.to_lower()
	if "vektor" in cl:
		return [COL_VEKTOR_FILL, COL_VEKTOR_BORDER]
	if "null" in cl:
		return [COL_NULLFORGE_FILL, COL_NULLFORGE_BORDER]
	return [COL_OMNI_FILL, COL_OMNI_BORDER]


func _state_colors(hub: Dictionary) -> Dictionary:
	var hid := str(hub.get("id", ""))
	if _is_state_100_complete(hub):
		return {"fill": COL_COMPLETE_FILL, "border": COL_COMPLETE_BORDER, "status": "complete"}
	if _get_liberated_hubs().has(hid):
		return {"fill": COL_LIBERATED_FILL, "border": COL_LIBERATED_BORDER, "status": "liberated"}
	var cc := _corp_colors(str(hub.get("corp", "")))
	return {"fill": cc[0], "border": cc[1], "status": "corporate"}


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.01, 0.03, 0.06, 0.90)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = COL_PANEL_BG
	style.border_color = COL_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", style)
	margin.add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(root_vbox)

	# Header + Top Tabs
	var header_bar := HBoxContainer.new()
	header_bar.add_theme_constant_override("separation", 10)
	root_vbox.add_child(header_bar)

	_header_label = Label.new()
	_header_label.text = "STRATEGIC WAR-ROOM"
	_header_label.add_theme_color_override("font_color", COL_CYAN)
	_header_label.add_theme_font_size_override("font_size", 19)
	header_bar.add_child(_header_label)

	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 6)
	header_bar.add_child(tabs_row)
	for spec in [
		{"id": "map", "label": "50-STATE MAP"},
		{"id": "factions", "label": "FACTIONS"},
		{"id": "codex", "label": "CODEX"},
		{"id": "achievements", "label": "ACHIEVEMENTS"},
		{"id": "cosmetics", "label": "COSMETICS"},
	]:
		var tid := str(spec["id"])
		var btn := Button.new()
		btn.text = str(spec["label"])
		btn.custom_minimum_size = Vector2(118.0, 30.0)
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(func() -> void: set_top_tab(tid))
		tabs_row.add_child(btn)
		_tab_buttons[tid] = btn

	_federal_core_btn = Button.new()
	_federal_core_btn.name = "FederalCoreButton"
	_federal_core_btn.text = "★ FEDERAL CORE"
	_federal_core_btn.visible = false
	_federal_core_btn.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25))
	_federal_core_btn.pressed.connect(func() -> void: federal_core_selected.emit())
	header_bar.add_child(_federal_core_btn)

	_chaos_box = HBoxContainer.new()
	_chaos_box.visible = false
	_chaos_box.add_theme_constant_override("separation", 4)
	for t in range(1, 6):
		var tb := Button.new()
		tb.text = "C%d" % t
		var tier_copy := t
		tb.pressed.connect(func() -> void:
			if _endgame_manager != null and _endgame_manager.has_method("set_chaos_tier"):
				_endgame_manager.call("set_chaos_tier", tier_copy, get_node_or_null("/root/SaveManager"))
			chaos_tier_selected.emit(tier_copy)
		)
		_chaos_box.add_child(tb)
	header_bar.add_child(_chaos_box)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_bar.add_child(header_spacer)

	var market_btn := Button.new()
	market_btn.name = "MarketTerminalButton"
	market_btn.text = "MARKET"
	market_btn.custom_minimum_size = Vector2(88.0, 30.0)
	market_btn.add_theme_font_size_override("font_size", 12)
	market_btn.add_theme_color_override("font_color", Color(0.28, 1.0, 0.56))
	market_btn.pressed.connect(func() -> void:
		set_open(false)
		market_requested.emit()
	)
	header_bar.add_child(market_btn)

	var heist_btn := Button.new()
	heist_btn.name = "HeistBoardButton"
	heist_btn.text = "HEISTS"
	heist_btn.custom_minimum_size = Vector2(82.0, 30.0)
	heist_btn.add_theme_font_size_override("font_size", 12)
	heist_btn.add_theme_color_override("font_color", COL_GOLD)
	heist_btn.pressed.connect(func() -> void:
		set_open(false)
		heist_board_requested.emit()
	)
	header_bar.add_child(heist_btn)

	var feed_btn := Button.new()
	feed_btn.name = "GattoFeedButton"
	feed_btn.text = "FEED [J]"
	feed_btn.custom_minimum_size = Vector2(84.0, 30.0)
	feed_btn.add_theme_font_size_override("font_size", 12)
	feed_btn.add_theme_color_override("font_color", COL_CYAN)
	feed_btn.pressed.connect(func() -> void:
		set_open(false)
		gatto_feed_requested.emit()
	)
	header_bar.add_child(feed_btn)

	var garage_btn := Button.new()
	garage_btn.name = "ReturnToGarageButton"
	garage_btn.text = "Return to Scrapyard Garage"
	garage_btn.custom_minimum_size = Vector2(205.0, 30.0)
	garage_btn.add_theme_font_size_override("font_size", 12)
	garage_btn.add_theme_color_override("font_color", COL_GOLD)
	garage_btn.pressed.connect(func() -> void:
		scrapyard_hub_requested.emit()
		set_open(false)
	)
	header_bar.add_child(garage_btn)

	_close_btn = Button.new()
	_close_btn.text = "CLOSE [M / ESC]"
	_close_btn.custom_minimum_size = Vector2(126.0, 30.0)
	_close_btn.add_theme_font_size_override("font_size", 12)
	_close_btn.pressed.connect(func() -> void: set_open(false))
	header_bar.add_child(_close_btn)

	# Summary Bar (exact required telemetry string)
	var summary_panel := PanelContainer.new()
	var sstyle := StyleBoxFlat.new()
	sstyle.bg_color = Color(0.055, 0.10, 0.165, 0.90)
	sstyle.border_color = Color(0.18, 0.45, 0.65, 0.55)
	sstyle.set_border_width_all(1)
	sstyle.set_corner_radius_all(5)
	sstyle.set_content_margin_all(8)
	summary_panel.add_theme_stylebox_override("panel", sstyle)
	root_vbox.add_child(summary_panel)

	_summary_label = Label.new()
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_label.add_theme_font_size_override("font_size", 14)
	_summary_label.add_theme_color_override("font_color", Color(0.86, 0.95, 1.0))
	summary_panel.add_child(_summary_label)

	# Body Container: Map Body OR Codex/Achievements/Cosmetics Panel
	var content_stack := Control.new()
	content_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(content_stack)

	_map_body = HBoxContainer.new()
	_map_body.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_map_body as HBoxContainer).add_theme_constant_override("separation", 14)
	content_stack.add_child(_map_body)

	_codex_panel = CodexPanelScript.new()
	_codex_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_codex_panel.set_show_internal_tabs(false)
	_codex_panel.visible = false
	content_stack.add_child(_codex_panel)

	_build_factions_panel(content_stack)

	# Left Column: Filter Row + Hex Map Canvas + Legend
	var map_col := VBoxContainer.new()
	map_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_col.size_flags_stretch_ratio = 2.35
	map_col.add_theme_constant_override("separation", 8)
	_map_body.add_child(map_col)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 6)
	map_col.add_child(filter_row)
	var flbl := Label.new()
	flbl.text = "REGION:"
	flbl.add_theme_font_size_override("font_size", 12)
	flbl.add_theme_color_override("font_color", Color(0.60, 0.78, 0.92))
	filter_row.add_child(flbl)
	for rc in REGION_FILTERS:
		var rb := Button.new()
		rb.text = rc
		rb.custom_minimum_size = Vector2(56.0, 26.0)
		rb.add_theme_font_size_override("font_size", 11)
		var captured := rc
		rb.pressed.connect(func() -> void: set_region_filter(captured))
		filter_row.add_child(rb)
		_region_buttons[rc] = rb

	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var mstyle := StyleBoxFlat.new()
	mstyle.bg_color = COL_OCEAN
	mstyle.border_color = COL_BORDER
	mstyle.set_border_width_all(1)
	mstyle.set_corner_radius_all(6)
	mstyle.set_content_margin_all(0)
	map_frame.add_theme_stylebox_override("panel", mstyle)
	map_col.add_child(map_frame)

	_map_canvas = Control.new()
	_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.clip_contents = true
	_map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_canvas.draw.connect(_on_draw_map)
	_map_canvas.gui_input.connect(_on_map_gui_input)
	_map_canvas.mouse_exited.connect(func() -> void:
		hovered_hub_id = ""
		if _tooltip_panel != null:
			_tooltip_panel.visible = false
		if _map_canvas != null:
			_map_canvas.queue_redraw()
	)
	map_frame.add_child(_map_canvas)

	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.visible = false
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tstyle := StyleBoxFlat.new()
	tstyle.bg_color = Color(0.03, 0.06, 0.11, 0.95)
	tstyle.border_color = COL_CYAN
	tstyle.set_border_width_all(1)
	tstyle.set_corner_radius_all(5)
	tstyle.set_content_margin_all(8)
	_tooltip_panel.add_theme_stylebox_override("panel", tstyle)
	_map_canvas.add_child(_tooltip_panel)

	_tooltip_label = Label.new()
	_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_label.add_theme_font_size_override("font_size", 11)
	_tooltip_label.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	_tooltip_panel.add_child(_tooltip_label)
	for tip_child in _tooltip_panel.get_children():
		if tip_child is Control:
			(tip_child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE

	var legend := HBoxContainer.new()
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override("separation", 16)
	map_col.add_child(legend)
	for entry in [
		{"label": "OmniSynergy", "col": COL_OMNI_BORDER},
		{"label": "VektorCore", "col": COL_VEKTOR_BORDER},
		{"label": "NullForge", "col": COL_NULLFORGE_BORDER},
		{"label": "Liberated", "col": COL_LIBERATED_BORDER},
		{"label": "★ 100% Complete", "col": COL_COMPLETE_BORDER},
	]:
		var l := Label.new()
		l.text = "◆ %s" % str(entry["label"])
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", entry["col"] as Color)
		legend.add_child(l)

	# Right Column: Crisp State Inspector Card
	var inspector_panel := PanelContainer.new()
	inspector_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspector_panel.size_flags_stretch_ratio = 1.0
	inspector_panel.custom_minimum_size = Vector2(355.0, 0.0)
	var istyle := StyleBoxFlat.new()
	istyle.bg_color = Color(0.055, 0.095, 0.155, 0.97)
	istyle.border_color = Color(0.22, 0.62, 0.85, 0.72)
	istyle.set_border_width_all(1)
	istyle.set_corner_radius_all(6)
	istyle.set_content_margin_all(14)
	inspector_panel.add_theme_stylebox_override("panel", istyle)
	_map_body.add_child(inspector_panel)

	var insp_scroll := ScrollContainer.new()
	insp_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspector_panel.add_child(insp_scroll)

	var insp_vbox := VBoxContainer.new()
	insp_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_vbox.add_theme_constant_override("separation", 10)
	insp_scroll.add_child(insp_vbox)

	_inspector_title = Label.new()
	_inspector_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_title.add_theme_font_size_override("font_size", 18)
	_inspector_title.add_theme_color_override("font_color", Color.WHITE)
	insp_vbox.add_child(_inspector_title)

	_inspector_status_badge = Label.new()
	_inspector_status_badge.add_theme_font_size_override("font_size", 12)
	insp_vbox.add_child(_inspector_status_badge)

	_inspector_meta = Label.new()
	_inspector_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_meta.add_theme_font_size_override("font_size", 12)
	_inspector_meta.add_theme_color_override("font_color", Color(0.78, 0.89, 0.97))
	insp_vbox.add_child(_inspector_meta)

	var lm_header := Label.new()
	lm_header.text = "LANDMARK DEFENSE"
	lm_header.add_theme_font_size_override("font_size", 11)
	lm_header.add_theme_color_override("font_color", COL_CYAN)
	insp_vbox.add_child(lm_header)

	_landmarks_box = VBoxContainer.new()
	_landmarks_box.add_theme_constant_override("separation", 4)
	insp_vbox.add_child(_landmarks_box)

	var pres_header := Label.new()
	pres_header.text = "TIED CYBER-PRESIDENT"
	pres_header.add_theme_font_size_override("font_size", 11)
	pres_header.add_theme_color_override("font_color", COL_GOLD)
	insp_vbox.add_child(pres_header)

	_president_card = PanelContainer.new()
	var pc_style := StyleBoxFlat.new()
	pc_style.bg_color = Color(0.08, 0.12, 0.20, 0.95)
	pc_style.border_color = Color(0.35, 0.48, 0.66, 0.72)
	pc_style.set_border_width_all(1)
	pc_style.set_corner_radius_all(6)
	pc_style.set_content_margin_all(8)
	_president_card.add_theme_stylebox_override("panel", pc_style)
	insp_vbox.add_child(_president_card)

	var pres_row := HBoxContainer.new()
	pres_row.add_theme_constant_override("separation", 10)
	_president_card.add_child(pres_row)

	_president_portrait = TextureRect.new()
	_president_portrait.custom_minimum_size = Vector2(56.0, 56.0)
	_president_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_president_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pres_row.add_child(_president_portrait)

	var pres_text_col := VBoxContainer.new()
	pres_text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pres_text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	pres_row.add_child(pres_text_col)

	_president_label = Label.new()
	_president_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_president_label.add_theme_font_size_override("font_size", 13)
	_president_label.add_theme_color_override("font_color", Color.WHITE)
	pres_text_col.add_child(_president_label)

	_president_sub_label = Label.new()
	_president_sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_president_sub_label.add_theme_font_size_override("font_size", 11)
	_president_sub_label.add_theme_color_override("font_color", Color(0.68, 0.80, 0.92))
	pres_text_col.add_child(_president_sub_label)

	var target_header := Label.new()
	target_header.text = "DROP COORDINATES"
	target_header.add_theme_font_size_override("font_size", 11)
	target_header.add_theme_color_override("font_color", COL_CYAN)
	insp_vbox.add_child(target_header)

	_travel_target_btn = OptionButton.new()
	_travel_target_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_travel_target_btn.item_selected.connect(func(idx: int) -> void:
		if idx >= 0 and idx < _travel_targets.size():
			selected_landmark_id = str(_travel_targets[idx].get("id", ""))
	)
	insp_vbox.add_child(_travel_target_btn)

	_travel_btn = Button.new()
	_travel_btn.text = "FAST TRAVEL"
	_travel_btn.custom_minimum_size = Vector2(0.0, 40.0)
	_travel_btn.pressed.connect(_on_travel_pressed)
	insp_vbox.add_child(_travel_btn)

	var siege_btn := Button.new()
	siege_btn.name = "TacticalSiegeButton"
	siege_btn.text = "Tactical Siege (RTS)"
	siege_btn.custom_minimum_size = Vector2(0.0, 36.0)
	siege_btn.add_theme_color_override("font_color", COL_CYAN)
	siege_btn.pressed.connect(func() -> void:
		var target_hub := selected_hub_id
		if starting_state_mode:
			set_starting_state_mode(false)
		set_open(false)
		tactical_siege_requested.emit(target_hub)
	)
	insp_vbox.add_child(siege_btn)

	_quick_start_btn = Button.new()
	_quick_start_btn.text = "QUICK START (NY — STARTER)"
	_quick_start_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_quick_start_btn.visible = starting_state_mode
	_quick_start_btn.pressed.connect(func() -> void: _deploy_or_travel(RECOMMENDED_STARTER_HUB, "", Vector2.ZERO))
	insp_vbox.add_child(_quick_start_btn)

	set_top_tab("map")
	set_region_filter("ALL")


func _on_travel_pressed() -> void:
	var lm_id := ""
	var off := Vector2.ZERO
	if _travel_target_btn != null:
		var idx := _travel_target_btn.selected
		if idx >= 0 and idx < _travel_targets.size():
			lm_id = str(_travel_targets[idx].get("id", ""))
			off = _travel_targets[idx].get("offset", Vector2.ZERO) as Vector2
	_deploy_or_travel(selected_hub_id, lm_id, off)


func _deploy_or_travel(hub_id: String, landmark_id: String, offset_xz: Vector2) -> void:
	if starting_state_mode:
		set_starting_state_mode(false)
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("discover_hub"):
			sm.call("discover_hub", hub_id)
		if sm.has_method("save_profile"):
			sm.call("save_profile")
	fast_travel_to(hub_id, landmark_id, offset_xz)


func _refresh_summary_bar() -> void:
	if _summary_label == null:
		return
	var lib_count := _get_liberated_hubs().size()
	var cleared_count := _get_total_100_cleared()
	var lm_count := _get_total_defended_landmarks()
	var pres_count := 0
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_unlocked_president_count"):
		pres_count = int(sm.call("get_unlocked_president_count"))
	_summary_label.text = "States Liberated: %d / 50 | 100%% Cleared: %d / 50 | Landmarks Defended: %d / 150 | Cyber-Presidents: %d / 45" % [
		lib_count,
		cleared_count,
		lm_count,
		pres_count,
	]
	_refresh_endgame_controls()


func _refresh_endgame_controls() -> void:
	var unlocked := false
	var defeated := false
	var current_tier := 0
	if _endgame_manager != null:
		unlocked = bool(_endgame_manager.get("is_federal_core_unlocked"))
		defeated = bool(_endgame_manager.get("is_overmind_defeated"))
		current_tier = int(_endgame_manager.get("chaos_tier"))
	else:
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null:
			unlocked = bool(sm.get("federal_core_unlocked"))
			defeated = bool(sm.get("overmind_defeated"))
			current_tier = int(sm.get("chaos_tier"))
	if _federal_core_btn != null:
		_federal_core_btn.visible = unlocked
	if _chaos_box != null:
		_chaos_box.visible = defeated
		_chaos_box.tooltip_text = "Active Chaos Tier: %d" % current_tier


func _refresh_inspector() -> void:
	if _inspector_title == null:
		return
	var h := USWorldMap.get_hub(selected_hub_id)
	if h.is_empty():
		return
	var hid := str(h.get("id", selected_hub_id))
	var code := str(h.get("state_code", "")).to_upper()
	var state_name := str(h.get("state", h.get("name", hid)))
	var hub_name := str(h.get("name", state_name))
	var corp := str(h.get("corp", "OmniSynergy Dynamics"))
	var biome_cat := _map_biome_category(h)
	var biome_label := USWorldMap.get_biome_label(str(h.get("biome", "corp_wasteland")))
	var gov: Dictionary = _governors_by_hub.get(hid, {})
	var gov_name := str(gov.get("name", "Regional Governor"))
	var is_lib := _get_liberated_hubs().has(hid)
	var lm_stats := _get_state_landmark_stats(h)
	var is_100 := _is_state_100_complete(h)
	var colors := _state_colors(h)

	_inspector_title.text = "%s — %s" % [code, state_name.to_upper()]
	if is_100:
		_inspector_status_badge.text = "★ 100% CLEARED  |  ALL LANDMARKS DEFENDED"
		_inspector_status_badge.add_theme_color_override("font_color", COL_GOLD)
	elif is_lib:
		_inspector_status_badge.text = "✓ LIBERATED  |  MAIN MISSION COMPLETE"
		_inspector_status_badge.add_theme_color_override("font_color", COL_CYAN)
	else:
		_inspector_status_badge.text = "● CORPORATE-HELD  |  %s" % corp.to_upper()
		_inspector_status_badge.add_theme_color_override("font_color", colors["border"] as Color)

	_inspector_meta.text = (
		"HUB: %s\n" % hub_name +
		"CORP: %s\n" % corp +
		"BIOME: %s  (%s)\n" % [biome_cat.to_upper(), biome_label] +
		"GOVERNOR: %s\n" % gov_name +
		"MAIN MISSION: %s\n" % ("LIBERATED ✓" if is_lib else "CONTESTED") +
		"LANDMARKS: %d / %d" % [int(lm_stats["defended"]), int(lm_stats["total"])]
	)

	# Individual landmarks list + fast travel targets
	for c in _landmarks_box.get_children():
		_landmarks_box.remove_child(c)
		c.queue_free()

	_travel_targets.clear()
	_travel_targets.append({"id": "", "label": "Hub Spawn — %s" % hub_name, "offset": Vector2.ZERO})

	var lms: Array = lm_stats["landmarks"]
	var statuses: Array = lm_stats["statuses"]
	for i in range(lms.size()):
		var lm: Dictionary = lms[i]
		var ok := bool(statuses[i]) if i < statuses.size() else false
		var row := Label.new()
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.text = "%s %s" % [("✓" if ok else "○"), str(lm.get("name", "Landmark"))]
		row.add_theme_font_size_override("font_size", 12)
		row.add_theme_color_override("font_color", COL_GOLD if ok else Color(0.76, 0.84, 0.92))
		_landmarks_box.add_child(row)
		_travel_targets.append({
			"id": str(lm.get("id", "")),
			"label": "Landmark — %s" % str(lm.get("name", "Landmark")),
			"offset": lm.get("offset", Vector2.ZERO) as Vector2,
		})

	if _travel_target_btn != null:
		_travel_target_btn.clear()
		for i in range(_travel_targets.size()):
			_travel_target_btn.add_item(str(_travel_targets[i]["label"]), i)
		_travel_target_btn.select(0)

	# Tied Cyber-President card
	var pres := _find_tied_president(code)
	var sm := get_node_or_null("/root/SaveManager")
	if pres.is_empty():
		_president_portrait.texture = null
		_president_portrait.visible = false
		_president_label.text = "Locked Cyber-President — Defend a Landmark"
		_president_sub_label.text = "No home-state tie; defending a landmark here unlocks the next Cyber-President in order."
		_president_label.add_theme_color_override("font_color", Color(0.82, 0.88, 0.95))
	else:
		var pid := str(pres.get("id", ""))
		var unlocked := sm != null and sm.has_method("is_sidekick_unlocked") and bool(sm.call("is_sidekick_unlocked", pid))
		if unlocked:
			_president_portrait.visible = true
			_president_portrait.texture = SidekickCatalogScript.load_portrait_texture(pid)
			_president_label.text = "%s %s" % [str(pres.get("number_label", "")), str(pres.get("name", ""))]
			_president_label.add_theme_color_override("font_color", COL_GOLD)
			_president_sub_label.text = "%s — %s" % [str(pres.get("perk_name", "")), str(pres.get("perk_description", ""))]
		else:
			_president_portrait.texture = null
			_president_portrait.visible = false
			_president_label.text = "Locked Cyber-President — Defend a Landmark"
			_president_label.add_theme_color_override("font_color", Color(0.86, 0.72, 0.45))
			_president_sub_label.text = "State tie available (%s). Defend any landmark to recruit." % str(pres.get("era", "Presidential"))

	if _travel_btn != null:
		_travel_btn.text = ("DEPLOY TO %s" % state_name.to_upper()) if starting_state_mode else "FAST TRAVEL"


# ---------------------------------------------------------------------------
# Holographic Hex-Grid Rendering & Input
# ---------------------------------------------------------------------------

func _compute_layout(sz: Vector2) -> void:
	if sz.is_equal_approx(_cached_layout_size) and not _hex_centers.is_empty():
		return
	_cached_layout_size = sz
	_hex_centers.clear()
	var usable_w := maxf(sz.x - 40.0, 200.0)
	var usable_h := maxf(sz.y - 44.0, 200.0)
	var r_from_w := usable_w / (sqrt(3.0) * HEX_COLS)
	var r_from_h := usable_h / (1.5 * HEX_ROWS + 0.6)
	_hex_radius = clampf(minf(r_from_w, r_from_h), 18.0, 44.0)

	var hex_w := sqrt(3.0) * _hex_radius
	var grid_w := hex_w * (HEX_COLS - 0.5)
	var grid_h := _hex_radius * (1.5 * (HEX_ROWS - 1.0) + 2.0)
	var origin := Vector2((sz.x - grid_w) * 0.5 + hex_w * 0.55, (sz.y - grid_h) * 0.5 + _hex_radius * 0.85)

	for code_key in CONUS_HEX_COORDS.keys():
		var code := str(code_key)
		var hub: Dictionary = _hub_by_state_code.get(code, {})
		if hub.is_empty():
			continue
		var gp: Vector2i = CONUS_HEX_COORDS[code] as Vector2i
		var x_off := (0.5 * hex_w) if (gp.y % 2 == 1) else 0.0
		var center := origin + Vector2(float(gp.x) * hex_w + x_off, float(gp.y) * (_hex_radius * 1.5))
		_hex_centers[str(hub.get("id", ""))] = center

	# Inset boxes for Alaska & Hawaii in bottom-left
	var ak_rect := _get_ak_rect(sz)
	var hi_rect := _get_hi_rect(sz)
	if _hub_by_state_code.has("AK"):
		_hex_centers[str((_hub_by_state_code["AK"] as Dictionary).get("id", ""))] = ak_rect.get_center() + Vector2(0.0, 6.0)
	if _hub_by_state_code.has("HI"):
		_hex_centers[str((_hub_by_state_code["HI"] as Dictionary).get("id", ""))] = hi_rect.get_center() + Vector2(0.0, 6.0)


func _get_ak_rect(sz: Vector2) -> Rect2:
	return Rect2(18.0, sz.y - 108.0, 108.0, 90.0)


func _get_hi_rect(sz: Vector2) -> Rect2:
	return Rect2(138.0, sz.y - 108.0, 108.0, 90.0)


func _make_hex_poly(center: Vector2, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(6):
		var ang := deg_to_rad(60.0 * float(i) - 30.0)
		pts.append(center + Vector2(cos(ang) * radius, sin(ang) * radius))
	return pts


func _on_draw_map() -> void:
	if _map_canvas == null:
		return
	var sz := _map_canvas.size
	if sz.x < 10.0 or sz.y < 10.0:
		return

	_compute_layout(sz)
	var high_q := CombatJuice.is_high_quality()
	var font := ThemeDB.fallback_font

	# Holographic grid background
	var step := 44.0
	var gx := 0.0
	while gx < sz.x:
		_map_canvas.draw_line(Vector2(gx, 0.0), Vector2(gx, sz.y), COL_GRID, 1.0)
		gx += step
	var gy := 0.0
	while gy < sz.y:
		_map_canvas.draw_line(Vector2(0.0, gy), Vector2(sz.x, gy), COL_GRID, 1.0)
		gy += step

	# Subtle scanlines in Forward Plus high quality mode
	if high_q:
		var sy := fmod(_pulse_time * 18.0, 12.0)
		while sy < sz.y:
			_map_canvas.draw_line(Vector2(0.0, sy), Vector2(sz.x, sy), COL_SCANLINE, 1.0)
			sy += 12.0

	# Interstate corridor links under hex tiles
	for edge in USWorldMap.get_highway_edges():
		var h1 := str(edge.get("from_id", ""))
		var h2 := str(edge.get("to_id", ""))
		if not _hex_centers.has(h1) or not _hex_centers.has(h2):
			continue
		var hub1 := USWorldMap.get_hub(h1)
		var hub2 := USWorldMap.get_hub(h2)
		if not str(hub1.get("inset", "")).is_empty() or not str(hub2.get("inset", "")).is_empty():
			continue
		_map_canvas.draw_line(_hex_centers[h1] as Vector2, _hex_centers[h2] as Vector2, Color(0.18, 0.72, 0.96, 0.16), 1.2, true)

	# Alaska & Hawaii inset frames
	for spec in [
		{"rect": _get_ak_rect(sz), "label": "ALASKA"},
		{"rect": _get_hi_rect(sz), "label": "HAWAII"},
	]:
		var r: Rect2 = spec["rect"] as Rect2
		_map_canvas.draw_rect(r, Color(0.03, 0.075, 0.13, 0.92), true)
		_map_canvas.draw_rect(r, COL_BORDER, false, 1.4)
		if font != null:
			_map_canvas.draw_string(font, r.position + Vector2(8.0, 15.0), str(spec["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.62, 0.84, 0.96))

	# Draw all 50 hex state tiles
	if _state_render_cache.is_empty():
		_rebuild_state_render_cache()
	var pulse := 0.5 + 0.5 * sin(_pulse_time * 4.2)
	var selected_center := Vector2.ZERO
	var selected_found := false
	for h in USWorldMap.get_all_hubs():
		var hid := str(h.get("id", ""))
		if not _hex_centers.has(hid):
			continue
		var code := str(h.get("state_code", "")).to_upper()
		var center: Vector2 = _hex_centers[hid] as Vector2
		var cached: Dictionary = _state_render_cache.get(hid, {})
		var filtered_out := bool(cached.get("filtered_out", false))
		var is_sel := (hid == selected_hub_id)
		var is_hov := (hid == hovered_hub_id)
		var fill_col: Color = cached.get("fill", COL_OMNI_FILL) as Color
		var border_col: Color = cached.get("border", COL_OMNI_BORDER) as Color
		var status := str(cached.get("status", "corporate"))
		var lm_def := int(cached.get("defended", 0))

		if is_sel:
			selected_center = center
			selected_found = true

		if filtered_out:
			fill_col.a *= 0.24
			border_col.a *= 0.30
		elif is_hov:
			fill_col = fill_col.lightened(0.22)

		var draw_r := _hex_radius * (0.94 if not is_hov else 1.00)
		var poly := _make_hex_poly(center, draw_r)
		_map_canvas.draw_colored_polygon(poly, fill_col)

		var closed := poly.duplicate()
		closed.append(poly[0])
		var border_w := 3.0 if (status == "complete" or is_sel) else (2.2 if is_hov else 1.6)
		_map_canvas.draw_polyline(closed, border_col, border_w, true)

		# Subtle holographic glow ring for liberated / 100% states
		if not filtered_out and not is_sel and high_q and status in ["liberated", "complete"]:
			var glow_col := border_col
			glow_col.a = 0.26
			var outer_r := draw_r + 2.2
			var gpoly := _make_hex_poly(center, outer_r)
			gpoly.append(gpoly[0])
			_map_canvas.draw_polyline(gpoly, glow_col, 1.2, true)

		# Subtle hover outline when hovering a non-selected state
		if is_hov and not is_sel and not filtered_out:
			var hov_poly := _make_hex_poly(center, draw_r + 1.5)
			hov_poly.append(hov_poly[0])
			_map_canvas.draw_polyline(hov_poly, Color(1.0, 1.0, 1.0, 0.55), 1.6, true)

		# 2-letter state code + landmark progress ticks / 100% star badge
		if font != null:
			var t_col := Color.WHITE if not filtered_out else Color(0.55, 0.62, 0.70, 0.55)
			var txt_sz := clampi(int(_hex_radius * 0.44), 10, 14)
			var text_pos := center + Vector2(-float(txt_sz) * 0.74, float(txt_sz) * 0.26)
			_map_canvas.draw_string_outline(font, text_pos, code, HORIZONTAL_ALIGNMENT_LEFT, -1, txt_sz, 2, COL_TEXT_OUTLINE)
			_map_canvas.draw_string(font, text_pos, code, HORIZONTAL_ALIGNMENT_LEFT, -1, txt_sz, t_col)

			if status == "complete":
				_map_canvas.draw_string_outline(font, center + Vector2(-5.0, -_hex_radius * 0.34), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 2, COL_TEXT_OUTLINE)
				_map_canvas.draw_string(font, center + Vector2(-5.0, -_hex_radius * 0.34), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_GOLD)
			elif not filtered_out:
				for dot_i in range(3):
					var dx := (float(dot_i) - 1.0) * 6.5
					var dpos := center + Vector2(dx, _hex_radius * 0.44)
					var dcol := COL_GOLD if dot_i < lm_def else Color(0.18, 0.28, 0.40, 0.75)
					_map_canvas.draw_circle(dpos, 2.1, dcol)

	# Persistent high-contrast gold/cyan selection ring drawn on top even while hovering other states
	if selected_found:
		var sel_base_r := _hex_radius * (1.00 if selected_hub_id == hovered_hub_id else 0.94)
		var inner_ring := _make_hex_poly(selected_center, sel_base_r + 1.0)
		inner_ring.append(inner_ring[0])
		_map_canvas.draw_polyline(inner_ring, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.95), 2.4, true)
		var outer_ring := _make_hex_poly(selected_center, sel_base_r + 3.8 + pulse * 1.8)
		outer_ring.append(outer_ring[0])
		_map_canvas.draw_polyline(outer_ring, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.80 + pulse * 0.20), 2.8, true)


func _find_hub_at(mouse_pos: Vector2) -> String:
	var best_id := ""
	var best_d := _hex_radius * 0.98
	for hid_key in _hex_centers.keys():
		var hid := str(hid_key)
		var d := mouse_pos.distance_to(_hex_centers[hid] as Vector2)
		if d <= best_d:
			best_d = d
			best_id = hid
	return best_id


func _on_map_gui_input(event: InputEvent) -> void:
	if _map_canvas == null:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var hit_id := _find_hub_at(mm.position)
		if hit_id != hovered_hub_id:
			hovered_hub_id = hit_id
			_map_canvas.queue_redraw()
		if not hit_id.is_empty() and _tooltip_panel != null and _tooltip_label != null:
			var h := USWorldMap.get_hub(hit_id)
			var cached: Dictionary = _state_render_cache.get(hit_id, {})
			var st := str(cached.get("status", ""))
			var lm_def := int(cached.get("defended", 0))
			var lm_tot := int(cached.get("total", 3))
			if cached.is_empty():
				var lm_stats := _get_state_landmark_stats(h)
				var cinfo := _state_colors(h)
				st = str(cinfo["status"])
				lm_def = int(lm_stats["defended"])
				lm_tot = int(lm_stats["total"])
			var status_txt := "★ 100% COMPLETE" if st == "complete" else ("LIBERATED" if st == "liberated" else str(h.get("corp", "")))
			_tooltip_label.text = "%s — %s\n%s  |  Biome: %s  |  Landmarks: %d/%d" % [
				str(h.get("state_code", "")),
				str(h.get("state", h.get("name", hit_id))),
				status_txt,
				_map_biome_category(h).to_upper(),
				lm_def,
				lm_tot,
			]
			_tooltip_panel.visible = true
			_tooltip_panel.reset_size()
			var tsz := _tooltip_panel.size
			var tx := clampf(mm.position.x + 14.0, 8.0, maxf(8.0, _map_canvas.size.x - tsz.x - 8.0))
			var ty := clampf(mm.position.y - tsz.y - 10.0, 8.0, maxf(8.0, _map_canvas.size.y - tsz.y - 8.0))
			_tooltip_panel.position = Vector2(tx, ty)
		elif _tooltip_panel != null:
			_tooltip_panel.visible = false
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var hit_id := _find_hub_at(mb.position)
			if not hit_id.is_empty():
				select_hub(hit_id)
				_map_canvas.accept_event()
