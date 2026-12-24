class_name TechnoWizardCompanion
extends CharacterBody3D

## Friendly AI Techno-Wizard summon (default Q key).
## Stylized holographic cyan/violet silhouette with orbiting spell rings
## and floating staff emitter. Automatically swaps in a .glb if present.

signal summoned()
signal dismissed()
signal spell_cast(spell_name: String, target_count: int)
signal cooldown_updated(remaining: float, active_remaining: float)

const OPTIONAL_MODEL_PATH := "res://packs/base_campaign/assets/models/companions/techno_wizard.glb"
const ACTIVE_DURATION: float = 30.0
const SUMMON_COOLDOWN: float = 45.0
const SPELL_INTERVAL: float = 4.5
const FOLLOW_DISTANCE: float = 3.2
const SPELL_RANGE: float = 18.0

var is_active: bool = false
var active_timer: float = 0.0
var cooldown_timer: float = 0.0
var _spell_timer: float = 0.0
var _spell_index: int = 0
var _owner_node: Node3D = null
var _visual_root: Node3D = null
var _rune_ring_a: MeshInstance3D = null
var _rune_ring_b: MeshInstance3D = null
var _staff_orb: MeshInstance3D = null
var _hover_time: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	_build_visuals()
	visible = false


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	if ResourceLoader.exists(OPTIONAL_MODEL_PATH):
		var packed := load(OPTIONAL_MODEL_PATH) as PackedScene
		if packed != null:
			_visual_root.add_child(packed.instantiate())
			return

	var holo_cyan := StandardMaterial3D.new()
	holo_cyan.albedo_color = Color(0.18, 0.88, 1.0, 0.65)
	holo_cyan.emission_enabled = true
	holo_cyan.emission = Color(0.15, 0.85, 1.0)
	holo_cyan.emission_energy_multiplier = 2.4
	holo_cyan.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var holo_violet := StandardMaterial3D.new()
	holo_violet.albedo_color = Color(0.62, 0.28, 1.0, 0.72)
	holo_violet.emission_enabled = true
	holo_violet.emission = Color(0.58, 0.22, 1.0)
	holo_violet.emission_energy_multiplier = 2.8
	holo_violet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var robe := MeshInstance3D.new()
	var robe_mesh := CylinderMesh.new()
	robe_mesh.top_radius = 0.22
	robe_mesh.bottom_radius = 0.62
	robe_mesh.height = 1.45
	robe.mesh = robe_mesh
	robe.material_override = holo_cyan
	robe.position = Vector3(0.0, 0.72, 0.0)
	_visual_root.add_child(robe)

	var hat := MeshInstance3D.new()
	var hat_mesh := CylinderMesh.new()
	hat_mesh.top_radius = 0.03
	hat_mesh.bottom_radius = 0.42
	hat_mesh.height = 0.58
	hat.mesh = hat_mesh
	hat.material_override = holo_violet
	hat.position = Vector3(0.0, 1.85, 0.0)
	_visual_root.add_child(hat)

	_rune_ring_a = MeshInstance3D.new()
	var torus_a := TorusMesh.new()
	torus_a.inner_radius = 0.72
	torus_a.outer_radius = 0.78
	_rune_ring_a.mesh = torus_a
	_rune_ring_a.material_override = holo_cyan
	_rune_ring_a.position = Vector3(0.0, 1.1, 0.0)
	_visual_root.add_child(_rune_ring_a)

	_rune_ring_b = MeshInstance3D.new()
	var torus_b := TorusMesh.new()
	torus_b.inner_radius = 0.92
	torus_b.outer_radius = 0.96
	_rune_ring_b.mesh = torus_b
	_rune_ring_b.material_override = holo_violet
	_rune_ring_b.position = Vector3(0.0, 1.1, 0.0)
	_rune_ring_b.rotation_degrees = Vector3(38.0, 0.0, 22.0)
	_visual_root.add_child(_rune_ring_b)

	_staff_orb = MeshInstance3D.new()
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.16
	orb_mesh.height = 0.32
	_staff_orb.mesh = orb_mesh
	_staff_orb.material_override = holo_cyan
	_staff_orb.position = Vector3(0.68, 1.48, 0.0)
	_visual_root.add_child(_staff_orb)


