extends Resource
class_name MapDefinition

enum MapTier {
	PROCEDURAL_SECTOR,
	VAULT_DUNGEON,
	CAMPAIGN_SCENE,
}

@export var map_id: String = ""
@export var display_name: String = "Unnamed Sector"
@export_multiline var description: String = ""
@export var tier: MapTier = MapTier.CAMPAIGN_SCENE
@export var scene_path: String = ""
@export var default_biome_id: String = "base:corp_wasteland"
@export var default_seed: int = 0
@export var spawn_point: Vector3 = Vector3(0.0, 1.2, 5.0)
