class_name FactionReputation
extends Node

## 4-Faction Reputation & RPG Skill Derivation System for GattoGadot.
## Tracks standing (-100..+100) and rank titles across 4 original factions:
##   1) rebels    — Free-State Rebels (Safehouse/Chop-Shop discounts)
##   2) locals    — Street Locals (boosted NPC favors & slower Corporate Heat gain)
##   3) syndicate — Black-Market Syndicate (reduced Workbench mod/crafting costs)
##   4) watchlist — Megacorp Watchlist (notoriety -> higher enemy credit/salvage drops)

signal reputation_changed(faction_id: String, standing: int, rank: String)
signal rank_changed(faction_id: String, old_rank: String, new_rank: String, standing: int)

const MIN_STANDING: int = -100
const MAX_STANDING: int = 100

const FACTION_ORDER: Array[String] = ["rebels", "locals", "syndicate", "watchlist"]

const FACTIONS: Dictionary = {
	"rebels": {
		"id": "rebels",
		"name": "Free-State Rebels",
		"short": "REBELS",
		"color": Color(0.22, 0.96, 0.62),
		"source": "Liberate states, win Tactical Sieges, rescue roadside civilians.",
		"perk_label": "Safehouse & Chop-Shop Discount",
	},
	"locals": {
		"id": "locals",
		"name": "Street Locals",
		"short": "LOCALS",
		"color": Color(0.26, 0.86, 1.0),
		"source": "Help ambient NPCs, grant favors, and stop street shakedowns.",
		"perk_label": "Favor Rewards & Slower Heat Gain",
	},
	"syndicate": {
		"id": "syndicate",
		"name": "Black-Market Syndicate",
		"short": "SYNDICATE",
		"color": Color(0.76, 0.46, 1.0),
		"source": "Complete Megacorp Heists, sabotage stocks, dismantle weapons.",
		"perk_label": "Workbench Mod & Craft Discount",
	},
	"watchlist": {
		"id": "watchlist",
		"name": "Megacorp Watchlist",
		"short": "WATCHLIST",
		"color": Color(1.0, 0.42, 0.22),
		"source": "Notoriety from fighting OmniSynergy, VektorCore, and NullForge.",
		"perk_label": "Enemy Credit & Salvage Drop Bonus",
	},
}

const RANK_THRESHOLDS: Array[Dictionary] = [
	{"min": 90, "title": "Legend"},
	{"min": 70, "title": "Hero"},
	{"min": 45, "title": "Ally"},
	{"min": 20, "title": "Trusted"},
	{"min": 0, "title": "Unknown"},
]

var standings: Dictionary = {
	"rebels": 0,
	"locals": 0,
	"syndicate": 0,
	"watchlist": 0,
}

var _save_manager: Node = null


func _ready() -> void:
	add_to_group("faction_reputation")
	_save_manager = get_node_or_null("/root/SaveManager")
	sync_from_save()
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event"):
		if not sb.objective_event.is_connected(_on_objective_event):
			sb.objective_event.connect(_on_objective_event)


func _exit_tree() -> void:
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event"):
		if sb.objective_event.is_connected(_on_objective_event):
			sb.objective_event.disconnect(_on_objective_event)


func sync_from_save() -> void:
	var sm := _get_save_manager()
	if sm == null:
		return
	var saved: Variant = sm.get("faction_reputation")
	if saved is Dictionary:
		from_save_dict(saved as Dictionary)


func _sync_to_save() -> void:
	var sm := _get_save_manager()
	if sm != null:
		sm.set("faction_reputation", to_save_dict())


func _get_save_manager() -> Node:
	if _save_manager != null and is_instance_valid(_save_manager):
		return _save_manager
	if is_inside_tree():
		_save_manager = get_node_or_null("/root/SaveManager")
	return _save_manager


func to_save_dict() -> Dictionary:
	var out: Dictionary = {}
	for fid in FACTION_ORDER:
		out[fid] = clampi(int(standings.get(fid, 0)), MIN_STANDING, MAX_STANDING)
	return out


func from_save_dict(data: Dictionary) -> void:
	for fid in FACTION_ORDER:
		standings[fid] = clampi(int(data.get(fid, 0)), MIN_STANDING, MAX_STANDING)


static func get_rank_title(standing: int, faction_id: String = "") -> String:
	if standing < 0:
		return "Flagged" if faction_id == "watchlist" else "Hostile"
	for row in RANK_THRESHOLDS:
		if standing >= int(row["min"]):
			return str(row["title"])
	return "Unknown"


static func get_rank_tier_index(standing: int) -> int:
	if standing >= 90:
		return 5
	if standing >= 70:
		return 4
	if standing >= 45:
		return 3
	if standing >= 20:
		return 2
	if standing >= 0:
		return 1
	return 0


static func get_faction_name(faction_id: String) -> String:
	var def: Dictionary = FACTIONS.get(faction_id, {})
	return str(def.get("name", faction_id.capitalize()))


static func get_faction_color(faction_id: String) -> Color:
	var def: Dictionary = FACTIONS.get(faction_id, {})
	return def.get("color", Color(0.24, 0.90, 1.0)) as Color


