class_name BountyGenerator
extends RefCounted

## Mission Engine v2: Infinite Procedural Rogue Contract generator.
## Rolls endless contracts combining a random sector seed, biome (or Vault Dungeon),
## an elemental/timed/encore twist, and XP + guaranteed rarity rewards.

const BIOMES: Array[String] = [
	"corp_wasteland",
	"cryo_server_tundra",
	"neon_megacity_ruins",
	"toxic_server_swamp",
	"orbital_scrapyard",
	"volcanic_foundry",
]

const ELEMENTS: Array[String] = [
	"INCENDIARY",
	"SHOCK",
	"CORROSIVE",
	"CRYO",
	"RADIATION",
]

const RARITIES: Array[String] = ["Rare", "Epic", "Legendary"]


static func generate_contract(seed_value: int = -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()

	var is_dungeon := rng.randf() < 0.25
	var biome_id := "dungeon" if is_dungeon else BIOMES[rng.randi_range(0, BIOMES.size() - 1)]
	var sector_seed := rng.randi_range(10000, 999999)
	var twist_idx := rng.randi_range(0, 2)
	var element := ELEMENTS[rng.randi_range(0, ELEMENTS.size() - 1)]
	var rarity := RARITIES[rng.randi_range(0, RARITIES.size() - 1)]
	var xp_reward := rng.randi_range(220, 650)

	var title := ""
	var objectives: Array = []
	var time_limit := 0

	if twist_idx == 0:
		var kills := rng.randi_range(3, 6)
		title = "%s Drone Purge" % element.capitalize()
		objectives.append({
			"id": "purge_el",
			"label": "%s Kills" % element.capitalize(),
			"event": "elemental_kill",
			"element": element,
			"count": kills,
		})
	elif twist_idx == 1:
		title = "Timed Uplink Heist"
		time_limit = rng.randi_range(90, 150)
		objectives.append({
			"id": "heist_crates",
			"label": "Raid Supply Crates",
			"event": "interacted",
			"tag": "supply_crate",
			"count": 2,
		})
		objectives.append({
			"id": "heist_term",
			"label": "Hack Terminal",
			"event": "interacted",
			"tag": "terminal",
			"count": 1,
		})
	else:
		var tier := rng.randi_range(1, 3)
		title = "Tier-%d Encore Takeover" % tier
		objectives.append({
			"id": "encore_boss",
			"label": "Clear Encore Boss (T%d+)" % tier,
			"event": "encore_clear",
			"min_tier": tier,
			"count": 1,
		})

	var mission: Dictionary = {
		"id": "bounty_%d" % sector_seed,
		"title": title,
		"reward_xp": xp_reward,
		"reward_rarity": rarity,
		"voiceover_start": "New Rogue Contract: %s in %s (seed %d). Reward: %d XP + %s weapon." % [title, biome_id, sector_seed, xp_reward, rarity],
		"voiceover_complete": "Contract closed. Depositing %d XP and questionable ethics." % xp_reward,
		"objectives": objectives,
	}
	if time_limit > 0:
		mission["time_limit_sec"] = time_limit

	return {
		"id": "bounty:%d" % sector_seed,
		"title": "Bounty: %s" % title,
		"sector_seed": sector_seed,
		"biome_id": biome_id,
		"is_dungeon": is_dungeon,
		"reward_xp": xp_reward,
		"reward_rarity": rarity,
		"missions": [mission],
	}
