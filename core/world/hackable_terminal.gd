class_name HackableTerminal
extends StaticBody3D

## Interactable Megacorp Relay Terminal.
## Pressing [E] starts a 15-second upload timer with a glowing holographic progress ring,
## spawns a 3-4 enemy patrol wave, and drops guaranteed rare/epic loot + bonus XP on completion.

signal hack_started(terminal: HackableTerminal)
signal hack_completed(terminal: HackableTerminal)
## Grid Surge Overload: emitted when 3 successful hacks chain within SURGE_WINDOW seconds.
signal surge_chained(chain_count: int)

const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
const EnemyBaseScript = preload("res://core/enemies/enemy_base.gd")

## Seconds within which SURGE_CHAIN_THRESHOLD successful hacks count as a chain.
const SURGE_WINDOW: float = 12.0
const SURGE_CHAIN_THRESHOLD: int = 3

@export var hack_duration: float = 15.0
@export var xp_reward: int = 150
@export var credit_reward: int = 85
@export var wave_min: int = 3
@export var wave_max: int = 4

var _hacking: bool = false
var _completed: bool = false
var _elapsed: float = 0.0
var _progress_ring: MeshInstance3D = null
var _ring_mat: StandardMaterial3D = null
var _screen_mat: StandardMaterial3D = null
var _status_label: Label3D = null
var _glow_light: OmniLight3D = null
## Timestamps (seconds) of recent successful hacks, pruned to SURGE_WINDOW.
## Static so the rolling window is shared across ALL terminal instances:
## chaining is evaluated grid-wide, not per-terminal.
static var _hack_history: Array[float] = []


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("hackable_terminals")
	_build_visuals()


func get_interaction_prompt() -> String:
	if _completed or _hacking:
		return ""
	return "[E] HACK MEGACORP RELAY"


func interact(_actor: Node = null) -> String:
	if _completed or _hacking:
		return ""
	_hacking = true
	_elapsed = 0.0
	remove_from_group("interactables")
	_set_accent(Color(1.0, 0.56, 0.14), 3.4)
	if _progress_ring != null:
		_progress_ring.visible = true
	if _status_label != null:
		_status_label.visible = true
		_status_label.text = "UPLOADING %.1fs (0%%)" % hack_duration
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_radar_scan"):
		am.call("play_radar_scan")
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("ai_log_message"):
		sb.ai_log_message.emit("[OVERRIDE] Relay hack initiated! Hold position for 15s.")
	_spawn_patrol_wave()
	hack_started.emit(self)
	return "Relay upload started — defend the terminal!"


func _process(delta: float) -> void:
	if _progress_ring != null:
		_progress_ring.rotate_y(delta * (3.2 if _hacking else 0.7))
	if not _hacking:
		return
	_elapsed += delta
	var progress := clampf(_elapsed / maxf(hack_duration, 0.1), 0.0, 1.0)
	var remaining := maxf(hack_duration - _elapsed, 0.0)
	if _progress_ring != null:
		var pulse := 1.0 + sin(_elapsed * 7.0) * 0.06
		_progress_ring.scale = Vector3(pulse, 1.0, pulse)
	if _status_label != null:
		_status_label.text = "UPLOADING %.1fs (%d%%)" % [remaining, int(round(progress * 100.0))]
	if _elapsed >= hack_duration:
		_complete_hack()


func _complete_hack() -> void:
	_hacking = false
	_completed = true
	_set_accent(Color(0.22, 0.96, 0.48), 2.8)
	if _progress_ring != null:
		_progress_ring.scale = Vector3.ONE
	if _status_label != null:
		_status_label.text = "UPLOAD COMPLETE"

	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("add_xp"):
			sm.call("add_xp", xp_reward)
		if sm.has_method("add_credits"):
			sm.call("add_credits", credit_reward)

	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_mission_complete"):
		am.call("play_mission_complete")

	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("ai_log_message"):
		sb.ai_log_message.emit("[OVERRIDE] Relay hacked! +%d XP, +%d CR, Rare/Epic drop!" % [xp_reward, credit_reward])

	_drop_guaranteed_loot()
	hack_completed.emit(self)
	_track_surge_chain()


func _track_surge_chain() -> void:
	## Grid Surge Overload: keep a rolling window of successful hack timestamps;
	## 3 within SURGE_WINDOW seconds emits surge_chained() and resets the window.
	_hack_history.append(Time.get_ticks_msec() / 1000.0)
	var cutoff := _hack_history[-1] - SURGE_WINDOW
	while not _hack_history.is_empty() and _hack_history[0] < cutoff:
		_hack_history.pop_front()
	if _hack_history.size() >= SURGE_CHAIN_THRESHOLD:
		var chain_count := _hack_history.size()
		_hack_history.clear()
		surge_chained.emit(chain_count)


