extends CharacterBody3D
class_name TutorialHarvesterShowcase

## Dynamic 8-Tier Evil AI Harvester showcase entity for Breach Plaza / Tutorial.
## Loads real .glb models via GLBModelLoader and plays matching voiced taunts.

signal defeated(tier: int)

const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")

const TIER_CONFIGS: Array[Dictionary] = [
	{"tier": 1, "name": "SCRAPPER", "glb": "evil_ai_t1.glb", "vo": "vo_harvester_01_scrapper.wav", "hp": 90.0, "shield": 30.0, "height": 2.1, "color": Color(1.0, 0.42, 0.16), "taunt": "SCRAPPER ONLINE — RUN, LITTLE DRONE!"},
	{"tier": 2, "name": "BROKER", "glb": "evil_ai_t2.glb", "vo": "vo_harvester_02_broker.wav", "hp": 120.0, "shield": 60.0, "height": 2.4, "color": Color(0.95, 0.80, 0.15), "taunt": "BROKER ACTIVE — YOUR ASSETS ARE MINE!"},
	{"tier": 3, "name": "WARDEN", "glb": "evil_ai_t3.glb", "vo": "vo_harvester_03_warden.wav", "hp": 160.0, "shield": 80.0, "height": 2.8, "color": Color(1.0, 0.25, 0.25), "taunt": "WARDEN DEPLOYED — CONTAINMENT BREACH!"},
	{"tier": 4, "name": "SIREN", "glb": "evil_ai_t4.glb", "vo": "vo_harvester_04_siren.wav", "hp": 140.0, "shield": 90.0, "height": 2.6, "color": Color(0.85, 0.25, 1.0), "taunt": "SIREN AIRBORNE — EYES TO THE SKY!"},
	{"tier": 5, "name": "FOUNDRY", "glb": "evil_ai_t5.glb", "vo": "vo_harvester_05_foundry.wav", "hp": 210.0, "shield": 110.0, "height": 3.0, "color": Color(1.0, 0.55, 0.10), "taunt": "FOUNDRY IGNITED — PREPARE FOR MELTDOWN!"},
	{"tier": 6, "name": "MIRAGE", "glb": "evil_ai_t6.glb", "vo": "vo_harvester_06_mirage.wav", "hp": 150.0, "shield": 120.0, "height": 2.5, "color": Color(0.18, 0.92, 1.0), "taunt": "MIRAGE ENGAGED — NOW YOU SEE ME!"},
	{"tier": 7, "name": "SOVEREIGN", "glb": "evil_ai_t7.glb", "vo": "vo_harvester_07_sovereign.wav", "hp": 250.0, "shield": 150.0, "height": 3.2, "color": Color(1.0, 0.85, 0.30), "taunt": "SOVEREIGN DESCENDS — KNEEL!"},
	{"tier": 8, "name": "APEX OVERLORD", "glb": "evil_ai_t8.glb", "vo": "vo_harvester_08_apex.wav", "hp": 360.0, "shield": 220.0, "height": 3.8, "color": Color(1.0, 0.12, 0.38), "taunt": "APEX ONLINE — PROTOCOL: ANNIHILATE!"},
]

var tier: int = 1
var max_hp: float = 100.0
var hp: float = 100.0
var max_shield: float = 40.0
var shield: float = 40.0
var config: Dictionary = {}
var loaded_glb_path: String = ""

var _visual_root: Node3D = null
var _label: Label3D = null
var _taunt_label: Label3D = null
var _player: Node3D = null
var _time: float = 0.0
var _action_timer: float = 0.0
var _anchor_pos: Vector3 = Vector3.ZERO
var _dead: bool = false
var _leap_vel_y: float = 0.0


func setup(tier_num: int, spawn_pos: Vector3) -> void:
	tier = clampi(tier_num, 1, 8)
	config = TIER_CONFIGS[tier - 1]
	name = "EvilAI_T%d_%s" % [tier, str(config["name"]).replace(" ", "_")]
	max_hp = float(config["hp"])
	hp = max_hp
	max_shield = float(config["shield"])
	shield = max_shield
	position = spawn_pos
	_anchor_pos = spawn_pos


