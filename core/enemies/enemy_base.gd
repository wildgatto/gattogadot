class_name EnemyBase
extends CharacterBody3D

## Shared corp enemy base for all faction combatants (drone / enforcer / boss).
## Builds its own collision, visual mesh, and CoreHealthComponent at runtime,
## so variant scenes only need to override the exported stat blocks.

signal enemy_died(enemy: EnemyBase)
signal enemy_subverted(enemy: EnemyBase)

@export_group("Identity")
@export var enemy_id: String = "corp_drone"
@export var faction: String = "HOSTILE"

@export_group("Vitals")
@export var max_bio: float = 100.0
@export var max_shield: float = 0.0
@export var max_armor: float = 0.0

@export_group("Combat AI")
@export var megacorp_tactic: String = "" # "omnisynergy" | "vektorcore" | "nullforge"
@export var move_speed: float = 4.0
@export var preferred_range: float = 14.0
@export var detection_range: float = 35.0
@export var attack_damage: float = 10.0
@export var attack_interval: float = 1.5

@export_group("Appearance")
@export var body_color: Color = Color(0.75, 0.2, 0.25)
@export var body_radius: float = 0.45
@export var body_height: float = 1.6

@export_group("Loot")
@export var loot_drop_scene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
@export_range(0.0, 1.0) var loot_drop_chance: float = 1.0

var health: CoreHealthComponent = null

var _target: Node3D = null
var _attack_timer: float = 0.0
var _flash_timer: float = 0.0
var _spawn_aggro_delay: float = 3.0
var _aggro_forced: bool = false
var _dead: bool = false
var _shocked: bool = false
var _spawn_origin: Vector3 = Vector3.ZERO
var _patrol_time: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_switch_timer: float = 2.5
var _telegraph_timer: float = 0.0
var _telegraph_duration: float = 0.25
var _burst_shots_left: int = 0
var _burst_timer: float = 0.0
var _cover_seek_timer: float = 0.0
var _cover_target: Vector3 = Vector3.ZERO
# Elemental Primer & Combo Reaction state
var _primer_element: int = -1
var _primer_timer: float = 0.0
const CombatVFX = preload("res://core/combat/combat_vfx.gd")
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")
const ProceduralLocomotionScript = preload("res://core/visuals/procedural_locomotion.gd")
const PRIMER_DURATION: float = 5.0

const PACK_I_ENEMY_GLBS: Dictionary = {
	"corp_trooper": "res://packs/base_campaign/assets/models/enemies/enemy_corp_trooper.glb",
	"corp_heavy_riot": "res://packs/base_campaign/assets/models/enemies/enemy_corp_heavy_riot.glb",
	"corp_sniper_drone": "res://packs/base_campaign/assets/models/enemies/enemy_corp_sniper_drone.glb",
	"wasteland_raider": "res://packs/base_campaign/assets/models/enemies/enemy_wasteland_raider.glb",
	"rebel_militia": "res://packs/base_campaign/assets/models/enemies/enemy_rebel_militia.glb",
	"cyber_hound": "res://packs/base_campaign/assets/models/enemies/enemy_cyber_hound.glb",
}
var _stun_timer: float = 0.0
var _disarmed_timer: float = 0.0
var _crippled_timer: float = 0.0
var _toxic_decay_timer: float = 0.0
var _toxic_decay_tick: float = 0.0
var _combo_cooldown: float = 0.0
const FactionReputationScript = preload("res://core/rpg/faction_reputation.gd")
var _muzzle_light: OmniLight3D = null
const ENEMY_TAUNTS_PATH: String = "res://packs/base_campaign/data/enemy_taunts.json"
static var _enemy_taunts_cache: Dictionary = {}
static var _enemy_taunts_loaded: bool = false

var _health_bar_3d: EnemyHealthBar3D = null
var _taunt_label: Label3D = null
var _taunt_timer: float = 0.0
var _taunt_fade_timer: float = 0.0
var _taunt_cooldown: float = 0.0
var _last_taunt_line: String = ""
var _aggro_taunt_played: bool = false
var _low_hp_taunt_played: bool = false
const TAUNT_LINES: PackedStringArray = [
	"Rogue unit spotted!",
	"OmniSynergy owns this plaza!",
	"Hold still, scrap-heap!",
	"Taking fire!",
	"Compliance is mandatory!",
]

var _body_mesh: MeshInstance3D = null
var _all_meshes: Array[MeshInstance3D] = []
var _visual_root: Node3D = null
var _flash_mat: StandardMaterial3D = null
var _ally_mat: StandardMaterial3D = null
var _last_hit_element: int = 0
var _loco: ProceduralLocomotionScript = ProceduralLocomotionScript.new()
var _flank_burst_timer: float = 0.0
var _flank_burst_cd: float = 3.2
var _evade_timer: float = 0.0
var _evade_cd: float = 1.6
var _evade_dir: float = 1.0
var _juke_phase: float = 0.0
var _was_on_floor_enemy: bool = true

# --- Perf: cached node refs + distance-based AI tick throttling ---
# <45m: full-rate AI ticks; 45-95m: half-rate; >95m: quarter-rate.
const AI_FULL_TICK_DISTANCE: float = 45.0
const AI_HALF_TICK_DISTANCE: float = 95.0
var _player_ref: Node3D = null
var _combat_hud_ref: Node = null
var _ai_tick_scale: float = 1.0
var _ai_tick_phase: float = 0.0
var _ai_full_tick: bool = true


func _ready() -> void:
	add_to_group("enemies")
	_spawn_origin = global_position
	_patrol_time = randf() * TAU
	_strafe_dir = -1.0 if (randi() % 2 == 0) else 1.0
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 1.0, 1.0)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 1.0, 1.0)
	_flash_mat.emission_energy_multiplier = 3.5
	_ally_mat = StandardMaterial3D.new()
	_ally_mat.albedo_color = Color(0.1, 0.85, 0.95)
	_ally_mat.emission_enabled = true
	_ally_mat.emission = Color(0.1, 0.9, 1.0)
	_ally_mat.emission_energy_multiplier = 1.6
	_build_body()
	_build_health()


func _get_model_folder() -> String:
	if enemy_id.contains("enforcer"):
		return AssetResolver.DIR_CORP_ENFORCER
	return AssetResolver.DIR_CORP_DRONE


func _build_fallback_visual() -> Node3D:
	if enemy_id.contains("enforcer"):
		return StylizedMeshFactory.build_corp_enforcer()
	return StylizedMeshFactory.build_corp_drone(faction == "ALLY")


