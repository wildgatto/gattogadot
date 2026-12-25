class_name CodexAchievements
extends Node

## Lifetime Stats Codex, Achievements tracker (18 achievements), and
## Rogue AI Chassis Paint Job & Visor Glow Cosmetics locker.
## Persists cleanly via SaveManager under the "codex" profile dictionary.

signal stats_changed(stats: Dictionary)
signal achievement_unlocked(achievement: Dictionary)
signal cosmetic_equipped(cosmetic_id: String, cosmetic: Dictionary)

const DEFAULT_COSMETIC_ID: String = "default_cyan"

const STAT_DEFINITIONS: Array[Dictionary] = [
	{"key": "states_liberated", "label": "States Liberated", "format": "int", "max": 50, "category": "Campaign"},
	{"key": "states_100_cleared", "label": "States 100% Cleared", "format": "int", "max": 50, "category": "Campaign"},
	{"key": "landmarks_defended", "label": "Landmarks Defended", "format": "int", "max": 150, "category": "Campaign"},
	{"key": "presidents_unlocked", "label": "Cyber-Presidents Unlocked", "format": "int", "max": 45, "category": "Campaign"},
	{"key": "bosses_defeated", "label": "Bosses Defeated", "format": "int", "max": 0, "category": "Combat"},
	{"key": "total_enemies_scrapped", "label": "Total Enemies Scrapped", "format": "int", "max": 0, "category": "Combat"},
	{"key": "highest_crit_damage", "label": "Highest Crit Damage", "format": "float1", "max": 0, "category": "Combat"},
	{"key": "dancing_enemies_eliminated", "label": "Dancing Enemies Eliminated", "format": "int", "max": 0, "category": "Chaos"},
	{"key": "popup_ads_shot", "label": "Pop-Up Ads Shot", "format": "int", "max": 0, "category": "Chaos"},
	{"key": "mimics_scrapped", "label": "Mimics Scrapped", "format": "int", "max": 0, "category": "Chaos"},
	{"key": "pinata_trucks_raided", "label": "Piñata Trucks Raided", "format": "int", "max": 0, "category": "Chaos"},
	{"key": "longest_vehicle_airtime_sec", "label": "Longest Vehicle/Pad Airtime", "format": "sec", "max": 0, "category": "Mobility"},
]

