class_name SkillTree
extends Node

## T12: Rogue-AI Skill Tree & Leveling.
## Awards XP on enemy_killed and mission_completed events via SignalBus,
## with 3 branches (Subversion, Overclock, Ballistics) of 4 skills each.

signal progression_changed(level: int, xp: int, xp_to_next: int, skill_points: int)
signal skill_unlocked(skill_id: String, bonuses: Dictionary)

var level: int = 1
var xp: int = 0
var xp_to_next: int = 100
var skill_points: int = 1
var unlocked: Dictionary = {}

const SKILLS: Dictionary = {
	# Subversion (hacking/shield/DoT)
	"sub_shield_1": {"branch": "Subversion", "name": "Firewall Plating I", "desc": "+20% Max Shield", "stat": "shield_mult", "value": 0.20},
	"sub_dot_1": {"branch": "Subversion", "name": "Corrosive Payload", "desc": "+25% DoT Damage", "stat": "dot_mult", "value": 0.25},
	"sub_hack_1": {"branch": "Subversion", "name": "Fast Override", "desc": "+15% Hack Speed", "stat": "hack_mult", "value": 0.15},
	"sub_shield_2": {"branch": "Subversion", "name": "Capacitor Surge", "desc": "+30% Max Shield", "stat": "shield_mult", "value": 0.30},
	# Overclock (dash, grapple, repkit, ordnance)
	"ov_dash_1": {"branch": "Overclock", "name": "Servo Boost", "desc": "-20% Dash Cooldown", "stat": "dash_cd_mult", "value": -0.20},
	"ov_grapple_1": {"branch": "Overclock", "name": "Winch Overdrive", "desc": "+20% Grapple Speed", "stat": "grapple_speed_mult", "value": 0.20},
	"ov_repkit_1": {"branch": "Overclock", "name": "Nanite Dose", "desc": "+25% Repkit Heal", "stat": "repkit_mult", "value": 0.25},
	"ov_ord_1": {"branch": "Overclock", "name": "Thermal Vent", "desc": "-20% Ordnance Cooldown", "stat": "ordnance_cd_mult", "value": -0.20},
	# Ballistics (weapon damage, crit, reload, mag)
	"bal_dmg_1": {"branch": "Ballistics", "name": "Hot-Load Rounds", "desc": "+15% Weapon Damage", "stat": "damage_mult", "value": 0.15},
	"bal_crit_1": {"branch": "Ballistics", "name": "Target Lock", "desc": "+10% Crit Chance", "stat": "crit_chance_add", "value": 0.10},
	"bal_reload_1": {"branch": "Ballistics", "name": "Quick Mag", "desc": "-20% Reload Time", "stat": "reload_mult", "value": -0.20},
	"bal_mag_1": {"branch": "Ballistics", "name": "Extended Drum", "desc": "+25% Magazine Size", "stat": "mag_mult", "value": 0.25},
}


func _ready() -> void:
	if SignalBus != null and SignalBus.has_signal("objective_event"):
		if not SignalBus.objective_event.is_connected(_on_objective_event):
			SignalBus.objective_event.connect(_on_objective_event)


func _exit_tree() -> void:
	if SignalBus != null and SignalBus.has_signal("objective_event"):
		if SignalBus.objective_event.is_connected(_on_objective_event):
			SignalBus.objective_event.disconnect(_on_objective_event)


func add_xp(amount: int) -> void:
	if amount <= 0:
		return
	xp += amount
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		skill_points += 1
		xp_to_next = int(float(xp_to_next) * 1.35)
		SignalBus.ai_log_message.emit("[LEVEL UP] Level %d reached. +1 Skill Point (press K)." % level)
	progression_changed.emit(level, xp, xp_to_next, skill_points)


func unlock_skill(skill_id: String) -> bool:
	if unlocked.get(skill_id, false) or skill_points <= 0 or not SKILLS.has(skill_id):
		return false
	unlocked[skill_id] = true
	skill_points -= 1
	skill_unlocked.emit(skill_id, get_bonuses())
	progression_changed.emit(level, xp, xp_to_next, skill_points)
	return true


func get_bonuses() -> Dictionary:
	var bonuses: Dictionary = {
		"shield_mult": 1.0,
		"dot_mult": 1.0,
		"hack_mult": 1.0,
		"dash_cd_mult": 1.0,
		"grapple_speed_mult": 1.0,
		"repkit_mult": 1.0,
		"ordnance_cd_mult": 1.0,
		"damage_mult": 1.0,
		"crit_chance_add": 0.0,
		"reload_mult": 1.0,
		"mag_mult": 1.0,
	}
	for id in unlocked.keys():
		if not unlocked[id] or not SKILLS.has(id):
			continue
		var s: Dictionary = SKILLS[id]
		var stat := str(s.get("stat", ""))
		var val := float(s.get("value", 0.0))
		if stat in bonuses:
			bonuses[stat] = float(bonuses[stat]) + val
	bonuses["dash_cd_mult"] = maxf(0.4, float(bonuses["dash_cd_mult"]))
	bonuses["ordnance_cd_mult"] = maxf(0.4, float(bonuses["ordnance_cd_mult"]))
	bonuses["reload_mult"] = maxf(0.4, float(bonuses["reload_mult"]))
	return bonuses


func _on_objective_event(event_type: String, _target_id: String, tags: PackedStringArray, _actor: Node) -> void:
	if event_type == "enemy_killed":
		add_xp(100 if tags.has("boss") else 35)
	elif event_type == "mission_completed":
		for tag in tags:
			if tag.begins_with("xp:"):
				add_xp(int(tag.substr(3)))