func _spawn_patrol_wave() -> void:
	var parent := get_parent()
	if parent == null and get_tree() != null:
		parent = get_tree().current_scene
	if parent == null:
		return
	var wave_count := randi_range(wave_min, maxi(wave_min, wave_max))
	for i in range(wave_count):
		var angle := (TAU * float(i) / float(wave_count)) + randf_range(-0.25, 0.25)
		var dist := randf_range(8.5, 13.0)
		var spawn_pos := global_position + Vector3(cos(angle) * dist, 1.2, sin(angle) * dist)
		var enemy := EnemyBaseScript.new()
		enemy.name = "RelayPatrol_%d" % i
		if i == 0:
			enemy.enemy_id = "corp_enforcer"
			enemy.max_bio = 120.0
			enemy.max_shield = 40.0
			enemy.body_height = 1.85
			enemy.body_color = Color(0.95, 0.28, 0.16)
		else:
			enemy.enemy_id = "corp_drone"
			enemy.max_bio = 75.0
			enemy.max_shield = 25.0
			enemy.body_color = Color(0.90, 0.22, 0.26)
		enemy.faction = "HOSTILE"
		enemy.set("_aggro_forced", true)
		enemy.set("_spawn_aggro_delay", 0.0)
		parent.add_child(enemy)
		enemy.global_position = spawn_pos


func _drop_guaranteed_loot() -> void:
	var parent := get_parent()
	if parent == null and get_tree() != null:
		parent = get_tree().current_scene
	if parent == null or LootPickupScene == null:
		return
	var pickup := LootPickupScene.instantiate() as CoreLootPickup
	if pickup == null:
		return
	var weapon := ProceduralWeaponGenerator.generate()
	weapon.rarity = ProceduralWeaponData.Rarity.EPIC if randf() < 0.4 else ProceduralWeaponData.Rarity.RARE
	pickup.weapon = weapon
	parent.add_child(pickup)
	var start_pos := global_position + Vector3(0.0, 1.5, 0.0)
	var land_pos := global_position + Vector3(randf_range(-1.6, 1.6), 0.15, randf_range(1.4, 2.6))
	pickup.global_position = start_pos
	var tw := parent.create_tween()
	tw.tween_property(pickup, "global_position:x", land_pos.x, 0.42)
	tw.parallel().tween_property(pickup, "global_position:z", land_pos.z, 0.42)
	tw.parallel().tween_property(pickup, "global_position:y", start_pos.y + 1.4, 0.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pickup, "global_position:y", land_pos.y, 0.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _set_accent(col: Color, energy: float) -> void:
	if _ring_mat != null:
		_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
		_ring_mat.emission = col
		_ring_mat.emission_energy_multiplier = energy
	if _screen_mat != null:
		_screen_mat.emission = col
		_screen_mat.emission_energy_multiplier = energy * 0.85
	if _glow_light != null:
		_glow_light.light_color = col
		_glow_light.light_energy = 2.6 if CombatJuice.is_high_quality() else 1.4


func _build_visuals() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.1, 2.1, 0.9)
		col.shape = box
		col.position = Vector3(0.0, 1.05, 0.0)
		add_child(col)

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.14, 0.17, 0.22)
	metal_mat.metallic = 0.8
	metal_mat.roughness = 0.35

	var pedestal := MeshInstance3D.new()
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.95, 1.85, 0.72)
	pmesh.material = metal_mat
	pedestal.mesh = pmesh
	pedestal.position = Vector3(0.0, 0.925, 0.0)
	add_child(pedestal)

	var screen := MeshInstance3D.new()
	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.76, 0.62, 0.06)
	_screen_mat = StandardMaterial3D.new()
	_screen_mat.albedo_color = Color(0.08, 0.12, 0.18)
	_screen_mat.emission_enabled = true
	_screen_mat.emission = Color(0.18, 0.90, 1.0)
	_screen_mat.emission_energy_multiplier = 2.2
	smesh.material = _screen_mat
	screen.mesh = smesh
	screen.position = Vector3(0.0, 1.42, 0.38)
	screen.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	add_child(screen)

	_progress_ring = MeshInstance3D.new()
	_progress_ring.name = "HoloProgressRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 1.15
	torus.outer_radius = 1.32
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color(0.18, 0.90, 1.0, 0.72)
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(0.18, 0.90, 1.0)
	_ring_mat.emission_energy_multiplier = 2.8
	torus.material = _ring_mat
	_progress_ring.mesh = torus
	_progress_ring.position = Vector3(0.0, 2.35, 0.0)
	add_child(_progress_ring)

	_glow_light = OmniLight3D.new()
	_glow_light.light_color = Color(0.18, 0.90, 1.0)
	_glow_light.light_energy = 2.2 if CombatJuice.is_high_quality() else 1.2
	_glow_light.omni_range = 8.5
	_glow_light.position = Vector3(0.0, 2.2, 0.5)
	add_child(_glow_light)

	_status_label = Label3D.new()
	_status_label.position = Vector3(0.0, 2.95, 0.0)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.font_size = 28
	_status_label.pixel_size = 0.008
	_status_label.outline_size = 6
	_status_label.text = "MEGACORP RELAY"
	_status_label.modulate = Color(0.28, 0.92, 1.0)
	add_child(_status_label)