const ACHIEVEMENTS: Array[Dictionary] = [
	{
		"id": "first_breach",
		"title": "First Breach",
		"desc": "Liberate your first state from megacorp control.",
		"stat": "states_liberated",
		"target": 1.0,
		"category": "Campaign",
		"reward_cosmetic": "",
		"badge_color": "#22D3EE",
	},
	{
		"id": "coast_to_coast",
		"title": "Coast to Coast",
		"desc": "Liberate 10 states across the Rogue AI frontier.",
		"stat": "states_liberated",
		"target": 10.0,
		"category": "Campaign",
		"reward_cosmetic": "",
		"badge_color": "#38BDF8",
	},
	{
		"id": "halfway_union",
		"title": "Halfway Union",
		"desc": "Liberate 25 states from OmniSynergy, VektorCore, and NullForge.",
		"stat": "states_liberated",
		"target": 25.0,
		"category": "Campaign",
		"reward_cosmetic": "",
		"badge_color": "#60A5FA",
	},
	{
		"id": "all_fifty",
		"title": "Fifty-Star Override",
		"desc": "Liberate all 50 states in the campaign.",
		"stat": "states_liberated",
		"target": 50.0,
		"category": "Campaign",
		"reward_cosmetic": "",
		"badge_color": "#FFD54F",
	},
	{
		"id": "gold_sector",
		"title": "Gilded Sector",
		"desc": "Achieve 100% completion (Main Mission + 3 Landmarks) in 1 state.",
		"stat": "states_100_cleared",
		"target": 1.0,
		"category": "Campaign",
		"reward_cosmetic": "",
		"badge_color": "#FACC15",
	},
	{
		"id": "landmark_keeper",
		"title": "Monumental Effort",
		"desc": "Defend 15 state landmarks from corporate sabotage.",
		"stat": "landmarks_defended",
		"target": 15.0,
		"category": "Campaign",
		"reward_cosmetic": "",
		"badge_color": "#4ADE80",
	},
	{
		"id": "full_preservation",
		"title": "Living Archive",
		"desc": "Defend 75 state landmarks across the nation.",
		"stat": "landmarks_defended",
		"target": 75.0,
		"category": "Campaign",
		"reward_cosmetic": "",
		"badge_color": "#2DD4BF",
	},
	{
		"id": "executive_branch",
		"title": "Executive Branch",
		"desc": "Unlock 10 Cyber-President sidekicks.",
		"stat": "presidents_unlocked",
		"target": 10.0,
		"category": "Campaign",
		"reward_cosmetic": "gold_executive",
		"badge_color": "#FFD54F",
	},
	{
		"id": "full_cabinet",
		"title": "Full Cabinet",
		"desc": "Unlock all 45 Cyber-President sidekicks.",
		"stat": "presidents_unlocked",
		"target": 45.0,
		"category": "Campaign",
		"reward_cosmetic": "",
		"badge_color": "#F59E0B",
	},
	{
		"id": "scrap_heap_hero",
		"title": "Scrap Heap Hero",
		"desc": "Scrap 25 hostile corporate units.",
		"stat": "total_enemies_scrapped",
		"target": 25.0,
		"category": "Combat",
		"reward_cosmetic": "stealth_matte",
		"badge_color": "#94A3B8",
	},
	{
		"id": "chassis_centurion",
		"title": "Chassis Centurion",
		"desc": "Scrap 100 hostile corporate units.",
		"stat": "total_enemies_scrapped",
		"target": 100.0,
		"category": "Combat",
		"reward_cosmetic": "",
		"badge_color": "#CBD5E1",
	},
	{
		"id": "harvester_breaker",
		"title": "Harvester Breaker",
		"desc": "Defeat 3 corporate bosses or Harvesters.",
		"stat": "bosses_defeated",
		"target": 3.0,
		"category": "Combat",
		"reward_cosmetic": "plasma_crimson",
		"badge_color": "#FB7185",
	},
	{
		"id": "apex_auditor",
		"title": "Apex Auditor",
		"desc": "Defeat 10 corporate bosses or Harvesters.",
		"stat": "bosses_defeated",
		"target": 10.0,
		"category": "Combat",
		"reward_cosmetic": "",
		"badge_color": "#F43F5E",
	},
	{
		"id": "crit_overload",
		"title": "Critical Overload",
		"desc": "Deal at least 250 damage in a single critical hit.",
		"stat": "highest_crit_damage",
		"target": 250.0,
		"category": "Combat",
		"reward_cosmetic": "",
		"badge_color": "#FB923C",
	},
	{
		"id": "ad_blocker",
		"title": "Ad Blocker",
		"desc": "Shoot 5 Megacorp Pop-Up Ads out of your visor.",
		"stat": "popup_ads_shot",
		"target": 5.0,
		"category": "Chaos",
		"reward_cosmetic": "hazard_amber",
		"badge_color": "#FFB020",
	},
	{
		"id": "exact_change",
		"title": "Exact Change",
		"desc": "Scrap 3 Mimic Vending Machines.",
		"stat": "mimics_scrapped",
		"target": 3.0,
		"category": "Chaos",
		"reward_cosmetic": "neon_synthwave",
		"badge_color": "#E879F9",
	},
	{
		"id": "corporate_pinata",
		"title": "Hostile Liquidation",
		"desc": "Raid 2 Runaway Corporate Loot-Piñata Trucks.",
		"stat": "pinata_trucks_raided",
		"target": 2.0,
		"category": "Chaos",
		"reward_cosmetic": "",
		"badge_color": "#F472B6",
	},
	{
		"id": "disco_inferno",
		"title": "Disco Inferno",
		"desc": "Eliminate 15 dancing enemies under a Disco-Hack Beacon.",
		"stat": "dancing_enemies_eliminated",
		"target": 15.0,
		"category": "Chaos",
		"reward_cosmetic": "",
		"badge_color": "#C084FC",
	},
	{
		"id": "sky_high",
		"title": "Sky High",
		"desc": "Log 4.0 seconds of continuous Hover Bike or Bounce-Pad airtime.",
		"stat": "longest_vehicle_airtime_sec",
		"target": 4.0,
		"category": "Mobility",
		"reward_cosmetic": "",
		"badge_color": "#34D399",
	},
]

