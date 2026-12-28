class_name EscalationArena
extends Node

## M5 Phase 5C: Endless Corporate Escalation Mode.
## Scales enemy waves across any unlocked biome, applying escalating corporate
## modifiers every 3 waves and persisting the best-wave high score.

const CORPORATE_MODIFIERS: Array[String] = [
	"Overcharged Shields",
	"Drone Swarm",
	"ARCHON Mini-Boss",
	"Low-Gravity Scrapyard",
]

signal wave_started(wave: int, enemy_count: int, active_modifiers: Array[String])
signal wave_cleared(wave: int, reward_rarity_floor: int)
signal high_score_updated(best_wave: int)

var biome_id: String = "neon_docks"
var current_wave: int = 0
var best_wave: int = 0
var is_active: bool = false
var active_modifiers: Array[String] = []


func start_run(target_biome: String = "neon_docks") -> void:
	biome_id = target_biome
	current_wave = 0
	is_active = true
	active_modifiers.clear()
	advance_wave()


func stop_run() -> void:
	is_active = false


func advance_wave() -> Dictionary:
	current_wave += 1
	if current_wave > 1 and current_wave % 3 == 0:
		var mod_idx := (int(current_wave / 3.0) - 1) % CORPORATE_MODIFIERS.size()
		var mod_name := CORPORATE_MODIFIERS[mod_idx]
		if not active_modifiers.has(mod_name):
			active_modifiers.append(mod_name)

	var enemy_count := get_enemy_count_for_wave(current_wave)
	var hp_mult := get_hp_multiplier_for_wave(current_wave)
	var rarity_floor := get_loot_rarity_floor(current_wave)
	wave_started.emit(current_wave, enemy_count, active_modifiers.duplicate())
	return {
		"wave": current_wave,
		"biome_id": biome_id,
		"enemy_count": enemy_count,
		"hp_multiplier": hp_mult,
		"modifiers": active_modifiers.duplicate(),
		"loot_rarity_floor": rarity_floor,
	}


func mark_wave_cleared() -> void:
	if current_wave > best_wave:
		best_wave = current_wave
		high_score_updated.emit(best_wave)
	wave_cleared.emit(current_wave, get_loot_rarity_floor(current_wave))


static func get_enemy_count_for_wave(wave: int) -> int:
	return maxi(4, 3 + wave * 2)


static func get_hp_multiplier_for_wave(wave: int) -> float:
	return 1.0 + maxf(0.0, float(wave - 1)) * 0.18


static func get_loot_rarity_floor(wave: int) -> int:
	if wave >= 12:
		return int(ProceduralWeaponData.Rarity.LEGENDARY)
	if wave >= 9:
		return int(ProceduralWeaponData.Rarity.EPIC)
	if wave >= 6:
		return int(ProceduralWeaponData.Rarity.RARE)
	if wave >= 3:
		return int(ProceduralWeaponData.Rarity.UNCOMMON)
	return int(ProceduralWeaponData.Rarity.COMMON)


func to_save_dict() -> Dictionary:
	return {"best_wave": best_wave}


func from_save_dict(data: Dictionary) -> void:
	best_wave = maxi(best_wave, int(data.get("best_wave", 0)))
