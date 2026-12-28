class_name EvilAIHarvester
extends EnemyBase

## 8-tier progressive Evil AI Harvester enemy system.
## Each US state spawns harvesters themed to its signature natural resource,
## tinted with the state's resource_color, actively firing extraction beams
## into glowing resource veins until alerted by the player.

const STATE_RESOURCES_PATH := "res://packs/base_campaign/data/state_resources.json"
const TIERS_PATH := "res://packs/base_campaign/data/evil_ai_tiers.json"

static var _state_resources_cache: Dictionary = {}
static var _tiers_cache: Array = []

signal boss_vitals_changed(boss_name: String, hp: float, max_hp: float, shield: float, max_shield: float, accent: Color)
signal boss_defeated(harvester: EvilAIHarvester)

@export var state_code: String = "FL"
@export var tier: int = 1
@export var resource_vein: Node3D = null
@export var force_boss: bool = false
@export var skip_auto_vo: bool = false

var tier_id: String = "t1_survey_skimmer"
var display_role: String = "Survey Skimmer"
var display_name: String = "[T1] Florida Phosphate Survey Skimmer"
var resource_name: String = "Phosphate"
var resource_color: Color = Color(0.0, 0.94, 1.0)
var megacorp: String = "OmniSynergy Dynamics"
var behavior: String = "flank_alert"
var asset_id: String = "enemies/evil_ai_t1"
var xp_reward: int = 35
var credits_reward: int = 25
var loot_rarity: String = "COMMON"
var is_boss: bool = false
var boss_phase: int = 1
var is_mining: bool = true

var _beam_mesh: MeshInstance3D = null
var _beam_mat: StandardMaterial3D = null
var _beam_pulse_t: float = 0.0
var _special_timer: float = 4.0
var _boss_attack_timer: float = 3.2
var _boss_attack_index: int = 0
var _summon_count: int = 0
var _flank_sign: float = 1.0