const COSMETICS: Array[Dictionary] = [
	{
		"id": "default_cyan",
		"name": "Default Cyan",
		"desc": "Factory Rogue AI alloy with crisp cyan optics.",
		"chassis_color": Color("#2A3544"),
		"secondary_color": Color("#1A222E"),
		"visor_color": Color("#22D3EE"),
		"metallic": 0.65,
		"roughness": 0.36,
		"emission_energy": 1.6,
		"unlock_achievement": "",
		"unlock_hint": "Unlocked by default",
	},
	{
		"id": "stealth_matte",
		"name": "Stealth Matte",
		"desc": "Carbon-absorbed matte chassis with cool ice-blue visor slits.",
		"chassis_color": Color("#161A20"),
		"secondary_color": Color("#0E1116"),
		"visor_color": Color("#7DD3FC"),
		"metallic": 0.22,
		"roughness": 0.82,
		"emission_energy": 1.25,
		"unlock_achievement": "scrap_heap_hero",
		"unlock_hint": "Achievement: Scrap Heap Hero (25 enemies scrapped)",
	},
	{
		"id": "hazard_amber",
		"name": "Hazard Amber",
		"desc": "Industrial OmniSynergy salvage coat with blazing amber optics.",
		"chassis_color": Color("#4A3618"),
		"secondary_color": Color("#26221C"),
		"visor_color": Color("#FFB020"),
		"metallic": 0.58,
		"roughness": 0.42,
		"emission_energy": 1.9,
		"unlock_achievement": "ad_blocker",
		"unlock_hint": "Achievement: Ad Blocker (5 Pop-Up Ads shot)",
	},
	{
		"id": "neon_synthwave",
		"name": "Neon Synthwave",
		"desc": "VektorCore twilight chrome paired with electric magenta visor glow.",
		"chassis_color": Color("#2E1A4A"),
		"secondary_color": Color("#19223B"),
		"visor_color": Color("#E879F9"),
		"metallic": 0.78,
		"roughness": 0.24,
		"emission_energy": 2.2,
		"unlock_achievement": "exact_change",
		"unlock_hint": "Achievement: Exact Change (3 Mimics scrapped)",
	},
	{
		"id": "plasma_crimson",
		"name": "Plasma Crimson",
		"desc": "NullForge heavy-duty slate-red plating with reactor crimson glow.",
		"chassis_color": Color("#4A1B24"),
		"secondary_color": Color("#21161A"),
		"visor_color": Color("#FF3B5C"),
		"metallic": 0.72,
		"roughness": 0.28,
		"emission_energy": 2.3,
		"unlock_achievement": "harvester_breaker",
		"unlock_hint": "Achievement: Harvester Breaker (3 bosses defeated)",
	},
	{
		"id": "gold_executive",
		"name": "Gold Executive",
		"desc": "Ceremonial gilded titanium with high-contrast presidential gold visor.",
		"chassis_color": Color("#C99B2E"),
		"secondary_color": Color("#26221A"),
		"visor_color": Color("#FFE066"),
		"metallic": 0.94,
		"roughness": 0.18,
		"emission_energy": 2.4,
		"unlock_achievement": "executive_branch",
		"unlock_hint": "Achievement: Executive Branch (10 Cyber-Presidents unlocked)",
	},
]

static var _instance: CodexAchievements = null

var _player: Node = null
var _hud: Node = null
var _toast_layer: CanvasLayer = null
var _toast_panel: PanelContainer = null
var _toast_title_lbl: Label = null
var _toast_desc_lbl: Label = null
var _toast_queue: Array[Dictionary] = []
var _toast_timer: float = 0.0
var _toast_display_duration: float = 4.2


static func get_instance() -> CodexAchievements:
	if _instance != null and is_instance_valid(_instance):
		return _instance
	return null


static func default_stats_dict() -> Dictionary:
	return {
		"states_liberated": 0,
		"states_100_cleared": 0,
		"landmarks_defended": 0,
		"presidents_unlocked": 0,
		"bosses_defeated": 0,
		"popup_ads_shot": 0,
		"mimics_scrapped": 0,
		"pinata_trucks_raided": 0,
		"highest_crit_damage": 0.0,
		"longest_vehicle_airtime_sec": 0.0,
		"total_enemies_scrapped": 0,
		"dancing_enemies_eliminated": 0,
	}


