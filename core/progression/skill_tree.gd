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
	# Combat (Overclock): weapon damage %, crit multiplier, reload speed, elemental proc chance
	"combat_dmg_1": {"branch": "Combat (Overclock)", "name": "Overclocked Chamber", "desc": "+15% Weapon Damage", "stat": "damage_mult", "value": 0.15},
	"combat_crit_1": {"branch": "Combat (Overclock)", "name": "Neural Target Lock", "desc": "+0.35x Crit Multiplier", "stat": "crit_mult_add", "value": 0.35},
	"combat_reload_1": {"branch": "Combat (Overclock)", "name": "Mag-Rail Eject", "desc": "-20% Reload Time", "stat": "reload_mult", "value": -0.20},
	"combat_proc_1": {"branch": "Combat (Overclock)", "name": "Elemental Surge", "desc": "+18% Elemental Proc Chance", "stat": "elem_proc_add", "value": 0.18},
	"combat_dmg_2": {"branch": "Combat (Overclock)", "name": "APEX Barrel", "desc": "+20% Weapon Damage", "stat": "damage_mult", "value": 0.20},
	# Tech (Subversion): [Q] Hijack duration/cooldown, [F] EMP blast radius + chain-lightning arcs, [C] Ping weakpoint crit bonus
	"tech_hijack_1": {"branch": "Tech (Subversion)", "name": "Deep Override", "desc": "+30% [Q] Hijack Duration", "stat": "hijack_dur_mult", "value": 0.30},
	"tech_hijack_cd": {"branch": "Tech (Subversion)", "name": "Daemon Cache", "desc": "-25% [Q] Hijack Cooldown", "stat": "hijack_cd_mult", "value": -0.25},
	"tech_emp_rad": {"branch": "Tech (Subversion)", "name": "Wideband EMP", "desc": "+35% [F] EMP Blast Radius", "stat": "emp_radius_mult", "value": 0.35},
	"tech_emp_chain": {"branch": "Tech (Subversion)", "name": "Arc Relay", "desc": "+2 [F] Chain-Lightning Arcs", "stat": "emp_chain_arcs", "value": 2.0},
	"tech_ping_crit": {"branch": "Tech (Subversion)", "name": "Weakpoint Mesh", "desc": "+25% [C] Ping Weakpoint Crit", "stat": "ping_crit_bonus", "value": 0.25},
	# Chassis (Mobility): max shield & faster recharge delay, sprint/slide speed, mantle speed, Hover Bike boost capacity
	"chassis_shield_1": {"branch": "Chassis (Mobility)", "name": "Aegis Capacitor", "desc": "+25% Max Shield", "stat": "shield_mult", "value": 0.25},
	"chassis_recharge": {"branch": "Chassis (Mobility)", "name": "Rapid Cycle", "desc": "-25% Shield Recharge Delay", "stat": "shield_delay_mult", "value": -0.25},
	"chassis_speed": {"branch": "Chassis (Mobility)", "name": "Kinetic Striders", "desc": "+16% Sprint & Slide Speed", "stat": "move_speed_mult", "value": 0.16},
	"chassis_mantle": {"branch": "Chassis (Mobility)", "name": "Hydraulic Grips", "desc": "+30% Mantle Speed", "stat": "mantle_speed_mult", "value": 0.30},
	"chassis_bike": {"branch": "Chassis (Mobility)", "name": "Nitro Core", "desc": "+35% Hover Bike Boost Cap", "stat": "bike_boost_mult", "value": 0.35},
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


var liberated_states_awarded: Array[String] = []


func award_state_liberation_point(hub_id: String = "") -> void:
	if not hub_id.is_empty():
		if liberated_states_awarded.has(hub_id):
			return
		liberated_states_awarded.append(hub_id)
	skill_points += 1
	if SignalBus != null and SignalBus.has_signal("ai_log_message"):
		SignalBus.ai_log_message.emit("[STATE LIBERATED] +1 Bonus Skill Point (press K).")
	progression_changed.emit(level, xp, xp_to_next, skill_points)


func get_bonuses() -> Dictionary:
	var bonuses: Dictionary = {
		"damage_mult": 1.0,
		"crit_mult_add": 0.0,
		"crit_chance_add": 0.0,
		"reload_mult": 1.0,
		"elem_proc_add": 0.0,
		"mag_mult": 1.0,
		"hijack_dur_mult": 1.0,
		"hijack_cd_mult": 1.0,
		"emp_radius_mult": 1.0,
		"emp_chain_arcs": 0.0,
		"ping_crit_bonus": 0.0,
		"shield_mult": 1.0,
		"shield_delay_mult": 1.0,
		"move_speed_mult": 1.0,
		"mantle_speed_mult": 1.0,
		"bike_boost_mult": 1.0,
		"dash_cd_mult": 1.0,
		"ordnance_cd_mult": 1.0,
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
	bonuses["hijack_cd_mult"] = maxf(0.4, float(bonuses["hijack_cd_mult"]))
	bonuses["ordnance_cd_mult"] = maxf(0.4, float(bonuses["ordnance_cd_mult"]))
	bonuses["reload_mult"] = maxf(0.4, float(bonuses["reload_mult"]))
	bonuses["shield_delay_mult"] = maxf(0.35, float(bonuses["shield_delay_mult"]))
	return bonuses


func _on_objective_event(event_type: String, _target_id: String, tags: PackedStringArray, _actor: Node) -> void:
	if event_type == "enemy_killed":
		add_xp(100 if tags.has("boss") else 35)
	elif event_type == "mission_completed":
		for tag in tags:
			if tag.begins_with("xp:"):
				add_xp(int(tag.substr(3)))