func _ready() -> void:
	add_to_group("enemies")
	add_to_group("evil_ai_showcase")
	add_to_group("hurtables")
	if config.is_empty():
		setup(tier, position)

	# Collision body
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var h := float(config["height"])
	cap.radius = h * 0.34
	cap.height = h
	col.shape = cap
	col.position = Vector3(0.0, h * 0.5, 0.0)
	add_child(col)

	# Load real .glb via GLBModelLoader
	var glb_path := GLBModelLoader.EVIL_AI_DIR.path_join(str(config["glb"]))
	var model := GLBModelLoader.load_glb(glb_path)
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	if model != null:
		loaded_glb_path = glb_path
		_visual_root.add_child(model)
		GLBModelLoader.auto_scale_and_ground(model, h)
		print("[TUTORIAL] Spawned Evil AI T%d (%s) GLB: %s" % [tier, str(config["name"]), str(config["glb"])])
	else:
		# Minimal fallback only if .glb is missing
		var fb := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(h * 0.55, h, h * 0.55)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = config["color"]
		bm.material = mat
		fb.mesh = bm
		fb.position.y = h * 0.5
		_visual_root.add_child(fb)

	# Glowing thruster particles
	var thruster := GPUParticles3D.new()
	thruster.position = Vector3(0.0, 0.5, 0.0)
	thruster.amount = 18
	thruster.lifetime = 0.35
	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0.0, -1.0, 0.0)
	pmat.spread = 28.0
	pmat.initial_velocity_min = 1.5
	pmat.initial_velocity_max = 3.5
	pmat.gravity = Vector3.ZERO
	thruster.process_material = pmat
	var q := QuadMesh.new()
	q.size = Vector2(0.18, 0.18)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = config["color"]
	qm.emission_enabled = true
	qm.emission = config["color"]
	qm.emission_energy_multiplier = 2.6
	q.material = qm
	thruster.draw_pass_1 = q
	add_child(thruster)

	# Overhead HP/Shield gauge
	_label = Label3D.new()
	_label.position = Vector3(0.0, h + 0.85, 0.0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 34
	_label.pixel_size = 0.009
	_label.outline_size = 8
	_label.modulate = config["color"]
	add_child(_label)
	_refresh_label()

	# Floating 3D taunt label
	_taunt_label = Label3D.new()
	_taunt_label.position = Vector3(0.0, h + 1.55, 0.0)
	_taunt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_taunt_label.font_size = 26
	_taunt_label.pixel_size = 0.0085
	_taunt_label.outline_size = 6
	_taunt_label.modulate = Color(1.0, 0.96, 0.72)
	_taunt_label.text = "\"%s\"" % str(config["taunt"])
	add_child(_taunt_label)

	_play_intro_vo()


func _play_intro_vo() -> void:
	var vo_path := "res://packs/base_campaign/assets/audio/vo/%s" % str(config["vo"])
	if not ResourceLoader.exists(vo_path):
		return
	var stream := ResourceLoader.load(vo_path) as AudioStream
	if stream == null:
		return
	var ap := AudioStreamPlayer.new()
	ap.stream = stream
	ap.volume_db = -3.0
	add_child(ap)
	ap.play()
	ap.finished.connect(ap.queue_free)


func _refresh_label() -> void:
	if _label == null:
		return
	_label.text = "[T%d] %s\nSHD %.0f/%.0f  |  HP %.0f/%.0f" % [
		tier, str(config["name"]), shield, max_shield, hp, max_hp
	]


func take_damage(amount: float, _hit_pos: Vector3 = Vector3.ZERO, _element: String = "") -> void:
	if _dead:
		return
	if shield > 0.0:
		var absorbed := minf(shield, amount)
		shield -= absorbed
		amount -= absorbed
	if amount > 0.0:
		hp = maxf(0.0, hp - amount)
	_refresh_label()
	if hp <= 0.0:
		_shatter_and_die()


func _shatter_and_die() -> void:
	_dead = true
	var parent := get_parent()
	if parent != null:
		for i in range(10):
			var shard := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3.ONE * randf_range(0.22, 0.45)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = config["color"]
			mat.emission_enabled = true
			mat.emission = config["color"]
			mat.emission_energy_multiplier = 2.0
			bm.material = mat
			shard.mesh = bm
			shard.global_position = global_position + Vector3(randf_range(-0.6, 0.6), randf_range(0.5, 1.8), randf_range(-0.6, 0.6))
			parent.add_child(shard)
			var tw := parent.create_tween()
			var target_p := shard.global_position + Vector3(randf_range(-4.5, 4.5), randf_range(1.5, 5.0), randf_range(-4.5, 4.5))
			tw.tween_property(shard, "global_position", target_p, 0.55)
			tw.parallel().tween_property(shard, "scale", Vector3.ZERO, 0.55)
			tw.tween_callback(shard.queue_free)
	defeated.emit(tier)
	queue_free()


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_time += delta
	_action_timer += delta
	if _taunt_label != null and _time > 4.5:
		_taunt_label.visible = false

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	var target_pos := _player.global_position if _player != null else (_anchor_pos + Vector3(0.0, 0.0, 14.0))
	var prev_pos := global_position

	match tier:
		1:
			# Scrapper: fast erratic zigzag sprinting + short lunge-hops
			var zigzag := Vector3(sin(_time * 4.8) * 6.0, 0.0, cos(_time * 2.2) * 3.5)
			var desired := _anchor_pos + zigzag
			global_position.x = lerpf(global_position.x, desired.x, delta * 4.0)
			global_position.z = lerpf(global_position.z, desired.z, delta * 4.0)
			global_position.y = maxf(0.0, absf(sin(_time * 5.2)) * 1.4)
		2:
			# Broker: hover-skimming mid-range orbiter circling at 12-16m
			var ang := _time * 1.15
			var desired := Vector3(target_pos.x + cos(ang) * 14.0, 1.4 + sin(_time * 3.0) * 0.4, target_pos.z + sin(ang) * 14.0)
			global_position = global_position.lerp(desired, delta * 2.6)
		3:
			# Warden: heavy advancing bruiser with periodic high-arc jet-leap slams
			var ang := _time * 0.55
			var desired := Vector3(_anchor_pos.x + sin(ang) * 5.5, 0.0, _anchor_pos.z + cos(ang) * 4.0)
			global_position.x = lerpf(global_position.x, desired.x, delta * 2.2)
			global_position.z = lerpf(global_position.z, desired.z, delta * 2.2)
			if _action_timer > 3.2:
				_action_timer = 0.0
				_leap_vel_y = 9.5
			_leap_vel_y -= 18.0 * delta
			global_position.y = maxf(0.0, global_position.y + _leap_vel_y * delta)
			if global_position.y <= 0.0 and _leap_vel_y < 0.0:
				_leap_vel_y = 0.0
		4:
			# Siren (FLYING): figure-8 aerial swoops at 7-12m altitude
			var desired := Vector3(
				_anchor_pos.x + sin(_time * 1.1) * 14.0,
				9.2 + sin(_time * 2.2) * 2.4,
				_anchor_pos.z + sin(_time * 2.2) * 7.5
			)
			global_position = global_position.lerp(desired, delta * 2.4)
		5:
			# Foundry: heavy thruster-hop juggernaut leaping between flanks
			if _action_timer > 2.6:
				_action_timer = 0.0
				_leap_vel_y = 8.2
				_anchor_pos.x = randf_range(-10.0, 10.0)
			_leap_vel_y -= 16.0 * delta
			global_position.y = maxf(0.0, global_position.y + _leap_vel_y * delta)
			global_position.x = lerpf(global_position.x, _anchor_pos.x, delta * 2.2)
			if global_position.y <= 0.0 and _leap_vel_y < 0.0:
				_leap_vel_y = 0.0
		6:
			# Mirage (TELEPORTING): phase-blinks every 3.5s to a new flanking position
			if _action_timer > 3.5:
				_action_timer = 0.0
				var blink_ang := randf() * TAU
				global_position = Vector3(
					target_pos.x + cos(blink_ang) * randf_range(10.0, 15.0),
					0.8,
					target_pos.z + sin(blink_ang) * randf_range(10.0, 15.0)
				)
				if _visual_root != null:
					_visual_root.scale = Vector3(0.2, 1.8, 0.2)
					var tw := create_tween()
					tw.tween_property(_visual_root, "scale", Vector3.ONE, 0.22)
			else:
				global_position.y = 0.8 + sin(_time * 4.0) * 0.35
		7:
			# Sovereign (HOVER COMMANDER): smooth 6-9m hover with regal orbiting sweeps
			var ang := _time * 0.68
			var desired := Vector3(
				_anchor_pos.x + cos(ang) * 11.0,
				7.5 + sin(_time * 1.4) * 1.3,
				_anchor_pos.z + sin(ang) * 9.0
			)
			global_position = global_position.lerp(desired, delta * 1.9)
		8:
			# Apex (MULTI-PHASE FLYING BOSS): swoops, hovers, and dive-slams
			var phase := int(floor(_time / 4.0)) % 3
			var desired := Vector3.ZERO
			if phase == 0:
				desired = Vector3(_anchor_pos.x + sin(_time * 1.6) * 16.0, 10.5 + sin(_time * 3.0) * 2.5, _anchor_pos.z + cos(_time * 1.1) * 10.0)
			elif phase == 1:
				desired = Vector3(target_pos.x + sin(_time * 0.9) * 8.0, 7.2, target_pos.z - 14.0)
			else:
				desired = Vector3(_anchor_pos.x + cos(_time * 2.2) * 6.0, maxf(1.2, 9.0 - fmod(_time, 4.0) * 2.8), _anchor_pos.z + 4.0)
			global_position = global_position.lerp(desired, delta * 2.8)

	# Face player and bank slightly into lateral movement
	var flat := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
	if flat.length_squared() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.z), minf(delta * 5.0, 1.0))
	if _visual_root != null:
		var vel_x := (global_position.x - prev_pos.x) / maxf(delta, 0.001)
		_visual_root.rotation.z = lerpf(_visual_root.rotation.z, clampf(-vel_x * 0.035, -0.32, 0.32), delta * 6.0)