func _resolve_pack_i_model_path() -> String:
	var key := enemy_id.to_lower()
	if "hound" in key or "k9" in key or "dog" in key:
		return str(PACK_I_ENEMY_GLBS["cyber_hound"])
	if "rebel" in key or "militia" in key:
		return str(PACK_I_ENEMY_GLBS["rebel_militia"])
	if "raider" in key or "wasteland" in key or "bandit" in key:
		return str(PACK_I_ENEMY_GLBS["wasteland_raider"])
	if "sniper" in key or ("drone" in key and "corp" in key):
		return str(PACK_I_ENEMY_GLBS["corp_sniper_drone"])
	if "heavy" in key or "riot" in key or "enforcer" in key:
		return str(PACK_I_ENEMY_GLBS["corp_heavy_riot"])
	if "trooper" in key or "guard" in key:
		return str(PACK_I_ENEMY_GLBS["corp_trooper"])
	if faction == "ALLY":
		return str(PACK_I_ENEMY_GLBS["rebel_militia"])
	return ""


func _build_body() -> void:
	var accent := StylizedMeshFactory.SUBVERTED_CYAN if faction == "ALLY" else body_color
	var pack_i_path := _resolve_pack_i_model_path()
	if not pack_i_path.is_empty() and ResourceLoader.exists(pack_i_path):
		var glb_node := GLBModelLoaderScript.load_glb(pack_i_path)
		if glb_node != null:
			_visual_root = glb_node
			AssetResolver.normalize_bounds(_visual_root, body_height)
			AssetResolver.apply_cel_style(_visual_root, accent)
			StylizedMaterialLibScript.apply_ink_outline_recursive(_visual_root, 0.015)
			AssetResolver.bind_animations(_visual_root)
	if _visual_root == null:
		_visual_root = AssetResolver.instantiate_first_or_fallback(
			_get_model_folder(),
			_build_fallback_visual,
			body_height,
			accent,
			true
		)
	_visual_root.name = "VisualRoot"
	if enemy_id.contains("enforcer") or enemy_id.contains("heavy") or enemy_id.contains("trooper"):
		_visual_root.rotation.y += PI
	add_child(_visual_root)
	var is_hover_enemy := enemy_id.contains("drone") or enemy_id.contains("skimmer")
	_loco.reset(_visual_root.position, _visual_root.rotation, _visual_root.scale)
	_loco.bind_animation_player(_visual_root)
	if is_hover_enemy:
		_loco.configure_for_hover(3.0, 0.16, 0.10)
		_loco.forward_lean_max = 0.28
		_loco.bank_strength = 0.20
	else:
		_loco.configure_for_ground(8.8, 0.055, 0.24)
		_loco.bank_strength = 0.15
	_juke_phase = randf() * TAU
	_flank_burst_cd = randf_range(2.2, 4.5)

	# Collect all MeshInstance3D descendants for full hit-flash & ally-tint support
	_all_meshes.clear()
	_collect_meshes(_visual_root)
	if not _all_meshes.is_empty():
		_body_mesh = _all_meshes[0]

	# Muzzle charge telegraph light
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "MuzzleChargeLight"
	_muzzle_light.position = Vector3(0.0, body_height * 0.65, -body_radius - 0.35)
	_muzzle_light.light_color = Color(1.0, 0.35, 0.2)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 4.5
	add_child(_muzzle_light)

	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var shape := CapsuleShape3D.new()
	shape.radius = body_radius
	shape.height = body_height
	col.shape = shape
	col.position = Vector3(0.0, body_height * 0.5, 0.0)
	add_child(col)

	var label := Label3D.new()
	label.name = "StatusLabel"
	label.position = Vector3(0.0, body_height + 0.6, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.visible = false
	add_child(label)

	_health_bar_3d = EnemyHealthBar3D.new()
	_health_bar_3d.name = "EnemyHealthBar3D"
	_health_bar_3d.position = Vector3(0.0, body_height + 0.58, 0.0)
	add_child(_health_bar_3d)
	_health_bar_3d.configure(get_display_name(), body_color)

	_taunt_label = Label3D.new()
	_taunt_label.name = "TauntLabel"
	_taunt_label.position = Vector3(0.0, body_height + 1.05, 0.0)
	_taunt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_taunt_label.font_size = 28
	_taunt_label.pixel_size = 0.008
	_taunt_label.modulate = Color(1.0, 0.9, 0.25, 0.0)
	_taunt_label.outline_size = 6
	add_child(_taunt_label)
	_taunt_timer = randf_range(1.5, 4.5)


func _build_health() -> void:
	health = CoreHealthComponent.new()
	health.name = "HealthComponent"
	health.max_bio = max_bio
	health.max_shield = max_shield
	health.max_armor = max_armor
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	add_child(health)
	if _health_bar_3d != null:
		_health_bar_3d.configure(get_display_name(), body_color)
		_health_bar_3d.update_vitals(health.current_bio, health.max_bio, health.current_shield, health.max_shield)


func get_display_name() -> String:
	var dn: Variant = get("display_name")
	if dn != null and not str(dn).is_empty():
		return str(dn)
	return enemy_id.replace("_", " ").capitalize()


func _physics_process(delta: float) -> void:
	if _dead:
		return

	_resolve_player_ref()
	if _player_ref != null and is_instance_valid(_player_ref):
		_ai_tick_scale = _ai_tick_scale_for_distance(global_position.distance_to(_player_ref.global_position))
	else:
		_ai_tick_scale = 1.0
	_ai_full_tick = _advance_ai_tick_gate()
	_patrol_time += delta
	_juke_phase += delta * 4.8
	_flank_burst_cd = maxf(0.0, _flank_burst_cd - delta)
	_flank_burst_timer = maxf(0.0, _flank_burst_timer - delta)
	_evade_cd = maxf(0.0, _evade_cd - delta)
	_evade_timer = maxf(0.0, _evade_timer - delta)
	var is_drone := enemy_id.contains("drone") or enemy_id.contains("skimmer")
	var enemy_sprinting := false

	if not is_on_floor():
		velocity += get_gravity() * delta
	elif not _was_on_floor_enemy:
		_loco.trigger_land(6.0)
	_was_on_floor_enemy = is_on_floor()

	_tick_elemental_states(delta)
	if _stun_timer > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, move_speed * 6.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, move_speed * 6.0 * delta)
		move_and_slide()
		_step_enemy_locomotion(delta, is_drone, false)
		if _flash_timer > 0.0:
			_flash_timer -= delta
			if _flash_timer <= 0.0:
				_apply_override_material(_ally_mat if faction == "ALLY" else null)
		return

	if _spawn_aggro_delay > 0.0 and not _aggro_forced:
		_spawn_aggro_delay = maxf(0.0, _spawn_aggro_delay - delta)
		_tick_patrol(delta, is_drone)
		move_and_slide()
		_step_enemy_locomotion(delta, is_drone, false)
		return
	if get_tree().has_group("tutorial_aggro_paused") and not _aggro_forced:
		_tick_patrol(delta, is_drone)
		move_and_slide()
		_step_enemy_locomotion(delta, is_drone, false)
		return

	# Distance-throttled tick: distant enemies keep motion/gravity alive but skip
	# expensive tactical AI work (target acquisition, LOS probes, firing logic).
	if not _ai_full_tick and _target != null and is_instance_valid(_target) and _target.is_inside_tree():
		if not is_on_floor():
			velocity += get_gravity() * delta
		else:
			velocity.x = move_toward(velocity.x, 0.0, move_speed * 6.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, move_speed * 6.0 * delta)
		move_and_slide()
		_step_enemy_locomotion(delta, is_drone, false)
		return

	if _target == null or not is_instance_valid(_target) or (faction == "ALLY" and _target.get("faction") != "HOSTILE"):
		_target = _acquire_target()

	if _target != null and is_inside_tree() and _target.is_inside_tree():
		var to_target := _target.global_position - global_position
		var flat_dist := Vector2(to_target.x, to_target.z).length()
		if flat_dist <= detection_range or _aggro_forced:
			if not _aggro_taunt_played and faction == "HOSTILE":
				_aggro_taunt_played = true
				_trigger_taunt("aggro", true)
			var flat_dir := Vector3(to_target.x, 0.0, to_target.z).normalized() if flat_dist > 0.05 else Vector3.ZERO
			if flat_dist > 0.05:
				_face_target_smooth(_target.global_position, 6.8 if is_drone else 5.8, delta)

			_strafe_switch_timer -= delta
			if _strafe_switch_timer <= 0.0:
				_strafe_switch_timer = randf_range(1.4, 2.8)
				_strafe_dir = -_strafe_dir

			# Short tactical sprint-flank bursts to close or reposition
			if _flank_burst_cd <= 0.0 and flat_dist > 6.5 and flat_dist < detection_range * 0.95:
				_flank_burst_timer = randf_range(0.55, 0.95)
				_flank_burst_cd = randf_range(3.8, 6.2)

			var tactic := _resolve_tactic()
			var shields_broken := health != null and max_shield > 0.0 and health.current_shield <= 0.0
			var desired_vel := Vector3.ZERO
			var right_dir := Vector3(-flat_dir.z, 0.0, flat_dir.x) * _strafe_dir
			var juke_offset := sin(_juke_phase) * (0.48 if _telegraph_timer > 0.0 or _burst_shots_left > 0 else 0.18)
			var juke_vec := right_dir * (move_speed * juke_offset)
			match tactic:
				"omnisynergy":
					# Heavy/shielded: advances steadily behind shields with burst suppression.
					var omni_speed := move_speed * 0.82
					if flat_dist > 14.0:
						desired_vel = flat_dir * omni_speed + right_dir * (omni_speed * 0.20)
					elif flat_dist < 8.5:
						desired_vel = -flat_dir * (omni_speed * 0.35) + right_dir * (omni_speed * 0.38)
					else:
						desired_vel = right_dir * (omni_speed * 0.42)
				"vektorcore":
					# Recon/agile: fast lateral strafe, flanks, and seeks cover when shields break.
					var vek_speed := move_speed * 1.28
					if shields_broken:
						_cover_seek_timer -= delta
						if _cover_seek_timer <= 0.0:
							_cover_seek_timer = 1.6
							_cover_target = _find_flank_cover_point(flat_dir, right_dir)
						var to_cov := _cover_target - global_position
						to_cov.y = 0.0
						desired_vel = to_cov.normalized() * vek_speed if to_cov.length() > 1.2 else right_dir * vek_speed
					else:
						desired_vel = right_dir * (vek_speed * 0.96)
						if flat_dist > 18.0:
							desired_vel += flat_dir * (vek_speed * 0.68)
						elif flat_dist < 9.0:
							desired_vel -= flat_dir * (vek_speed * 0.58)
				"nullforge":
					# Sniper/ordnance: holds mid-to-long range and charges rail/mortar telegraphs.
					var nf_speed := move_speed * 0.74
					if flat_dist > 30.0:
						desired_vel = flat_dir * nf_speed
					elif flat_dist < 18.0:
						desired_vel = -flat_dir * nf_speed + right_dir * (nf_speed * 0.42)
					else:
						desired_vel = right_dir * (nf_speed * 0.38)
				_:
					if flat_dist > 18.0:
						desired_vel = flat_dir * move_speed + right_dir * (move_speed * 0.32)
					elif flat_dist < 10.0:
						desired_vel = -flat_dir * (move_speed * 0.55) + right_dir * (move_speed * 0.72)
					else:
						desired_vel = right_dir * (move_speed * 0.76)

			desired_vel += juke_vec
			if _flank_burst_timer > 0.0:
				var burst_dir := (flat_dir * 0.62 + right_dir * 0.78).normalized()
				desired_vel = burst_dir * (move_speed * 1.48)
				enemy_sprinting = true
			if _evade_timer > 0.0:
				var evade_vec := Vector3(-flat_dir.z, 0.0, flat_dir.x) * _evade_dir
				desired_vel = (evade_vec * 0.92 - flat_dir * 0.25).normalized() * (move_speed * 1.65)
				enemy_sprinting = true

			var los_origin := global_position + Vector3(0.0, body_height * 0.65, 0.0)
			var los_dest := _target.global_position + Vector3(0.0, 1.0, 0.0)
			var has_los := has_line_of_sight_to(_target, los_origin, los_dest)
			if not has_los:
				var probe_right := global_position + right_dir * 3.0 + Vector3(0.0, body_height * 0.65, 0.0)
				var probe_left := global_position - right_dir * 3.0 + Vector3(0.0, body_height * 0.65, 0.0)
				var right_clear := has_line_of_sight_to(_target, probe_right, los_dest)
				var left_clear := has_line_of_sight_to(_target, probe_left, los_dest)
				if left_clear and not right_clear:
					_strafe_dir = -_strafe_dir
					right_dir = -right_dir
				desired_vel = (right_dir * 0.85 + flat_dir * 0.55).normalized() * (move_speed * 1.15)
				if _flank_burst_cd <= 0.0:
					_flank_burst_timer = 0.5
					_flank_burst_cd = 2.4

			var speed_mult := 0.5 if _crippled_timer > 0.0 else 1.0
			var accel := move_speed * (8.5 if enemy_sprinting else 5.0)
			velocity.x = move_toward(velocity.x, desired_vel.x * speed_mult, accel * delta)
			velocity.z = move_toward(velocity.z, desired_vel.z * speed_mult, accel * delta)

			if not has_los:
				_burst_shots_left = 0
				if _telegraph_timer > 0.0:
					_telegraph_timer = 0.0
					if _muzzle_light != null:
						_muzzle_light.light_energy = 0.0
				_attack_timer = maxf(_attack_timer, 0.2)
			else:
				# Burst suppression follow-up shots (OmniSynergy)
				if _burst_shots_left > 0:
					_burst_timer -= delta
					if _burst_timer <= 0.0:
						_burst_timer = 0.14
						_burst_shots_left -= 1
						_fire_at_target(0.65)

				# Telegraph & fire visible plasma/rail/mortar shot
				if _telegraph_timer > 0.0:
					_telegraph_timer -= delta
					if _muzzle_light != null:
						_muzzle_light.light_energy = 4.5 * (1.0 - maxf(0.0, _telegraph_timer) / maxf(_telegraph_duration, 0.05))
					if _telegraph_timer <= 0.0:
						if _muzzle_light != null:
							_muzzle_light.light_energy = 0.0
						if tactic == "nullforge":
							_fire_nullforge_shot()
						else:
							_fire_at_target()
							if tactic == "omnisynergy":
								_burst_shots_left = 2
								_burst_timer = 0.14
				else:
					_attack_timer -= delta
					if _attack_timer <= 0.0 and flat_dist <= detection_range * 1.1:
						_attack_timer = attack_interval
						if tactic == "nullforge":
							_telegraph_duration = 0.9
							_telegraph_timer = 0.9
							_spawn_laser_telegraph(los_origin, los_dest, Color(1.0, 0.24, 0.14), 0.9)
							if randf() < 0.45:
								var ground_dest := Vector3(_target.global_position.x, _target.global_position.y - 0.85, _target.global_position.z)
								_spawn_ground_warning_ring(ground_dest, 3.8, Color(1.0, 0.56, 0.12), 1.1)
						else:
							_telegraph_duration = 0.25
							_telegraph_timer = 0.25
		else:
			_tick_patrol(delta, is_drone)
	else:
		_tick_patrol(delta, is_drone)

	move_and_slide()
	_step_enemy_locomotion(delta, is_drone, enemy_sprinting)

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_apply_override_material(_ally_mat if faction == "ALLY" else null)

	_tick_taunts(delta)


