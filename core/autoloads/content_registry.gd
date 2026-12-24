extends Node

## Central registry for all mod-loaded content packs, maps, biomes, campaigns, and loot tables.

var loaded_packs: Dictionary = {}
var maps: Dictionary = {}
var biomes: Dictionary = {}
var campaigns: Dictionary = {}
var loot_tables: Dictionary = {}
var default_map_id: String = "base:test_yard"


func register_pack(pack_id: String, manifest: Dictionary) -> void:
	loaded_packs[pack_id] = manifest


func register_map(map_id: String, map_def: MapDefinition) -> void:
	if map_id.is_empty() or map_def == null:
		return
	maps[map_id] = map_def


func register_biome(biome_id: String, biome: BiomeProfile) -> void:
	if biome_id.is_empty() or biome == null:
		return
	biomes[biome_id] = biome


func register_campaign(campaign_id: String, data: Dictionary) -> void:
	if campaign_id.is_empty():
		return
	campaigns[campaign_id] = data


func register_loot_table(table_id: String, data: Dictionary) -> void:
	if table_id.is_empty():
		return
	loot_tables[table_id] = data


func get_map(map_id: String) -> MapDefinition:
	return maps.get(map_id, null)


func get_all_maps() -> Array[MapDefinition]:
	var result: Array[MapDefinition] = []
	for key in maps.keys():
		var m: MapDefinition = maps[key]
		if m != null:
			result.append(m)
	return result


func get_biome(biome_id: String) -> BiomeProfile:
	return biomes.get(biome_id, null)


func get_all_biomes() -> Array[BiomeProfile]:
	var result: Array[BiomeProfile] = []
	for key in biomes.keys():
		var b: BiomeProfile = biomes[key]
		if b != null:
			result.append(b)
	return result


func get_default_map() -> MapDefinition:
	var m: MapDefinition = get_map(default_map_id)
	if m != null:
		return m
	if not maps.is_empty():
		return maps[maps.keys()[0]]
	return null
