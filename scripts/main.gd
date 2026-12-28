extends Node3D

## Thin WorldHost that mounts mod-loaded maps or deterministic procedural sectors into WorldContainer.

const CampaignRunnerScript = preload("res://core/narrative/campaign_runner.gd")
const SkillTreeScript = preload("res://core/progression/skill_tree.gd")
const SkillTreeUIScene: PackedScene = preload("res://core/ui/skill_tree_ui.tscn")
const ModManagerUIScene: PackedScene = preload("res://core/ui/mod_manager_ui.tscn")
const WorldMapUIScene: PackedScene = preload("res://core/ui/war_room_map.tscn")
const CodexAchievementsScript = preload("res://core/progression/codex_achievements.gd")
const WorkbenchUIScene: PackedScene = preload("res://core/ui/workbench_ui.tscn")
const WeaponWorkbenchScript = preload("res://core/combat/weapon_workbench.gd")
const DialogueUIScene: PackedScene = preload("res://core/ui/dialogue_ui.tscn")
const PauseMenuScript = preload("res://core/ui/pause_menu.gd")
const TutorialHUDScript = preload("res://core/ui/tutorial_hud.gd")
const CommsBannerScript = preload("res://core/ui/comms_banner.gd")
const MissionManagerScript = preload("res://core/missions/mission_manager.gd")
const GovernorNPCScene: PackedScene = preload("res://core/npcs/governor_npc.tscn")
const StateMapBuilderScript = preload("res://core/world/state_map_builder.gd")
const HoverBikeScene: PackedScene = preload("res://core/vehicles/hover_bike.tscn")
const VehicleSelectorUIScript = preload("res://core/vehicles/vehicle_selector_ui.gd")
const VehiclePadScript = preload("res://core/vehicles/vehicle_pad.gd")
const SidekickAIScript = preload("res://core/companions/sidekick_ai.gd")
const CutsceneDirectorScript = preload("res://core/cutscenes/cutscene_director.gd")
const VideoCutscenePlayerScript = preload("res://core/cutscenes/video_cutscene_player.gd")
const ChaosEventsManagerScript = preload("res://core/world/chaos_events.gd")
const WackyGadgetsScript = preload("res://core/combat/wacky_gadgets.gd")
const CombatVFX = preload("res://core/combat/combat_vfx.gd")
const AirSupportManagerScript = preload("res://core/combat/air_support_manager.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
const LootCrateScript = preload("res://core/world/loot_crate.gd")
const UplinkZoneScript = preload("res://core/narrative/uplink_zone.gd")
const ConvoyHaulerScript = preload("res://core/narrative/convoy_hauler.gd")
const EnemyBaseScript = preload("res://core/enemies/enemy_base.gd")
const TutorialHarvesterShowcaseScript = preload("res://core/enemies/tutorial_harvester_showcase.gd")
const CorporateHeatManagerScript = preload("res://core/world/corporate_heat_manager.gd")
const MegacorpMarketScript = preload("res://core/economy/megacorp_market.gd")
const MarketTerminalUISceneScript = preload("res://core/ui/market_terminal_ui.gd")
const HeistManagerScript = preload("res://core/missions/heist_manager.gd")
const HeistPlanningUIScript = preload("res://core/ui/heist_planning_ui.gd")
const SafehouseManagerScript = preload("res://core/world/safehouse_manager.gd")
const HoverBikeRaceScript = preload("res://core/world/hover_bike_race.gd")
const BountyBoardScript = preload("res://core/world/bounty_board.gd")
const ReconDroneScript = preload("res://core/player/recon_drone.gd")
const PhotoModeScript = preload("res://core/ui/photo_mode.gd")
const ScrapyardHubScript = preload("res://core/world/scrapyard_hub.gd")
const HarvesterGauntletScript = preload("res://core/modes/harvester_gauntlet.gd")
const TacticalSiegeArenaScript = preload("res://core/modes/rts_siege/tactical_siege_arena.gd")
const TrafficManagerScript = preload("res://core/world/traffic_manager.gd")
const StreetEncountersScript = preload("res://core/world/street_encounters.gd")
const NpcCrowdManagerScript = preload("res://core/npcs/npc_crowd_manager.gd")
const NpcInteractionBarScript = preload("res://core/ui/npc_interaction_bar.gd")
const OllamaBanterClientScript = preload("res://core/ai/ollama_banter_client.gd")
const PirateRadioScript = preload("res://core/audio/pirate_radio.gd")
const GattoFeedUIScript = preload("res://core/ui/gatto_feed_ui.gd")
const LandmarkInfoUIScript = preload("res://core/ui/landmark_info_ui.gd")
const InteriorActivitiesScript = preload("res://core/world/interior_activities.gd")
const AtmosphereWeatherManagerScript = preload("res://core/world/atmosphere_weather_manager.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const RadialWheelUIScript = preload("res://core/ui/radial_wheel_ui.gd")
const FactionReputationScript = preload("res://core/rpg/faction_reputation.gd")
const GlbModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const SUNSET_HDRI_PATH := "res://packs/base_campaign/assets/environments/hdri/industrial_sunset_puresky_2k.exr"
const CLEAR_SKY_HDRI_PATH := "res://packs/base_campaign/assets/environments/hdri/syferfontein_0d_clear_puresky_2k.exr"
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
var codex_achievements: Node = null
var skill_tree_ui: CanvasLayer = null
var mod_manager_ui: CanvasLayer = null
var world_map_ui: CanvasLayer = null
var workbench: WeaponWorkbench = null
var workbench_ui: CanvasLayer = null
var mission_manager: MissionManager = null
var dialogue_ui: DialogueUI = null
var pause_menu: CanvasLayer = null
var tutorial_hud: CanvasLayer = null
var comms_banner: CanvasLayer = null
var corporate_heat_manager: Node = null
var megacorp_market: MegacorpMarket = null
var market_terminal_ui: CanvasLayer = null
var heist_manager: Node = null
var heist_planning_ui: CanvasLayer = null
var safehouse_manager: Node = null
var recon_drone: Node3D = null
var photo_mode: CanvasLayer = null
var vehicle_selector_ui: CanvasLayer = null
var active_sidekick: Node3D = null
var cutscene_director: Node = null
var video_cutscene_player: CanvasLayer = null
var chaos_events: Node = null
var wacky_gadgets: Node = null
var air_support_manager: Node3D = null
var traffic_manager: Node3D = null
var street_encounters: Node3D = null
var npc_crowd_manager: Node3D = null
var npc_interaction_bar: CanvasLayer = null
var ollama_banter_client: Node = null
var pirate_radio: Node = null
var gatto_feed_ui: CanvasLayer = null
var landmark_info_ui: CanvasLayer = null
var atmosphere_weather_manager: Node3D = null
var gamepad_input_manager: Node = null
var radial_wheel_ui: CanvasLayer = null
var faction_reputation: Node = null
var _tutorial_aggro_pause_node: Node = null
var _active_governor: GovernorNPC = null
var _active_zones: Dictionary = {}
var _active_hub_id: String = "nyc_spire"
var _active_region_banner: String = "BREACH PLAZA // INTERCEPT CONVOY"
var _omni_stock_price: float = 94.20
var _stock_billboard: Node3D = null
var _minimap_timer: float = 0.0
var _convoy_ref: Node3D = null
var _showcase_tier: int = 0
var _active_showcase_parent: Node3D = null
var _active_showcase_node: Node3D = null
var _active_mode: String = "world" # "world" | "scrapyard_hub" | "harvester_gauntlet" | "tactical_siege"
var _active_hub_node: Node3D = null
var _active_gauntlet_node: Node3D = null
var _active_siege_node: Node3D = null
var _war_room_from_main_menu: bool = false


func _ready() -> void:
	if hud.has_method("set_prompt"):
		player.interaction_prompt_changed.connect(hud.set_prompt)
	player.interaction_triggered.connect(_on_interaction_triggered)
	if player.has_signal("player_stats_changed"):
		player.player_stats_changed.connect(_on_player_stats_changed)
	if player.has_signal("camera_view_changed") and hud.has_method("set_camera_mode_display"):
		player.camera_view_changed.connect(func(mode_idx: int, shoulder_sign: float) -> void:
			hud.call("set_camera_mode_display", mode_idx, shoulder_sign, true)
		)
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

	world_map_ui = WorldMapUIScene.instantiate() as CanvasLayer
	world_map_ui.name = "WorldMapUI"
	if "handle_hotkey_internally" in world_map_ui:
		world_map_ui.handle_hotkey_internally = false
	add_child(world_map_ui)
	if world_map_ui.has_method("set_open"):
		world_map_ui.call("set_open", false)
	else:
		world_map_ui.visible = false
	if world_map_ui.has_signal("fast_travel_requested"):
		world_map_ui.connect("fast_travel_requested", _on_fast_travel_requested)
	if world_map_ui.has_signal("fast_travel_target_requested"):
		world_map_ui.connect("fast_travel_target_requested", _on_fast_travel_target_requested)
	if world_map_ui.has_signal("scrapyard_hub_requested"):
		world_map_ui.connect("scrapyard_hub_requested", enter_scrapyard_hub)
	if world_map_ui.has_signal("market_requested"):
		world_map_ui.connect("market_requested", open_market_terminal)
	if world_map_ui.has_signal("heist_board_requested"):
		world_map_ui.connect("heist_board_requested", open_heist_planning_board)
	if world_map_ui.has_signal("gatto_feed_requested"):
		world_map_ui.connect("gatto_feed_requested", _toggle_gatto_feed)
	if world_map_ui.has_signal("tactical_siege_requested"):
		world_map_ui.connect("tactical_siege_requested", enter_tactical_siege)
	if world_map_ui.has_signal("map_toggled"):
		world_map_ui.connect("map_toggled", _on_world_map_toggled)

	workbench = WeaponWorkbenchScript.new()
	workbench.name = "WeaponWorkbench"
	add_child(workbench)
	workbench_ui = WorkbenchUIScene.instantiate() as CanvasLayer
	workbench_ui.name = "WorkbenchUI"
	if "handle_hotkey_internally" in workbench_ui:
		workbench_ui.handle_hotkey_internally = false
	workbench_ui.visible = false
	add_child(workbench_ui)
	if workbench_ui.has_method("bind_workbench"):
		workbench_ui.call("bind_workbench", workbench)

	if SaveManager != null and SaveManager.has_method("bind_runtime"):
		SaveManager.bind_runtime(player, skill_tree, campaign_runner)

	faction_reputation = FactionReputationScript.new()
	faction_reputation.name = "FactionReputation"
	add_child(faction_reputation)

	codex_achievements = CodexAchievementsScript.new()
	codex_achievements.name = "CodexAchievements"
	add_child(codex_achievements)
	if codex_achievements.has_method("bind_runtime"):
		codex_achievements.call("bind_runtime", player, hud)

	mission_manager = MissionManagerScript.new()
	mission_manager.name = "MissionManager"
	add_child(mission_manager)
	mission_manager.mission_state_changed.connect(_on_gov_mission_state_changed)
	mission_manager.stage_advanced.connect(_on_gov_mission_stage_advanced)
	mission_manager.sidekick_unlocked.connect(_on_sidekick_unlocked_cutscene)
	mission_manager.mission_completed.connect(_on_gov_mission_completed_cutscene)
	mission_manager.state_100_completed.connect(_on_state_100_completed)
	mission_manager.campaign_victory_50_states.connect(_on_campaign_victory_50_states)
	if SaveManager != null:
		if SaveManager.has_method("bind_mission_manager"):
			SaveManager.call("bind_mission_manager", mission_manager)
		else:
			SaveManager.set("_mission_manager", mission_manager)

	dialogue_ui = DialogueUIScene.instantiate() as DialogueUI
	dialogue_ui.name = "DialogueUI"
	add_child(dialogue_ui)
	dialogue_ui.accept_mission_pressed.connect(_on_accept_gov_mission)
	dialogue_ui.turn_in_mission_pressed.connect(_on_turn_in_gov_mission)

	pause_menu = PauseMenuScript.new()
	pause_menu.name = "PauseMenu"
	pause_menu.connect("war_room_map_requested", _toggle_world_map)
	if pause_menu.has_signal("gatto_feed_requested"):
		pause_menu.connect("gatto_feed_requested", _toggle_gatto_feed)
	if pause_menu.has_signal("scrapyard_hub_requested"):
		pause_menu.connect("scrapyard_hub_requested", enter_scrapyard_hub)
	if pause_menu.has_signal("sidekick_selected"):
		pause_menu.connect("sidekick_selected", set_active_sidekick)
	if pause_menu.has_signal("restart_mission_requested"):
		pause_menu.connect("restart_mission_requested", _on_restart_mission_requested)
	if pause_menu.has_signal("reset_all_missions_requested"):
		pause_menu.connect("reset_all_missions_requested", _on_reset_all_missions_requested)
	if pause_menu.has_signal("resumed"):
		pause_menu.connect("resumed", _on_pause_resumed)
	add_child(pause_menu)

	tutorial_hud = TutorialHUDScript.new()
	tutorial_hud.name = "TutorialHUD"
	add_child(tutorial_hud)
	tutorial_hud.connect("skip_to_state_selector_requested", _open_starting_state_selector)
	tutorial_hud.connect("tutorial_step_completed", _on_tutorial_step_completed)
	tutorial_hud.connect("tutorial_completed", _open_starting_state_selector)

	comms_banner = CommsBannerScript.new()
	comms_banner.name = "CommsBanner"
	add_child(comms_banner)

	corporate_heat_manager = CorporateHeatManagerScript.new()
	corporate_heat_manager.name = "CorporateHeatManager"
	add_child(corporate_heat_manager)

	megacorp_market = MegacorpMarketScript.new() as MegacorpMarket
	megacorp_market.name = "MegacorpMarket"
	add_child(megacorp_market)
	if SaveManager != null and SaveManager.has_method("get_market_state"):
		megacorp_market.from_save_dict(SaveManager.get_market_state())
	_omni_stock_price = megacorp_market.get_price("OMNI")

	market_terminal_ui = MarketTerminalUISceneScript.new() as CanvasLayer
	market_terminal_ui.name = "MarketTerminalUI"
	add_child(market_terminal_ui)
	market_terminal_ui.call("bind_market", megacorp_market)

	heist_manager = HeistManagerScript.new() as Node
	heist_manager.name = "HeistManager"
	add_child(heist_manager)
	heist_manager.call("bind_dependencies", corporate_heat_manager, megacorp_market)
	heist_manager.connect("heist_travel_requested", _on_heist_travel_requested)

	heist_planning_ui = HeistPlanningUIScript.new() as CanvasLayer
	heist_planning_ui.name = "HeistPlanningUI"
	add_child(heist_planning_ui)
	heist_planning_ui.connect("launch_heist_requested", _on_launch_heist_requested)

	safehouse_manager = SafehouseManagerScript.new() as Node
	safehouse_manager.name = "SafehouseManager"
	add_child(safehouse_manager)
	safehouse_manager.call("bind_heat_manager", corporate_heat_manager)
	safehouse_manager.connect("market_requested", open_market_terminal)
	safehouse_manager.connect("heist_board_requested", open_heist_planning_board)
	safehouse_manager.connect("sidekick_selector_requested", open_hub_sidekick_selector)

	recon_drone = ReconDroneScript.new() as Node3D
	recon_drone.name = "ReconDrone"
	add_child(recon_drone)
	if recon_drone.has_method("bind_player"):
		recon_drone.call("bind_player", player)

	photo_mode = PhotoModeScript.new() as CanvasLayer
	photo_mode.name = "PhotoMode"
	add_child(photo_mode)

	vehicle_selector_ui = VehicleSelectorUIScript.new() as CanvasLayer
	vehicle_selector_ui.name = "VehicleSelectorUI"
	add_child(vehicle_selector_ui)
	if vehicle_selector_ui.has_signal("vehicle_selected"):
		vehicle_selector_ui.connect("vehicle_selected", _on_vehicle_selected)

	cutscene_director = CutsceneDirectorScript.new()
	cutscene_director.name = "CutsceneDirector"
	add_child(cutscene_director)

	video_cutscene_player = VideoCutscenePlayerScript.new()
	video_cutscene_player.name = "VideoCutscenePlayer"
	add_child(video_cutscene_player)

	chaos_events = ChaosEventsManagerScript.new()
	chaos_events.name = "ChaosEventsManager"
	add_child(chaos_events)

	wacky_gadgets = WackyGadgetsScript.new()
	wacky_gadgets.name = "WackyGadgets"
	add_child(wacky_gadgets)

	air_support_manager = AirSupportManagerScript.new() as Node3D
	air_support_manager.name = "AirSupportManager"
	add_child(air_support_manager)
	if air_support_manager.has_method("bind_runtime"):
		air_support_manager.call("bind_runtime", player, hud, comms_banner)

	traffic_manager = TrafficManagerScript.new() as Node3D
	traffic_manager.name = "TrafficManager"
	add_child(traffic_manager)

	street_encounters = StreetEncountersScript.new() as Node3D
	street_encounters.name = "StreetEncounters"
	add_child(street_encounters)

	ollama_banter_client = OllamaBanterClientScript.new()
	ollama_banter_client.name = "OllamaBanterClient"
	add_child(ollama_banter_client)

	npc_crowd_manager = NpcCrowdManagerScript.new() as Node3D
	npc_crowd_manager.name = "NpcCrowdManager"
	add_child(npc_crowd_manager)

	npc_interaction_bar = NpcInteractionBarScript.new() as CanvasLayer
	npc_interaction_bar.name = "NpcInteractionBar"
	add_child(npc_interaction_bar)

	pirate_radio = PirateRadioScript.new()
	pirate_radio.name = "PirateRadio"
	add_child(pirate_radio)
	if pirate_radio.has_method("bind_dependencies"):
		pirate_radio.call("bind_dependencies", hud, megacorp_market, corporate_heat_manager, ollama_banter_client, mission_manager)

	gatto_feed_ui = GattoFeedUIScript.new() as CanvasLayer
	gatto_feed_ui.name = "GattoFeedUI"
	add_child(gatto_feed_ui)
	if gatto_feed_ui.has_method("bind_dependencies"):
		gatto_feed_ui.call("bind_dependencies", megacorp_market, mission_manager)
	if gatto_feed_ui.has_signal("ticker_headline_posted") and hud != null and hud.has_method("show_gatto_feed_ticker"):
		gatto_feed_ui.connect("ticker_headline_posted", func(headline: String, accent_col: Color) -> void:
			hud.call("show_gatto_feed_ticker", headline, accent_col)
		)

	atmosphere_weather_manager = AtmosphereWeatherManagerScript.new() as Node3D
	atmosphere_weather_manager.name = "AtmosphereWeatherManager"
	add_child(atmosphere_weather_manager)
	if atmosphere_weather_manager.has_method("bind_scene_refs"):
		atmosphere_weather_manager.call("bind_scene_refs", world_env, sun, player, hud)

	gamepad_input_manager = GamepadInputManagerScript.new()
	gamepad_input_manager.name = "GamepadInputManager"
	add_child(gamepad_input_manager)

	radial_wheel_ui = RadialWheelUIScript.new() as CanvasLayer
	radial_wheel_ui.name = "RadialWheelUI"
	add_child(radial_wheel_ui)

	landmark_info_ui = LandmarkInfoUIScript.new() as CanvasLayer
	landmark_info_ui.name = "LandmarkInfoUI"
	add_child(landmark_info_ui)
	landmark_info_ui.connect("plaque_opened", func(_id: String) -> void:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	)
	landmark_info_ui.connect("plaque_closed", func() -> void:
		if not is_overlay_open():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)

	AssetResolver.print_model_diagnostics()
	var pending_mode: String = str(SaveManager.pending_start_mode) if SaveManager != null else "normal"
	var has_resume_target := (
		SaveManager != null
		and pending_mode == "resume"
		and not SaveManager.pending_restore_player_state.is_empty()
	)
	var defer_world_load := (
		pending_mode in ["war_room", "state_select", "scrapyard_hub", "harvester_gauntlet", "tactical_siege"]
		or has_resume_target
	)
	if not defer_world_load:
		_upgrade_megastructure_spire()
		_spawn_active_sidekick()
		_load_neon_megacity_plaza()
	elif pending_mode == "war_room" or pending_mode == "state_select":
		if player != null and is_instance_valid(player):
			player.set_physics_process(false)
			player.visible = false
		if hud != null and is_instance_valid(hud):
			hud.visible = false
	_sync_hud_from_player()
	_apply_pending_start_mode()


func _process(delta: float) -> void:
	if megacorp_market != null and is_instance_valid(megacorp_market):
		_omni_stock_price = megacorp_market.get_price("OMNI")
	else:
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
	if hud.has_method("set_camera_mode_display") and player.has_method("get_camera_mode"):
		var cam_mode: int = int(player.call("get_camera_mode"))
		var shoulder_sign: float = float(player.call("get_camera_shoulder_sign")) if player.has_method("get_camera_shoulder_sign") else 1.0
		hud.call("set_camera_mode_display", cam_mode, shoulder_sign, false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quick_save") or (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (((event as InputEventKey).keycode if (event as InputEventKey).keycode != 0 else (event as InputEventKey).physical_keycode) == KEY_F5)):
		if not _is_cutscene_playing():
			_handle_quick_save()
			if get_viewport():
				get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("quick_load") or (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (((event as InputEventKey).keycode if (event as InputEventKey).keycode != 0 else (event as InputEventKey).physical_keycode) == KEY_F9)):
		if not _is_cutscene_playing():
			_handle_quick_load()
			if get_viewport():
				get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_war_room_map"):
		_toggle_world_map()
		if get_viewport():
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("gamepad_radial_wheel"):
		if not is_overlay_open() and radial_wheel_ui != null and radial_wheel_ui.has_method("open_wheel"):
			radial_wheel_ui.call("open_wheel")
			if get_viewport():
				get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("gamepad_vehicle_selector"):
		if not is_overlay_open():
			toggle_vehicle_selector()
			if get_viewport():
				get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("gamepad_dpad_left") or event.is_action_pressed("gamepad_dpad_right"):
		if not is_overlay_open():
			var dir := -1 if event.is_action_pressed("gamepad_dpad_left") else 1
			if pirate_radio != null and bool(pirate_radio.get("is_mounted")) and pirate_radio.has_method("cycle_station"):
				pirate_radio.call("cycle_station", dir)
			elif wacky_gadgets != null and wacky_gadgets.has_method("cycle_gadget"):
				wacky_gadgets.call("cycle_gadget")
			if get_viewport():
				get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("gamepad_gatto_feed"):
		_toggle_gatto_feed()
		if get_viewport():
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("gamepad_pause"):
		if pause_menu != null:
			if pause_menu.visible:
				if not pause_menu.is_settings_open():
					pause_menu.close_pause()
			else:
				pause_menu.open_pause()
			if get_viewport():
				get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var code := key_event.keycode if key_event.keycode != 0 else key_event.physical_keycode
	if code == KEY_N:
		_toggle_world_map()
		if get_viewport():
			get_viewport().set_input_as_handled()
	elif code == KEY_B or code == KEY_I:
		_toggle_workbench()
		if get_viewport():
			get_viewport().set_input_as_handled()
	elif code == KEY_H:
		if hud != null and hud.has_method("toggle_controls_help"):
			hud.call("toggle_controls_help")
		if get_viewport():
			get_viewport().set_input_as_handled()
	elif code == KEY_V:
		if _active_mode == "tactical_siege" and _active_siege_node != null and is_instance_valid(_active_siege_node) and _active_siege_node.has_method("toggle_view_mode"):
			_active_siege_node.call("toggle_view_mode")
		elif recon_drone != null and recon_drone.has_method("toggle_deploy"):
			recon_drone.call("toggle_deploy")
		if get_viewport():
			get_viewport().set_input_as_handled()
	elif code == KEY_P:
		if photo_mode != null and photo_mode.has_method("toggle_photo_mode"):
			photo_mode.call("toggle_photo_mode")
		if get_viewport():
			get_viewport().set_input_as_handled()
	elif code == KEY_T:
		if not is_overlay_open() and wacky_gadgets != null and wacky_gadgets.has_method("throw_active_gadget"):
			wacky_gadgets.call("throw_active_gadget")
			if get_viewport():
				get_viewport().set_input_as_handled()
	elif code == KEY_Z:
		if not is_overlay_open() and wacky_gadgets != null and wacky_gadgets.has_method("cycle_gadget"):
			wacky_gadgets.call("cycle_gadget")
			if get_viewport():
				get_viewport().set_input_as_handled()
	elif code == KEY_J and not key_event.shift_pressed:
		_toggle_gatto_feed()
		if get_viewport():
			get_viewport().set_input_as_handled()
	elif code == KEY_F8:
		if AudioManager != null and AudioManager.has_method("toggle_music_mute"):
			var muted := bool(AudioManager.toggle_music_mute())
			var msg := "Music: MUTED" if muted else "Music: ON"
			SignalBus.ai_log_message.emit(msg)
			if hud != null and hud.has_method("show_toast"):
				hud.call("show_toast", msg)
		if get_viewport():
			get_viewport().set_input_as_handled()
	elif code == KEY_ESCAPE:
		if _active_mode == "tactical_siege" and _active_siege_node != null and is_instance_valid(_active_siege_node) and _active_siege_node.has_method("handle_escape"):
			if bool(_active_siege_node.call("handle_escape")):
				if get_viewport():
					get_viewport().set_input_as_handled()
				return
		if _is_world_map_open() and _war_room_from_main_menu:
			_war_room_from_main_menu = false
			if world_map_ui != null and world_map_ui.has_method("set_return_to_menu_mode"):
				world_map_ui.call("set_return_to_menu_mode", false)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			if get_viewport():
				get_viewport().set_input_as_handled()
			CombatVFX.restore_time_scale()
			CombatVFX.clear_pools()
			get_tree().change_scene_to_file("res://core/ui/main_menu.tscn")
		elif (market_terminal_ui != null and market_terminal_ui.visible) or (heist_planning_ui != null and heist_planning_ui.visible) or (gatto_feed_ui != null and gatto_feed_ui.visible) or (safehouse_manager != null and safehouse_manager.is_menu_open()) or (_active_hub_node != null and is_instance_valid(_active_hub_node) and _active_hub_node.has_method("is_popup_open") and bool(_active_hub_node.call("is_popup_open"))) or _is_world_map_open() or (workbench_ui != null and workbench_ui.visible) or (skill_tree_ui != null and skill_tree_ui.visible) or (mod_manager_ui != null and mod_manager_ui.visible):
			_close_overlay_set()
			_release_tutorial_aggro_pause()
			call_deferred("_recapture_mouse_if_gameplay")
			if get_viewport():
				get_viewport().set_input_as_handled()
		elif pause_menu != null:
			if pause_menu.visible:
				if not pause_menu.is_settings_open():
					pause_menu.close_pause()
			else:
				pause_menu.open_pause()
			if get_viewport():
				get_viewport().set_input_as_handled()


func _is_cutscene_playing() -> bool:
	return (
		(video_cutscene_player != null and bool(video_cutscene_player.get("is_playing")))
		or (cutscene_director != null and bool(cutscene_director.get("is_playing")))
	)


func _show_hud_toast(message: String, duration: float = 3.2) -> void:
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", message, duration)
	SignalBus.ai_log_message.emit(message)


func _handle_quick_save() -> void:
	if SaveManager == null or not SaveManager.has_method("save_to_slot"):
		return
	SaveManager.current_hub_id = _active_hub_id
	var ok := bool(SaveManager.call("save_to_slot", "quicksave", "Quick Save"))
	var state_label := str(SaveManager.call("get_state_display_name", _active_hub_id)) if SaveManager.has_method("get_state_display_name") else _active_hub_id
	if ok:
		_show_hud_toast("Quick Saved — %s" % state_label, 3.0)
	else:
		_show_hud_toast("Quick Save failed", 3.0)


func _handle_quick_load() -> void:
	if not restore_from_save_slot("quicksave"):
		_show_hud_toast("No Quick Save found", 3.0)


func _trigger_autosave() -> void:
	if SaveManager == null or not SaveManager.has_method("save_to_slot"):
		return
	SaveManager.current_hub_id = _active_hub_id
	SaveManager.call("save_to_slot", "autosave", "Auto Save")


func _force_dismount_player_vehicles() -> void:
	if not is_inside_tree() or player == null:
		return
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v != null and is_instance_valid(v) and v.get("_rider") == player and v.has_method("force_dismount"):
			v.call("force_dismount")


func restore_from_save_slot(slot_id: String) -> bool:
	if SaveManager == null or not SaveManager.has_method("load_from_slot"):
		return false
	var path := str(SaveManager.call("get_slot_path", slot_id)) if SaveManager.has_method("get_slot_path") else ""
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	if not bool(SaveManager.call("load_from_slot", slot_id)):
		_show_hud_toast("Failed to load save", 3.0)
		return false
	var slot_name := str(SaveManager.call("get_slot_display_name", slot_id)) if SaveManager.has_method("get_slot_display_name") else slot_id
	if SaveManager.has_method("bind_mission_manager") and mission_manager != null:
		SaveManager.call("bind_mission_manager", mission_manager)
	if codex_achievements != null and codex_achievements.has_method("sync_from_save"):
		codex_achievements.call("sync_from_save", false)
	if SaveManager.has_method("get_selected_sidekick"):
		set_active_sidekick(str(SaveManager.call("get_selected_sidekick")), false)
	if pause_menu != null and pause_menu.visible:
		pause_menu.close_pause()
	_close_overlay_set()
	var state: Dictionary = SaveManager.pending_restore_player_state.duplicate(true)
	SaveManager.pending_restore_player_state = {}
	if not state.is_empty():
		_restore_player_state_from_dict(state, "Loaded: %s" % slot_name)
	else:
		_sync_hud_from_player()
		_update_minimap_and_ticker()
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_show_hud_toast("Loaded: %s" % slot_name, 3.0)
	return true


func _restore_player_state_from_dict(state: Dictionary, toast_text: String = "") -> void:
	_force_dismount_player_vehicles()
	_release_tutorial_aggro_pause()
	if tutorial_hud != null and tutorial_hud.has_method("stop_tutorial"):
		tutorial_hud.call("stop_tutorial")
	var saved_hub_id := str(state.get("hub_id", "nyc_spire")).strip_edges()
	if saved_hub_id.is_empty():
		saved_hub_id = "nyc_spire"
	if saved_hub_id == "scrapyard_hub" or saved_hub_id == "harvester_gauntlet":
		enter_scrapyard_hub(false)
	elif saved_hub_id == "nyc_spire":
		_perform_fast_travel("nyc_spire", Vector2.ZERO, false)
	elif not USWorldMap.get_hub(saved_hub_id).is_empty():
		_perform_fast_travel(saved_hub_id, Vector2.ZERO, false)
	else:
		_perform_fast_travel("nyc_spire", Vector2.ZERO, false)
		saved_hub_id = "nyc_spire"

	var pos_v: Variant = state.get("position", [])
	if pos_v is Array and (pos_v as Array).size() >= 3:
		var pa := pos_v as Array
		var target_pos := Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
		if saved_hub_id != "nyc_spire" and saved_hub_id != "scrapyard_hub" and saved_hub_id != "harvester_gauntlet":
			var hub: Dictionary = USWorldMap.get_hub(saved_hub_id)
			var hub_wp: Vector2 = hub.get("world_pos", Vector2.ZERO) as Vector2
			var sampled_h := USWorldMap.get_height(hub_wp.x + target_pos.x, hub_wp.y + target_pos.z)
			target_pos.y = maxf(target_pos.y, sampled_h + 0.5)
		else:
			target_pos.y = maxf(target_pos.y, 0.5)
		_warp_player_and_sidekick_safely(target_pos)

	if player != null and is_instance_valid(player):
		player.rotation.y = float(state.get("yaw", player.rotation.y))
		var hc = player.get("health_component")
		if hc != null:
			if state.has("hp"):
				hc.current_health = clampf(float(state.get("hp", hc.max_health)), 1.0, hc.max_health)
			if state.has("shield"):
				hc.current_shield = clampf(float(state.get("shield", hc.max_shield)), 0.0, hc.max_shield)
		if player.has_method("reset_spawn_invulnerability"):
			player.call("reset_spawn_invulnerability", 2.0)

	if SaveManager != null:
		SaveManager.current_hub_id = _active_hub_id
	_sync_hud_from_player()
	_update_minimap_and_ticker()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not toast_text.is_empty():
		_show_hud_toast(toast_text, 3.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		if is_inside_tree() and not is_overlay_open():
			call_deferred("_recapture_mouse_if_gameplay")


func _recapture_mouse_if_gameplay() -> void:
	if not is_inside_tree() or is_overlay_open():
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	call_deferred("_apply_mouse_capture_if_gameplay")


func _apply_mouse_capture_if_gameplay() -> void:
	if is_inside_tree() and not is_overlay_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_pause_resumed() -> void:
	call_deferred("_recapture_mouse_if_gameplay")


func is_in_starting_plaza() -> bool:
	return _active_mode == "world" and _active_hub_id == "nyc_spire"


func is_tutorial_active() -> bool:
	if tutorial_hud != null and is_instance_valid(tutorial_hud) and bool(tutorial_hud.get("is_active")):
		return true
	return _tutorial_aggro_pause_node != null and is_instance_valid(_tutorial_aggro_pause_node)


func is_governor_mission_active() -> bool:
	if mission_manager == null or not is_instance_valid(mission_manager):
		return false
	return not mission_manager.active_hub_id.is_empty() and not mission_manager.active_mission.is_empty()


func is_heist_active() -> bool:
	if heist_manager == null or not is_instance_valid(heist_manager):
		return false
	return bool(heist_manager.get("is_active"))


func is_overlay_open() -> bool:
	return (
		(video_cutscene_player != null and bool(video_cutscene_player.get("is_playing")))
		or (cutscene_director != null and bool(cutscene_director.get("is_playing")))
		or (pause_menu != null and pause_menu.visible)
		or (vehicle_selector_ui != null and vehicle_selector_ui.visible)
		or (npc_interaction_bar != null and npc_interaction_bar.visible)
		or (_active_hub_node != null and is_instance_valid(_active_hub_node) and _active_hub_node.has_method("is_popup_open") and bool(_active_hub_node.call("is_popup_open")))
		or (_active_gauntlet_node != null and is_instance_valid(_active_gauntlet_node) and _active_gauntlet_node.has_method("is_overlay_open") and bool(_active_gauntlet_node.call("is_overlay_open")))
		or (_active_siege_node != null and is_instance_valid(_active_siege_node) and _active_siege_node.has_method("is_overlay_open") and bool(_active_siege_node.call("is_overlay_open")))
		or _is_world_map_open()
		or (workbench_ui != null and workbench_ui.visible)
		or (skill_tree_ui != null and skill_tree_ui.visible)
		or (mod_manager_ui != null and mod_manager_ui.visible)
		or (market_terminal_ui != null and market_terminal_ui.visible)
		or (heist_planning_ui != null and heist_planning_ui.visible)
		or (gatto_feed_ui != null and gatto_feed_ui.visible)
		or (landmark_info_ui != null and landmark_info_ui.visible)
		or InteriorActivitiesScript.is_any_overlay_open(get_tree())
		or (safehouse_manager != null and bool(safehouse_manager.call("is_menu_open")))
		or (air_support_manager != null and is_instance_valid(air_support_manager) and air_support_manager.has_method("is_selector_open") and bool(air_support_manager.call("is_selector_open")))
	)


func open_vehicle_selector() -> void:
	if vehicle_selector_ui == null:
		return
	var cur := str(player.call("get_selected_vehicle_type")) if (player != null and player.has_method("get_selected_vehicle_type")) else "hover_bike"
	_close_overlay_set()
	if vehicle_selector_ui.has_method("open_menu"):
		vehicle_selector_ui.call("open_menu", cur)


func toggle_vehicle_selector() -> void:
	if vehicle_selector_ui == null:
		return
	if vehicle_selector_ui.visible:
		if vehicle_selector_ui.has_method("close_menu"):
			vehicle_selector_ui.call("close_menu")
		else:
			vehicle_selector_ui.visible = false
	else:
		open_vehicle_selector()


func _on_vehicle_selected(vehicle_id: String) -> void:
	if player != null and player.has_method("summon_vehicle"):
		player.call("summon_vehicle", vehicle_id)


func _spawn_active_sidekick() -> void:
	var sid := "scrapjaw"
	if SaveManager != null and SaveManager.has_method("get_selected_sidekick"):
		sid = str(SaveManager.call("get_selected_sidekick"))
	set_active_sidekick(sid)


func set_active_sidekick(sidekick_id: String, persist: bool = true) -> void:
	var clean_id := sidekick_id.to_lower().strip_edges()
	if SaveManager != null and SaveManager.has_method("is_sidekick_unlocked"):
		if not bool(SaveManager.call("is_sidekick_unlocked", clean_id)):
			clean_id = str(SaveManager.call("get_selected_sidekick")) if SaveManager.has_method("get_selected_sidekick") else "scrapjaw"
	if SaveManager != null and SaveManager.has_method("set_selected_sidekick"):
		SaveManager.call("set_selected_sidekick", clean_id)
		if persist and SaveManager.has_method("save_profile"):
			SaveManager.call("save_profile")
	if active_sidekick != null and is_instance_valid(active_sidekick):
		if active_sidekick.has_method("apply_archetype"):
			active_sidekick.call("apply_archetype", clean_id)
			return
		active_sidekick.queue_free()
		active_sidekick = null
	var sk := SidekickAIScript.new() as Node3D
	sk.name = "ActiveSidekick"
	sk.set("sidekick_id", clean_id)
	add_child(sk)
	if sk.has_method("bind_player") and player != null:
		sk.call("bind_player", player)
	active_sidekick = sk


func _is_world_map_open() -> bool:
	if world_map_ui == null:
		return false
	if "is_open" in world_map_ui:
		return bool(world_map_ui.get("is_open"))
	return world_map_ui.visible


func _exit_tree() -> void:
	if radial_wheel_ui != null and radial_wheel_ui.has_method("force_close"):
		radial_wheel_ui.call("force_close")
	CombatVFX.restore_time_scale()
	CombatVFX.clear_pools()
	GlbModelLoaderScript.clear_caches()


func _close_overlay_set() -> void:
	if radial_wheel_ui != null and radial_wheel_ui.has_method("force_close"):
		radial_wheel_ui.call("force_close")
	CombatVFX.restore_time_scale()
	if _active_hub_node != null and is_instance_valid(_active_hub_node) and _active_hub_node.has_method("close_popups"):
		_active_hub_node.call("close_popups")
	if world_map_ui != null:
		if world_map_ui.has_method("set_open"):
			world_map_ui.call("set_open", false)
		else:
			world_map_ui.visible = false
	if workbench_ui != null:
		workbench_ui.visible = false
	if skill_tree_ui != null:
		skill_tree_ui.visible = false
	if mod_manager_ui != null:
		mod_manager_ui.visible = false
	if market_terminal_ui != null:
		market_terminal_ui.visible = false
	if heist_planning_ui != null:
		heist_planning_ui.visible = false
	if gatto_feed_ui != null:
		gatto_feed_ui.visible = false
	InteriorActivitiesScript.cleanup_overlays(get_tree())
	if safehouse_manager != null and safehouse_manager.has_method("close_menu"):
		safehouse_manager.call("close_menu")
	if npc_interaction_bar != null and npc_interaction_bar.has_method("close_bar"):
		npc_interaction_bar.call("close_bar")


func _toggle_world_map() -> void:
	if world_map_ui == null:
		return
	var will_open := not _is_world_map_open()
	_close_overlay_set()
	if will_open:
		if tutorial_hud != null and tutorial_hud.has_method("mark_map_opened"):
			tutorial_hud.call("mark_map_opened")
		if world_map_ui.has_method("set_open"):
			world_map_ui.call("set_open", true)
		else:
			world_map_ui.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		call_deferred("_recapture_mouse_if_gameplay")


func _on_world_map_toggled(open_state: bool) -> void:
	if open_state:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif _war_room_from_main_menu:
		_war_room_from_main_menu = false
		if world_map_ui != null and world_map_ui.has_method("set_return_to_menu_mode"):
			world_map_ui.call("set_return_to_menu_mode", false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		CombatVFX.restore_time_scale()
		CombatVFX.clear_pools()
		get_tree().change_scene_to_file("res://core/ui/main_menu.tscn")
	else:
		_release_tutorial_aggro_pause()
		if not is_overlay_open():
			call_deferred("_recapture_mouse_if_gameplay")


func _apply_pending_start_mode() -> void:
	if player != null and player.has_method("reset_spawn_invulnerability"):
		player.call("reset_spawn_invulnerability", 3.0)
	if SaveManager == null:
		return
	var mode: String = str(SaveManager.pending_start_mode)
	var restore_state: Dictionary = SaveManager.pending_restore_player_state.duplicate(true)
	SaveManager.pending_start_mode = "normal"
	SaveManager.pending_starting_hub_id = ""
	SaveManager.pending_restore_player_state = {}
	if mode == "war_room" or mode == "state_select":
		call_deferred("_open_war_room_on_start")
	elif mode == "tutorial":
		_start_boot_camp_tutorial()
	elif mode == "scrapyard_hub":
		enter_scrapyard_hub(false)
	elif mode == "harvester_gauntlet":
		enter_harvester_gauntlet()
	elif mode == "tactical_siege":
		enter_tactical_siege("")
	elif mode == "resume":
		if not restore_state.is_empty():
			_restore_player_state_from_dict(restore_state, "")
		else:
			if SaveManager != null:
				SaveManager.current_hub_id = _active_hub_id
			_sync_hud_from_player()
			_update_minimap_and_ticker()
	else:
		_play_campaign_intro_cutscene()


func _open_war_room_on_start() -> void:
	if player != null and is_instance_valid(player):
		player.set_physics_process(false)
		player.visible = false
	if hud != null and is_instance_valid(hud):
		hud.visible = false
	if tutorial_hud != null and tutorial_hud.has_method("stop_tutorial"):
		tutorial_hud.call("stop_tutorial")
	if _tutorial_aggro_pause_node == null:
		_tutorial_aggro_pause_node = Node.new()
		_tutorial_aggro_pause_node.name = "TutorialAggroPause"
		_tutorial_aggro_pause_node.add_to_group("tutorial_aggro_paused")
		add_child(_tutorial_aggro_pause_node)
	_close_overlay_set()
	_war_room_from_main_menu = true
	if world_map_ui != null:
		if world_map_ui.has_method("set_starting_state_mode"):
			world_map_ui.call("set_starting_state_mode", false)
		if world_map_ui.has_method("set_return_to_menu_mode"):
			world_map_ui.call("set_return_to_menu_mode", true)
		if world_map_ui.has_method("set_top_tab"):
			world_map_ui.call("set_top_tab", "map")
		if world_map_ui.has_method("set_open"):
			world_map_ui.call("set_open", true)
		else:
			world_map_ui.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _ensure_world_actors_ready() -> void:
	if player != null and is_instance_valid(player):
		player.visible = true
		player.set_physics_process(true)
	if hud != null and is_instance_valid(hud):
		hud.visible = true
	_upgrade_megastructure_spire()
	if active_sidekick == null or not is_instance_valid(active_sidekick):
		_spawn_active_sidekick()


func enter_scrapyard_hub(trigger_autosave: bool = true) -> void:
	_ensure_world_actors_ready()
	_war_room_from_main_menu = false
	if world_map_ui != null and world_map_ui.has_method("set_return_to_menu_mode"):
		world_map_ui.call("set_return_to_menu_mode", false)
	_release_tutorial_aggro_pause()
	if tutorial_hud != null and tutorial_hud.has_method("stop_tutorial"):
		tutorial_hud.call("stop_tutorial")
	_close_overlay_set()
	if cutscene_director != null and cutscene_director.has_method("abort_cutscene"):
		cutscene_director.call("abort_cutscene", true)
	if video_cutscene_player != null and bool(video_cutscene_player.get("is_playing")) and video_cutscene_player.has_method("stop_video"):
		video_cutscene_player.call("stop_video")

	_clear_world()
	if traffic_manager != null and is_instance_valid(traffic_manager) and traffic_manager.has_method("clear_all"):
		traffic_manager.call("clear_all")
	if street_encounters != null and is_instance_valid(street_encounters) and street_encounters.has_method("clear_all"):
		street_encounters.call("clear_all")
	if npc_crowd_manager != null and is_instance_valid(npc_crowd_manager) and npc_crowd_manager.has_method("clear_all"):
		npc_crowd_manager.call("clear_all")
	if npc_interaction_bar != null and npc_interaction_bar.has_method("close_bar"):
		npc_interaction_bar.call("close_bar")
	if pirate_radio != null and is_instance_valid(pirate_radio) and pirate_radio.has_method("cleanup"):
		pirate_radio.call("cleanup")
	InteriorActivitiesScript.cleanup_overlays(get_tree())
	_active_mode = "scrapyard_hub"
	_active_hub_id = "scrapyard_hub"
	if SaveManager != null:
		SaveManager.current_hub_id = _active_hub_id
	_active_region_banner = "THE SCRAPYARD GARAGE // HOME BASE"
	if atmosphere_weather_manager != null and atmosphere_weather_manager.has_method("set_suspended"):
		atmosphere_weather_manager.call("set_suspended", true)
	_apply_sunset_atmosphere()

	var anchor := get_node_or_null("MegastructureAnchor") as Node3D
	if anchor != null:
		anchor.visible = false

	var hub := ScrapyardHubScript.new() as Node3D
	hub.name = "ScrapyardGarage"
	world_container.add_child(hub)
	_active_hub_node = hub

	if hub.has_signal("gauntlet_requested"):
		hub.connect("gauntlet_requested", enter_harvester_gauntlet)
	if hub.has_signal("war_room_map_requested"):
		hub.connect("war_room_map_requested", _toggle_world_map)
	if hub.has_signal("workbench_requested"):
		hub.connect("workbench_requested", open_hub_workbench)
	if hub.has_signal("skill_tree_requested"):
		hub.connect("skill_tree_requested", open_hub_skill_tree)
	if hub.has_signal("cosmetics_requested"):
		hub.connect("cosmetics_requested", open_hub_cosmetics)
	if hub.has_signal("sidekick_selector_requested"):
		hub.connect("sidekick_selector_requested", open_hub_sidekick_selector)
	if hub.has_signal("market_terminal_requested"):
		hub.connect("market_terminal_requested", open_market_terminal)
	if hub.has_signal("heist_board_requested"):
		hub.connect("heist_board_requested", open_heist_planning_board)
	if corporate_heat_manager != null and corporate_heat_manager.has_method("set_active_state"):
		corporate_heat_manager.call("set_active_state", "scrapyard_hub", "NY")
	if safehouse_manager != null:
		safehouse_manager.call("clear_safehouse")

	var sp: Vector3 = hub.get("spawn_point") if hub.get("spawn_point") is Vector3 else Vector3(0.0, 1.2, 11.5)
	_warp_player_and_sidekick_safely(sp)
	if player != null and player.has_method("reset_spawn_invulnerability"):
		player.call("reset_spawn_invulnerability", 2.0)
	if player != null and player.get("health_component") != null:
		var hc = player.health_component
		hc.current_health = hc.max_health
		hc.current_shield = hc.max_shield
		_sync_hud_from_player()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_minimap_and_ticker()
	if trigger_autosave:
		_trigger_autosave()
	SignalBus.sector_loaded.emit("The Scrapyard Garage", "scrapyard_hub", 1001, "scrapyard_garage")
	SignalBus.ai_log_message.emit("[OVERRIDE] Welcome home to The Scrapyard Garage.")


func enter_harvester_gauntlet() -> void:
	_ensure_world_actors_ready()
	_war_room_from_main_menu = false
	if world_map_ui != null and world_map_ui.has_method("set_return_to_menu_mode"):
		world_map_ui.call("set_return_to_menu_mode", false)
	_release_tutorial_aggro_pause()
	if tutorial_hud != null and tutorial_hud.has_method("stop_tutorial"):
		tutorial_hud.call("stop_tutorial")
	_close_overlay_set()
	if cutscene_director != null and cutscene_director.has_method("abort_cutscene"):
		cutscene_director.call("abort_cutscene", true)
	if video_cutscene_player != null and bool(video_cutscene_player.get("is_playing")) and video_cutscene_player.has_method("stop_video"):
		video_cutscene_player.call("stop_video")

	_clear_world()
	if traffic_manager != null and is_instance_valid(traffic_manager) and traffic_manager.has_method("clear_all"):
		traffic_manager.call("clear_all")
	if street_encounters != null and is_instance_valid(street_encounters) and street_encounters.has_method("clear_all"):
		street_encounters.call("clear_all")
	if npc_crowd_manager != null and is_instance_valid(npc_crowd_manager) and npc_crowd_manager.has_method("clear_all"):
		npc_crowd_manager.call("clear_all")
	if npc_interaction_bar != null and npc_interaction_bar.has_method("close_bar"):
		npc_interaction_bar.call("close_bar")
	if pirate_radio != null and is_instance_valid(pirate_radio) and pirate_radio.has_method("cleanup"):
		pirate_radio.call("cleanup")
	InteriorActivitiesScript.cleanup_overlays(get_tree())
	_active_mode = "harvester_gauntlet"
	_active_hub_id = "harvester_gauntlet"
	if SaveManager != null:
		SaveManager.current_hub_id = _active_hub_id
	_active_region_banner = "HARVESTER GAUNTLET // ENDLESS ARENA"
	if atmosphere_weather_manager != null and atmosphere_weather_manager.has_method("set_suspended"):
		atmosphere_weather_manager.call("set_suspended", true)
	_apply_gauntlet_atmosphere()

	var anchor := get_node_or_null("MegastructureAnchor") as Node3D
	if anchor != null:
		anchor.visible = false

	var arena := HarvesterGauntletScript.new() as Node3D
	arena.name = "HarvesterGauntlet"
	if arena.has_method("bind_player"):
		arena.call("bind_player", player)
	if arena.has_signal("return_to_garage_requested"):
		arena.connect("return_to_garage_requested", enter_scrapyard_hub)
	world_container.add_child(arena)
	_active_gauntlet_node = arena

	var sp: Vector3 = arena.get("spawn_point") if arena.get("spawn_point") is Vector3 else Vector3(0.0, 1.2, 16.0)
	_warp_player_and_sidekick_safely(sp)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_update_minimap_and_ticker()
	SignalBus.sector_loaded.emit("Harvester Gauntlet", "harvester_gauntlet", 2002, "harvester_gauntlet")
	SignalBus.ai_log_message.emit("[OVERRIDE] Harvester Gauntlet armed. Select mutators to deploy.")


func enter_tactical_siege(hub_id: String = "") -> void:
	_ensure_world_actors_ready()
	_war_room_from_main_menu = false
	if world_map_ui != null and world_map_ui.has_method("set_return_to_menu_mode"):
		world_map_ui.call("set_return_to_menu_mode", false)
	_release_tutorial_aggro_pause()
	if tutorial_hud != null and tutorial_hud.has_method("stop_tutorial"):
		tutorial_hud.call("stop_tutorial")
	_close_overlay_set()
	if cutscene_director != null and cutscene_director.has_method("abort_cutscene"):
		cutscene_director.call("abort_cutscene", true)
	if video_cutscene_player != null and bool(video_cutscene_player.get("is_playing")) and video_cutscene_player.has_method("stop_video"):
		video_cutscene_player.call("stop_video")

	_clear_world()
	if traffic_manager != null and is_instance_valid(traffic_manager) and traffic_manager.has_method("clear_all"):
		traffic_manager.call("clear_all")
	if street_encounters != null and is_instance_valid(street_encounters) and street_encounters.has_method("clear_all"):
		street_encounters.call("clear_all")
	if npc_crowd_manager != null and is_instance_valid(npc_crowd_manager) and npc_crowd_manager.has_method("clear_all"):
		npc_crowd_manager.call("clear_all")
	if npc_interaction_bar != null and npc_interaction_bar.has_method("close_bar"):
		npc_interaction_bar.call("close_bar")
	if pirate_radio != null and is_instance_valid(pirate_radio) and pirate_radio.has_method("cleanup"):
		pirate_radio.call("cleanup")
	InteriorActivitiesScript.cleanup_overlays(get_tree())
	_active_mode = "tactical_siege"
	_active_hub_id = "tactical_siege"
	if SaveManager != null:
		SaveManager.current_hub_id = _active_hub_id
	var hub_label := hub_id.to_upper() if not hub_id.is_empty() else "GLOBAL SECTOR"
	_active_region_banner = "TACTICAL SIEGE // %s" % hub_label
	if atmosphere_weather_manager != null and atmosphere_weather_manager.has_method("set_suspended"):
		atmosphere_weather_manager.call("set_suspended", true)
	_apply_sunset_atmosphere()

	var anchor := get_node_or_null("MegastructureAnchor") as Node3D
	if anchor != null:
		anchor.visible = false

	var siege := TacticalSiegeArenaScript.new() as Node3D
	siege.name = "TacticalSiegeArena"
	if siege.has_method("bind_player"):
		siege.call("bind_player", player)
	if not hub_id.is_empty() and siege.has_method("set_theme_hub"):
		siege.call("set_theme_hub", hub_id)
	if siege.has_signal("exit_siege_requested"):
		siege.connect("exit_siege_requested", _on_exit_tactical_siege)
	world_container.add_child(siege)
	_active_siege_node = siege

	var sp: Vector3 = siege.get("spawn_point") if siege.get("spawn_point") is Vector3 else Vector3(0.0, 1.4, 34.0)
	_warp_player_and_sidekick_safely(sp)
	if player != null and player.get("health_component") != null:
		var hc = player.health_component
		hc.current_health = hc.max_health
		hc.current_shield = hc.max_shield
		_sync_hud_from_player()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_update_minimap_and_ticker()
	SignalBus.sector_loaded.emit("Tactical Siege", "tactical_siege", 3003, "tactical_siege")
	SignalBus.ai_log_message.emit("[OVERRIDE] Tactical Siege armed. [1]-[6] Build, [R] Rally, [V] Ground Combat.")


func _on_exit_tactical_siege() -> void:
	if player != null and is_instance_valid(player):
		var pcam := player.get("camera") as Camera3D
		if pcam == null:
			pcam = player.get_node_or_null("Head/Camera3D") as Camera3D
		if pcam != null:
			pcam.current = true
	enter_scrapyard_hub(false)


func open_hub_workbench() -> void:
	_close_overlay_set()
	if workbench_ui != null:
		workbench_ui.visible = true
		if workbench_ui.has_method("bind_workbench") and player != null and player.has_method("get_equipped_weapons"):
			var eq: Array = player.call("get_equipped_weapons")
			var slot_i := int(player.call("get_active_slot")) if player.has_method("get_active_slot") else 0
			var cur_w: ProceduralWeaponData = eq[clampi(slot_i, 0, eq.size() - 1)] if not eq.is_empty() else null
			workbench_ui.call("bind_workbench", workbench, cur_w)
		elif workbench_ui.has_method("refresh"):
			workbench_ui.call("refresh")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_hub_skill_tree() -> void:
	_close_overlay_set()
	if skill_tree_ui != null:
		skill_tree_ui.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_hub_cosmetics() -> void:
	_close_overlay_set()
	if world_map_ui != null:
		if world_map_ui.has_method("open_to_tab"):
			world_map_ui.call("open_to_tab", "cosmetics")
		elif world_map_ui.has_method("set_open"):
			world_map_ui.call("set_open", true)
		else:
			world_map_ui.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_hub_sidekick_selector() -> void:
	_close_overlay_set()
	if pause_menu != null and pause_menu.has_method("open_sidekick_selector"):
		pause_menu.call("open_sidekick_selector")


func open_market_terminal() -> void:
	_close_overlay_set()
	if market_terminal_ui != null:
		market_terminal_ui.call("open_terminal")


func open_heist_planning_board() -> void:
	_close_overlay_set()
	if heist_planning_ui != null:
		heist_planning_ui.call("open_board")


func _toggle_gatto_feed() -> void:
	if gatto_feed_ui == null:
		return
	if gatto_feed_ui.visible:
		if gatto_feed_ui.has_method("close_panel"):
			gatto_feed_ui.call("close_panel")
		else:
			gatto_feed_ui.visible = false
	else:
		_close_overlay_set()
		if gatto_feed_ui.has_method("open_panel"):
			gatto_feed_ui.call("open_panel")
		else:
			gatto_feed_ui.visible = true


func _on_launch_heist_requested(heist_id: String, approach: String, crew_ids: Array) -> void:
	if heist_manager != null:
		heist_manager.call("start_heist", heist_id, approach, crew_ids, _active_hub_id)


func _on_heist_travel_requested(hub_id: String) -> void:
	_perform_fast_travel(hub_id, Vector2.ZERO, false)


func _play_campaign_intro_cutscene() -> void:
	if SaveManager != null and SaveManager.has_method("has_played_cutscene"):
		if bool(SaveManager.call("has_played_cutscene", "intro_boot")):
			return
	if video_cutscene_player != null and video_cutscene_player.has_method("play_named_video"):
		if bool(video_cutscene_player.call("play_named_video", "cutscene_intro_boot.ogv", "intro_boot", true)):
			return
	if cutscene_director != null and cutscene_director.has_method("play_cold_open"):
		if bool(cutscene_director.call("play_cold_open", false)):
			if SaveManager != null and SaveManager.has_method("mark_cutscene_played"):
				SaveManager.call("mark_cutscene_played", "intro_boot")


func _start_boot_camp_tutorial() -> void:
	if _tutorial_aggro_pause_node == null:
		_tutorial_aggro_pause_node = Node.new()
		_tutorial_aggro_pause_node.name = "TutorialAggroPause"
		_tutorial_aggro_pause_node.add_to_group("tutorial_aggro_paused")
		add_child(_tutorial_aggro_pause_node)
	if tutorial_hud != null and tutorial_hud.has_method("start_tutorial"):
		tutorial_hud.call("start_tutorial")


func _release_tutorial_aggro_pause() -> void:
	if _tutorial_aggro_pause_node != null:
		_tutorial_aggro_pause_node.queue_free()
		_tutorial_aggro_pause_node = null


func _on_tutorial_step_completed(step_index: int) -> void:
	if step_index >= 0:
		_release_tutorial_aggro_pause()


func _open_starting_state_selector() -> void:
	_release_tutorial_aggro_pause()
	if tutorial_hud != null and tutorial_hud.has_method("stop_tutorial"):
		tutorial_hud.call("stop_tutorial")
	_close_overlay_set()
	if world_map_ui != null:
		if world_map_ui.has_method("set_starting_state_mode"):
			world_map_ui.call("set_starting_state_mode", true)
		if world_map_ui.has_method("set_open"):
			world_map_ui.call("set_open", true)
		else:
			world_map_ui.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _toggle_workbench() -> void:
	if workbench_ui == null:
		return
	var will_open := not workbench_ui.visible
	_close_overlay_set()
	if will_open:
		workbench_ui.visible = true
		if workbench_ui.has_method("bind_workbench") and player != null and player.has_method("get_equipped_weapons"):
			var eq: Array = player.call("get_equipped_weapons")
			var slot_i := int(player.call("get_active_slot")) if player.has_method("get_active_slot") else 0
			var cur_w: ProceduralWeaponData = eq[clampi(slot_i, 0, eq.size() - 1)] if not eq.is_empty() else null
			workbench_ui.call("bind_workbench", workbench, cur_w)
		elif workbench_ui.has_method("refresh"):
			workbench_ui.call("refresh")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_fast_travel_target_requested(hub_id: String, _landmark_id: String, offset_xz: Vector2) -> void:
	_ensure_world_actors_ready()
	_war_room_from_main_menu = false
	if world_map_ui != null and world_map_ui.has_method("set_return_to_menu_mode"):
		world_map_ui.call("set_return_to_menu_mode", false)
	_perform_fast_travel(hub_id, offset_xz)


func _on_fast_travel_requested(hub_id: String) -> void:
	_ensure_world_actors_ready()
	_war_room_from_main_menu = false
	if world_map_ui != null and world_map_ui.has_method("set_return_to_menu_mode"):
		world_map_ui.call("set_return_to_menu_mode", false)
	_perform_fast_travel(hub_id, Vector2.ZERO)


func _warp_player_and_sidekick_safely(spawn_pos: Vector3) -> void:
	if player != null and is_instance_valid(player):
		if player.has_method("reset_after_fast_travel"):
			player.call("reset_after_fast_travel", spawn_pos)
		else:
			player.global_position = spawn_pos
			player.velocity = Vector3.ZERO
	if active_sidekick != null and is_instance_valid(active_sidekick):
		active_sidekick.global_position = spawn_pos + Vector3(2.8, 0.25, 1.8)
		if active_sidekick is CharacterBody3D:
			(active_sidekick as CharacterBody3D).velocity = Vector3.ZERO


func _perform_fast_travel(hub_id: String, landmark_offset_xz: Vector2, trigger_autosave: bool = true) -> void:
	_release_tutorial_aggro_pause()
	if tutorial_hud != null and tutorial_hud.has_method("stop_tutorial"):
		tutorial_hud.call("stop_tutorial")
	if player != null and player.has_method("reset_spawn_invulnerability"):
		player.call("reset_spawn_invulnerability", 3.0)
	if hub_id == "nyc_spire":
		_active_hub_id = "nyc_spire"
		if SaveManager != null:
			SaveManager.current_hub_id = _active_hub_id
		_active_region_banner = "BREACH PLAZA // INTERCEPT CONVOY"
		_load_neon_megacity_plaza()
		var plaza_spawn := Vector3(landmark_offset_xz.x, 1.5, landmark_offset_xz.y)
		if landmark_offset_xz != Vector2.ZERO:
			_warp_player_and_sidekick_safely(plaza_spawn)
		else:
			_warp_player_and_sidekick_safely(Vector3(0.0, 1.2, 4.0))
		_close_overlay_set()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_update_minimap_and_ticker()
		if trigger_autosave:
			_trigger_autosave()
		return

	var hub: Dictionary = USWorldMap.get_hub(hub_id)
	if hub.is_empty():
		SignalBus.ai_log_message.emit("[OVERRIDE] Unknown US hub id: %s" % hub_id)
		return

	_active_hub_id = hub_id
	if SaveManager != null:
		SaveManager.current_hub_id = _active_hub_id
	_clear_world()

	var gen := SectorGenerator.new()
	gen.name = "USOpenWorld_%s" % hub_id
	gen.us_world_mode = true
	gen.enable_chunk_streaming = false
	world_container.add_child(gen)
	var spawn_pos: Vector3 = gen.teleport_to_us_hub(hub_id)
	var final_spawn := spawn_pos
	if landmark_offset_xz != Vector2.ZERO:
		final_spawn = Vector3(
			spawn_pos.x + landmark_offset_xz.x,
			spawn_pos.y + 1.5,
			spawn_pos.z + landmark_offset_xz.y
		)
		var hub_wp: Vector2 = hub.get("world_pos", Vector2.ZERO) as Vector2
		var sampled_h := USWorldMap.get_height(hub_wp.x + landmark_offset_xz.x, hub_wp.y + landmark_offset_xz.y)
		final_spawn.y = maxf(spawn_pos.y, sampled_h + 2.0)

	var biome_id: String = str(hub.get("biome", "corp_wasteland"))
	var biome: BiomeProfile = ContentRegistry.get_biome(biome_id)
	_apply_state_atmosphere(hub_id, biome)

	_warp_player_and_sidekick_safely(final_spawn)
	_active_region_banner = "%s // %s" % [str(hub.get("name", hub_id)).to_upper(), USWorldMap.get_biome_label(biome_id)]

	var built_info: Dictionary = StateMapBuilderScript.build_hub_set_piece(gen, hub_id, spawn_pos.y - 1.5)
	_active_zones = built_info.get("zones", {})
	var gov_pos: Vector3 = built_info.get("governor_pos", Vector3(0.0, spawn_pos.y - 1.5, -4.2))
	_spawn_governor_for_hub(gen, hub_id, gov_pos)
	_reposition_megastructure_for_state(hub_id, spawn_pos.y - 1.5)

	var state_road_loops: Array = built_info.get("road_loops", [])
	var state_corp := str(hub.get("megacorp", "OmniSynergy Dynamics"))
	if traffic_manager != null and is_instance_valid(traffic_manager) and traffic_manager.has_method("start_for_hub"):
		traffic_manager.call("start_for_hub", hub_id, state_road_loops, state_corp, spawn_pos.y - 1.5)
	if street_encounters != null and is_instance_valid(street_encounters) and street_encounters.has_method("start_for_hub"):
		street_encounters.call("start_for_hub", hub_id, state_road_loops, state_corp, spawn_pos.y - 1.5)
	var state_code := str(hub.get("state_code", hub.get("state", "")))
	if atmosphere_weather_manager != null and atmosphere_weather_manager.has_method("set_hub_context"):
		atmosphere_weather_manager.call("set_hub_context", hub_id, biome, state_code)
	if npc_crowd_manager != null and is_instance_valid(npc_crowd_manager) and npc_crowd_manager.has_method("start_for_hub"):
		npc_crowd_manager.call("start_for_hub", hub_id, state_code, biome_id, state_road_loops, spawn_pos.y - 1.5)
	if active_sidekick != null and is_instance_valid(active_sidekick) and active_sidekick.has_method("notify_state_arrival"):
		active_sidekick.call("notify_state_arrival", str(hub.get("name", hub_id)))

	_close_overlay_set()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_minimap_and_ticker()
	if trigger_autosave:
		_trigger_autosave()
	if comms_banner != null and comms_banner.has_method("play_corp_pa"):
		comms_banner.call("play_corp_pa", str(hub.get("megacorp", "OmniSynergy")), hub_id)
	if corporate_heat_manager != null and corporate_heat_manager.has_method("set_active_state"):
		corporate_heat_manager.call("set_active_state", hub_id, state_code)
	if safehouse_manager != null:
		var is_lib := SaveManager != null and SaveManager.completed_mission_hubs.has(hub_id)
		safehouse_manager.call("spawn_for_hub", gen, hub_id, Vector3(-7.2, spawn_pos.y - 1.5, -3.8), is_lib)
	if heist_manager != null:
		heist_manager.call("notify_hub_loaded", hub_id)
	SignalBus.sector_loaded.emit(str(hub.get("name", hub_id)), hub_id, 7001, biome_id)
	SignalBus.ai_log_message.emit("[OVERRIDE] Fast traveled to %s (%s)." % [str(hub.get("name", hub_id)), USWorldMap.get_biome_label(biome_id)])


func _spawn_governor_for_hub(parent: Node3D, hub_id: String, pos: Vector3) -> void:
	if mission_manager == null or GovernorNPCScene == null:
		return
	var gdata := mission_manager.get_governor(hub_id)
	if gdata.is_empty():
		return
	var npc := GovernorNPCScene.instantiate() as GovernorNPC
	npc.position = pos
	parent.add_child(npc)
	npc.setup(gdata)
	npc.set_mission_state(mission_manager.get_hub_mission_state(hub_id))
	npc.interacted.connect(_on_governor_interacted)
	_active_governor = npc
	var hub_info: Dictionary = USWorldMap.get_hub(hub_id)
	var corp_key := str(hub_info.get("megacorp", "omnisynergy")).to_lower().replace(" ", "_")
	var alert_id := "megacorp_alert_%s" % corp_key
	var played_alert := false
	if SaveManager != null and SaveManager.has_method("has_played_cutscene"):
		played_alert = bool(SaveManager.call("has_played_cutscene", alert_id))
	if not played_alert and video_cutscene_player != null and video_cutscene_player.has_method("play_named_video"):
		if bool(video_cutscene_player.call("play_named_video", "cutscene_megacorp_alert.ogv", alert_id, true)):
			return
	if cutscene_director != null and cutscene_director.has_method("play_boss_intro"):
		var gname := str(gdata.get("name", "STATE GOVERNOR"))
		var gtitle := str(gdata.get("title", "Regional Executive Proxy"))
		cutscene_director.call("play_boss_intro", npc, gname, gtitle, "", "gov_%s" % hub_id)


func _on_governor_interacted(gov_data: Dictionary, _npc: GovernorNPC) -> void:
	if dialogue_ui == null or mission_manager == null:
		return
	var hid := str(gov_data.get("hub_id", _active_hub_id))
	var mdata := mission_manager.get_mission(hid)
	dialogue_ui.open_for_governor(gov_data, mission_manager.get_hub_mission_state(hid), str(mdata.get("title", "")))


func _on_accept_gov_mission(hub_id: String) -> void:
	if mission_manager == null:
		return
	if mission_manager.accept_mission(hub_id, world_container, _active_zones):
		if _active_governor != null and is_instance_valid(_active_governor):
			_active_governor.set_mission_state("in_progress")
		_active_region_banner = mission_manager.get_hud_objective_text()
		_update_minimap_and_ticker()


func _on_turn_in_gov_mission(hub_id: String) -> void:
	if mission_manager == null:
		return
	var drop_pos := _active_governor.global_position if (_active_governor != null and is_instance_valid(_active_governor)) else player.global_position
	if mission_manager.turn_in_mission(hub_id, skill_tree, world_container, drop_pos):
		if _active_governor != null and is_instance_valid(_active_governor):
			_active_governor.set_mission_state("completed")
		if SaveManager != null:
			var ch: Array = SaveManager.get("completed_mission_hubs")
			if ch is Array and not ch.has(hub_id):
				ch.append(hub_id)
		if codex_achievements != null and codex_achievements.has_method("sync_from_save"):
			codex_achievements.call("sync_from_save", true)
		_active_region_banner = "%s // LIBERATED ✓" % hub_id.to_upper()
		_update_minimap_and_ticker()


func _on_gov_mission_state_changed(_hub_id: String, state: String, hud_text: String) -> void:
	if not hud_text.is_empty():
		_active_region_banner = hud_text
		_update_minimap_and_ticker()
	if _active_governor != null and is_instance_valid(_active_governor):
		_active_governor.set_mission_state(state)


func _on_restart_mission_requested() -> void:
	if mission_manager == null:
		return
	var result: Dictionary = mission_manager.restart_current_state_mission(_active_hub_id, world_container, _active_zones)
	var hub_state: String = mission_manager.get_hub_mission_state(_active_hub_id)
	if _active_governor != null and is_instance_valid(_active_governor):
		_active_governor.set_mission_state(hub_state)
	var mode: String = str(result.get("mode", "unlocked"))
	if mode == "restarted":
		var obj_txt: String = mission_manager.get_hud_objective_text()
		if not obj_txt.is_empty():
			_active_region_banner = obj_txt
		if hud != null and hud.has_method("update_side_mission_tracker"):
			hud.call("update_side_mission_tracker", mission_manager.get_hud_side_objective_text())
		_show_hud_toast("State mission restarted", 3.2)
	else:
		var hub: Dictionary = USWorldMap.get_hub(_active_hub_id)
		var hub_name: String = str(hub.get("name", _active_hub_id)).to_upper() if not hub.is_empty() else _active_hub_id.to_upper()
		_active_region_banner = "%s // READY FOR REPLAY" % hub_name
		if hud != null and hud.has_method("update_side_mission_tracker"):
			hud.call("update_side_mission_tracker", "")
		_show_hud_toast("State unlocked for replay", 3.2)
	_update_minimap_and_ticker()
	if world_map_ui != null and world_map_ui.has_method("refresh"):
		world_map_ui.call("refresh")
	_trigger_autosave()


func _on_reset_all_missions_requested() -> void:
	if mission_manager != null:
		mission_manager.reset_all_missions()
	if SaveManager != null:
		if SaveManager.has_method("sync_from_mission_manager"):
			SaveManager.call("sync_from_mission_manager")
		if SaveManager.has_method("save_profile"):
			SaveManager.call("save_profile")
	if _active_governor != null and is_instance_valid(_active_governor):
		_active_governor.set_mission_state("available")
	var hub: Dictionary = USWorldMap.get_hub(_active_hub_id)
	var hub_name: String = str(hub.get("name", _active_hub_id)).to_upper() if not hub.is_empty() else _active_hub_id.to_upper()
	_active_region_banner = "%s // MISSIONS RESET" % hub_name
	if hud != null and hud.has_method("update_side_mission_tracker"):
		hud.call("update_side_mission_tracker", "")
	_update_minimap_and_ticker()
	if world_map_ui != null and world_map_ui.has_method("refresh"):
		world_map_ui.call("refresh")
	_show_hud_toast("All 50-state missions reset (gear & skins kept)", 4.0)


func _on_gov_mission_stage_advanced(_hub_id: String, new_stage: int, _stage_title: String, hud_text: String) -> void:
	if not hud_text.is_empty():
		_active_region_banner = hud_text
		_update_minimap_and_ticker()
	_trigger_autosave()
	if new_stage == 3:
		var played_harv := false
		if SaveManager != null and SaveManager.has_method("has_played_cutscene"):
			played_harv = bool(SaveManager.call("has_played_cutscene", "harvester_arrival"))
		if not played_harv and video_cutscene_player != null and video_cutscene_player.has_method("play_named_video"):
			if bool(video_cutscene_player.call("play_named_video", "cutscene_harvester_arrival.ogv", "harvester_arrival", true)):
				return
		if cutscene_director != null and cutscene_director.has_method("play_boss_intro"):
			var boss_node := get_tree().get_first_node_in_group("bosses") as Node3D
			if boss_node == null:
				boss_node = get_tree().get_first_node_in_group("evil_ai_harvesters") as Node3D
			if boss_node != null:
				var bname := str(boss_node.call("get_display_name")) if boss_node.has_method("get_display_name") else "Evil AI Harvester"
				cutscene_director.call("play_boss_intro", boss_node, bname, "Chief Compliance Harvester", "", "stage3_%s" % _hub_id)


func collect_state_landmark_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	var seen_ids: Dictionary = {}
	for n in get_tree().get_nodes_in_group("landmark_consoles"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var lid := str(n.get_meta("landmark_id", ""))
		if not lid.is_empty() and seen_ids.has(lid):
			continue
		if not lid.is_empty():
			seen_ids[lid] = true
		positions.append((n as Node3D).global_position)
		if positions.size() >= 3:
			return positions
	if positions.is_empty():
		var base_pos := _active_governor.global_position if (_active_governor != null and is_instance_valid(_active_governor)) else (player.global_position if player != null else Vector3.ZERO)
		positions.append(base_pos + Vector3(0.0, 0.0, -18.0))
		positions.append(base_pos + Vector3(-28.0, 0.0, -34.0))
		positions.append(base_pos + Vector3(28.0, 0.0, -34.0))
	return positions


func _on_state_100_completed(_hub_id: String, state_code: String, state_name: String, stats: Dictionary) -> void:
	if video_cutscene_player != null and video_cutscene_player.has_method("play_state_100_celebration"):
		video_cutscene_player.call("play_state_100_celebration", state_code, state_name, collect_state_landmark_positions(), stats)


func _on_campaign_victory_50_states() -> void:
	if video_cutscene_player != null and video_cutscene_player.has_method("play_named_video"):
		if bool(video_cutscene_player.call("play_named_video", "cutscene_campaign_victory.ogv", "campaign_victory", true)):
			return
	if cutscene_director != null and cutscene_director.has_method("play_state_liberation_reel"):
		var pos := player.global_position if player != null else Vector3.ZERO
		cutscene_director.call("play_state_liberation_reel", pos, "ALL 50 STATES", "All Megacorps")


func preview_current_state_100_reel() -> void:
	var hub: Dictionary = USWorldMap.get_hub(_active_hub_id)
	var state_code := str(hub.get("state_code", "NY")).to_upper()
	var state_name := str(hub.get("name", _active_hub_id))
	var stats := {
		"landmarks_saved": 3,
		"landmarks_total": 3,
		"governor_defeated": true,
		"president_label": "Preview Mode",
	}
	if video_cutscene_player != null and video_cutscene_player.has_method("play_state_100_celebration"):
		video_cutscene_player.call("play_state_100_celebration", state_code, state_name, collect_state_landmark_positions(), stats)


func _on_sidekick_unlocked_cutscene(sidekick_data: Dictionary) -> void:
	_trigger_autosave()
	if cutscene_director == null or not cutscene_director.has_method("play_president_drop_pod"):
		return
	var land_pos := player.global_position + (-player.global_transform.basis.z * 7.5) if player != null else Vector3.ZERO
	cutscene_director.call("play_president_drop_pod", sidekick_data, land_pos)


func _on_gov_mission_completed_cutscene(hub_id: String, _mission_id: String, _xp: int, _credits: int) -> void:
	if cutscene_director == null or not cutscene_director.has_method("play_state_liberation_reel"):
		return
	var hub: Dictionary = USWorldMap.get_hub(hub_id)
	var state_name := str(hub.get("name", hub_id))
	var corp_name := str(hub.get("megacorp", "OmniSynergy Dynamics"))
	var center := _active_governor.global_position if (_active_governor != null and is_instance_valid(_active_governor)) else (player.global_position if player != null else Vector3.ZERO)
	cutscene_director.call("play_state_liberation_reel", center, state_name, corp_name)


func _update_minimap_and_ticker() -> void:
	if hud.has_method("update_mission_tracker"):
		var stage_txt := ""
		if mission_manager != null and not mission_manager.active_hub_id.is_empty():
			stage_txt = "%d/3" % clampi(mission_manager.current_stage, 1, 3)
		hud.update_mission_tracker(_active_region_banner, stage_txt, _omni_stock_price)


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
	asphalt.albedo_color = Color(0.14, 0.16, 0.20)
	asphalt.metallic = 0.42
	asphalt.roughness = 0.28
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

	# Elevated concrete overpass bridge (perimeter at z = -36m, 38m from player spawn)
	var overpass := MeshInstance3D.new()
	overpass.name = "OverpassBridge"
	var obox := BoxMesh.new()
	obox.size = Vector3(50.0, 1.2, 5.0)
	var facade_mat := ShaderMaterial.new()
	facade_mat.shader = URBAN_FACADE_SHADER
	facade_mat.set_shader_parameter("neon_color", StylizedMeshFactory.OMNI_AMBER)
	facade_mat.set_shader_parameter("window_density", 12.0)
	obox.material = facade_mat
	overpass.mesh = obox
	overpass.position = Vector3(0.0, 6.5, -36.0)
	plaza.add_child(overpass)

	for px in [-20.0, -7.0, 7.0, 20.0]:
		var pillar := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(2.0, 6.5, 2.2)
		pbox.material = facade_mat
		pillar.mesh = pbox
		pillar.position = Vector3(px, 3.25, -36.0)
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
		barrier.position = cover_positions[c_idx]
		_ground_on_y0(barrier)
		plaza.add_child(barrier)

	# Towering UplinkZone relay tower + live crashing OMNI stock billboard (behind overpass at z = -40m)
	var uplink := UplinkZoneScript.new()
	uplink.name = "UplinkZone"
	uplink.add_to_group("uplink_zones")
	uplink.position = Vector3(0.0, 0.0, -40.0)
	plaza.add_child(uplink)

	var tower_mesh := AssetResolver.build_stylized_box(Vector3(2.2, 18.0, 2.2), Color(0.14, 0.16, 0.20), StylizedMeshFactory.HOSTILE_RED)
	tower_mesh.position = Vector3(0.0, 9.0, 0.0)
	uplink.add_child(tower_mesh)

	_stock_billboard = HoloStockBillboardScript.new()
	_stock_billboard.name = "HoloStockBillboard"
	_stock_billboard.billboard_size = Vector2(14.0, 8.5)
	_stock_billboard.position = Vector3(0.0, 12.5, 1.5)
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

	# Ready HoverBike 5.0m forward-left of player spawn, snapped to ground_y + 0.65m
	var bike_pos := Vector3(-3.5, 0.65, -1.5)
	if HoverBikeScene != null:
		var bike := HoverBikeScene.instantiate() as Node3D
		bike.name = "ReadyHoverBike"
		bike.position = bike_pos
		bike.rotation_degrees = Vector3(0.0, 28.0, 0.0)
		plaza.add_child(bike)
		# Subtle cyan ground ring under the Hover Bike
		var bike_ring := MeshInstance3D.new()
		var bt := TorusMesh.new()
		bt.inner_radius = 1.65
		bt.outer_radius = 1.82
		var brm := StandardMaterial3D.new()
		brm.albedo_color = Color(0.18, 0.90, 1.0)
		brm.emission_enabled = true
		brm.emission = Color(0.18, 0.90, 1.0)
		brm.emission_energy_multiplier = 2.0
		bt.material = brm
		bike_ring.mesh = bt
		bike_ring.position = Vector3(bike_pos.x, 0.04, bike_pos.z)
		plaza.add_child(bike_ring)
		print("[TUTORIAL] HoverBike pos: %s" % str(bike.position))

	# Hub Vehicle Summon Pad ([E] opens Vehicle Selector, or press [G] anywhere)
	var vpad := VehiclePadScript.new() as Node3D
	vpad.name = "HubVehiclePad"
	vpad.position = Vector3(-6.8, 0.0, -3.5)
	plaza.add_child(vpad)

	var race_beacon := HoverBikeRaceScript.new() as Node3D
	race_beacon.name = "HoverBikeRaceBeacon"
	race_beacon.set("hub_id", _active_hub_id)
	race_beacon.position = Vector3(11.5, 0.0, 2.0)
	plaza.add_child(race_beacon)

	var bounty_board := BountyBoardScript.new() as Node3D
	bounty_board.name = "StateBountyBoard"
	bounty_board.set("hub_id", _active_hub_id)
	bounty_board.position = Vector3(-9.5, 0.0, 2.5)
	plaza.add_child(bounty_board)

	# 1 friendly cyan subverted corp_drone hovering upper-right
	var ally_drone := EnemyBaseScript.new()
	ally_drone.name = "SubvertedCorpDrone"
	ally_drone.enemy_id = "corp_drone"
	ally_drone.faction = "ALLY"
	ally_drone.add_to_group("subverted_allies")
	ally_drone.body_color = StylizedMeshFactory.SUBVERTED_CYAN
	ally_drone.position = Vector3(4.5, 3.6, -8.5)
	plaza.add_child(ally_drone)

	# 3 hostile CorpEnforcers patrolling the outer perimeter (>= 31m from player spawn at (0, 2))
	var enforcer_positions := [
		Vector3(-18.0, 0.1, -24.0),
		Vector3(0.0, 0.1, -36.0),
		Vector3(18.0, 0.1, -24.0),
	]
	for e_idx in range(enforcer_positions.size()):
		var enforcer := EnemyBaseScript.new()
		enforcer.name = "CorpEnforcer_%d" % e_idx
		enforcer.enemy_id = "corp_enforcer"
		enforcer.faction = "HOSTILE"
		enforcer.body_color = StylizedMeshFactory.HOSTILE_RED
		enforcer.position = enforcer_positions[e_idx]
		plaza.add_child(enforcer)

	# 8-Tier Evil AI Harvester Showcase Gauntlet (starts with Tier 1 Scrapper)
	_active_showcase_parent = plaza
	_showcase_tier = 0
	_spawn_next_harvester_tier()

	# ConvoyHauler crossing the perimeter overpass (38m–45m from player spawn)
	var convoy := ConvoyHaulerScript.new()
	convoy.name = "ConvoyHauler"
	convoy.add_to_group("convoy_haulers")
	convoy.waypoints = [Vector3(-24.0, 7.6, -36.0), Vector3(24.0, 7.6, -36.0)]
	convoy.move_speed = 4.5
	plaza.add_child(convoy)
	_convoy_ref = convoy

	# Unmistakable glowing Loot Crate 5.0m forward-right of player spawn
	var crate_pos := Vector3(3.5, 0.0, -1.5)
	var crate := _build_tutorial_loot_crate(crate_pos)
	plaza.add_child(crate)
	print("[TUTORIAL] LootCrate pos: %s" % str(crate.position))

	# 2 glowing 8.5m rarity loot beams in clear view on the plaza
	var loot_specs := [
		{"pos": Vector3(-3.2, 0.05, -10.0), "rarity": ProceduralWeaponData.Rarity.LEGENDARY},
		{"pos": Vector3(4.6, 0.05, -11.5), "rarity": ProceduralWeaponData.Rarity.EPIC},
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

	# Starter Nova Core shield pickup on the plaza for immediate testing
	var core_drop := LootPickupScene.instantiate() as CoreLootPickup
	core_drop.name = "PlazaNovaCorePickup"
	core_drop.shield_core_id = "nova"
	core_drop.position = Vector3(1.6, 0.05, -6.5)
	plaza.add_child(core_drop)

	player.global_position = Vector3(0.0, 1.2, 2.0)
	player.velocity = Vector3.ZERO
	_active_zones = {
		"outpost": Vector3(0.0, 0.0, -32.0),
		"relays": [Vector3(-22.0, 0.0, -28.0), Vector3(0.0, 0.0, -40.0), Vector3(22.0, 0.0, -28.0)],
		"convoy_start": Vector3(-24.0, 7.6, -36.0),
		"convoy_end": Vector3(24.0, 7.6, -36.0),
		"boss_arena": Vector3(0.0, 0.0, -36.0),
	}
	_spawn_governor_for_hub(plaza, "nyc_spire", Vector3(2.8, 0.0, -3.6))
	_reposition_megastructure_for_state("nyc_spire", 0.0)
	if atmosphere_weather_manager != null and atmosphere_weather_manager.has_method("set_hub_context"):
		atmosphere_weather_manager.call("set_hub_context", "nyc_spire", ContentRegistry.get_biome("neon_megacity_ruins"), "NY")
	if corporate_heat_manager != null and corporate_heat_manager.has_method("set_active_state"):
		corporate_heat_manager.call("set_active_state", "nyc_spire", "NY")
	if safehouse_manager != null:
		var ny_lib := SaveManager != null and SaveManager.completed_mission_hubs.has("nyc_spire")
		safehouse_manager.call("spawn_for_hub", plaza, "nyc_spire", Vector3(-6.8, 0.0, -3.2), ny_lib)
	if heist_manager != null:
		heist_manager.call("notify_hub_loaded", "nyc_spire")
	var gov_glb := _active_governor.loaded_glb_path if (_active_governor != null and is_instance_valid(_active_governor)) else "none"
	print("[TUTORIAL] Governor GLB: %s" % gov_glb)
	print("[TUTORIAL] Live Evil AI Showcase active: Tier %d" % _showcase_tier)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	SignalBus.sector_loaded.emit("Neon Megacity Ruins", "neon_megacity_ruins", 6001, "neon_megacity_ruins")
	SignalBus.ai_log_message.emit("[OVERRIDE] Entered Neon Megacity Ruins. OMNI shares plummeting.")


func _upgrade_megastructure_spire() -> void:
	var anchor := get_node_or_null("MegastructureAnchor") as Node3D
	if anchor == null:
		return
	var spire := anchor.get_node_or_null("OmniSpire") as MeshInstance3D
	if spire == null:
		return
	if anchor.get_node_or_null("SpireArchitecture") != null:
		return

	# Replace plain gray box material with urban_facade lit window grid + neon bands
	var facade_mat := ShaderMaterial.new()
	facade_mat.shader = URBAN_FACADE_SHADER
	facade_mat.set_shader_parameter("concrete_color", Color(0.07, 0.09, 0.13, 1.0))
	facade_mat.set_shader_parameter("grime_color", Color(0.03, 0.04, 0.06, 1.0))
	facade_mat.set_shader_parameter("window_color", Color(1.0, 0.72, 0.34, 1.0))
	facade_mat.set_shader_parameter("neon_color", Color(1.0, 0.42, 0.14, 1.0))
	facade_mat.set_shader_parameter("window_density", 14.0)
	facade_mat.set_shader_parameter("emissive_strength", 2.2)
	spire.material_override = facade_mat
	spire.set_meta("spire_facade_mat", facade_mat)
	if atmosphere_weather_manager != null and atmosphere_weather_manager.has_method("register_facade_material"):
		atmosphere_weather_manager.call("register_facade_material", facade_mat)

	var arch := Node3D.new()
	arch.name = "SpireArchitecture"
	anchor.add_child(arch)

	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.16, 0.17, 0.19)
	concrete_mat.roughness = 0.88
	concrete_mat.metallic = 0.08
	if ResourceLoader.exists(ASPHALT_NORM_PATH):
		concrete_mat.normal_enabled = true
		concrete_mat.normal_texture = ResourceLoader.load(ASPHALT_NORM_PATH) as Texture2D
		concrete_mat.normal_scale = 0.45
	if ResourceLoader.exists(ASPHALT_ROUGH_PATH):
		concrete_mat.roughness_texture = ResourceLoader.load(ASPHALT_ROUGH_PATH) as Texture2D

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.10, 0.12, 0.15)
	steel_mat.metallic = 0.78
	steel_mat.roughness = 0.38

	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = Color(1.0, 0.38, 0.14)
	beacon_mat.emission_enabled = true
	beacon_mat.emission = Color(1.0, 0.38, 0.14)
	beacon_mat.emission_energy_multiplier = 3.2

	# Stepped weathered concrete foundation plinths
	for base_spec in [
		{"y": -86.0, "sz": Vector3(34.0, 22.0, 34.0)},
		{"y": -70.0, "sz": Vector3(28.0, 14.0, 28.0)},
	]:
		var b_mi := MeshInstance3D.new()
		var b_mesh := BoxMesh.new()
		b_mesh.size = base_spec["sz"]
		b_mesh.material = concrete_mat
		b_mi.mesh = b_mesh
		b_mi.position = Vector3(0.0, base_spec["y"], 0.0)
		arch.add_child(b_mi)

	# 4 dark steel corner exoskeleton columns
	for sx in [-11.2, 11.2]:
		for sz in [-11.2, 11.2]:
			var rib := MeshInstance3D.new()
			var rmesh := BoxMesh.new()
			rmesh.size = Vector3(2.4, 192.0, 2.4)
			rmesh.material = steel_mat
			rib.mesh = rmesh
			rib.position = Vector3(sx, 0.0, sz)
			arch.add_child(rib)

	# Horizontal structural steel collar bands & recessed lit strips
	for cy in [-42.0, 4.0, 48.0, 88.0]:
		var collar := MeshInstance3D.new()
		var cmesh := BoxMesh.new()
		cmesh.size = Vector3(25.2, 3.2, 25.2)
		cmesh.material = steel_mat
		collar.mesh = cmesh
		collar.position = Vector3(0.0, cy, 0.0)
		arch.add_child(collar)

		var strip := MeshInstance3D.new()
		var smesh := BoxMesh.new()
		smesh.size = Vector3(25.6, 0.65, 25.6)
		smesh.material = beacon_mat
		strip.mesh = smesh
		strip.position = Vector3(0.0, cy + 1.9, 0.0)
		arch.add_child(strip)

	# Upper setback crown & roof comms antennae with beacons
	var crown := MeshInstance3D.new()
	var crown_mesh := BoxMesh.new()
	crown_mesh.size = Vector3(14.5, 22.0, 14.5)
	crown_mesh.material = facade_mat
	crown.mesh = crown_mesh
	crown.position = Vector3(0.0, 105.0, 0.0)
	arch.add_child(crown)

	for mast_off in [Vector3(0.0, 128.0, 0.0), Vector3(-4.5, 122.0, -4.5), Vector3(4.5, 122.0, 4.5)]:
		var mast := MeshInstance3D.new()
		var m_cyl := CylinderMesh.new()
		m_cyl.top_radius = 0.25
		m_cyl.bottom_radius = 0.65
		m_cyl.height = 24.0
		m_cyl.material = steel_mat
		mast.mesh = m_cyl
		mast.position = mast_off
		arch.add_child(mast)

		var tip := MeshInstance3D.new()
		var t_sph := SphereMesh.new()
		t_sph.radius = 0.85
		t_sph.height = 1.7
		t_sph.material = beacon_mat
		tip.mesh = t_sph
		tip.position = mast_off + Vector3(0.0, 12.2, 0.0)
		arch.add_child(tip)


func _reposition_megastructure_for_state(hub_id: String, anchor_y: float) -> void:
	var anchor := get_node_or_null("MegastructureAnchor") as Node3D
	if anchor == null:
		return
	var spire := anchor.get_node_or_null("OmniSpire") as MeshInstance3D
	if hub_id == "nyc_spire":
		anchor.position = Vector3(-45.0, 75.0, -165.0)
		anchor.visible = true
		if spire != null and spire.has_meta("spire_facade_mat"):
			var fmat := spire.get_meta("spire_facade_mat") as ShaderMaterial
			if fmat != null:
				fmat.set_shader_parameter("neon_color", Color(1.0, 0.42, 0.14, 1.0))
		return

	# Place the architectural spire on the distant horizon so it frames state skylines without intruding on local landmarks
	anchor.position = Vector3(-135.0, anchor_y + 72.0, -265.0)
	anchor.visible = true
	if spire != null and spire.has_meta("spire_facade_mat"):
		var fmat := spire.get_meta("spire_facade_mat") as ShaderMaterial
		if fmat != null:
			var family := StateMapBuilderScript.get_state_terrain_family(hub_id)
			var accent := Color(0.22, 0.88, 0.78, 1.0)
			if family in ["red_rock_canyon", "desert_neon", "texas_plains"]:
				accent = Color(1.0, 0.56, 0.18, 1.0)
			elif family in ["rockies_snow", "alaska_fjord", "great_lakes"]:
				accent = Color(0.28, 0.82, 1.0, 1.0)
			fmat.set_shader_parameter("neon_color", accent)


func _apply_user_graphics_preset() -> void:
	if get_tree() == null:
		return
	var sm := get_tree().get_first_node_in_group("settings_menu")
	if sm != null and sm.has_method("apply_graphics_preset"):
		sm.call("apply_graphics_preset")


func _apply_sunset_atmosphere() -> void:
	if world_env != null and world_env.environment != null:
		var env := world_env.environment
		env.background_mode = Environment.BG_SKY
		env.background_energy_multiplier = 0.90
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		env.tonemap_exposure = 1.08
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.08
		env.adjustment_saturation = 1.15
		env.ssao_radius = 0.85
		env.ssao_intensity = 0.95
		env.ssao_power = 1.2
		env.glow_intensity = 0.62
		env.glow_bloom = 0.12
		env.glow_hdr_threshold = 1.1
		env.fog_enabled = true
		env.fog_light_color = Color(0.92, 0.56, 0.34)
		env.fog_density = 0.0015
		env.fog_aerial_perspective = 0.45
		env.fog_sun_scatter = 0.32
		env.fog_sky_affect = 0.0
		env.volumetric_fog_enabled = false
		env.volumetric_fog_density = 0.0028
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_albedo = Color(0.95, 0.68, 0.45)
		env.volumetric_fog_sky_affect = 0.0
		if ResourceLoader.exists(SUNSET_HDRI_PATH):
			var tex := ResourceLoader.load(SUNSET_HDRI_PATH)
			if tex is Texture2D:
				var sky := Sky.new()
				sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
				var pmat := PanoramaSkyMaterial.new()
				pmat.panorama = tex as Texture2D
				sky.sky_material = pmat
				env.sky = sky
	if sun != null:
		sun.rotation_degrees = Vector3(-24.0, -34.0, 0.0)
		sun.light_color = Color(1.0, 0.72, 0.44)
		sun.light_energy = 1.55
		sun.directional_shadow_blend_splits = true
		sun.shadow_blur = 1.5
		sun.shadow_bias = 0.025
	_apply_user_graphics_preset()


func _apply_gauntlet_atmosphere() -> void:
	var is_high := CombatJuice.is_high_quality()
	if world_env != null and world_env.environment != null:
		var env := world_env.environment
		env.background_mode = Environment.BG_SKY
		env.background_energy_multiplier = 0.72
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		env.tonemap_exposure = 1.08
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.08
		env.adjustment_saturation = 1.15
		env.ssao_radius = 0.85
		env.ssao_intensity = 0.95
		env.ssao_power = 1.2
		env.glow_intensity = 0.78
		env.glow_bloom = 0.16
		env.glow_hdr_threshold = 1.02
		env.fog_enabled = true
		env.fog_light_color = Color(0.11, 0.08, 0.16)
		env.fog_density = 0.0045
		env.fog_aerial_perspective = 0.38
		env.fog_sun_scatter = 0.10
		env.fog_sky_affect = 0.0
		env.volumetric_fog_enabled = false
		env.volumetric_fog_density = 0.0052
		env.volumetric_fog_anisotropy = 0.62
		env.volumetric_fog_albedo = Color(0.24, 0.12, 0.22)
		env.volumetric_fog_sky_affect = 0.0

		var sky := Sky.new()
		sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		var pmat := ProceduralSkyMaterial.new()
		pmat.sky_top_color = Color(0.02, 0.03, 0.08)
		pmat.sky_horizon_color = Color(0.24, 0.06, 0.12)
		pmat.ground_horizon_color = Color(0.10, 0.04, 0.08)
		pmat.ground_bottom_color = Color(0.02, 0.02, 0.04)
		pmat.sky_curve = 0.18
		pmat.sun_angle_max = 0.0
		sky.sky_material = pmat
		env.sky = sky

	if sun != null:
		sun.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
		sun.light_color = Color(0.42, 0.56, 0.86)
		sun.light_energy = 0.42 if is_high else 0.62
		sun.directional_shadow_blend_splits = true
		sun.shadow_blur = 1.6
		sun.shadow_bias = 0.025
	_apply_user_graphics_preset()


func _apply_shader_recursive(node: Node, shader_mat: ShaderMaterial) -> void:
	if shader_mat == null:
		return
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


func _build_tutorial_loot_crate(pos: Vector3) -> StaticBody3D:
	var crate: StaticBody3D = LootCrateScript.new()
	crate.name = "TutorialLootCrate"
	crate.position = pos
	return crate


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
	Engine.time_scale = 1.0
	if player != null and is_instance_valid(player):
		player.set_meta("gravity_scale_mult", 1.0)
		player.set_meta("cooldown_speed_mult", 1.0)
	if air_support_manager != null and is_instance_valid(air_support_manager) and air_support_manager.has_method("cleanup_active_strikes"):
		air_support_manager.call("cleanup_active_strikes")
	if traffic_manager != null and is_instance_valid(traffic_manager) and traffic_manager.has_method("clear_all"):
		traffic_manager.call("clear_all")
	if street_encounters != null and is_instance_valid(street_encounters) and street_encounters.has_method("clear_all"):
		street_encounters.call("clear_all")
	if npc_crowd_manager != null and is_instance_valid(npc_crowd_manager) and npc_crowd_manager.has_method("clear_all"):
		npc_crowd_manager.call("clear_all")
	if npc_interaction_bar != null and npc_interaction_bar.has_method("close_bar"):
		npc_interaction_bar.call("close_bar")
	if pirate_radio != null and is_instance_valid(pirate_radio) and pirate_radio.has_method("cleanup"):
		pirate_radio.call("cleanup")
	if gatto_feed_ui != null and gatto_feed_ui.visible:
		gatto_feed_ui.visible = false
	InteriorActivitiesScript.cleanup_overlays(get_tree())
	if _active_hub_node != null and is_instance_valid(_active_hub_node) and _active_hub_node.has_method("cleanup"):
		_active_hub_node.call("cleanup")
	_active_hub_node = null
	if _active_gauntlet_node != null and is_instance_valid(_active_gauntlet_node) and _active_gauntlet_node.has_method("cleanup"):
		_active_gauntlet_node.call("cleanup")
	_active_gauntlet_node = null
	if _active_siege_node != null and is_instance_valid(_active_siege_node) and _active_siege_node.has_method("cleanup"):
		_active_siege_node.call("cleanup")
	_active_siege_node = null
	_active_showcase_node = null
	_active_showcase_parent = null
	_active_mode = "world"
	var anchor := get_node_or_null("MegastructureAnchor") as Node3D
	if anchor != null:
		anchor.visible = true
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
	if atmosphere_weather_manager != null and atmosphere_weather_manager.has_method("set_hub_context"):
		atmosphere_weather_manager.call("set_hub_context", map_def.map_id, biome, "")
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
	if atmosphere_weather_manager != null and atmosphere_weather_manager.has_method("set_hub_context"):
		atmosphere_weather_manager.call("set_hub_context", biome_id, biome, "")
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
	if atmosphere_weather_manager != null and atmosphere_weather_manager.has_method("set_suspended"):
		atmosphere_weather_manager.call("set_suspended", true)
	player.global_position = spawn_pos
	player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	SignalBus.sector_loaded.emit("OmniSynergy Vault Dungeon", "dungeon", seed_value, "vault")
	SignalBus.ai_log_message.emit("[OVERRIDE] Breached corporate vault dungeon (seed %d)." % seed_value)


func _apply_state_atmosphere(hub_id: String, biome: BiomeProfile) -> void:
	var theme: Dictionary = StateMapBuilderScript.get_state_theme(hub_id)
	var fog_col: Color = theme.get("fog", biome.fog_color if biome else Color(0.74, 0.78, 0.76))
	if world_env != null and world_env.environment != null:
		var env := world_env.environment
		env.background_mode = Environment.BG_SKY
		env.background_energy_multiplier = 0.94
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		env.tonemap_exposure = 1.08
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.08
		env.adjustment_saturation = 1.15
		env.ssao_radius = 0.85
		env.ssao_intensity = 0.95
		env.ssao_power = 1.2
		env.glow_intensity = 0.58
		env.glow_bloom = 0.11
		env.glow_hdr_threshold = 1.12
		env.fog_enabled = true
		env.fog_light_color = fog_col
		env.fog_density = clampf(float(theme.get("fog_density", 0.0015)), 0.0012, 0.0018)
		env.fog_aerial_perspective = 0.45
		env.fog_sun_scatter = 0.35
		env.fog_sky_affect = 0.0
		env.volumetric_fog_enabled = false
		env.volumetric_fog_density = clampf(float(theme.get("fog_density", 0.0018)) * 1.15, 0.0016, 0.0032)
		env.volumetric_fog_anisotropy = 0.58
		env.volumetric_fog_albedo = fog_col.lerp(Color(1.0, 0.88, 0.72), 0.32)
		env.volumetric_fog_sky_affect = 0.0

		var hdri_choice := biome.hdri_path if (biome != null and not biome.hdri_path.is_empty()) else SUNSET_HDRI_PATH
		if not ResourceLoader.exists(hdri_choice):
			hdri_choice = CLEAR_SKY_HDRI_PATH if ResourceLoader.exists(CLEAR_SKY_HDRI_PATH) else SUNSET_HDRI_PATH
		if ResourceLoader.exists(hdri_choice):
			var tex := ResourceLoader.load(hdri_choice)
			if tex is Texture2D:
				var sky := Sky.new()
				sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
				var pmat := PanoramaSkyMaterial.new()
				pmat.panorama = tex as Texture2D
				sky.sky_material = pmat
				env.sky = sky

	if sun != null:
		sun.rotation_degrees = Vector3(-24.0, -35.0, 0.0)
		sun.directional_shadow_blend_splits = true
		sun.shadow_blur = 1.65
		sun.shadow_bias = 0.025
		sun.light_energy = 1.65
		var family: String = StateMapBuilderScript.get_state_terrain_family(hub_id)
		match family:
			"red_rock_canyon", "desert_neon", "california_coast":
				sun.light_color = Color(1.0, 0.78, 0.52)
			"rockies_snow", "alaska_fjord", "great_lakes":
				sun.light_color = Color(1.0, 0.93, 0.84)
			"bayou_swamp", "florida_bay":
				sun.light_color = Color(1.0, 0.86, 0.64)
			_:
				sun.light_color = Color(1.0, 0.85, 0.66)
	_apply_user_graphics_preset()


func _apply_biome_atmosphere(biome: BiomeProfile) -> void:
	if biome == null or world_env == null or world_env.environment == null:
		return
	var env := world_env.environment
	env.background_mode = Environment.BG_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.08
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.15
	env.ssao_radius = 0.85
	env.ssao_intensity = 0.95
	env.ssao_power = 1.2
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = biome.fog_color
	env.fog_density = clampf(biome.fog_density, 0.0012, 0.0018)
	env.fog_aerial_perspective = 0.45
	env.fog_sky_affect = 0.0
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = biome.volumetric_fog_density
	env.volumetric_fog_albedo = biome.fog_color
	env.volumetric_fog_sky_affect = 0.0

	if not biome.hdri_path.is_empty() and ResourceLoader.exists(biome.hdri_path):
		var tex := ResourceLoader.load(biome.hdri_path)
		if tex is Texture2D:
			var sky := Sky.new()
			sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
			var pmat := PanoramaSkyMaterial.new()
			pmat.panorama = tex as Texture2D
			sky.sky_material = pmat
			env.sky = sky
			_apply_user_graphics_preset()
			return

	if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
		var sky_mat: ProceduralSkyMaterial = env.sky.sky_material
		sky_mat.sky_top_color = biome.sky_top_color
		sky_mat.sky_horizon_color = biome.sky_horizon_color
		sky_mat.ground_horizon_color = biome.sky_horizon_color
	_apply_user_graphics_preset()


func _spawn_next_harvester_tier() -> void:
	if _active_showcase_parent == null or not is_instance_valid(_active_showcase_parent):
		return
	if _active_showcase_node != null and is_instance_valid(_active_showcase_node):
		_active_showcase_node.queue_free()
		_active_showcase_node = null
	_showcase_tier = (_showcase_tier % 8) + 1
	var harvester := TutorialHarvesterShowcaseScript.new()
	harvester.setup(_showcase_tier, Vector3(0.0, 0.0, -28.5))
	harvester.defeated.connect(_on_showcase_harvester_defeated)
	_active_showcase_parent.add_child(harvester)
	_active_showcase_node = harvester
	if hud != null and hud.has_method("set_mission_text"):
		hud.call("set_mission_text", "EVIL AI T%d/8  |  [N] Next Tier  |  [M] 50-State Map" % _showcase_tier)


func _on_showcase_harvester_defeated(tier_num: int) -> void:
	SignalBus.ai_log_message.emit("[OVERRIDE] Evil AI Tier %d shattered! Next tier incoming..." % tier_num)
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(_spawn_next_harvester_tier)