func _face_target_smooth(target_pos: Vector3, turn_speed: float, delta: float) -> void:
	var to_t := target_pos - global_position
	to_t.y = 0.0
	if to_t.length_squared() < 0.0025:
		return
	var target_yaw := atan2(-to_t.x, -to_t.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * turn_speed, 0.0, 1.0))


func _step_enemy_locomotion(delta: float, is_drone: bool, is_sprinting: bool) -> void:
	if _visual_root == null or not is_instance_valid(_visual_root):
		return
	_loco.step(delta, _visual_root, velocity, rotation.y, {
		"on_floor": is_on_floor() or is_drone,
		"max_speed": maxf(move_speed, 1.0),
		"is_sprinting": is_sprinting,
		"is_hover": is_drone,
	})


static func _load_enemy_taunts() -> Dictionary:
	if _enemy_taunts_loaded:
		return _enemy_taunts_cache
	_enemy_taunts_loaded = true
	if FileAccess.file_exists(ENEMY_TAUNTS_PATH):
		var text := FileAccess.get_file_as_string(ENEMY_TAUNTS_PATH)
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			_enemy_taunts_cache = parsed as Dictionary
	return _enemy_taunts_cache


func get_taunt_archetype_key() -> String:
	var key := enemy_id.to_lower()
	if "drone" in key or "skimmer" in key or "sniper" in key:
		return "corp_drone"
	if "heavy" in key or "riot" in key:
		return "corp_heavy_riot"
	if "enforcer" in key:
		return "corp_enforcer"
	if "mirror" in key or "archon" in key:
		return "mirror_boss"
	if "harvester" in key or "evil_ai" in key:
		return "evil_ai_harvester"
	return "generic_hostile"


