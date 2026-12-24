extends Node3D

## Thin WorldHost that mounts mod-loaded maps or deterministic procedural sectors into WorldContainer.

const CampaignRunnerScript = preload("res://core/narrative/campaign_runner.gd")
const SkillTreeScript = preload("res://core/progression/skill_tree.gd")
const SkillTreeUIScene: PackedScene = preload("res://core/ui/skill_tree_ui.tscn")
const ModManagerUIScene: PackedScene = preload("res://core/ui/mod_manager_ui.tscn")
const HoverBikeScene: PackedScene = preload("res://core/vehicles/hover_bike.tscn")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
const UplinkZoneScript = preload("res://core/narrative/uplink_zone.gd")
const ConvoyHaulerScript = preload("res://core/narrative/convoy_hauler.gd")
const EnemyBaseScript = preload("res://core/enemies/enemy_base.gd")
const SUNSET_HDRI_PATH := "res://packs/base_campaign/assets/environments/hdri/industrial_sunset_puresky_2k.exr"
const URBAN_FACADE_SHADER: Shader = preload("res://core/visuals/urban_facade.gdshader")
const HoloStockBillboardScript = preload("res://core/visuals/holo_stock_billboard.gd")
const ASPHALT_DIFF_PATH := "res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_diff_2k.jpg"
const ASPHALT_NORM_PATH := "res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_nor_gl_2k.jpg"
const ASPHALT_ROUGH_PATH := "res://packs/base_campaign/assets/textures/terrain/rocky_terrain_02_rough_2k.jpg"

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var world_container: Node3D = $WorldContainer
@onready var player: CharacterBody3D = $Player
@onready var hud: CanvasLayer = $CombatHUD
@onready var sun: DirectionalLight3D = $Sun

var campaign_runner: Node = null
var skill_tree: Node = null
var skill_tree_ui: CanvasLayer = null
var mod_manager_ui: CanvasLayer = null
var _omni_stock_price: float = 94.20
var _stock_billboard: Node3D = null
var _minimap_timer: float = 0.0
var _convoy_ref: Node3D = null


func _ready() -> void:
	if hud.has_method("set_prompt"):
		player.interaction_prompt_changed.connect(hud.set_prompt)
	player.interaction_triggered.connect(_on_interaction_triggered)
	if player.has_signal("player_stats_changed"):
		player.player_stats_changed.connect(_on_player_stats_changed)
	SignalBus.sector_travel_requested.connect(_on_sector_travel_requested)
	SignalBus.weapon_loadout_changed.connect(_on_weapon_loadout_changed)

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

	AssetResolver.print_model_diagnostics()
	_load_neon_megacity_plaza()
	_sync_hud_from_player()


func _process(delta: float) -> void:
	_omni_stock_price = maxf(0.42, _omni_stock_price - delta * 1.15)
	if _stock_billboard != null and _stock_billboard.has_method("update_price"):
		_stock_billboard.call("update_price", _omni_stock_price)
	_minimap_timer += delta
	if _minimap_timer >= 0.12:
		_minimap_timer = 0.0
		_update_minimap_and_ticker()


func _on_player_stats_changed(hp: float, max_hp: float, shield: float, max_shield: float) -> void:
	if hud.has_method("update_vitals"):
		hud.update_vitals(hp, max_hp, shield, max_shield)


func _on_weapon_loadout_changed(_names: Array, _active: int, _ammo: int, _mag: int, _reloading: bool, _wname: String, _rarity: String, _elem: String) -> void:
	_sync_hud_from_player()


func _sync_hud_from_player() -> void:
	if hud.has_method("sync_loadout") and player.has_method("get_loadout_snapshot"):
		var snap: Array = player.call("get_loadout_snapshot")
		var active_slot: int = int(player.call("get_active_slot")) if player.has_method("get_active_slot") else 0
		hud.sync_loadout(snap, active_slot)
	if hud.has_method("update_vitals") and player.get("health_component") != null:
		var hc = player.health_component
		hud.update_vitals(hc.current_health, hc.max_health, hc.current_shield, hc.max_shield)


func _update_minimap_and_ticker() -> void:
	if hud.has_method("update_mission_tracker"):
		hud.update_mission_tracker("BREACH PLAZA // INTERCEPT CONVOY", "1/3", _omni_stock_price)