func get_standing(faction_id: String) -> int:
	var key := faction_id.to_lower().strip_edges()
	return clampi(int(standings.get(key, 0)), MIN_STANDING, MAX_STANDING)


func get_rank(faction_id: String) -> String:
	return get_rank_title(get_standing(faction_id), faction_id.to_lower().strip_edges())


func add_reputation(faction_id: String, delta: int, reason: String = "") -> int:
	var key := faction_id.to_lower().strip_edges()
	if not FACTIONS.has(key) or delta == 0:
		return get_standing(key)
	var old_val := get_standing(key)
	var old_rank := get_rank_title(old_val, key)
	var old_tier := get_rank_tier_index(old_val)
	var new_val := clampi(old_val + delta, MIN_STANDING, MAX_STANDING)
	standings[key] = new_val
	_sync_to_save()
	var new_rank := get_rank_title(new_val, key)
	var new_tier := get_rank_tier_index(new_val)
	reputation_changed.emit(key, new_val, new_rank)
	if new_tier != old_tier:
		rank_changed.emit(key, old_rank, new_rank, new_val)
		var fname := get_faction_name(key)
		var arrow := "RANK UP" if new_tier > old_tier else "RANK SHIFT"
		var msg := "%s: %s — %s (%d)" % [fname.to_upper(), arrow, new_rank.to_upper(), new_val]
		if not reason.is_empty():
			msg += " [%s]" % reason
		_notify_toast(msg, 4.5)
	return new_val


func set_standing(faction_id: String, value: int) -> void:
	var key := faction_id.to_lower().strip_edges()
	if not FACTIONS.has(key):
		return
	standings[key] = clampi(value, MIN_STANDING, MAX_STANDING)
	_sync_to_save()
	reputation_changed.emit(key, standings[key], get_rank_title(standings[key], key))


# ---------------------------------------------------------------------------
# Gameplay Perk Multipliers (live from standings)
# ---------------------------------------------------------------------------

## Free-State Rebels: 0%..35% discount on Safehouse / Chop-Shop services.
func get_safehouse_cost_multiplier() -> float:
	var rep := maxi(0, get_standing("rebels"))
	return clampf(1.0 - (float(rep) / 100.0) * 0.35, 0.65, 1.0)


## Street Locals: +0%..+50% NPC favor reward boost.
func get_npc_favor_multiplier() -> float:
	var rep := maxi(0, get_standing("locals"))
	return clampf(1.0 + (float(rep) / 100.0) * 0.50, 1.0, 1.50)


## Street Locals: 0%..35% slower Corporate Heat buildup.
func get_heat_gain_multiplier() -> float:
	var rep := maxi(0, get_standing("locals"))
	return clampf(1.0 - (float(rep) / 100.0) * 0.35, 0.65, 1.0)


## Black-Market Syndicate: 0%..35% discount on Workbench mod & crafting costs.
func get_workbench_cost_multiplier() -> float:
	var rep := maxi(0, get_standing("syndicate"))
	return clampf(1.0 - (float(rep) / 100.0) * 0.35, 0.65, 1.0)


## Megacorp Watchlist: +0%..+50% enemy credit & salvage drop bonus.
func get_enemy_drop_multiplier() -> float:
	var rep := maxi(0, get_standing("watchlist"))
	return clampf(1.0 + (float(rep) / 100.0) * 0.50, 1.0, 1.50)


func get_perk_summary(faction_id: String) -> String:
	match faction_id:
		"rebels":
			var pct := int(round((1.0 - get_safehouse_cost_multiplier()) * 100.0))
			return "-%d%% Safehouse / Chop-Shop cost" % pct
		"locals":
			var fav := int(round((get_npc_favor_multiplier() - 1.0) * 100.0))
			var ht := int(round((1.0 - get_heat_gain_multiplier()) * 100.0))
			return "+%d%% NPC Favors  •  -%d%% Heat Gain" % [fav, ht]
		"syndicate":
			var pct_s := int(round((1.0 - get_workbench_cost_multiplier()) * 100.0))
			return "-%d%% Workbench Craft / Mod cost" % pct_s
		"watchlist":
			var pct_w := int(round((get_enemy_drop_multiplier() - 1.0) * 100.0))
			return "+%d%% Enemy Credits & Salvage" % pct_w
		_:
			return ""


# ---------------------------------------------------------------------------
# Static convenience helpers for call sites anywhere in the project
# ---------------------------------------------------------------------------

static func get_active_instance(tree: SceneTree) -> FactionReputation:
	if tree == null:
		return null
	return tree.get_first_node_in_group("faction_reputation") as FactionReputation


static func grant(tree: SceneTree, faction_id: String, delta: int, reason: String = "") -> int:
	var inst := get_active_instance(tree)
	if inst != null:
		return inst.add_reputation(faction_id, delta, reason)
	# Fallback directly to SaveManager if node isn't mounted yet (e.g. headless test)
	if tree != null and tree.root != null:
		var sm := tree.root.get_node_or_null("SaveManager")
		if sm != null and sm.has_method("add_faction_reputation"):
			return int(sm.call("add_faction_reputation", faction_id, delta))
	return 0