func _get_fallback_taunt_lines() -> PackedStringArray:
	return TAUNT_LINES


func get_taunt_line(archetype_key: String, trigger: String) -> String:
	var data := _load_enemy_taunts()
	var candidates: Array[String] = []
	var source_arrays: Array = []
	if data.has(archetype_key) and data[archetype_key] is Dictionary:
		var arch_dict := data[archetype_key] as Dictionary
		if arch_dict.has(trigger) and arch_dict[trigger] is Array:
			source_arrays.append(arch_dict[trigger] as Array)
	if source_arrays.is_empty() and data.has("generic_hostile") and data["generic_hostile"] is Dictionary:
		var gen_dict := data["generic_hostile"] as Dictionary
		if gen_dict.has(trigger) and gen_dict[trigger] is Array:
			source_arrays.append(gen_dict[trigger] as Array)
	if not source_arrays.is_empty():
		for item in (source_arrays[0] as Array):
			var line := str(item).strip_edges()
			if not line.is_empty():
				candidates.append(line)
	if candidates.is_empty():
		for item in _get_fallback_taunt_lines():
			var line := str(item).strip_edges()
			if not line.is_empty():
				candidates.append(line)
	if candidates.is_empty():
		return ""
	var pool: Array[String] = []
	if candidates.size() > 1 and not _last_taunt_line.is_empty():
		for line in candidates:
			if line != _last_taunt_line:
				pool.append(line)
	if pool.is_empty():
		pool = candidates
	return pool[randi() % pool.size()]


func _trigger_taunt(trigger: String, force: bool = false, duration: float = 2.6, cooldown: float = 3.2) -> bool:
	if faction != "HOSTILE":
		return false
	if not force and _taunt_cooldown > 0.0:
		return false
	var line := get_taunt_line(get_taunt_archetype_key(), trigger)
	if line.is_empty():
		return false
	_last_taunt_line = line
	if trigger == "death":
		_spawn_death_taunt_popup(line)
		return true
	if _taunt_label == null:
		return false
	_taunt_label.text = line
	_taunt_label.modulate = Color(1.0, 0.88, 0.25, 1.0)
	_taunt_fade_timer = duration
	_taunt_cooldown = cooldown
	_taunt_timer = randf_range(5.5, 9.0)
	return true


func _spawn_death_taunt_popup(text: String) -> void:
	if not is_inside_tree() or get_tree() == null or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var lbl := Label3D.new()
	lbl.text = text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 28
	lbl.pixel_size = 0.008
	lbl.outline_size = 6
	lbl.modulate = Color(1.0, 0.72, 0.22, 1.0)
	var start_pos := global_position + Vector3(0.0, body_height + 1.05, 0.0)
	host.add_child(lbl)
	lbl.global_position = start_pos
	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", start_pos.y + 0.9, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.4).set_delay(0.35)
	tw.chain().tween_callback(lbl.queue_free)


func _tick_taunts(delta: float) -> void:
	if _taunt_cooldown > 0.0:
		_taunt_cooldown = maxf(0.0, _taunt_cooldown - delta)
	if _taunt_label == null or faction != "HOSTILE":
		return
	if _taunt_fade_timer > 0.0:
		_taunt_fade_timer -= delta
		var alpha := clampf(_taunt_fade_timer / 0.6, 0.0, 1.0)
		_taunt_label.modulate = Color(1.0, 0.88, 0.25, alpha)
		if _taunt_fade_timer <= 0.0:
			_taunt_label.text = ""
	else:
		_taunt_timer -= delta
		if _taunt_timer <= 0.0:
			_taunt_timer = randf_range(5.0, 8.5)
			if is_aggroed():
				_trigger_taunt("firing", false, 2.6, 3.8)


