class_name HeistManager
extends Node

## Multi-Stage Regional Megacorp Vault Heists (Phase 3).
## 5 replayable regional heists across the US super-regions:
##   1. Northeast  - OmniSynergy Data Vault (nyc_spire, OMNI)
##   2. Midwest    - NullForge Automated Foundry (il_chicago, NLFG)
##   3. South      - Bayou Bio-Reserve (la_nola, OMNI)
##   4. Southwest  - VektorCore Desert Reserve (az_phoenix, VKTR)
##   5. West Coast - Silicon Orbital Exchange (ca_la, VKTR)
## 3-Stage Loop:
##   Stage 1: Breach / Override 2 Security Relays
##   Stage 2: Crack the Megacorp Vault Core (spawns glowing vault + security wave)
##   Stage 3: Getaway Extraction (reach extraction beacon OR escape 4★/5★ pursuit)

signal heist_started(heist_id: String, approach: String, crew_ids: Array)
signal heist_stage_changed(stage: int, label: String)
signal heist_completed(heist_id: String, payout: int, ticker: String)
signal heist_aborted(heist_id: String)
signal heist_travel_requested(hub_id: String)

const PresidentPersonaScript = preload("res://core/companions/president_persona_behaviors.gd")
const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const MegacorpMarketScript = preload("res://core/economy/megacorp_market.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
const WeaponGeneratorScript = preload("res://core/combat/weapon_generator.gd")
const WeaponDataScript = preload("res://core/combat/weapon_data.gd")
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")

const MEGACORP_VAULT_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_megacorp_vault.glb"
const MEGACORP_BANK_GLB_PATH: String = "res://packs/base_campaign/assets/models/buildings/bldg_megacorp_bank.glb"
const VAULT_BLAST_DOOR_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_vault_blast_door.glb"
const SECURITY_TURRET_CAM_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_security_turret_cam.glb"
const DATA_CORE_PALLET_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_data_core_pallet.glb"

const HEIST_CATALOG: Array[Dictionary] = [
	{
		"id": "heist_ne_omni",
		"region": "Northeast",
		"name": "OmniSynergy Data Vault",
		"hub_id": "nyc_spire",
		"state_code": "NY",
		"corp_ticker": "OMNI",
		"corp_name": "OmniSynergy Dynamics",
		"base_payout": 2500,
		"xp_reward": 650,
		"crash_pct": 24.0,
		"description": "Infiltrate the Manhattan compliance tower archive and siphon OmniSynergy's black-ledger keys.",
	},
	{
		"id": "heist_mw_nlfg",
		"region": "Midwest",
		"name": "NullForge Automated Foundry",
		"hub_id": "il_chicago",
		"state_code": "IL",
		"corp_ticker": "NLFG",
		"corp_name": "NullForge",
		"base_payout": 2800,
		"xp_reward": 720,
		"crash_pct": 26.0,
		"description": "Sabotage the robotic assembly core beneath Chicago and seize experimental alloy schematics.",
	},
	{
		"id": "heist_s_bayou",
		"region": "South",
		"name": "Bayou Bio-Reserve",
		"hub_id": "la_nola",
		"state_code": "LA",
		"corp_ticker": "OMNI",
		"corp_name": "OmniSynergy Dynamics",
		"base_payout": 2650,
		"xp_reward": 690,
		"crash_pct": 25.0,
		"description": "Hit OmniSynergy's wetland biotech bunker outside New Orleans and purge the syndicate vault.",
	},
	{
		"id": "heist_sw_vktr",
		"region": "Southwest",
		"name": "VektorCore Desert Reserve",
		"hub_id": "az_phoenix",
		"state_code": "AZ",
		"corp_ticker": "VKTR",
		"corp_name": "VektorCore",
		"base_payout": 3000,
		"xp_reward": 780,
		"crash_pct": 28.0,
		"description": "Crack VektorCore's solar-hardened bullion silo in the Phoenix exclusion zone.",
	},
	{
		"id": "heist_wc_silicon",
		"region": "West Coast",
		"name": "Silicon Orbital Exchange",
		"hub_id": "ca_la",
		"state_code": "CA",
		"corp_ticker": "VKTR",
		"corp_name": "VektorCore",
		"base_payout": 3400,
		"xp_reward": 880,
		"crash_pct": 30.0,
		"description": "Drain VektorCore's high-frequency orbital clearinghouse overlooking the Los Angeles basin.",
	},
]

const STANCE_BONUSES: Dictionary = {
	"tech_support": {"hack_speed": 0.30, "armor_bonus": 0.0, "heat_reduction": 0.10, "label": "+30% Hack Speed, -10% Heat"},
	"sharpshooter": {"hack_speed": 0.20, "armor_bonus": 0.05, "heat_reduction": 0.15, "label": "+20% Hack Speed, -15% Heat"},
	"vanguard_brawler": {"hack_speed": 0.0, "armor_bonus": 0.25, "heat_reduction": 0.0, "label": "+25% Armor & Breach Toughness"},
	"heavy_artillery": {"hack_speed": 0.0, "armor_bonus": 0.22, "heat_reduction": 0.0, "label": "+22% Armor & Heavy Breach Power"},
	"guerrilla_flanker": {"hack_speed": 0.15, "armor_bonus": 0.0, "heat_reduction": 0.28, "label": "-28% Heat Gain & Faster Evasion"},
	"tactical_commander": {"hack_speed": 0.15, "armor_bonus": 0.10, "heat_reduction": 0.20, "label": "+15% Hack, +10% Armor, -20% Heat"},
}

var is_active: bool = false
var active_heist: Dictionary = {}
var active_approach: String = "stealth" # "stealth" | "loud"
var active_crew_ids: Array[String] = []
var current_stage: int = 0 # 0 idle, 1 relays, 2 vault, 3 extraction
var relays_completed: int = 0
var relays_total: int = 2
var vault_cracked: bool = false
var completed_heists: Array[String] = []

var _pending_spawn_in_hub: String = ""
var _spawned_props: Array[Node] = []
var _beacon_ref: Node3D = null
var _heat_manager: Node = null
var _market: Node = null
var _crew_bonuses: Dictionary = {"hack_speed": 0.0, "armor_bonus": 0.0, "heat_reduction": 0.0}
var _applied_shield_bonus: float = 0.0
var _extract_check_timer: float = 0.0


func _ready() -> void:
	add_to_group("heist_manager")


func bind_dependencies(heat_mgr: Node, market_node: Node) -> void:
	if _heat_manager != null and is_instance_valid(_heat_manager):
		if _heat_manager.has_signal("pursuit_state_changed") and _heat_manager.pursuit_state_changed.is_connected(_on_pursuit_state_changed):
			_heat_manager.pursuit_state_changed.disconnect(_on_pursuit_state_changed)
	_heat_manager = heat_mgr
	_market = market_node
	if _heat_manager != null and _heat_manager.has_signal("pursuit_state_changed"):
		if not _heat_manager.pursuit_state_changed.is_connected(_on_pursuit_state_changed):
			_heat_manager.pursuit_state_changed.connect(_on_pursuit_state_changed)


static func get_catalog() -> Array[Dictionary]:
	return HEIST_CATALOG.duplicate(true)


static func get_heist_by_id(heist_id: String) -> Dictionary:
	for h in HEIST_CATALOG:
		if str(h.get("id", "")) == heist_id:
			return h.duplicate(true)
	return {}


static func compute_crew_bonuses(crew_ids: Array) -> Dictionary:
	var hack_speed := 0.0
	var armor_bonus := 0.0
	var heat_reduction := 0.0
	var summaries: Array[String] = []
	for raw_id in crew_ids:
		var cid := str(raw_id).to_lower().strip_edges()
		if cid.is_empty():
			continue
		var prof := PresidentPersonaScript.get_profile(cid)
		var stance := str(prof.get("stance", "tactical_commander"))
		var b: Dictionary = STANCE_BONUSES.get(stance, STANCE_BONUSES["tactical_commander"])
		hack_speed += float(b.get("hack_speed", 0.0))
		armor_bonus += float(b.get("armor_bonus", 0.0))
		heat_reduction += float(b.get("heat_reduction", 0.0))
		var spec := SidekickCatalogScript.get_sidekick(cid)
		var cname := str(spec.get("name", cid))
		summaries.append("%s (%s): %s" % [cname, stance.replace("_", " ").capitalize(), str(b.get("label", ""))])
	return {
		"hack_speed": clampf(hack_speed, 0.0, 0.85),
		"armor_bonus": clampf(armor_bonus, 0.0, 0.65),
		"heat_reduction": clampf(heat_reduction, 0.0, 0.60),
		"summaries": summaries,
	}


func get_estimated_payout(heist_id: String, approach: String) -> int:
	var h := get_heist_by_id(heist_id)
	if h.is_empty():
		return 0
	var base := float(h.get("base_payout", 2500))
	if approach.to_lower() == "loud":
		base *= 1.25
	return int(round(base))


func start_heist(heist_id: String, approach: String, crew_ids: Array, active_hub_id: String = "") -> bool:
	var spec := get_heist_by_id(heist_id)
	if spec.is_empty():
		return false
	if is_active:
		abort_heist(false)

	active_heist = spec
	active_approach = "loud" if approach.to_lower() == "loud" else "stealth"
	active_crew_ids.clear()
	for raw_id in crew_ids:
		var cid := str(raw_id).to_lower().strip_edges()
		if not cid.is_empty() and active_crew_ids.size() < 2:
			active_crew_ids.append(cid)

	_crew_bonuses = compute_crew_bonuses(active_crew_ids)
	is_active = true
	current_stage = 1
	relays_completed = 0
	relays_total = 2
	vault_cracked = false

	_apply_crew_modifiers()

	var target_hub := str(spec.get("hub_id", "nyc_spire"))
	heist_started.emit(heist_id, active_approach, active_crew_ids.duplicate())

	if active_hub_id == target_hub:
		_spawn_stage1_relays()
	else:
		_pending_spawn_in_hub = target_hub
		heist_travel_requested.emit(target_hub)

	return true


func notify_hub_loaded(hub_id: String) -> void:
	if not is_active:
		return
	if not _pending_spawn_in_hub.is_empty() and hub_id == _pending_spawn_in_hub:
		_pending_spawn_in_hub = ""
		_spawn_stage1_relays()
	elif hub_id != str(active_heist.get("hub_id", "")):
		# Player left the target heist state hub cleanly
		abort_heist(true)


func abort_heist(show_toast: bool = true) -> void:
	if not is_active:
		return
	var hid := str(active_heist.get("id", ""))
	_clear_props()
	_revert_crew_modifiers()
	is_active = false
	active_heist = {}
	current_stage = 0
	relays_completed = 0
	vault_cracked = false
	_pending_spawn_in_hub = ""
	heist_aborted.emit(hid)
	if show_toast:
		_show_hud_toast("HEIST ABORTED", 3.0)


func _apply_crew_modifiers() -> void:
	var heat_red := float(_crew_bonuses.get("heat_reduction", 0.0))
	if _heat_manager != null and _heat_manager.has_method("set_crew_modifiers"):
		_heat_manager.call("set_crew_modifiers", 1.0 - heat_red, 1.0 + heat_red * 0.85)
	var armor_b := float(_crew_bonuses.get("armor_bonus", 0.0))
	if armor_b > 0.0:
		var player := _get_player()
		if player != null and player.get("health_component") != null:
			var hc = player.health_component
			var add_shd := roundf(float(hc.max_shield) * armor_b)
			hc.max_shield += add_shd
			hc.current_shield = hc.max_shield
			_applied_shield_bonus = add_shd


func _revert_crew_modifiers() -> void:
	if _heat_manager != null and _heat_manager.has_method("set_crew_modifiers"):
		_heat_manager.call("set_crew_modifiers", 1.0, 1.0)
	if _applied_shield_bonus > 0.0:
		var player := _get_player()
		if player != null and player.get("health_component") != null:
			var hc = player.health_component
			hc.max_shield = maxf(50.0, hc.max_shield - _applied_shield_bonus)
			hc.current_shield = minf(hc.current_shield, hc.max_shield)
		_applied_shield_bonus = 0.0


func _get_heist_origin() -> Vector3:
	var player := _get_player()
	if player != null:
		return player.global_position
	return Vector3(0.0, 0.0, -8.0)


func _sample_ground(pos: Vector3) -> Vector3:
	var hub_id := str(active_heist.get("hub_id", "nyc_spire"))
	var y := 0.0
	if hub_id != "nyc_spire":
		y = StateMapBuilder.sample_terrain_height(pos.x, pos.z, hub_id)
	return Vector3(pos.x, y, pos.z)


func _spawn_stage1_relays() -> void:
	_clear_props()
	current_stage = 1
	relays_completed = 0
	var host := get_tree().current_scene if get_tree() != null else null
	if host == null:
		return
	var origin := _get_heist_origin()
	var offsets := [Vector3(-12.0, 0.0, -14.0), Vector3(12.0, 0.0, -14.0)]
	var hack_speed_mult := 1.0 + float(_crew_bonuses.get("hack_speed", 0.0))
	var accent := Color(0.18, 0.92, 1.0) if active_approach == "stealth" else Color(1.0, 0.42, 0.16)

	for i in range(offsets.size()):
		var pos := _sample_ground(origin + offsets[i])
		var relay := _HeistProp.new()
		relay.setup(
			"relay",
			"SECURITY RELAY %d/2" % (i + 1),
			"[E] %s Relay %d" % [("Override" if active_approach == "stealth" else "Breach"), i + 1],
			accent,
			func(p: _HeistProp) -> void: _on_relay_completed(p)
		)
		relay.name = "HeistRelay_%d" % i
		relay.hack_mult = hack_speed_mult
		relay.add_to_group("objectives")
		host.add_child(relay)
		relay.global_position = pos
		_spawned_props.append(relay)

	if active_approach == "loud":
		if _heat_manager != null and _heat_manager.has_method("set_heat_level_min"):
			_heat_manager.call("set_heat_level_min", 4)
		_spawn_security_wave(origin + Vector3(0.0, 0.0, -18.0), 4, false)
	else:
		if _heat_manager != null and _heat_manager.has_method("set_heat_level_min"):
			_heat_manager.call("set_heat_level_min", 1)

	var label := "STAGE 1/3: %s 2 SECURITY RELAYS (0/2)" % ("OVERRIDE" if active_approach == "stealth" else "BREACH")
	heist_stage_changed.emit(1, label)
	_show_stage_banner(
		"HEIST: %s" % str(active_heist.get("name", "VAULT")).to_upper(),
		"%s  |  %s" % [active_approach.to_upper(), label]
	)


func _on_relay_completed(prop: _HeistProp) -> void:
	if not is_active or current_stage != 1:
		return
	relays_completed += 1
	prop.mark_done()
	if _heat_manager != null and _heat_manager.has_method("add_heat"):
		_heat_manager.call("add_heat", 10.0 if active_approach == "stealth" else 16.0)
	_show_hud_toast("RELAY %d / %d %s!" % [relays_completed, relays_total, "OVERRIDDEN" if active_approach == "stealth" else "BREACHED"], 3.0)
	if relays_completed >= relays_total:
		_spawn_stage2_vault()
	else:
		var lbl := "STAGE 1/3: SECURITY RELAYS (%d/%d)" % [relays_completed, relays_total]
		heist_stage_changed.emit(1, lbl)


func _spawn_stage2_vault() -> void:
	_clear_props()
	current_stage = 2
	var host := get_tree().current_scene if get_tree() != null else null
	if host == null:
		return
	var origin := _get_heist_origin()
	var vault_pos := _sample_ground(origin + Vector3(0.0, 0.0, -16.0))
	var vault := _HeistProp.new()
	vault.setup(
		"vault",
		"MEGACORP VAULT CORE",
		"[E] Crack %s Vault Core" % str(active_heist.get("corp_ticker", "CORP")),
		Color(1.0, 0.80, 0.20),
		func(p: _HeistProp) -> void: _on_vault_cracked(p)
	)
	vault.name = "HeistVaultCore"
	vault.add_to_group("objectives")
	host.add_child(vault)
	vault.global_position = vault_pos
	_spawned_props.append(vault)

	# Pack K: flanking data core pallet & ceiling security turret/camera hazards
	for side_x in [-4.8, 4.8]:
		var cam := _HeistProp.new()
		cam.setup(
			"turret_cam",
			"SECURITY TURRET CAM",
			"[E] Jam Turret Camera",
			Color(1.0, 0.28, 0.20),
			func(p: _HeistProp) -> void: p.mark_done()
		)
		cam.name = "HeistTurretCam_%s" % ("L" if side_x < 0.0 else "R")
		host.add_child(cam)
		cam.global_position = _sample_ground(vault_pos + Vector3(side_x, 0.0, 2.5))
		_spawned_props.append(cam)

	var pallet := _HeistProp.new()
	pallet.setup(
		"data_pallet",
		"DATA CORE PALLET",
		"[E] Tag Data Core Haul",
		Color(0.20, 0.94, 1.0),
		func(p: _HeistProp) -> void: p.mark_done()
	)
	pallet.name = "HeistDataCorePallet"
	host.add_child(pallet)
	pallet.global_position = _sample_ground(vault_pos + Vector3(3.4, 0.0, -2.0))
	_spawned_props.append(pallet)

	_spawn_security_wave(vault_pos + Vector3(0.0, 0.0, -4.0), 4 if active_approach == "loud" else 3, false)
	if _heat_manager != null and _heat_manager.has_method("set_heat_level_min"):
		_heat_manager.call("set_heat_level_min", 4 if active_approach == "loud" else 2)

	var label := "STAGE 2/3: CRACK THE %s VAULT CORE" % str(active_heist.get("corp_ticker", "CORP"))
	heist_stage_changed.emit(2, label)
	_show_stage_banner("RELAYS DISABLED", label)


func _on_vault_cracked(prop: _HeistProp) -> void:
	if not is_active or current_stage != 2:
		return
	vault_cracked = true
	prop.mark_done()
	if _heat_manager != null and _heat_manager.has_method("set_heat_level_min"):
		_heat_manager.call("set_heat_level_min", 5 if active_approach == "loud" else 4)
	_spawn_security_wave(prop.global_position + Vector3(0.0, 0.0, -6.0), 3, active_approach == "loud")
	_spawn_stage3_extraction(prop.global_position)


func _spawn_stage3_extraction(from_pos: Vector3) -> void:
	_clear_props()
	current_stage = 3
	var host := get_tree().current_scene if get_tree() != null else null
	if host == null:
		return
	var extract_pos := _sample_ground(from_pos + Vector3(24.0, 0.0, 26.0))
	var beacon := _HeistProp.new()
	beacon.setup(
		"beacon",
		"EXTRACTION BEACON",
		"[E] Extract with Vault Haul",
		Color(0.24, 1.0, 0.56),
		func(_p: _HeistProp) -> void: _complete_heist("BEACON EXTRACTION")
	)
	beacon.name = "HeistExtractionBeacon"
	beacon.add_to_group("objectives")
	host.add_child(beacon)
	beacon.global_position = extract_pos
	_beacon_ref = beacon
	_spawned_props.append(beacon)

	var label := "STAGE 3/3: REACH EXTRACTION BEACON OR ESCAPE PURSUIT"
	heist_stage_changed.emit(3, label)
	_show_stage_banner("VAULT CRACKED!", label)


func _process(delta: float) -> void:
	if not is_active or current_stage != 3:
		return
	_extract_check_timer -= delta
	if _extract_check_timer > 0.0:
		return
	_extract_check_timer = 0.35
	if _beacon_ref != null and is_instance_valid(_beacon_ref):
		var player := _get_player()
		if player != null and player.global_position.distance_to(_beacon_ref.global_position) <= 4.2:
			_complete_heist("BEACON EXTRACTION")


func _on_pursuit_state_changed(state: String, _evade_progress: float, heat_level: int) -> void:
	if is_active and current_stage == 3 and state == "clear" and heat_level <= 0:
		_complete_heist("PURSUIT EVADED")


func _complete_heist(method_label: String) -> void:
	if not is_active:
		return
	var hid := str(active_heist.get("id", ""))
	var hname := str(active_heist.get("name", "Megacorp Vault"))
	var ticker := str(active_heist.get("corp_ticker", "OMNI"))
	var crash_pct := float(active_heist.get("crash_pct", 25.0))
	var xp_reward := int(active_heist.get("xp_reward", 700))
	var payout := get_estimated_payout(hid, active_approach)

	if not completed_heists.has(hid):
		completed_heists.append(hid)

	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("add_credits"):
			sm.call("add_credits", payout)
		if sm.has_method("add_xp"):
			sm.call("add_xp", xp_reward)
		if sm.has_method("mark_heist_completed"):
			sm.call("mark_heist_completed", hid)
		if sm.has_method("save_profile"):
			sm.call("save_profile")

	# Guaranteed high-rarity loot drop (EPIC or LEGENDARY)
	_spawn_heist_loot_drop()

	# Crash the target megacorp's stock sharply
	if _market != null and _market.has_method("crash_corp"):
		_market.call("crash_corp", ticker, crash_pct, "VAULT HEIST: " + hname.to_upper(), sm)

	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event"):
		sb.objective_event.emit("heist_completed", hid, PackedStringArray(["heist", ticker]), self)

	_clear_props()
	_revert_crew_modifiers()
	is_active = false
	active_heist = {}
	current_stage = 0
	relays_completed = 0
	vault_cracked = false
	_pending_spawn_in_hub = ""

	heist_completed.emit(hid, payout, ticker)
	_show_stage_banner(
		"HEIST COMPLETE — %s" % method_label,
		"%s: +%d CR  |  +%d XP  |  %s CRASHED -%.0f%%" % [hname.to_upper(), payout, xp_reward, ticker, crash_pct],
		4.5
	)
	_show_hud_toast("VAULT LOOT DROPPED! Check nearby high-rarity beacon.", 4.5)


func _spawn_heist_loot_drop() -> void:
	var host := get_tree().current_scene if get_tree() != null else null
	var player := _get_player()
	if host == null or player == null or LootPickupScene == null:
		return
	var drop := LootPickupScene.instantiate() as Node3D
	var w = WeaponGeneratorScript.generate()
	if w != null:
		w.rarity = WeaponDataScript.Rarity.LEGENDARY if (active_approach == "loud" or randf() < 0.45) else WeaponDataScript.Rarity.EPIC
		drop.set("weapon", w)
	host.add_child(drop)
	var dpos := player.global_position + (-player.global_transform.basis.z * 2.6)
	dpos.y = maxf(player.global_position.y, _sample_ground(dpos).y + 0.15)
	drop.global_position = dpos


func _spawn_security_wave(center: Vector3, count: int, with_harvester: bool) -> void:
	var host := get_tree().current_scene if get_tree() != null else null
	if host == null:
		return
	var guard_roles: Array[String] = ["corp_heavy_riot", "corp_trooper", "corp_sniper_drone", "cyber_hound"]
	for i in range(count):
		var role := guard_roles[i % guard_roles.size()]
		var ang := (TAU * float(i)) / float(maxi(count, 1))
		var pos := _sample_ground(center + Vector3(cos(ang) * 4.5, 0.0, sin(ang) * 4.5))
		var unit := EnemyBase.new()
		var heavy := (role == "corp_heavy_riot")
		var hound := (role == "cyber_hound")
		var drone := (role == "corp_sniper_drone")
		unit.enemy_id = "heist_guard_%s" % role
		unit.faction = "HOSTILE"
		unit.max_bio = 165.0 if heavy else (105.0 if hound else (95.0 if drone else 125.0))
		unit.max_shield = 85.0 if heavy else (30.0 if hound else (55.0 if drone else 48.0))
		unit.max_armor = 70.0 if heavy else (20.0 if drone else 35.0)
		unit.move_speed = 4.4 if heavy else (7.6 if hound else (5.8 if drone else 4.9))
		unit.attack_damage = 15.0 if heavy else (16.5 if drone else 12.0)
		unit.body_color = Color(1.0, 0.24, 0.16) if heavy else (Color(0.98, 0.56, 0.14) if hound else Color(0.95, 0.44, 0.14))
		unit.body_height = 2.02 if heavy else (1.05 if hound else (1.35 if drone else 1.84))
		unit.body_radius = 0.54 if heavy else (0.38 if hound else (0.42 if drone else 0.48))
		unit._aggro_forced = true
		unit._spawn_aggro_delay = 0.0
		host.add_child(unit)
		unit.global_position = pos + Vector3(0.0, 0.2, 0.0)
	if with_harvester:
		var harv := EvilAIHarvester.new()
		harv.name = "HeistSecurityHarvester"
		harv.configure(str(active_heist.get("state_code", "NY")), 5, null)
		host.add_child(harv)
		harv.global_position = center + Vector3(0.0, 0.3, -4.0)


func _clear_props() -> void:
	for p in _spawned_props:
		if p != null and is_instance_valid(p):
			p.queue_free()
	_spawned_props.clear()
	_beacon_ref = null


func _get_player() -> Node3D:
	var tree := get_tree()
	if tree == null:
		return null
	var p := tree.get_first_node_in_group("player") as Node3D
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		return null
	return p


func _show_hud_toast(msg: String, duration: float = 3.5) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var hud := tree.get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", msg, duration)


func _show_stage_banner(title: String, sub: String, duration: float = 3.2) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var hud := tree.get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_stage_banner"):
		hud.call("show_stage_banner", title, sub, duration)


class _HeistProp extends StaticBody3D:
	var kind: String = "relay"
	var label_text: String = "HEIST PROP"
	var prompt_text: String = "[E] Interact"
	var accent: Color = Color(0.2, 0.9, 1.0)
	var hack_mult: float = 1.0
	var _callback: Callable = Callable()
	var _done: bool = false
	var _ring: MeshInstance3D = null
	var _t: float = 0.0

	func setup(p_kind: String, p_label: String, p_prompt: String, p_accent: Color, cb: Callable) -> void:
		kind = p_kind
		label_text = p_label
		prompt_text = p_prompt
		accent = p_accent
		_callback = cb

	func _ready() -> void:
		add_to_group("interactables")
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.2, 2.8, 2.2) if kind == "vault" else Vector3(1.4, 2.2, 1.4)
		col.shape = bs
		col.position = Vector3(0.0, bs.size.y * 0.5, 0.0)
		add_child(col)

		var hull_mat := StandardMaterial3D.new()
		hull_mat.albedo_color = Color(0.12, 0.15, 0.22)
		hull_mat.metallic = 0.78
		hull_mat.roughness = 0.30

		var glow_mat := StandardMaterial3D.new()
		glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow_mat.albedo_color = accent
		glow_mat.emission_enabled = true
		glow_mat.emission = accent
		glow_mat.emission_energy_multiplier = 3.2

		if kind == "vault":
			var bank_glb := GLBModelLoaderScript.load_glb_if_exists(MEGACORP_BANK_GLB_PATH)
			if bank_glb != null:
				bank_glb.name = "MegacorpBankExteriorGLB"
				bank_glb.position = Vector3(0.0, 0.0, -7.2)
				add_child(bank_glb)
				GLBModelLoaderScript.auto_scale_and_ground_footprint(bank_glb, 11.0, 16.0, true)
				StylizedMaterialLibScript.apply_ink_outline_recursive(bank_glb, 0.020)
			if ResourceLoader.exists(VAULT_BLAST_DOOR_GLB_PATH):
				var door_glb := GLBModelLoaderScript.load_glb(VAULT_BLAST_DOOR_GLB_PATH)
				if door_glb != null:
					door_glb.name = "VaultBlastDoorGLB"
					door_glb.position = Vector3(0.0, 0.0, 2.4)
					add_child(door_glb)
					GLBModelLoaderScript.auto_scale_and_ground_footprint(door_glb, 3.2, 3.6, true)
					AssetResolver.apply_cel_style(door_glb, accent)
					StylizedMaterialLibScript.apply_ink_outline_recursive(door_glb, 0.018)
			var vault_glb := GLBModelLoaderScript.load_glb_if_exists(MEGACORP_VAULT_GLB_PATH)
			if vault_glb != null:
				vault_glb.name = "MegacorpVaultGLB"
				add_child(vault_glb)
				GLBModelLoaderScript.auto_scale_and_ground_footprint(vault_glb, 2.6, 2.8, true)
				AssetResolver.apply_cel_style(vault_glb, accent)
				StylizedMaterialLibScript.apply_ink_outline_recursive(vault_glb, 0.020)
			else:
				var body := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(2.4, 2.6, 2.4)
				bm.material = hull_mat
				body.mesh = bm
				body.position = Vector3(0.0, 1.3, 0.0)
				add_child(body)

				var core := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.72
				sm.height = 1.44
				sm.material = glow_mat
				core.mesh = sm
				core.position = Vector3(0.0, 1.65, 1.1)
				add_child(core)
		elif kind == "turret_cam":
			var used_cam := false
			if ResourceLoader.exists(SECURITY_TURRET_CAM_GLB_PATH):
				var cam_glb := GLBModelLoaderScript.load_glb(SECURITY_TURRET_CAM_GLB_PATH)
				if cam_glb != null:
					used_cam = true
					cam_glb.name = "SecurityTurretCamGLB"
					cam_glb.position = Vector3(0.0, 2.4, 0.0)
					add_child(cam_glb)
					GLBModelLoaderScript.auto_scale_and_ground_footprint(cam_glb, 1.0, 1.2, true)
					AssetResolver.apply_cel_style(cam_glb, accent)
					StylizedMaterialLibScript.apply_ink_outline_recursive(cam_glb, 0.014)
			if not used_cam:
				var pole := MeshInstance3D.new()
				var pm := CylinderMesh.new()
				pm.top_radius = 0.14
				pm.bottom_radius = 0.20
				pm.height = 2.4
				pm.material = hull_mat
				pole.mesh = pm
				pole.position = Vector3(0.0, 1.2, 0.0)
				add_child(pole)
				var head := MeshInstance3D.new()
				var hm := BoxMesh.new()
				hm.size = Vector3(0.55, 0.42, 0.72)
				hm.material = glow_mat
				head.mesh = hm
				head.position = Vector3(0.0, 2.55, 0.15)
				add_child(head)
		elif kind == "data_pallet":
			var used_pal := false
			if ResourceLoader.exists(DATA_CORE_PALLET_GLB_PATH):
				var pal_glb := GLBModelLoaderScript.load_glb(DATA_CORE_PALLET_GLB_PATH)
				if pal_glb != null:
					used_pal = true
					pal_glb.name = "DataCorePalletGLB"
					add_child(pal_glb)
					GLBModelLoaderScript.auto_scale_and_ground_footprint(pal_glb, 1.6, 2.2, true)
					AssetResolver.apply_cel_style(pal_glb, accent)
					StylizedMaterialLibScript.apply_ink_outline_recursive(pal_glb, 0.016)
			if not used_pal:
				var crate := MeshInstance3D.new()
				var cm := BoxMesh.new()
				cm.size = Vector3(1.8, 1.2, 1.4)
				cm.material = hull_mat
				crate.mesh = cm
				crate.position = Vector3(0.0, 0.6, 0.0)
				add_child(crate)
				var strip := MeshInstance3D.new()
				var sm := BoxMesh.new()
				sm.size = Vector3(1.6, 0.22, 1.46)
				sm.material = glow_mat
				strip.mesh = sm
				strip.position = Vector3(0.0, 0.95, 0.0)
				add_child(strip)
		elif kind == "beacon":
			var beam := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.45
			cm.bottom_radius = 0.45
			cm.height = 24.0
			var bmat := glow_mat.duplicate() as StandardMaterial3D
			bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			bmat.albedo_color = Color(accent.r, accent.g, accent.b, 0.45)
			cm.material = bmat
			beam.mesh = cm
			beam.position = Vector3(0.0, 12.0, 0.0)
			add_child(beam)

			var pad := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 2.6
			pm.bottom_radius = 2.8
			pm.height = 0.22
			pm.material = glow_mat
			pad.mesh = pm
			pad.position = Vector3(0.0, 0.11, 0.0)
			add_child(pad)
		else:
			var pylon := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.48
			pm.bottom_radius = 0.65
			pm.height = 2.3
			pm.material = hull_mat
			pylon.mesh = pm
			pylon.position = Vector3(0.0, 1.15, 0.0)
			add_child(pylon)

			var cap := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.38
			sm.height = 0.76
			sm.material = glow_mat
			cap.mesh = sm
			cap.position = Vector3(0.0, 2.55, 0.0)
			add_child(cap)

		_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.65 if kind == "vault" else 1.25
		tm.outer_radius = 1.88 if kind == "vault" else 1.46
		tm.material = glow_mat
		_ring.mesh = tm
		_ring.position = Vector3(0.0, 0.22, 0.0)
		add_child(_ring)

		var lbl := Label3D.new()
		lbl.text = label_text
		lbl.font_size = 28
		lbl.pixel_size = 0.0082
		lbl.outline_size = 6
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = accent
		lbl.position = Vector3(0.0, 3.6 if kind == "vault" else 3.2, 0.0)
		add_child(lbl)

	func _process(delta: float) -> void:
		_t += delta
		if _ring != null and is_instance_valid(_ring):
			_ring.position.y = 0.22 + sin(_t * 3.0) * 0.14

	func get_interaction_prompt() -> String:
		return "" if _done else prompt_text

	func set_highlighted(_enabled: bool) -> void:
		pass

	func interact(_actor: Node = null) -> String:
		if _done:
			return ""
		if _callback.is_valid():
			_callback.call(self)
		return label_text + " triggered."

	func mark_done() -> void:
		_done = true