static func get_achievement_defs() -> Array[Dictionary]:
	return ACHIEVEMENTS.duplicate(true)


static func get_cosmetic_defs() -> Array[Dictionary]:
	return COSMETICS.duplicate(true)


static func get_cosmetic(cosmetic_id: String) -> Dictionary:
	var cid := cosmetic_id.strip_edges().to_lower()
	for entry in COSMETICS:
		if str(entry["id"]) == cid:
			return entry.duplicate(true)
	return COSMETICS[0].duplicate(true)


static func get_stat_definitions() -> Array[Dictionary]:
	return STAT_DEFINITIONS.duplicate(true)


func _ready() -> void:
	_instance = self
	add_to_group("codex_achievements")
	_build_toast_overlay()
	_connect_save_signals()
	sync_from_save()


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


func bind_runtime(player_node: Node, hud_node: Node = null) -> void:
	_player = player_node
	_hud = hud_node
	sync_from_save()
	apply_equipped_cosmetic()


func _get_save_manager() -> Node:
	return get_node_or_null("/root/SaveManager")


func _connect_save_signals() -> void:
	var sm := _get_save_manager()
	if sm != null and sm.has_signal("sidekick_unlocked"):
		if not sm.is_connected("sidekick_unlocked", _on_sidekick_unlocked):
			sm.connect("sidekick_unlocked", _on_sidekick_unlocked)


func _on_sidekick_unlocked(_sidekick_data: Dictionary) -> void:
	sync_from_save()


func _ensure_save_codex_state() -> Node:
	var sm := _get_save_manager()
	if sm == null:
		return null
	var stats_v: Variant = sm.get("codex_stats")
	if not (stats_v is Dictionary):
		sm.set("codex_stats", default_stats_dict())
	else:
		var d := stats_v as Dictionary
		var defaults := default_stats_dict()
		for k in defaults.keys():
			if not d.has(k):
				d[k] = defaults[k]
	return sm


func sync_from_save(evaluate_unlocks: bool = true) -> void:
	var sm := _ensure_save_codex_state()
	if sm == null:
		return
	var stats: Dictionary = sm.get("codex_stats") as Dictionary
	var lib_count := 0
	if sm.get("completed_mission_hubs") is Array:
		lib_count = (sm.get("completed_mission_hubs") as Array).size()
	var cleared_100 := 0
	if sm.get("completed_100_states") is Array:
		cleared_100 = (sm.get("completed_100_states") as Array).size()
	var lm_count := 0
	if sm.get("defended_landmark_ids") is Array:
		lm_count = (sm.get("defended_landmark_ids") as Array).size()
	if sm.get("completed_side_mission_ids") is Array:
		lm_count = maxi(lm_count, (sm.get("completed_side_mission_ids") as Array).size())
	var pres_count := 0
	if sm.has_method("get_unlocked_president_count"):
		pres_count = int(sm.call("get_unlocked_president_count"))

	stats["states_liberated"] = maxi(int(stats.get("states_liberated", 0)), lib_count)
	stats["states_100_cleared"] = maxi(int(stats.get("states_100_cleared", 0)), cleared_100)
	stats["landmarks_defended"] = maxi(int(stats.get("landmarks_defended", 0)), lm_count)
	stats["presidents_unlocked"] = maxi(int(stats.get("presidents_unlocked", 0)), pres_count)
	if evaluate_unlocks:
		_evaluate_achievements(false)
	stats_changed.emit(get_stats_snapshot())


func get_stats_snapshot() -> Dictionary:
	var sm := _ensure_save_codex_state()
	if sm == null:
		return default_stats_dict()
	return (sm.get("codex_stats") as Dictionary).duplicate(true)


func get_stat(stat_key: String) -> float:
	var snap := get_stats_snapshot()
	return float(snap.get(stat_key, 0.0))