func _tick_patrol(delta: float, is_drone: bool) -> void:
	var radius := 4.5 if is_drone else 2.5
	var speed := 0.8 if is_drone else 0.55
	var patrol_target := _spawn_origin + Vector3(cos(_patrol_time * speed) * radius, 0.0, sin(_patrol_time * speed) * radius)
	var to_p := patrol_target - global_position
	var flat_dist := Vector2(to_p.x, to_p.z).length()
	if flat_dist > 0.3:
		var dir := Vector3(to_p.x, 0.0, to_p.z).normalized()
		velocity.x = move_toward(velocity.x, dir.x * (move_speed * 0.45), move_speed * 2.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * (move_speed * 0.45), move_speed * 2.0 * delta)
		_face_target_smooth(patrol_target, 3.8, delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed * 2.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, move_speed * 2.0 * delta)


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		_all_meshes.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child)


func _apply_override_material(mat: Material) -> void:
	for mi in _all_meshes:
		if is_instance_valid(mi):
			mi.material_override = mat


func can_subvert() -> bool:
	if _dead or faction == "ALLY":
		return false
	if health == null:
		return _shocked
	var shields_broken := max_shield <= 0.0 or health.current_shield <= 0.0
	return shields_broken or _shocked


func subvert() -> bool:
	if not can_subvert():
		return false
	faction = "ALLY"
	_target = null
	if _body_mesh != null and _ally_mat != null:
		_body_mesh.material_override = _ally_mat
	var label := get_node_or_null("StatusLabel") as Label3D
	if label != null:
		label.text = "ALLY"
	enemy_subverted.emit(self)
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null:
		sb.objective_event.emit("enemy_subverted", enemy_id, PackedStringArray([enemy_id, "faction:ALLY"]), self)
	return true


func interact(_actor: Node = null) -> bool:
	return subvert()


func _acquire_target() -> Node3D:
	if faction == "ALLY":
		var nearest: Node3D = null
		var best_dist := INF
		for n in get_tree().get_nodes_in_group("enemies"):
			if n == self or not is_instance_valid(n):
				continue
			if str(n.get("faction")) != "HOSTILE":
				continue
			var n3 := n as Node3D
			if n3 == null:
				continue
			var d := global_position.distance_squared_to(n3.global_position)
			if d < best_dist:
				best_dist = d
				nearest = n3
		return nearest
	return _resolve_player_ref()


## Cached player lookup — avoids per-frame group scans.
func _resolve_player_ref() -> Node3D:
	if _player_ref == null or not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player") as Node3D
	return _player_ref


## Maps a distance to the AI tick rate: <45m full (1.0), 45-95m half (0.5), >95m quarter (0.25).
func _ai_tick_scale_for_distance(dist: float) -> float:
	if dist < AI_FULL_TICK_DISTANCE:
		return 1.0
	if dist < AI_HALF_TICK_DISTANCE:
		return 0.5
	return 0.25


## Accumulates the scaled tick budget; returns true only on frames where a full
## AI tick should run (every frame at 1x, every other at 0.5x, every fourth at 0.25x).
func _advance_ai_tick_gate() -> bool:
	_ai_tick_phase += _ai_tick_scale
	if _ai_tick_phase >= 1.0:
		_ai_tick_phase = fmod(_ai_tick_phase, 1.0)
		return true
	return false


## Hitscan entry point used by the player weapon system (mirrors EnemyRaider).
func take_damage(amount: float, element: int = 0, is_crit: bool = false) -> bool:
	return receive_hit(amount, element, is_crit, global_position + Vector3(0.0, body_height * 0.6, 0.0))


func receive_hit(amount: float, element: int, is_crit: bool, hit_pos: Vector3) -> bool:
	if _dead:
		return false
	# Wake up immediately when shot
	_aggro_forced = true
	_spawn_aggro_delay = 0.0
	if element == DamageTypes.Element.SHOCK:
		_shocked = true
	_last_hit_element = element
	var final_amount := amount * (1.25 if _toxic_decay_timer > 0.0 else 1.0)
	health.apply_damage(final_amount, element as DamageTypes.Element, null)
	_damage_number(hit_pos, final_amount, element, is_crit, false)
	if not _dead:
		var max_total := max_bio + max_shield + max_armor
		var cur_total := (health.current_bio + health.current_shield + health.current_armor) if health != null else 0.0
		if not _low_hp_taunt_played and max_total > 0.0 and (cur_total / max_total) < 0.30:
			_low_hp_taunt_played = true
			_trigger_taunt("low_hp", true)
		elif randf() < 0.35:
			_trigger_taunt("taking_hit")
		_process_elemental_primer(element, hit_pos, final_amount)
		var local_hit := global_transform.basis.inverse() * (hit_pos - global_position)
		var hit_side := 1.0 if local_hit.x >= 0.0 else -1.0
		_loco.trigger_flinch(1.15 if is_crit else 0.78, hit_side)
		if _evade_cd <= 0.0 and _stun_timer <= 0.0:
			_evade_dir = -hit_side
			_evade_timer = randf_range(0.26, 0.42)
			_evade_cd = randf_range(1.6, 2.8)
	if _flash_mat:
		var elem_name := CombatVFX.element_name_from_index(element)
		var elem_col := CombatVFX.get_element_color(elem_name)
		var pulse_col := Color(1.0, 0.90, 0.45) if is_crit else Color.WHITE.lerp(elem_col, 0.38 if element != DamageTypes.Element.KINETIC else 0.12)
		_flash_mat.albedo_color = pulse_col
		_flash_mat.emission = pulse_col
		_flash_mat.emission_energy_multiplier = 4.5 if is_crit else 3.4
		_apply_override_material(_flash_mat)
		_flash_timer = 0.085
	return _dead


func apply_disarmed(duration: float = 6.0) -> void:
	_disarmed_timer = maxf(_disarmed_timer, duration)
	var label := get_node_or_null("StatusLabel") as Label3D
	if label != null:
		label.visible = true
		label.text = "DISARMED"


func apply_crippled(duration: float = 6.0) -> void:
	_crippled_timer = maxf(_crippled_timer, duration)
	var label := get_node_or_null("StatusLabel") as Label3D
	if label != null:
		label.visible = true
		label.text = "CRIPPLED"


func _tick_elemental_states(delta: float) -> void:
	if _primer_timer > 0.0:
		_primer_timer -= delta
		if _primer_timer <= 0.0:
			_primer_timer = 0.0
			_primer_element = -1
	if _combo_cooldown > 0.0:
		_combo_cooldown = maxf(0.0, _combo_cooldown - delta)
	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - delta)
	if _disarmed_timer > 0.0:
		_disarmed_timer = maxf(0.0, _disarmed_timer - delta)
	if _crippled_timer > 0.0:
		_crippled_timer = maxf(0.0, _crippled_timer - delta)
	if _toxic_decay_timer > 0.0:
		_toxic_decay_timer -= delta
		_toxic_decay_tick -= delta
		if _toxic_decay_tick <= 0.0 and health != null and not _dead:
			_toxic_decay_tick = 0.5
			var dot_dmg := maxf(6.0, max_bio * 0.035)
			health.apply_damage(dot_dmg, DamageTypes.Element.CORROSIVE, null)
			if is_inside_tree():
				_damage_number(global_position + Vector3(0.0, body_height * 0.7, 0.0), dot_dmg, DamageTypes.Element.CORROSIVE, false, true)
		if _toxic_decay_timer <= 0.0:
			_toxic_decay_timer = 0.0
			_toxic_decay_tick = 0.0