static func get_perk_mult(tree: SceneTree, faction_id: String) -> float:
	var inst := get_active_instance(tree)
	if inst != null:
		match faction_id:
			"rebels": return inst.get_safehouse_cost_multiplier()
			"locals": return inst.get_heat_gain_multiplier()
			"locals_favor": return inst.get_npc_favor_multiplier()
			"syndicate": return inst.get_workbench_cost_multiplier()
			"watchlist": return inst.get_enemy_drop_multiplier()
	if tree != null and tree.root != null:
		var sm := tree.root.get_node_or_null("SaveManager")
		if sm != null and sm.has_method("get_faction_standing"):
			var rep := maxi(0, int(sm.call("get_faction_standing", faction_id.replace("_favor", ""))))
			match faction_id:
				"rebels", "locals", "syndicate":
					return clampf(1.0 - (float(rep) / 100.0) * 0.35, 0.65, 1.0)
				"locals_favor", "watchlist":
					return clampf(1.0 + (float(rep) / 100.0) * 0.50, 1.0, 1.50)
	return 1.0


## Live RPG Dialogue Skill Scores derived cleanly from existing player progression.
static func compute_rpg_skills(tree: SceneTree) -> Dictionary:
	var level := 1
	var tech_nodes := 0
	var rebels_rep := 0
	var locals_rep := 0
	var watchlist_rep := 0
	var pres_count := 0
	var heists_done := 0

	if tree != null:
		var scene := tree.current_scene
		var st: Node = scene.get_node_or_null("SkillTree") if scene != null else null
		if st != null:
			level = maxi(1, int(st.get("level")))
			var unl_v: Variant = st.get("unlocked")
			if unl_v is Dictionary:
				for k in (unl_v as Dictionary).keys():
					var sk := str(k)
					if bool((unl_v as Dictionary)[k]) and (sk.begins_with("tech_") or sk.contains("cyber") or sk.contains("hack") or sk.contains("emp") or sk.contains("ping")):
						tech_nodes += 1
		var rep_node := get_active_instance(tree)
		if rep_node != null:
			rebels_rep = rep_node.get_standing("rebels")
			locals_rep = rep_node.get_standing("locals")
			watchlist_rep = rep_node.get_standing("watchlist")
		var sm: Node = tree.root.get_node_or_null("SaveManager") if tree.root != null else null
		if sm != null:
			if rep_node == null and sm.has_method("get_faction_standing"):
				rebels_rep = int(sm.call("get_faction_standing", "rebels"))
				locals_rep = int(sm.call("get_faction_standing", "locals"))
				watchlist_rep = int(sm.call("get_faction_standing", "watchlist"))
			if sm.has_method("get_unlocked_president_count"):
				pres_count = int(sm.call("get_unlocked_president_count"))
			var heists_v: Variant = sm.get("completed_heists")
			if heists_v is Array:
				heists_done = (heists_v as Array).size()

	var hacking := clampi(1 + int(floor(float(level) * 0.5)) + tech_nodes, 1, 15)
	var charisma := clampi(1 + int(floor(float(maxi(0, rebels_rep)) / 20.0)) + int(floor(float(maxi(0, locals_rep)) / 25.0)) + int(floor(float(pres_count) / 4.0)), 1, 15)
	var intimidation := clampi(1 + int(floor(float(level) * 0.5)) + int(floor(float(maxi(0, watchlist_rep)) / 20.0)) + heists_done, 1, 15)

	return {
		"hacking": hacking,
		"charisma": charisma,
		"intimidation": intimidation,
	}


func _on_objective_event(event_type: String, _object_id: String, tags: PackedStringArray, _actor: Node) -> void:
	match event_type:
		"civilian_rescued":
			add_reputation("rebels", 10, "Civilian Rescued")
			add_reputation("locals", 12, "Street Shakedown Stopped")
		"heist_completed":
			add_reputation("syndicate", 18, "Megacorp Heist")
			add_reputation("watchlist", 14, "Heist Notoriety")
		"enemy_killed":
			if tags.has("boss"):
				add_reputation("watchlist", 12, "Boss Eliminated")
			else:
				add_reputation("watchlist", 2)
		"boss_defeated":
			add_reputation("watchlist", 14, "Boss Defeated")
		"convoy_destroyed", "convoy_intercepted":
			add_reputation("watchlist", 8, "Convoy Raid")
			add_reputation("rebels", 6, "Supply Disruption")
		"bounty_killed":
			add_reputation("watchlist", 10, "HVT Neutralized")
			add_reputation("locals", 6, "Neighborhood Secured")
		"pursuit_evaded":
			add_reputation("syndicate", 5, "Heat Evaded")
		"vehicle_hijacked":
			add_reputation("watchlist", 3)


func _notify_toast(message: String, duration: float = 4.0) -> void:
	if is_inside_tree() and get_tree() != null:
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", message, duration)
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("ai_log_message"):
		sb.ai_log_message.emit("[FACTIONS] %s" % message)