func _load_neon_megacity_plaza() -> void:
	_clear_world()
	_apply_sunset_atmosphere()

	var plaza := Node3D.new()
	plaza.name = "NeonMegacityRuins"
	world_container.add_child(plaza)

	# Dark wet-asphalt plaza floor with collision
	var floor_body := StaticBody3D.new()
	floor_body.name = "PlazaFloor"
	var floor_col := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(140.0, 1.0, 140.0)
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0.0, -0.5, -18.0)
	floor_body.add_child(floor_col)

	var floor_mesh := MeshInstance3D.new()
	var fbox := BoxMesh.new()
	fbox.size = Vector3(140.0, 1.0, 140.0)
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.16, 0.18, 0.22)
	asphalt.metallic = 0.35
	asphalt.roughness = 0.38
	asphalt.uv1_scale = Vector3(24.0, 24.0, 1.0)
	if ResourceLoader.exists(ASPHALT_DIFF_PATH):
		asphalt.albedo_texture = ResourceLoader.load(ASPHALT_DIFF_PATH) as Texture2D
	if ResourceLoader.exists(ASPHALT_NORM_PATH):
		asphalt.normal_enabled = true
		asphalt.normal_texture = ResourceLoader.load(ASPHALT_NORM_PATH) as Texture2D
	if ResourceLoader.exists(ASPHALT_ROUGH_PATH):
		asphalt.roughness_texture = ResourceLoader.load(ASPHALT_ROUGH_PATH) as Texture2D
	fbox.material = asphalt
	floor_mesh.mesh = fbox
	floor_mesh.position = Vector3(0.0, -0.5, -18.0)
	floor_body.add_child(floor_mesh)
	plaza.add_child(floor_body)

	# Elevated concrete overpass bridge with urban facade shader
	var overpass := MeshInstance3D.new()
	overpass.name = "OverpassBridge"
	var obox := BoxMesh.new()
	obox.size = Vector3(120.0, 1.4, 9.0)
	var facade_mat := ShaderMaterial.new()
	facade_mat.shader = URBAN_FACADE_SHADER
	facade_mat.set_shader_parameter("neon_color", StylizedMeshFactory.OMNI_AMBER)
	facade_mat.set_shader_parameter("window_density", 12.0)
	obox.material = facade_mat
	overpass.mesh = obox
	overpass.position = Vector3(0.0, 6.2, -34.0)
	plaza.add_child(overpass)

	for px in [-28.0, -8.0, 12.0, 32.0]:
		var pillar := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(2.4, 6.5, 2.8)
		pbox.material = facade_mat
		pillar.mesh = pbox
		pillar.position = Vector3(px, 3.0, -34.0)
		plaza.add_child(pillar)

	# Ruined multi-story skyline buildings (clear 28m open-sky radius around spawn)
	var building_specs := [
		{"pos": Vector3(-38.0, 0.0, -52.0), "size": Vector3(14.0, 34.0, 12.0), "neon": StylizedMeshFactory.SUBVERTED_CYAN},
		{"pos": Vector3(-18.0, 0.0, -58.0), "size": Vector3(12.0, 44.0, 12.0), "neon": StylizedMeshFactory.OMNI_AMBER},
		{"pos": Vector3(18.0, 0.0, -58.0), "size": Vector3(14.0, 48.0, 14.0), "neon": StylizedMeshFactory.HOSTILE_RED},
		{"pos": Vector3(38.0, 0.0, -52.0), "size": Vector3(14.0, 38.0, 12.0), "neon": StylizedMeshFactory.ARCHON_MAGENTA},
		{"pos": Vector3(-52.0, 0.0, -18.0), "size": Vector3(10.0, 22.0, 16.0), "neon": StylizedMeshFactory.OMNI_AMBER},
		{"pos": Vector3(52.0, 0.0, -18.0), "size": Vector3(10.0, 26.0, 16.0), "neon": StylizedMeshFactory.SUBVERTED_CYAN},
	]
	for idx in range(building_specs.size()):
		var spec: Dictionary = building_specs[idx]
		var b_size: Vector3 = spec["size"]
		var b_neon: Color = spec["neon"]
		var fmat := ShaderMaterial.new()
		fmat.shader = URBAN_FACADE_SHADER
		fmat.set_shader_parameter("neon_color", b_neon)
		fmat.set_shader_parameter("window_density", 10.0)
		var b_node := AssetResolver.instantiate_first_or_fallback(
			AssetResolver.DIR_BUILDINGS,
			func() -> Node3D:
				var root_b := Node3D.new()
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = b_size
				bm.material = fmat
				mi.mesh = bm
				root_b.add_child(mi)
				return root_b,
			b_size.y,
			b_neon,
			false
		)
		_apply_shader_recursive(b_node, fmat)
		b_node.name = "SkylineBuilding_%d" % idx
		var b_pos: Vector3 = spec["pos"]
		b_node.position = Vector3(b_pos.x, 0.0, b_pos.z)
		_ground_on_y0(b_node)
		plaza.add_child(b_node)

	# Concrete blast barriers for cover
	var cover_positions := [
		Vector3(-6.0, 0.0, -13.0),
		Vector3(6.5, 0.0, -15.0),
		Vector3(-1.5, 0.0, -19.0),
		Vector3(10.0, 0.0, -24.0),
	]
	for c_idx in range(cover_positions.size()):
		var barrier := AssetResolver.instantiate_first_or_fallback(
			AssetResolver.DIR_COVER,
			func() -> Node3D: return AssetResolver.build_stylized_box(Vector3(3.2, 1.2, 0.7), Color(0.28, 0.28, 0.32), StylizedMeshFactory.OMNI_AMBER),
			1.2,
			StylizedMeshFactory.OMNI_AMBER,
			false
		)
		barrier.name = "BlastBarrier_%d" % c_idx
		barrier.position = cover_positions[c_idx] + Vector3(0.0, 0.6, 0.0)
		plaza.add_child(barrier)

	# Towering UplinkZone relay tower + live crashing OMNI stock billboard (centered above overpass)
	var uplink := UplinkZoneScript.new()
	uplink.name = "UplinkZone"
	uplink.add_to_group("uplink_zones")
	uplink.position = Vector3(0.0, 0.0, -39.0)
	plaza.add_child(uplink)

	var tower_mesh := AssetResolver.build_stylized_box(Vector3(2.2, 18.0, 2.2), Color(0.14, 0.16, 0.20), StylizedMeshFactory.HOSTILE_RED)
	tower_mesh.position = Vector3(0.0, 9.0, 0.0)
	uplink.add_child(tower_mesh)

	_stock_billboard = HoloStockBillboardScript.new()
	_stock_billboard.name = "HoloStockBillboard"
	_stock_billboard.position = Vector3(0.0, 15.5, 1.8)
	uplink.add_child(_stock_billboard)

	# Cool cyan bounce fill light near the plaza center
	var bounce := OmniLight3D.new()
	bounce.name = "CyanBounceFill"
	bounce.light_color = Color(0.20, 0.85, 1.0)
	bounce.light_energy = 2.4
	bounce.omni_range = 32.0
	bounce.position = Vector3(-6.0, 4.5, -10.0)
	plaza.add_child(bounce)

	# Drifting sunset smoke/ember particles
	var embers := GPUParticles3D.new()
	embers.name = "SunsetEmbers"
	embers.amount = 64
	embers.lifetime = 4.5
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(28.0, 2.0, 24.0)
	pmat.gravity = Vector3(0.6, 0.9, 0.2)
	pmat.color = Color(1.0, 0.55, 0.18, 0.85)
	embers.process_material = pmat
	var emesh := BoxMesh.new()
	emesh.size = Vector3(0.08, 0.08, 0.08)
	embers.draw_pass_1 = emesh
	embers.position = Vector3(0.0, 2.0, -20.0)
	plaza.add_child(embers)

	# Ready HoverBike on the left
	if HoverBikeScene != null:
		var bike := HoverBikeScene.instantiate() as Node3D
		bike.name = "ReadyHoverBike"
		bike.position = Vector3(-5.5, 0.4, -7.0)
		plaza.add_child(bike)

	# 1 friendly cyan subverted corp_drone hovering on the right
	var ally_drone := EnemyBaseScript.new()
	ally_drone.name = "SubvertedCorpDrone"
	ally_drone.enemy_id = "corp_drone"
	ally_drone.faction = "ALLY"
	ally_drone.add_to_group("subverted_allies")
	ally_drone.body_color = StylizedMeshFactory.SUBVERTED_CYAN
	ally_drone.position = Vector3(4.5, 2.2, -8.0)
	plaza.add_child(ally_drone)

	# 3 hostile red corp_enforcers ahead
	var enforcer_positions := [
		Vector3(-4.0, 0.1, -22.0),
		Vector3(0.5, 0.1, -26.0),
		Vector3(5.5, 0.1, -21.0),
	]
	for e_idx in range(enforcer_positions.size()):
		var enforcer := EnemyBaseScript.new()
		enforcer.name = "CorpEnforcer_%d" % e_idx
		enforcer.enemy_id = "corp_enforcer"
		enforcer.faction = "HOSTILE"
		enforcer.max_bio = 120.0
		enforcer.max_shield = 60.0
		enforcer.body_color = StylizedMeshFactory.HOSTILE_RED
		enforcer.body_height = 1.9
		enforcer.position = enforcer_positions[e_idx]
		plaza.add_child(enforcer)

	# ConvoyHauler crossing the overpass
	var convoy := ConvoyHaulerScript.new()
	convoy.name = "ConvoyHauler"
	convoy.add_to_group("convoy_haulers")
	convoy.waypoints = [Vector3(-42.0, 7.6, -34.0), Vector3(42.0, 7.6, -34.0)]
	convoy.move_speed = 4.5
	plaza.add_child(convoy)
	_convoy_ref = convoy

	# 2 glowing 8.5m rarity loot beams in clear view on the plaza
	var loot_specs := [
		{"pos": Vector3(-2.5, 0.05, -10.0), "rarity": ProceduralWeaponData.Rarity.LEGENDARY},
		{"pos": Vector3(2.8, 0.05, -12.0), "rarity": ProceduralWeaponData.Rarity.EPIC},
	]
	for l_idx in range(loot_specs.size()):
		var ls: Dictionary = loot_specs[l_idx]
		var pickup := LootPickupScene.instantiate() as CoreLootPickup
		pickup.name = "PlazaLootBeam_%d" % l_idx
		var w := ProceduralWeaponGenerator.generate()
		w.rarity = int(ls["rarity"]) as ProceduralWeaponData.Rarity
		pickup.weapon = w
		pickup.position = ls["pos"]
		plaza.add_child(pickup)

	player.global_position = Vector3(0.0, 1.2, 2.0)
	player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	SignalBus.sector_loaded.emit("Neon Megacity Ruins", "neon_megacity_ruins", 6001, "neon_megacity_ruins")
	SignalBus.ai_log_message.emit("[OVERRIDE] Entered Neon Megacity Ruins. OMNI shares plummeting.")