static func _is_primer_element(elem: int) -> bool:
	return (
		elem == DamageTypes.Element.INCENDIARY
		or elem == DamageTypes.Element.SHOCK
		or elem == DamageTypes.Element.CORROSIVE
		or elem == DamageTypes.Element.RADIATION
	)


func _process_elemental_primer(element: int, hit_pos: Vector3, hit_damage: float) -> void:
	if not _is_primer_element(element):
		return
	if _primer_element == -1 or _primer_timer <= 0.0:
		_primer_element = element
		_primer_timer = PRIMER_DURATION
		return
	if _primer_element == element:
		_primer_timer = PRIMER_DURATION
		return
	if _combo_cooldown > 0.0:
		return

	var pair := [_primer_element, element]
	var has_fire := pair.has(DamageTypes.Element.INCENDIARY)
	var has_shock := pair.has(DamageTypes.Element.SHOCK)
	var has_corr := pair.has(DamageTypes.Element.CORROSIVE)
	var has_rad := pair.has(DamageTypes.Element.RADIATION)

	if has_corr and has_fire:
		_primer_element = -1
		_primer_timer = 0.0
		_combo_cooldown = 0.25
		_trigger_thermal_meltdown(hit_pos, maxf(45.0, hit_damage * 2.1))
	elif has_shock and has_rad:
		_primer_element = -1
		_primer_timer = 0.0
		_combo_cooldown = 0.25
		_trigger_arc_overload(hit_pos, maxf(32.0, hit_damage * 1.45))
	elif has_fire and has_shock:
		_primer_element = -1
		_primer_timer = 0.0
		_combo_cooldown = 0.25
		_trigger_shield_surge(hit_pos)
	elif has_corr and has_rad:
		_primer_element = -1
		_primer_timer = 0.0
		_combo_cooldown = 0.25
		_trigger_toxic_decay(hit_pos)
	else:
		_primer_element = element
		_primer_timer = PRIMER_DURATION


func _trigger_thermal_meltdown(hit_pos: Vector3, bonus_dmg: float) -> void:
	_spawn_combo_popup(hit_pos + Vector3(0.0, 0.7, 0.0), "THERMAL MELTDOWN!", Color(1.0, 0.42, 0.08))
	_spawn_combo_burst(hit_pos, Color(1.0, 0.40, 0.08), 6.0)
	if not is_inside_tree():
		return
	var origin := global_position
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is EnemyBase) or not is_instance_valid(n):
			continue
		var e := n as EnemyBase
		if e._dead or not e.is_inside_tree() or e.faction != faction:
			continue
		if e.global_position.distance_to(origin) <= 6.0 and e.health != null:
			# Armor-piercing bonus damage directly hits armor/bio
			if e.health.current_armor > 0.0:
				e.health.current_armor = maxf(0.0, e.health.current_armor - bonus_dmg * 0.65)
			e.health.apply_damage(bonus_dmg, DamageTypes.Element.INCENDIARY, null)
			e._damage_number(e.global_position + Vector3(0.0, e.body_height * 0.75, 0.0), bonus_dmg, DamageTypes.Element.INCENDIARY, true)


func _trigger_arc_overload(hit_pos: Vector3, chain_dmg: float) -> void:
	_spawn_combo_popup(hit_pos + Vector3(0.0, 0.7, 0.0), "ARC OVERLOAD!", Color(0.24, 0.92, 1.0))
	_spawn_combo_burst(hit_pos, Color(0.28, 0.92, 1.0), 3.6)
	if not is_inside_tree():
		return
	var candidates: Array[EnemyBase] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		if n == self or not (n is EnemyBase) or not is_instance_valid(n):
			continue
		var e := n as EnemyBase
		if e._dead or not e.is_inside_tree() or e.faction != faction:
			continue
		if e.global_position.distance_to(global_position) <= 10.0:
			candidates.append(e)
	candidates.sort_custom(func(a: EnemyBase, b: EnemyBase) -> bool:
		return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position)
	)
	var hits := mini(3, candidates.size())
	var prev_pos := hit_pos
	for i in range(hits):
		var target_e := candidates[i]
		var tpos := target_e.global_position + Vector3(0.0, target_e.body_height * 0.55, 0.0)
		_spawn_laser_telegraph(prev_pos, tpos, Color(0.25, 0.92, 1.0), 0.28)
		if target_e.health != null:
			target_e.health.apply_damage(chain_dmg, DamageTypes.Element.SHOCK, null)
			target_e._damage_number(tpos, chain_dmg, DamageTypes.Element.SHOCK, true)
		prev_pos = tpos


func _trigger_shield_surge(hit_pos: Vector3) -> void:
	_spawn_combo_popup(hit_pos + Vector3(0.0, 0.7, 0.0), "SHIELD SURGE!", Color(1.0, 0.88, 0.22))
	_spawn_combo_burst(hit_pos, Color(1.0, 0.88, 0.22), 3.4)
	if health != null and health.current_shield > 0.0:
		health.current_shield = 0.0
		health.shield_changed.emit(0.0, health.max_shield)
		health.health_changed.emit(health.current_bio, health.max_bio, health.current_shield, health.max_shield, health.current_armor, health.max_armor)
	_stun_timer = 1.8
	_shocked = true
	_telegraph_timer = 0.0
	_burst_shots_left = 0


func _trigger_toxic_decay(hit_pos: Vector3) -> void:
	_spawn_combo_popup(hit_pos + Vector3(0.0, 0.7, 0.0), "TOXIC DECAY! +25% DMG", Color(0.55, 1.0, 0.22))
	_spawn_combo_burst(hit_pos, Color(0.55, 1.0, 0.22), 3.2)
	_toxic_decay_timer = 6.0
	_toxic_decay_tick = 0.5


func _spawn_combo_popup(world_pos: Vector3, text: String, col: Color) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 42
	lbl.pixel_size = 0.0085
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.outline_size = 8
	lbl.modulate = col
	host.add_child(lbl)
	lbl.global_position = world_pos
	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", world_pos.y + 1.8, 1.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.05).set_delay(0.25)
	tw.chain().tween_callback(lbl.queue_free)