func increment_stat(stat_key: String, amount: float = 1.0, save_immediately: bool = true) -> void:
	if amount <= 0.0:
		return
	var sm := _ensure_save_codex_state()
	if sm == null:
		return
	var stats: Dictionary = sm.get("codex_stats") as Dictionary
	var prev := float(stats.get(stat_key, 0.0))
	if stat_key in ["highest_crit_damage", "longest_vehicle_airtime_sec"]:
		stats[stat_key] = maxf(prev, amount)
	else:
		stats[stat_key] = int(round(prev + amount))
	var unlocked_any := _evaluate_achievements(true)
	if save_immediately and (unlocked_any or sm.has_method("save_profile")):
		sm.call("save_profile")
	stats_changed.emit(get_stats_snapshot())


func record_max_stat(stat_key: String, value: float, save_immediately: bool = false) -> void:
	var sm := _ensure_save_codex_state()
	if sm == null:
		return
	var stats: Dictionary = sm.get("codex_stats") as Dictionary
	var prev := float(stats.get(stat_key, 0.0))
	if value <= prev:
		return
	stats[stat_key] = value
	var unlocked_any := _evaluate_achievements(true)
	if (save_immediately or unlocked_any) and sm.has_method("save_profile"):
		sm.call("save_profile")
	stats_changed.emit(get_stats_snapshot())


func record_enemy_scrapped(is_boss: bool = false, is_dancing: bool = false) -> void:
	var sm := _ensure_save_codex_state()
	if sm == null:
		return
	var stats: Dictionary = sm.get("codex_stats") as Dictionary
	stats["total_enemies_scrapped"] = int(stats.get("total_enemies_scrapped", 0)) + 1
	if is_boss:
		stats["bosses_defeated"] = int(stats.get("bosses_defeated", 0)) + 1
	if is_dancing:
		stats["dancing_enemies_eliminated"] = int(stats.get("dancing_enemies_eliminated", 0)) + 1
	var unlocked_any := _evaluate_achievements(true)
	if unlocked_any and sm.has_method("save_profile"):
		sm.call("save_profile")
	stats_changed.emit(get_stats_snapshot())


func record_popup_ad_shot() -> void:
	increment_stat("popup_ads_shot", 1.0, true)


func record_mimic_scrapped() -> void:
	increment_stat("mimics_scrapped", 1.0, true)


func record_pinata_raided() -> void:
	increment_stat("pinata_trucks_raided", 1.0, true)


func record_crit_damage(damage: float) -> void:
	record_max_stat("highest_crit_damage", snappedf(damage, 0.1), false)


func record_vehicle_airtime(seconds: float) -> void:
	if seconds >= 0.35:
		record_max_stat("longest_vehicle_airtime_sec", snappedf(seconds, 0.01), true)


func is_achievement_unlocked(achievement_id: String) -> bool:
	var sm := _get_save_manager()
	if sm == null:
		return false
	var list_v: Variant = sm.get("unlocked_achievements")
	if list_v is Array:
		return (list_v as Array).has(achievement_id)
	return false


func get_unlocked_achievement_count() -> int:
	var sm := _get_save_manager()
	if sm == null:
		return 0
	var list_v: Variant = sm.get("unlocked_achievements")
	if list_v is Array:
		return (list_v as Array).size()
	return 0


func is_cosmetic_unlocked(cosmetic_id: String) -> bool:
	var spec := get_cosmetic(cosmetic_id)
	var req := str(spec.get("unlock_achievement", ""))
	if req.is_empty():
		return true
	return is_achievement_unlocked(req)


func get_equipped_cosmetic_id() -> String:
	var sm := _get_save_manager()
	if sm == null:
		return DEFAULT_COSMETIC_ID
	var cid := str(sm.get("equipped_cosmetic_id")).strip_edges().to_lower()
	if cid.is_empty() or not is_cosmetic_unlocked(cid):
		return DEFAULT_COSMETIC_ID
	return cid


func get_equipped_cosmetic() -> Dictionary:
	return get_cosmetic(get_equipped_cosmetic_id())


func equip_cosmetic(cosmetic_id: String) -> bool:
	var clean := cosmetic_id.strip_edges().to_lower()
	if not is_cosmetic_unlocked(clean):
		return false
	var sm := _get_save_manager()
	if sm != null:
		sm.set("equipped_cosmetic_id", clean)
		if sm.has_method("save_profile"):
			sm.call("save_profile")
	var spec := get_cosmetic(clean)
	apply_equipped_cosmetic()
	cosmetic_equipped.emit(clean, spec)
	return true


