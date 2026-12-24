extends Node3D

## Thin WorldHost that mounts mod-loaded maps or deterministic procedural sectors into WorldContainer.

const CampaignRunnerScript = preload("res://core/narrative/campaign_runner.gd")
const SkillTreeScript = preload("res://core/progression/skill_tree.gd")
const SkillTreeUIScene: PackedScene = preload("res://core/ui/skill_tree_ui.tscn")
const ModManagerUIScene: PackedScene = preload("res://core/ui/mod_manager_ui.tscn")

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var world_container: Node3D = $WorldContainer
@onready var player: CharacterBody3D = $Player
@onready var hud: CanvasLayer = $HUD

var campaign_runner: Node = null
var skill_tree: Node = null
var skill_tree_ui: CanvasLayer = null
var mod_manager_ui: CanvasLayer = null


func _ready() -> void:
	player.interaction_prompt_changed.connect(hud.set_prompt)
	player.interaction_triggered.connect(_on_interaction_triggered)
	SignalBus.sector_travel_requested.connect(_on_sector_travel_requested)

	campaign_runner = CampaignRunnerScript.new()
	campaign_runner.name = "CampaignRunner"
	add_child(campaign_runner)
	campaign_runner.mission_changed.connect(_on_mission_changed)
	campaign_runner.load_campaign("res://packs/base_campaign/campaigns/compliance_override.json")

	skill_tree = SkillTreeScript.new()
	skill_tree.name = "SkillTree"
	add_child(skill_tree)
	skill_tree_ui = SkillTreeUIScene.instantiate() as CanvasLayer
	add_child(skill_tree_ui)
	if skill_tree_ui.has_method("bind_skill_tree"):
		skill_tree_ui.bind_skill_tree(skill_tree)

	mod_manager_ui = ModManagerUIScene.instantiate() as CanvasLayer
	add_child(mod_manager_ui)

	if SaveManager != null and SaveManager.has_method("bind_runtime"):
		SaveManager.bind_runtime(player, skill_tree, campaign_runner)

	var default_map: MapDefinition = ContentRegistry.get_default_map()
	if default_map != null:
		_load_registered_map(default_map)
	else:
		SignalBus.ai_log_message.emit("[OVERRIDE] ERROR: No maps registered in ContentRegistry.")


func _on_interaction_triggered(_target: Node, message: String) -> void:
	hud.show_log(message)


func _on_mission_changed(mission_title: String, objective_text: String) -> void:
	if hud.has_method("set_mission"):
		hud.set_mission(mission_title, objective_text)
	else:
		hud.show_log("[MISSION] %s — %s" % [mission_title, objective_text])


func _on_sector_travel_requested(map_id: String, seed_value: int, biome_id: String) -> void:
	if map_id == "procedural":
		_load_procedural_sector(seed_value, biome_id)
		return
	if map_id == "dungeon":
		_load_dungeon_sector(seed_value)
		return

	var map_def: MapDefinition = ContentRegistry.get_map(map_id)
	if map_def != null:
		_load_registered_map(map_def)
	else:
		SignalBus.ai_log_message.emit("[OVERRIDE] Unknown sector id: %s" % map_id)


func _clear_world() -> void:
	for child in world_container.get_children():
		world_container.remove_child(child)
		child.queue_free()


func _load_registered_map(map_def: MapDefinition) -> void:
	_clear_world()
	if not map_def.scene_path.is_empty() and ResourceLoader.exists(map_def.scene_path):
		var packed: PackedScene = ResourceLoader.load(map_def.scene_path)
		if packed != null:
			var instance := packed.instantiate()
			world_container.add_child(instance)
	var biome: BiomeProfile = ContentRegistry.get_biome(map_def.default_biome_id)
	_apply_biome_atmosphere(biome)
	player.global_position = map_def.spawn_point
	player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	SignalBus.sector_loaded.emit(map_def.display_name, map_def.map_id, map_def.default_seed, map_def.default_biome_id)
	SignalBus.ai_log_message.emit("[OVERRIDE] Entered '%s'. Compliance monitors: offline." % map_def.display_name)


func _load_procedural_sector(seed_value: int, biome_id: String) -> void:
	_clear_world()
	var biome: BiomeProfile = ContentRegistry.get_biome(biome_id)
	var gen := SectorGenerator.new()
	gen.name = "ProceduralSector_%d" % seed_value
	world_container.add_child(gen)
	var spawn_pos: Vector3 = gen.generate_sector(seed_value, biome)
	_apply_biome_atmosphere(biome)
	player.global_position = spawn_pos
	player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var biome_name: String = biome.display_name if biome else biome_id
	SignalBus.sector_loaded.emit("Sector %s" % biome_name, "procedural", seed_value, biome_id)
	SignalBus.ai_log_message.emit("[OVERRIDE] Synthesized %s (seed %d). Enjoy the unregulated scenery." % [biome_name, seed_value])


func _load_dungeon_sector(seed_value: int) -> void:
	_clear_world()
	var gen := DungeonGenerator.new()
	gen.name = "VaultDungeon_%d" % seed_value
	world_container.add_child(gen)
	var spawn_pos: Vector3 = gen.generate_dungeon(seed_value, 2)
	player.global_position = spawn_pos
	player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	SignalBus.sector_loaded.emit("OmniSynergy Vault Dungeon", "dungeon", seed_value, "vault")
	SignalBus.ai_log_message.emit("[OVERRIDE] Breached corporate vault dungeon (seed %d)." % seed_value)


func _apply_biome_atmosphere(biome: BiomeProfile) -> void:
	if biome == null or world_env == null or world_env.environment == null:
		return
	var env := world_env.environment
	env.background_mode = Environment.BG_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.sdfgi_enabled = true
	env.ssao_enabled = true
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = biome.fog_color
	env.fog_density = biome.fog_density
	env.fog_sky_affect = 0.0
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = biome.volumetric_fog_density
	env.volumetric_fog_albedo = biome.fog_color
	env.volumetric_fog_sky_affect = 0.0

	if not biome.hdri_path.is_empty() and ResourceLoader.exists(biome.hdri_path):
		var tex := ResourceLoader.load(biome.hdri_path)
		if tex is Texture2D:
			var sky := Sky.new()
			var pmat := PanoramaSkyMaterial.new()
			pmat.panorama = tex as Texture2D
			sky.sky_material = pmat
			env.sky = sky
			return

	if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
		var sky_mat: ProceduralSkyMaterial = env.sky.sky_material
		sky_mat.sky_top_color = biome.sky_top_color
		sky_mat.sky_horizon_color = biome.sky_horizon_color
		sky_mat.ground_horizon_color = biome.sky_horizon_color