func _spawn_combo_burst(world_pos: Vector3, col: Color, radius: float) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.72)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 4.2
	sm.material = mat
	orb.mesh = sm
	host.add_child(orb)
	orb.global_position = world_pos
	var tw := orb.create_tween()
	tw.set_parallel(true)
	tw.tween_property(orb, "scale", Vector3.ONE * radius, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.34)
	tw.chain().tween_callback(orb.queue_free)


func _resolve_tactic() -> String:
	if not megacorp_tactic.is_empty():
		return megacorp_tactic.to_lower()
	var corp_v: Variant = get("megacorp")
	var key := (str(corp_v) if corp_v != null else "") + " " + enemy_id
	key = key.to_lower()
	if "null" in key or "sniper" in key or "warden" in key or "foundry" in key:
		return "nullforge"
	if "vektor" in key or "recon" in key or "skimmer" in key or "mirage" in key or "siren" in key:
		return "vektorcore"
	if "omni" in key or "enforcer" in key or "heavy" in key or "sovereign" in key:
		return "omnisynergy"
	return "default"


func _find_flank_cover_point(flat_dir: Vector3, right_dir: Vector3) -> Vector3:
	if not is_inside_tree():
		return global_position
	var best := global_position - flat_dir * 6.0 + right_dir * 7.0
	var best_dist := INF
	for grp in ["cover", "interactables", "explosive_barrels"]:
		for n in get_tree().get_nodes_in_group(grp):
			if not (n is Node3D) or not is_instance_valid(n) or not (n as Node3D).is_inside_tree():
				continue
			var p := (n as Node3D).global_position
			var d := global_position.distance_to(p)
			if d > 3.0 and d < 18.0 and d < best_dist:
				best_dist = d
				best = p + (p - (_target.global_position if _target != null else global_position)).normalized() * 1.8
	return best


func _spawn_laser_telegraph(origin: Vector3, dest: Vector3, color: Color = Color(1.0, 0.24, 0.14), duration: float = 0.9) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var diff := dest - origin
	var length := maxf(diff.length(), 0.2)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.025
	cyl.bottom_radius = 0.025
	cyl.height = length
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.0
	cyl.material = mat
	beam.mesh = cyl
	host.add_child(beam)
	beam.global_position = (origin + dest) * 0.5
	beam.look_at(dest, Vector3.UP)
	beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.2, duration * 0.5)
	tw.tween_property(mat, "albedo_color:a", 1.0, duration * 0.5)
	tw.tween_callback(beam.queue_free)


func _spawn_ground_warning_ring(ground_pos: Vector3, radius: float = 3.8, color: Color = Color(1.0, 0.56, 0.12), duration: float = 1.1) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.78
	torus.outer_radius = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.5
	torus.material = mat
	ring.mesh = torus
	host.add_child(ring)
	ring.global_position = Vector3(ground_pos.x, ground_pos.y + 0.08, ground_pos.z)
	ring.scale = Vector3(0.25, 0.25, 0.25)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(radius, 1.0, radius), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.15, duration)
	tw.chain().tween_callback(ring.queue_free)


static func _raycast_world_occlusion_with_space(
	space_state: PhysicsDirectSpaceState3D,
	from_pos: Vector3,
	to_pos: Vector3,
	target_node: Node3D,
	exclude_rids: Array[RID]
) -> Dictionary:
	if space_state == null or from_pos.distance_squared_to(to_pos) < 0.0001:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos, 1)
	query.exclude = exclude_rids
	var hit: Dictionary = space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var collider: Object = hit.get("collider", null)
	if target_node != null and is_instance_valid(target_node):
		if collider == target_node:
			return {}
		if collider is Node and target_node.is_ancestor_of(collider as Node):
			return {}
	return hit


func _raycast_world_occlusion(from_pos: Vector3, to_pos: Vector3, target_node: Node3D = null) -> Dictionary:
	if not is_inside_tree():
		return {}
	var w3d := get_world_3d()
	if w3d == null:
		return {}
	var excl: Array[RID] = [get_rid()]
	return _raycast_world_occlusion_with_space(w3d.direct_space_state, from_pos, to_pos, target_node, excl)


func has_line_of_sight_to(target_node: Node3D, from_pos: Vector3, to_pos: Vector3) -> bool:
	if not is_inside_tree() or get_world_3d() == null:
		return false
	var hit := _raycast_world_occlusion(from_pos, to_pos, target_node)
	return hit.is_empty()


func _spawn_wall_impact_spark(parent: Node3D, hit_pos: Vector3, hit_normal: Vector3) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	CombatVFX.spawn_hit_sparks(parent, hit_pos, hit_normal, "KINETIC", false)


func _fire_nullforge_shot() -> void:
	_fire_at_target(1.65)


func _fire_at_target(damage_mult: float = 1.0) -> void:
	if _target == null or not is_instance_valid(_target) or not is_inside_tree() or not _target.is_inside_tree():
		return
	_loco.trigger_recoil(clampf(0.8 + damage_mult * 0.3, 0.7, 1.5))
	if randf() < 0.22:
		_trigger_taunt("firing")
	var origin := global_position + Vector3(0.0, body_height * 0.65, 0.0)
	var target_dest := _target.global_position + Vector3(0.0, 1.0, 0.0)
	var launch_hit := _raycast_world_occlusion(origin, target_dest, _target)
	var blocked_at_launch := not launch_hit.is_empty()
	var dest: Vector3 = (launch_hit.get("position", target_dest) as Vector3) if blocked_at_launch else target_dest
	var launch_normal: Vector3 = (launch_hit.get("normal", Vector3.UP) as Vector3) if blocked_at_launch else Vector3.UP
	var dist := origin.distance_to(dest)

	# Visible glowing plasma bolt
	var parent := get_tree().current_scene
	if parent != null:
		var bolt := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.14
		sm.height = 0.28
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.albedo_color = Color(1.0, 0.3, 0.18) if faction == "HOSTILE" else Color(0.1, 0.92, 1.0)
		bm.emission_enabled = true
		bm.emission = bm.albedo_color
		bm.emission_energy_multiplier = 3.5
		sm.material = bm
		bolt.mesh = sm
		parent.add_child(bolt)
		bolt.global_position = origin
		var flight_time := clampf(dist / 36.0, 0.08, 0.85)
		var tw := parent.create_tween()
		tw.tween_property(bolt, "global_position", dest, flight_time)
		var target_ref := _target
		var dmg := attack_damage * damage_mult * (0.6 if _disarmed_timer > 0.0 else 1.0)
		var excl_rids: Array[RID] = [get_rid()]
		tw.tween_callback(func() -> void:
			if is_instance_valid(bolt):
				bolt.queue_free()
			if blocked_at_launch:
				if is_instance_valid(parent) and parent is Node3D and parent.is_inside_tree():
					CombatVFX.spawn_hit_sparks(parent as Node3D, dest, launch_normal, "KINETIC", false)
				return
			if is_instance_valid(target_ref) and target_ref.is_inside_tree() and target_ref.has_method("receive_damage"):
				if target_ref.global_position.distance_to(dest) < 3.2:
					var arrival_dest := target_ref.global_position + Vector3(0.0, 1.0, 0.0)
					var w3d: World3D = parent.get_world_3d() if (is_instance_valid(parent) and parent is Node3D and parent.is_inside_tree()) else null
					if w3d != null:
						var arrival_hit := EnemyBase._raycast_world_occlusion_with_space(w3d.direct_space_state, origin, arrival_dest, target_ref, excl_rids)
						if not arrival_hit.is_empty():
							var wall_pt: Vector3 = arrival_hit.get("position", dest) as Vector3
							var wall_n: Vector3 = arrival_hit.get("normal", Vector3.UP) as Vector3
							CombatVFX.spawn_hit_sparks(parent as Node3D, wall_pt, wall_n, "KINETIC", false)
							return
					target_ref.receive_damage(dmg, WeaponData.Element.KINETIC, origin)
		)
	elif not blocked_at_launch and _target.has_method("receive_damage"):
		_target.receive_damage(attack_damage * damage_mult * (0.6 if _disarmed_timer > 0.0 else 1.0), WeaponData.Element.KINETIC, origin)