func _apply_sunset_atmosphere() -> void:
	if world_env != null and world_env.environment != null:
		var env := world_env.environment
		env.background_mode = Environment.BG_SKY
		env.background_energy_multiplier = 0.62
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 0.78
		env.sdfgi_enabled = true
		env.ssao_enabled = true
		env.glow_enabled = true
		env.glow_intensity = 0.6
		env.glow_bloom = 0.12
		env.glow_hdr_threshold = 1.1
		env.fog_enabled = true
		env.fog_light_color = Color(1.0, 0.52, 0.24)
		env.fog_density = 0.0055
		env.fog_sky_affect = 0.0
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.007
		env.volumetric_fog_albedo = Color(1.0, 0.54, 0.24)
		env.volumetric_fog_sky_affect = 0.0
		if ResourceLoader.exists(SUNSET_HDRI_PATH):
			var tex := ResourceLoader.load(SUNSET_HDRI_PATH)
			if tex is Texture2D:
				var sky := Sky.new()
				var pmat := PanoramaSkyMaterial.new()
				pmat.panorama = tex as Texture2D
				sky.sky_material = pmat
				env.sky = sky
	if sun != null:
		sun.light_color = Color(1.0, 0.549, 0.259) # #ff8c42
		sun.light_energy = 1.25


func _apply_shader_recursive(node: Node, shader_mat: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = shader_mat
	for child in node.get_children():
		_apply_shader_recursive(child, shader_mat)


func _ground_on_y0(node: Node3D) -> void:
	var has_bounds := false
	var min_y := 0.0
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb := mi.mesh.get_aabb()
				var bottom := aabb.position.y + mi.position.y
				if not has_bounds or bottom < min_y:
					min_y = bottom
					has_bounds = true
		for child in cur.get_children():
			stack.append(child)
	if has_bounds:
		node.position.y -= min_y * node.scale.y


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