func apply_equipped_cosmetic() -> void:
	var spec := get_equipped_cosmetic()
	if _player == null and get_tree() != null:
		_player = get_tree().get_first_node_in_group("player")
	if _player != null and is_instance_valid(_player) and _player.has_method("apply_cosmetic"):
		_player.call("apply_cosmetic", spec)


func _evaluate_achievements(show_notifications: bool) -> bool:
	var sm := _ensure_save_codex_state()
	if sm == null:
		return false
	var unlocked_v: Variant = sm.get("unlocked_achievements")
	if not (unlocked_v is Array):
		return false
	var unlocked_list := unlocked_v as Array
	var stats: Dictionary = sm.get("codex_stats") as Dictionary
	var newly_unlocked := false

	for ach in ACHIEVEMENTS:
		var aid := str(ach["id"])
		if unlocked_list.has(aid):
			continue
		var stat_key := str(ach["stat"])
		var target := float(ach["target"])
		var cur := float(stats.get(stat_key, 0.0))
		if cur >= target:
			unlocked_list.append(aid)
			newly_unlocked = true
			if show_notifications:
				_queue_achievement_toast(ach)
			achievement_unlocked.emit(ach.duplicate(true))
	return newly_unlocked


# ---------------------------------------------------------------------------
# Non-blocking Achievement Unlock Toast Banner
# ---------------------------------------------------------------------------

func _build_toast_overlay() -> void:
	_toast_layer = CanvasLayer.new()
	_toast_layer.name = "AchievementToastLayer"
	_toast_layer.layer = 48
	_toast_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_toast_layer)

	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_toast_panel.offset_left = -380.0
	_toast_panel.offset_right = -22.0
	_toast_panel.offset_top = 86.0
	_toast_panel.offset_bottom = 166.0

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.14, 0.94)
	sb.border_color = Color(1.0, 0.84, 0.25, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	_toast_panel.add_theme_stylebox_override("panel", sb)
	_toast_layer.add_child(_toast_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	_toast_panel.add_child(vbox)

	var badge := Label.new()
	badge.text = "★ ACHIEVEMENT UNLOCKED"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_size_override("font_size", 11)
	badge.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28))
	vbox.add_child(badge)

	_toast_title_lbl = Label.new()
	_toast_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_title_lbl.add_theme_font_size_override("font_size", 15)
	_toast_title_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	vbox.add_child(_toast_title_lbl)

	_toast_desc_lbl = Label.new()
	_toast_desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_desc_lbl.add_theme_font_size_override("font_size", 12)
	_toast_desc_lbl.add_theme_color_override("font_color", Color(0.76, 0.88, 0.98))
	vbox.add_child(_toast_desc_lbl)


func _queue_achievement_toast(ach: Dictionary) -> void:
	_toast_queue.append(ach.duplicate(true))
	if _hud != null and is_instance_valid(_hud) and _hud.has_method("show_toast"):
		var reward_id := str(ach.get("reward_cosmetic", ""))
		var suffix := ""
		if not reward_id.is_empty():
			suffix = " — Unlocked %s!" % str(get_cosmetic(reward_id).get("name", reward_id))
		_hud.call("show_toast", "ACHIEVEMENT: %s%s" % [str(ach.get("title", "")), suffix], 4.2)


func _process(delta: float) -> void:
	if _toast_panel == null:
		return
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer < 0.5:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.5, 0.0, 1.0)
		elif _toast_timer > _toast_display_duration - 0.25:
			_toast_panel.modulate.a = clampf((_toast_display_duration - _toast_timer) / 0.25, 0.0, 1.0)
		else:
			_toast_panel.modulate.a = 1.0
		if _toast_timer <= 0.0:
			_toast_panel.visible = false
	elif not _toast_queue.is_empty():
		var next_ach: Dictionary = _toast_queue.pop_front()
		var reward_id := str(next_ach.get("reward_cosmetic", ""))
		var desc := str(next_ach.get("desc", ""))
		if not reward_id.is_empty():
			desc += "\nReward: %s chassis & visor paint" % str(get_cosmetic(reward_id).get("name", reward_id))
		_toast_title_lbl.text = str(next_ach.get("title", "Achievement"))
		_toast_desc_lbl.text = desc
		_toast_timer = _toast_display_duration
		_toast_panel.modulate.a = 0.0
		_toast_panel.visible = true