func is_aggroed() -> bool:
	return not _dead and faction == "HOSTILE" and (_aggro_forced or _target != null)


func _damage_number(hit_pos: Vector3, amount: float, element: int = 0, is_crit: bool = false, is_status_tick: bool = false) -> void:
	if _combat_hud_ref == null or not is_instance_valid(_combat_hud_ref):
		_combat_hud_ref = get_tree().get_first_node_in_group("combat_hud")
	var hud := _combat_hud_ref
	if hud != null and hud.has_method("spawn_floating_damage"):
		var elem_name := CombatVFX.element_name_from_index(element)
		hud.call("spawn_floating_damage", hit_pos, amount, is_crit, elem_name, is_status_tick)
		return
	var parent := get_tree().current_scene
	if parent == null:
		return
	var clamped_elem := clampi(element, 0, 4) as WeaponData.Element
	DamageNumber.spawn(parent, hit_pos, amount, clamped_elem, is_crit)


func _on_health_changed(_bio: float, max_bio_now: float, _shield: float, max_shield_now: float, _armor: float, max_armor_now: float) -> void:
	if _health_bar_3d != null:
		_health_bar_3d.update_vitals(health.current_bio, max_bio_now, health.current_shield, max_shield_now)
	var label := get_node_or_null("StatusLabel") as Label3D
	if label == null:
		return
	label.text = "SHD %d | ARM %d | HP %d" % [
		int(ceil(health.current_shield)),
		int(ceil(health.current_armor)),
		int(ceil(health.current_bio))
	]


func _on_died(_owner: Node, _killer: Node) -> void:
	if _dead:
		return
	_dead = true
	_trigger_taunt("death", true)
	_loco.trigger_death()
	var boss_flag := bool(get("is_boss")) if get("is_boss") != null else false
	var burst_pos := global_position + Vector3(0.0, body_height * 0.5, 0.0)
	ShatterExplosionFX.spawn(self, burst_pos, body_color, boss_flag, body_radius)
	if get_tree() != null and get_tree().current_scene != null:
		var kill_elem := CombatVFX.element_name_from_index(_last_hit_element)
		CombatVFX.spawn_kill_burst(get_tree().current_scene, burst_pos, kill_elem, boss_flag, maxf(body_radius * 2.0, 0.9))
	_spawn_loot_drop()
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		var drop_mult := FactionReputationScript.get_perk_mult(get_tree(), "watchlist")
		if sm.has_method("add_xp"):
			sm.call("add_xp", 25)
		if sm.has_method("add_credits"):
			sm.call("add_credits", int(round(15.0 * drop_mult)))
		if sm.has_method("add_salvage_parts") and (boss_flag or drop_mult > 1.05) and randf() < (0.65 if boss_flag else clampf((drop_mult - 1.0) * 1.1, 0.0, 0.45)):
			sm.call("add_salvage_parts", int(round((12.0 if boss_flag else 4.0) * drop_mult)))
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event"):
		sb.objective_event.emit("enemy_killed", enemy_id, PackedStringArray([enemy_id, "faction:%s" % faction]), self)
	if get_tree() != null:
		var codex := get_tree().get_first_node_in_group("codex_achievements")
		if codex != null and codex.has_method("record_enemy_scrapped"):
			codex.call("record_enemy_scrapped", boss_flag, bool(get_meta("disco_vuln", false)))
	enemy_died.emit(self)
	queue_free()


func _spawn_death_burst() -> void:
	var parent := get_tree().current_scene
	if parent == null:
		return
	var fx := GPUParticles3D.new()
	fx.one_shot = true
	fx.explosiveness = 1.0
	fx.amount = 24
	fx.lifetime = 0.55
	var pmat := ParticleProcessMaterial.new()
	pmat.spread = 180.0
	pmat.initial_velocity_min = 4.0
	pmat.initial_velocity_max = 10.0
	pmat.gravity = Vector3(0.0, -9.8, 0.0)
	fx.process_material = pmat
	var q := QuadMesh.new()
	q.size = Vector2(0.24, 0.24)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = Color(1.0, 0.55, 0.15)
	qm.emission_enabled = true
	qm.emission = qm.albedo_color
	qm.emission_energy_multiplier = 3.0
	q.material = qm
	fx.draw_pass_1 = q
	parent.add_child(fx)
	fx.global_position = global_position + Vector3(0.0, body_height * 0.5, 0.0)
	fx.emitting = true
	parent.get_tree().create_timer(0.8).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free()
	)


func _spawn_loot_drop() -> void:
	if loot_drop_scene == null or randf() > loot_drop_chance:
		return
	var parent := get_parent()
	if parent == null and get_tree():
		parent = get_tree().current_scene
	if parent == null:
		return
	var pickup := loot_drop_scene.instantiate() as CoreLootPickup
	if pickup == null:
		return
	if randf() < 0.25:
		var core_pool := ["nova", "absorb", "amp", "adaptive"]
		pickup.shield_core_id = core_pool[randi() % core_pool.size()]
	else:
		pickup.weapon = ProceduralWeaponGenerator.generate()
	var start_pos := global_position + Vector3(0.0, body_height * 0.55, 0.0)
	var land_pos := global_position + Vector3(randf_range(-1.4, 1.4), 0.05, randf_range(-1.4, 1.4))
	(func() -> void:
		if not is_instance_valid(parent) or not is_instance_valid(pickup):
			return
		parent.add_child(pickup)
		pickup.global_position = start_pos
		var tw := parent.create_tween()
		tw.tween_property(pickup, "global_position:x", land_pos.x, 0.45)
		tw.parallel().tween_property(pickup, "global_position:z", land_pos.z, 0.45)
		tw.parallel().tween_property(pickup, "global_position:y", start_pos.y + 1.2, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(pickup, "global_position:y", land_pos.y, 0.23).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	).call_deferred()