static func load_state_resources() -> Dictionary:
	if not _state_resources_cache.is_empty():
		return _state_resources_cache
	if not FileAccess.file_exists(STATE_RESOURCES_PATH):
		return {}
	var text := FileAccess.get_file_as_string(STATE_RESOURCES_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_state_resources_cache = parsed as Dictionary
	return _state_resources_cache


static func get_state_resource(code: String) -> Dictionary:
	var all := load_state_resources()
	var key := code.to_upper()
	if all.has(key):
		return all[key] as Dictionary
	return {
		"state_name": key,
		"short_resource": "Mineral Ore",
		"resources": "Mineral Ore & Aquifer Water",
		"resource_color": "#00F0FF",
		"megacorp": "OmniSynergy Dynamics",
		"site_name": "%s Extraction Site" % key,
		"flavor": "Automated extraction rigs harvesting regional resources.",
	}


static func load_tiers() -> Array:
	if not _tiers_cache.is_empty():
		return _tiers_cache
	if not FileAccess.file_exists(TIERS_PATH):
		return []
	var text := FileAccess.get_file_as_string(TIERS_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary and (parsed as Dictionary).has("tiers"):
		_tiers_cache = (parsed as Dictionary)["tiers"] as Array
	return _tiers_cache


static func get_tier_def(tier_num: int) -> Dictionary:
	var tiers := load_tiers()
	var clamped := clampi(tier_num, 1, 8)
	for entry in tiers:
		if entry is Dictionary and int((entry as Dictionary).get("tier", 0)) == clamped:
			return entry as Dictionary
	return {}


## Configures this harvester for a specific US state and Tier (1–8).
## Safe to call before or after adding to the scene tree.
func configure(p_state_code: String, p_tier: int, p_vein: Node3D = null) -> void:
	state_code = p_state_code.to_upper()
	tier = clampi(p_tier, 1, 8)
	resource_vein = p_vein

	var sdata := get_state_resource(state_code)
	var tdata := get_tier_def(tier)

	resource_name = str(sdata.get("short_resource", "Mineral Ore"))
	resource_color = Color.from_string(str(sdata.get("resource_color", "#00F0FF")), Color(0.0, 0.94, 1.0))
	megacorp = str(sdata.get("megacorp", "OmniSynergy Dynamics"))
	var st_name := str(sdata.get("state_name", state_code))

	if not tdata.is_empty():
		tier_id = str(tdata.get("id", "t%d_harvester" % tier))
		display_role = str(tdata.get("display_role", "Harvester"))
		asset_id = str(tdata.get("asset_id", "enemies/evil_ai_t%d" % tier))
		max_bio = float(tdata.get("hp", 60.0))
		max_shield = float(tdata.get("shield", 15.0))
		max_armor = float(tdata.get("armor", 0.0))
		attack_damage = float(tdata.get("damage", 8.0))
		move_speed = float(tdata.get("move_speed", 4.5))
		preferred_range = float(tdata.get("preferred_range", 12.0))
		attack_interval = float(tdata.get("attack_interval", 1.5))
		var sc := float(tdata.get("scale", 1.0))
		scale = Vector3.ONE * sc
		xp_reward = int(tdata.get("xp", 35))
		credits_reward = int(tdata.get("credits", 25))
		loot_rarity = str(tdata.get("loot_rarity", "COMMON"))
		behavior = str(tdata.get("behavior", "flank_alert"))
	else:
		tier_id = "t%d_harvester" % tier
		display_role = "Harvester"
		asset_id = "enemies/evil_ai_t%d" % tier

	enemy_id = tier_id
	body_color = resource_color
	is_boss = force_boss or tier >= 8
	display_name = "[T%d] %s %s %s" % [tier, st_name, resource_name, display_role]
	_flank_sign = -1.0 if (randi() % 2 == 0) else 1.0

	if health != null:
		health.max_bio = max_bio
		health.max_shield = max_shield
		health.max_armor = max_armor
		health.current_bio = max_bio
		health.current_shield = max_shield
		health.current_armor = max_armor

	_update_status_label()
	if is_boss and is_inside_tree():
		_notify_boss_hud()


func _ready() -> void:
	# Ensure stats and resource tint are populated before EnemyBase._ready builds visuals & health.
	if tier_id.is_empty() or display_name.is_empty():
		configure(state_code, tier, resource_vein)
	super._ready()
	add_to_group("evil_ai_harvesters")
	if is_boss:
		add_to_group("bosses")
	_build_extraction_beam()
	_update_status_label()
	if is_inside_tree() and not skip_auto_vo:
		var comms := get_tree().get_first_node_in_group("comms_banner")
		if comms != null and comms.has_method("play_harvester_vo"):
			comms.call("play_harvester_vo", tier, display_name)
	if is_boss:
		_notify_boss_hud()


func set_boss_mode(enabled: bool) -> void:
	force_boss = enabled
	is_boss = enabled or tier >= 8
	if is_boss:
		add_to_group("bosses")
		if is_inside_tree():
			_notify_boss_hud()


func get_taunt_archetype_key() -> String:
	return "evil_ai_harvester"


func _get_model_folder() -> String:
	var direct := "res://packs/base_campaign/assets/models/evil_ai/evil_ai_t%d" % clampi(tier, 1, 8)
	if ResourceLoader.exists(direct + ".glb") or FileAccess.file_exists(direct + ".glb"):
		return direct
	return "res://packs/base_campaign/assets/models/%s" % asset_id


func _build_fallback_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "HarvesterFallback_T%d" % tier

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.16, 0.19, 0.24)
	body_mat.metallic = 0.65
	body_mat.roughness = 0.35

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = resource_color
	accent_mat.emission_enabled = true
	accent_mat.emission = resource_color
	accent_mat.emission_energy_multiplier = 2.0

	# Core chassis (distinct silhouette per tier)
	var core := MeshInstance3D.new()
	if tier <= 2:
		var sm := SphereMesh.new()
		sm.radius = 0.42
		sm.height = 0.65
		sm.material = body_mat
		core.mesh = sm
		core.position = Vector3(0.0, 1.0, 0.0)
	elif tier == 3:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.12
		cm.bottom_radius = 0.48
		cm.height = 1.4
		cm.material = body_mat
		core.mesh = cm
		core.position = Vector3(0.0, 0.85, 0.0)
	elif tier == 4:
		var bm := BoxMesh.new()
		bm.size = Vector3(1.1, 1.35, 0.7)
		bm.material = body_mat
		core.mesh = bm
		core.position = Vector3(0.0, 0.9, 0.0)
	elif tier == 5:
		var bm := BoxMesh.new()
		bm.size = Vector3(1.2, 1.1, 1.4)
		bm.material = body_mat
		core.mesh = bm
		core.position = Vector3(0.0, 0.85, 0.0)
	elif tier == 6:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.55
		cm.bottom_radius = 0.75
		cm.height = 1.8
		cm.material = body_mat
		core.mesh = cm
		core.position = Vector3(0.0, 0.95, 0.0)
	elif tier == 7:
		var bm := BoxMesh.new()
		bm.size = Vector3(1.3, 1.85, 1.0)
		bm.material = body_mat
		core.mesh = bm
		core.position = Vector3(0.0, 1.05, 0.0)
	else:
		# Tier 8 Apex Overlord
		var bm := BoxMesh.new()
		bm.size = Vector3(1.7, 2.2, 1.3)
		bm.material = body_mat
		core.mesh = bm
		core.position = Vector3(0.0, 1.25, 0.0)
	root.add_child(core)

	# Glowing emissive accent ring / canister tinted with state resource_color
	var accent := MeshInstance3D.new()
	if tier == 5:
		# Exploding back canister weakspot
		var can := CylinderMesh.new()
		can.top_radius = 0.28
		can.bottom_radius = 0.28
		can.height = 0.9
		can.material = accent_mat
		accent.mesh = can
		accent.position = Vector3(0.0, 1.0, 0.78)
		accent.name = "CanisterWeakspot"
	elif tier >= 7:
		var crown := TorusMesh.new()
		crown.inner_radius = 0.65
		crown.outer_radius = 0.85
		crown.material = accent_mat
		accent.mesh = crown
		accent.position = Vector3(0.0, 2.15 if tier == 8 else 1.85, 0.0)
	else:
		var visor := BoxMesh.new()
		visor.size = Vector3(0.55, 0.16, 0.22)
		visor.material = accent_mat
		accent.mesh = visor
		accent.position = Vector3(0.0, 1.05, -0.38)
	root.add_child(accent)

	return root


func _build_extraction_beam() -> void:
	_beam_mesh = MeshInstance3D.new()
	_beam_mesh.name = "ExtractionBeam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.06
	cyl.bottom_radius = 0.11
	cyl.height = 1.0
	cyl.radial_segments = 6
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.albedo_color = resource_color
	_beam_mat.emission_enabled = true
	_beam_mat.emission = resource_color
	_beam_mat.emission_energy_multiplier = 2.6
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.albedo_color.a = 0.65
	cyl.material = _beam_mat
	_beam_mesh.mesh = cyl
	_beam_mesh.visible = false
	add_child(_beam_mesh)


func _physics_process(delta: float) -> void:
	if _dead:
		return

	_target = _acquire_target()
	var player_in_range := false
	if _target != null and is_inside_tree() and _target.is_inside_tree():
		var flat_dist := Vector2(_target.global_position.x - global_position.x, _target.global_position.z - global_position.z).length()
		player_in_range = flat_dist <= detection_range or _aggro_forced

	if player_in_range:
		is_mining = false
		_hide_beam()
		_tick_special_behavior(delta)
		if is_boss:
			_tick_boss_telegraphed_attacks(delta)
		super._physics_process(delta)
		if behavior == "flank_alert" and _target != null and is_inside_tree() and _target.is_inside_tree():
			var side := (global_position - _target.global_position).cross(Vector3.UP).normalized() * _flank_sign
			velocity.x += side.x * move_speed * 0.35
			velocity.z += side.z * move_speed * 0.35
	else:
		is_mining = resource_vein != null and is_instance_valid(resource_vein)
		_update_mining_beam(delta)


func _update_mining_beam(delta: float) -> void:
	if not is_mining or _beam_mesh == null or resource_vein == null or not is_instance_valid(resource_vein):
		_hide_beam()
		return
	if not is_inside_tree() or not resource_vein.is_inside_tree() or not _beam_mesh.is_inside_tree():
		_hide_beam()
		return
	_beam_pulse_t += delta * 5.0
	var origin := global_position + Vector3(0.0, body_height * 0.7, 0.0)
	var dest := resource_vein.global_position + Vector3(0.0, 1.0, 0.0)
	var dist := origin.distance_to(dest)
	if dist < 0.2:
		_hide_beam()
		return
	_beam_mesh.visible = true
	_beam_mesh.global_position = (origin + dest) * 0.5
	_beam_mesh.scale = Vector3(1.0 + sin(_beam_pulse_t) * 0.25, dist, 1.0 + sin(_beam_pulse_t) * 0.25)
	_beam_mesh.look_at(dest, Vector3.UP)
	_beam_mesh.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	if _beam_mat != null:
		_beam_mat.emission_energy_multiplier = 2.0 + sin(_beam_pulse_t * 1.4) * 0.9


func _tick_boss_telegraphed_attacks(delta: float) -> void:
	if _dead or not is_inside_tree() or _target == null or not is_instance_valid(_target) or not _target.is_inside_tree():
		return
	_boss_attack_timer -= delta
	if _boss_attack_timer > 0.0:
		return
	var origin := global_position + Vector3(0.0, body_height * 0.72, 0.0)
	var dest := _target.global_position + Vector3(0.0, 1.0, 0.0)
	var has_los := has_line_of_sight_to(_target, origin, dest)
	var next_index := _boss_attack_index + 1
	if next_index % 2 == 1:
		var flat_dist := Vector2(_target.global_position.x - global_position.x, _target.global_position.z - global_position.z).length()
		if not has_los and flat_dist > 10.0:
			_boss_attack_timer = 0.45
			return
		_boss_attack_index = next_index
		_boss_attack_timer = maxf(2.6, 5.2 - float(boss_phase - 1) * 0.85)
		_perform_telegraphed_aoe_slam()
	else:
		if not has_los:
			_boss_attack_timer = 0.45
			return
		_boss_attack_index = next_index
		_boss_attack_timer = maxf(2.6, 5.2 - float(boss_phase - 1) * 0.85)
		_perform_telegraphed_beam_attack()


func _perform_telegraphed_aoe_slam() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var slam_center := global_position
	var slam_radius := 8.5 if tier >= 8 else 7.0
	var telegraph_time := 1.25
	_trigger_taunt("firing")
	_spawn_ground_warning_ring(slam_center, slam_radius, Color(1.0, 0.25, 0.16), telegraph_time)
	var dmg := attack_damage * 1.35
	get_tree().create_timer(telegraph_time).timeout.connect(func() -> void:
		if _dead or not is_inside_tree() or get_tree() == null:
			return
		_spawn_combo_burst(slam_center + Vector3(0.0, 0.5, 0.0), resource_color, slam_radius * 0.95)
		var player := get_tree().get_first_node_in_group("player") as Node3D
		if player != null and is_instance_valid(player) and player.is_inside_tree():
			var d := Vector2(player.global_position.x - slam_center.x, player.global_position.z - slam_center.z).length()
			if d <= slam_radius and player.has_method("receive_damage"):
				if has_line_of_sight_to(player, slam_center + Vector3(0.0, 0.8, 0.0), player.global_position + Vector3(0.0, 1.0, 0.0)):
					player.receive_damage(dmg, WeaponData.Element.INCENDIARY, slam_center)
	)


func _perform_telegraphed_beam_attack() -> void:
	if not is_inside_tree() or get_tree() == null or _target == null or not is_instance_valid(_target) or not _target.is_inside_tree():
		return
	var origin := global_position + Vector3(0.0, body_height * 0.72, 0.0)
	var target_dest := _target.global_position + Vector3(0.0, 1.0, 0.0)
	if not has_line_of_sight_to(_target, origin, target_dest):
		return
	var locked_dest := target_dest
	var telegraph_time := 1.05
	_trigger_taunt("firing")
	_spawn_laser_telegraph(origin, locked_dest, resource_color, telegraph_time)
	_spawn_ground_warning_ring(Vector3(locked_dest.x, locked_dest.y - 0.9, locked_dest.z), 3.4, resource_color, telegraph_time)
	var dmg := attack_damage * 1.5
	get_tree().create_timer(telegraph_time).timeout.connect(func() -> void:
		if _dead or not is_inside_tree() or get_tree() == null:
			return
		var fire_origin := global_position + Vector3(0.0, body_height * 0.72, 0.0)
		var player := get_tree().get_first_node_in_group("player") as Node3D
		var hit := _raycast_world_occlusion(fire_origin, locked_dest, player)
		var beam_end: Vector3 = (hit.get("position", locked_dest) as Vector3) if not hit.is_empty() else locked_dest
		_spawn_laser_telegraph(fire_origin, beam_end, Color(1.0, 0.95, 0.85), 0.25)
		if not hit.is_empty():
			var scene_host := get_tree().current_scene as Node3D
			if scene_host != null:
				CombatVFX.spawn_hit_sparks(scene_host, beam_end, hit.get("normal", Vector3.UP) as Vector3, "SHOCK", false)
			return
		_spawn_combo_burst(beam_end, resource_color, 3.2)
		if player != null and is_instance_valid(player) and player.is_inside_tree():
			if player.global_position.distance_to(beam_end) <= 3.6 and player.has_method("receive_damage"):
				if has_line_of_sight_to(player, fire_origin, player.global_position + Vector3(0.0, 1.0, 0.0)):
					player.receive_damage(dmg, WeaponData.Element.SHOCK, fire_origin)
	)


func _hide_beam() -> void:
	if _beam_mesh != null:
		_beam_mesh.visible = false


func _tick_special_behavior(delta: float) -> void:
	_special_timer -= delta
	if _special_timer > 0.0:
		return

	match behavior:
		"ally_shield_aura":
			_special_timer = 5.0
			for n in get_tree().get_nodes_in_group("evil_ai_harvesters"):
				if n == self or not is_instance_valid(n):
					continue
				var h := n.get("health") as CoreHealthComponent
				if h != null and h.max_shield > 0.0:
					h.current_shield = minf(h.max_shield, h.current_shield + h.max_shield * 0.15)
		"minion_summon":
			_special_timer = 9.0
			var max_enemies := 16 if CombatJuice.is_high_quality() else 10
			if _summon_count < 3 and get_parent() != null and is_inside_tree() and _count_live_enemies() < max_enemies:
				_summon_count += 1
				var drone := EvilAIHarvester.new()
				drone.configure(state_code, 1, resource_vein)
				drone.position = position + Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
				get_parent().add_child(drone)
		"multi_phase_boss":
			_special_timer = 3.5
			if health != null and health.max_bio > 0.0:
				var ratio := health.current_bio / health.max_bio
				var new_phase := 3 if ratio < 0.34 else (2 if ratio < 0.67 else 1)
				if new_phase > boss_phase:
					boss_phase = new_phase
					attack_interval = maxf(0.8, attack_interval * 0.85)
					move_speed *= 1.15
					_notify_boss_hud()
		_:
			_special_timer = 4.0


func _count_live_enemies() -> int:
	var tree := get_tree()
	if tree == null:
		return 0
	var count := 0
	for n in tree.get_nodes_in_group("enemies"):
		if is_instance_valid(n) and n.is_inside_tree() and n.get("_dead") != true:
			count += 1
	return count


func _update_status_label() -> void:
	var label := get_node_or_null("StatusLabel") as Label3D
	if label == null:
		return
	var vitals := ""
	if health != null:
		vitals = "\nSHD %d | HP %d" % [int(ceil(health.current_shield)), int(ceil(health.current_bio))]
	label.text = "%s%s" % [display_name, vitals]
	label.modulate = resource_color


func _on_health_changed(bio: float, max_bio_now: float, shield: float, max_shield_now: float, armor: float, max_armor_now: float) -> void:
	super._on_health_changed(bio, max_bio_now, shield, max_shield_now, armor, max_armor_now)
	_update_status_label()
	if is_boss:
		boss_vitals_changed.emit(display_name, bio, max_bio_now, shield, max_shield_now, resource_color)
		_notify_boss_hud()


func _notify_boss_hud() -> void:
	if health == null or get_tree() == null:
		return
	var hud := _find_combat_hud()
	if hud != null and hud.has_method("show_boss_bar"):
		hud.call(
			"show_boss_bar",
			display_name,
			health.current_bio,
			health.max_bio,
			health.current_shield,
			health.max_shield,
			resource_color,
			health.current_armor,
			health.max_armor
		)


func _clear_boss_hud() -> void:
	if get_tree() == null:
		return
	var hud := _find_combat_hud()
	if hud != null and hud.has_method("hide_boss_bar"):
		hud.call("hide_boss_bar")


func _find_combat_hud() -> Node:
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null:
		return hud
	var cur := get_tree().current_scene
	if cur != null:
		return cur.find_child("CombatHUD", true, false)
	return null


func _on_died(owner_node: Node, killer: Node) -> void:
	if _dead:
		return
	if behavior == "exploding_canister" and get_tree() != null and is_inside_tree():
		var player := get_tree().get_first_node_in_group("player") as Node3D
		if player != null and player.is_inside_tree() and player.global_position.distance_to(global_position) < 6.0 and player.has_method("receive_damage"):
			player.receive_damage(attack_damage * 1.4, WeaponData.Element.INCENDIARY, global_position)
	if is_boss:
		boss_defeated.emit(self)
		_clear_boss_hud()
	super._on_died(owner_node, killer)
