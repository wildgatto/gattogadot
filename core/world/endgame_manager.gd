class_name EndgameManager
extends Node

## 50-State Endgame ("The Federal Core") & Chaos Escalation (Milestone 12).
## Liberating all 5 Regional Acts unlocks The Federal Core on the US Map:
## a multi-phase boss showdown against the Continental Overmind:
##   Phase 1: Shield Pylons
##   Phase 2: Orbital Beam Barrage (volumetric laser telegraphing) + Harvester Reinforcements
##   Phase 3: Exposed Core Meltdown
## Defeating the Overmind unlocks Chaos Tiers 1–5 selectable from the US Map.

signal federal_core_unlocked()
signal boss_phase_changed(phase: int, phase_name: String)
signal overmind_defeated(max_chaos_tier: int)
signal chaos_tier_changed(tier: int, scaling: Dictionary)

enum BossPhase {
	INACTIVE = 0,
	SHIELD_PYLONS = 1,
	ORBITAL_BARRAGE = 2,
	CORE_MELTDOWN = 3,
	DEFEATED = 4,
}

const REQUIRED_ACTS: int = 5
const MAX_CHAOS_TIER: int = 5
const OVERMIND_MAX_HP: float = 12000.0

var is_federal_core_unlocked: bool = false
var is_overmind_defeated: bool = false
var current_phase: int = BossPhase.INACTIVE
var boss_hp: float = OVERMIND_MAX_HP
var active_pylons: int = 4
var orbital_beams_active: bool = false
var harvester_reinforcements_spawned: bool = false

var chaos_tier: int = 0
var max_chaos_tier_unlocked: int = 0


func check_federal_core_unlock(unlocked_act_perks: Array) -> bool:
	var unlocked := unlocked_act_perks.size() >= REQUIRED_ACTS
	if unlocked and not is_federal_core_unlocked:
		is_federal_core_unlocked = true
		federal_core_unlocked.emit()
	return is_federal_core_unlocked


func start_overmind_encounter() -> bool:
	if not is_federal_core_unlocked:
		return false
	boss_hp = OVERMIND_MAX_HP
	active_pylons = 4
	orbital_beams_active = false
	harvester_reinforcements_spawned = false
	current_phase = BossPhase.SHIELD_PYLONS
	boss_phase_changed.emit(current_phase, get_phase_name(current_phase))
	return true


func get_phase_name(phase: int) -> String:
	match phase:
		BossPhase.SHIELD_PYLONS:
			return "Phase 1: Shield Pylons"
		BossPhase.ORBITAL_BARRAGE:
			return "Phase 2: Orbital Beam Barrage & Harvesters"
		BossPhase.CORE_MELTDOWN:
			return "Phase 3: Exposed Core Meltdown"
		BossPhase.DEFEATED:
			return "Continental Overmind Defeated"
		_:
			return "Inactive"


func destroy_shield_pylon() -> void:
	if current_phase != BossPhase.SHIELD_PYLONS:
		return
	active_pylons = maxi(0, active_pylons - 1)
	if active_pylons == 0:
		current_phase = BossPhase.ORBITAL_BARRAGE
		orbital_beams_active = true
		harvester_reinforcements_spawned = true
		boss_phase_changed.emit(current_phase, get_phase_name(current_phase))


func damage_overmind(amount: float) -> float:
	if current_phase == BossPhase.INACTIVE or current_phase == BossPhase.DEFEATED:
		return boss_hp
	if current_phase == BossPhase.SHIELD_PYLONS and active_pylons > 0:
		# Shields absorb 90% of damage while pylons remain
		amount *= 0.10
	boss_hp = maxf(0.0, boss_hp - maxf(0.0, amount))
	if current_phase == BossPhase.ORBITAL_BARRAGE and boss_hp <= OVERMIND_MAX_HP * 0.35:
		current_phase = BossPhase.CORE_MELTDOWN
		orbital_beams_active = false
		boss_phase_changed.emit(current_phase, get_phase_name(current_phase))
	elif boss_hp <= 0.0:
		current_phase = BossPhase.DEFEATED
		is_overmind_defeated = true
		max_chaos_tier_unlocked = MAX_CHAOS_TIER
		boss_phase_changed.emit(current_phase, get_phase_name(current_phase))
		overmind_defeated.emit(max_chaos_tier_unlocked)
	return boss_hp


func set_chaos_tier(tier: int, save_mgr: Node = null) -> bool:
	var clamped := clampi(tier, 0, max_chaos_tier_unlocked)
	if tier < 0 or tier > max_chaos_tier_unlocked:
		return false
	chaos_tier = clamped
	if save_mgr != null:
		save_mgr.set("chaos_tier", chaos_tier)
	chaos_tier_changed.emit(chaos_tier, get_chaos_scaling(chaos_tier))
	return true


static func get_chaos_scaling(tier: int) -> Dictionary:
	var t := clampi(tier, 0, MAX_CHAOS_TIER)
	return {
		"tier": t,
		"enemy_density_mult": snappedf(1.0 + float(t) * 0.35, 0.01),
		"enemy_hp_mult": snappedf(1.0 + float(t) * 0.45, 0.01),
		"double_environmental_twists": t >= 1,
		"legendary_roll_mult": snappedf(1.0 + float(t) * 0.50, 0.01),
		"mythic_roll_mult": snappedf(1.0 + float(t) * 0.65, 0.01),
	}


func to_save_dict() -> Dictionary:
	return {
		"federal_core_unlocked": is_federal_core_unlocked,
		"overmind_defeated": is_overmind_defeated,
		"chaos_tier": chaos_tier,
		"max_chaos_tier_unlocked": max_chaos_tier_unlocked,
	}


func from_save_dict(data: Dictionary) -> void:
	is_federal_core_unlocked = bool(data.get("federal_core_unlocked", false))
	is_overmind_defeated = bool(data.get("overmind_defeated", false))
	max_chaos_tier_unlocked = clampi(int(data.get("max_chaos_tier_unlocked", MAX_CHAOS_TIER if is_overmind_defeated else 0)), 0, MAX_CHAOS_TIER)
	chaos_tier = clampi(int(data.get("chaos_tier", 0)), 0, max_chaos_tier_unlocked)