func try_summon(owner_node: Node3D) -> bool:
	if is_active or cooldown_timer > 0.0:
		return false
	_owner_node = owner_node
	is_active = true
	active_timer = ACTIVE_DURATION
	cooldown_timer = SUMMON_COOLDOWN
	_spell_timer = 1.0
	_spell_index = 0
	if _owner_node != null:
		global_position = _owner_node.global_position + Vector3(FOLLOW_DISTANCE, 0.4, 0.0)
	visible = true
	summoned.emit()
	return true


func dismiss() -> void:
	if not is_active:
		return
	is_active = false
	active_timer = 0.0
	visible = false
	dismissed.emit()


func _process(delta: float) -> void:
	if cooldown_timer > 0.0:
		cooldown_timer = maxf(0.0, cooldown_timer - delta)
	if is_active:
		active_timer = maxf(0.0, active_timer - delta)
		_hover_time += delta
		if _visual_root != null:
			_visual_root.position.y = sin(_hover_time * 2.6) * 0.18
		if _rune_ring_a != null:
			_rune_ring_a.rotate_y(delta * 1.6)
		if _rune_ring_b != null:
			_rune_ring_b.rotate_x(delta * 1.1)
			_rune_ring_b.rotate_y(-delta * 1.3)
		if _staff_orb != null:
			_staff_orb.position.y = 1.48 + cos(_hover_time * 3.8) * 0.10
		if active_timer <= 0.0:
			dismiss()
	cooldown_updated.emit(cooldown_timer, active_timer)


func _physics_process(delta: float) -> void:
	if not is_active:
		return
	if _owner_node != null and is_instance_valid(_owner_node):
		var target_pos := _owner_node.global_position + Vector3(FOLLOW_DISTANCE, 0.4, -1.8)
		global_position = global_position.lerp(target_pos, clampf(delta * 4.5, 0.0, 1.0))

	_spell_timer -= delta
	if _spell_timer <= 0.0:
		_spell_timer = SPELL_INTERVAL
		_cast_next_spell()


func _get_nearby_hostiles(max_range: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if not is_inside_tree():
		return result
	for node in get_tree().get_nodes_in_group("enemies"):
		if node is Node3D and is_instance_valid(node):
			var n3 := node as Node3D
			if not n3.is_in_group("player_allied") and n3.global_position.distance_to(global_position) <= max_range:
				result.append(n3)
	return result


func _cast_next_spell() -> void:
	match _spell_index % 3:
		0:
			_cast_arcane_chain_lightning()
		1:
			_cast_stasis_field()
		2:
			_cast_nano_mend_aura()
	_spell_index += 1


func _cast_arcane_chain_lightning() -> void:
	var hostiles := _get_nearby_hostiles(SPELL_RANGE)
	var hits := mini(3, hostiles.size())
	for i in range(hits):
		var target := hostiles[i]
		if target.has_method("take_damage"):
			target.call("take_damage", 32.0, "shock")
		elif target.has_node("HealthComponent"):
			var hc := target.get_node("HealthComponent")
			if hc.has_method("take_damage"):
				hc.call("take_damage", 32.0)
	spell_cast.emit("Arcane Chain Lightning", hits)


func _cast_stasis_field() -> void:
	var hostiles := _get_nearby_hostiles(SPELL_RANGE)
	for target in hostiles:
		if target.has_method("apply_stasis"):
			target.call("apply_stasis", 4.0)
		elif "speed_multiplier" in target:
			target.set("speed_multiplier", 0.25)
	_spawn_pulse_sphere(Color(0.28, 0.72, 1.0, 0.24), 4.5, 4.0)
	spell_cast.emit("Stasis Field", hostiles.size())


func _cast_nano_mend_aura() -> void:
	var healed := 0
	if _owner_node != null and is_instance_valid(_owner_node):
		if _owner_node.has_method("restore_shield_and_health"):
			_owner_node.call("restore_shield_and_health", 30.0, 20.0)
			healed += 1
	if is_inside_tree():
		for ally in get_tree().get_nodes_in_group("partner_units"):
			if ally.has_method("restore_shield"):
				ally.call("restore_shield", 35.0)
				healed += 1
	_spawn_pulse_sphere(Color(0.22, 1.0, 0.72, 0.22), 5.0, 1.2)
	spell_cast.emit("Nano-Mend Aura", healed)


func _spawn_pulse_sphere(color: Color, radius: float, duration: float) -> void:
	if not is_inside_tree():
		return
	var mesh_inst := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	mesh_inst.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = 1.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh_inst.material_override = mat
	get_parent().add_child(mesh_inst)
	mesh_inst.global_position = global_position
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.tween_callback(mesh_inst.queue_free)
