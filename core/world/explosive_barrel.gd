class_name ExplosiveBarrel
extends StaticBody3D

## Scatterable explosive fuel barrel that detonates in a chain-reaction fiery AoE when shot.

signal detonated(barrel: ExplosiveBarrel, world_pos: Vector3)

const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const BARREL_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_explosive_barrel.glb"

@export var max_hp: float = 30.0
@export var explosion_radius: float = 7.5
@export var explosion_damage: float = 115.0
@export var chain_delay: float = 0.14

var _hp: float = 30.0
var _exploded: bool = false
var _mesh: MeshInstance3D = null
var _body_mat: StandardMaterial3D = null
var _band_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("explosive_barrels")
	_hp = max_hp
	_build_barrel_visuals()


func get_interaction_prompt() -> String:
	return "" if _exploded else "[E] IGNITE PLASMA BARREL"


func interact(_actor: Node = null) -> String:
	if _exploded:
		return ""
	if _band_mat != null:
		_band_mat.emission_energy_multiplier = 5.5
	if get_tree() != null:
		var self_ref: WeakRef = weakref(self)
		get_tree().create_timer(0.32).timeout.connect(func() -> void:
			var b := self_ref.get_ref() as ExplosiveBarrel
			if b != null and is_instance_valid(b):
				b.detonate()
		)
	else:
		detonate()
	return "Plasma barrel ignited! Clear the blast zone!"


func _build_barrel_visuals() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cyl_shape := CylinderShape3D.new()
		cyl_shape.radius = 0.42
		cyl_shape.height = 1.25
		col.shape = cyl_shape
		col.position = Vector3(0.0, 0.625, 0.0)
		add_child(col)

	if ResourceLoader.exists(BARREL_GLB_PATH):
		var barrel_glb := GLBModelLoader.load_glb(BARREL_GLB_PATH)
		if barrel_glb != null:
			barrel_glb.name = "ExplosiveBarrelGLB"
			GLBModelLoader.auto_scale_and_ground(barrel_glb, 1.25)
			add_child(barrel_glb)
			var mat_holder := StandardMaterial3D.new()
			mat_holder.albedo_color = Color(0.95, 0.25, 0.14)
			_body_mat = mat_holder
			return

	_mesh = MeshInstance3D.new()
	_mesh.name = "BarrelMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.40
	cyl.bottom_radius = 0.40
	cyl.height = 1.22
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.86, 0.16, 0.12)
	_body_mat.metallic = 0.45
	_body_mat.roughness = 0.42
	cyl.material = _body_mat
	_mesh.mesh = cyl
	_mesh.position = Vector3(0.0, 0.61, 0.0)
	add_child(_mesh)

	var hazard_band := MeshInstance3D.new()
	hazard_band.name = "HazardBand"
	var band := CylinderMesh.new()
	band.top_radius = 0.415
	band.bottom_radius = 0.415
	band.height = 0.22
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = Color(1.0, 0.68, 0.12)
	band_mat.emission_enabled = true
	band_mat.emission = Color(1.0, 0.48, 0.08)
	band_mat.emission_energy_multiplier = 1.2
	_band_mat = band_mat
	band.material = band_mat
	hazard_band.mesh = band
	hazard_band.position = Vector3(0.0, 0.68, 0.0)
	add_child(hazard_band)


func receive_hit(amount: float, element: int = 0, is_crit: bool = false, _hit_pos: Vector3 = Vector3.ZERO) -> bool:
	if _exploded:
		return false
	var mult := 1.45 if (element == DamageTypes.Element.INCENDIARY or is_crit) else 1.0
	_hp -= amount * mult
	if _body_mat != null:
		_body_mat.emission_enabled = true
		_body_mat.emission = Color(1.0, 0.42, 0.08)
		_body_mat.emission_energy_multiplier = 2.0
	if _hp <= 0.0:
		detonate()
		return true
	return false


func take_damage(amount: float, element: int = 0, is_crit: bool = false) -> bool:
	return receive_hit(amount, element, is_crit, global_position + Vector3(0.0, 0.65, 0.0))


func detonate() -> void:
	if _exploded:
		return
	_exploded = true
	remove_from_group("interactables")
	remove_from_group("explosive_barrels")
	var blast_pos := global_position + Vector3(0.0, 0.65, 0.0)
	detonated.emit(self, blast_pos)

	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_explosion"):
		am.call("play_explosion")

	_spawn_explosion_fx(blast_pos)
	_apply_aoe_damage(blast_pos)
	queue_free()


func _spawn_explosion_fx(blast_pos: Vector3) -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var host := tree.current_scene

	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.52, 0.14)
	flash.light_energy = 10.0 if CombatJuice.is_high_quality() else 5.0
	flash.omni_range = explosion_radius * 2.1
	host.add_child(flash)
	flash.global_position = blast_pos
	var light_tw := host.create_tween()
	light_tw.tween_property(flash, "light_energy", 0.0, 0.28)
	light_tw.tween_callback(flash.queue_free)

	var fireball := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.6
	sph.height = 1.2
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.albedo_color = Color(1.0, 0.52, 0.10, 0.88)
	sph.material = fmat
	fireball.mesh = sph
	host.add_child(fireball)
	fireball.global_position = blast_pos
	var ball_tw := host.create_tween()
	ball_tw.set_parallel(true)
	ball_tw.tween_property(fireball, "scale", Vector3.ONE * (explosion_radius * 0.9), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ball_tw.tween_property(fmat, "albedo_color:a", 0.0, 0.28)
	ball_tw.chain().tween_callback(fireball.queue_free)


func _apply_aoe_damage(blast_pos: Vector3) -> void:
	var tree := get_tree()
	if tree == null:
		return

	for enemy in tree.get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not (enemy is Node3D):
			continue
		var dist := blast_pos.distance_to((enemy as Node3D).global_position)
		if dist <= explosion_radius:
			var falloff := lerpf(1.0, 0.35, dist / maxf(explosion_radius, 0.1))
			var dmg := explosion_damage * falloff
			if enemy.has_method("receive_hit"):
				enemy.call("receive_hit", dmg, DamageTypes.Element.INCENDIARY, false, (enemy as Node3D).global_position + Vector3(0.0, 0.8, 0.0))
			if enemy is CharacterBody3D:
				var push_dir := (enemy as Node3D).global_position - blast_pos
				push_dir.y = 0.0
				if push_dir.length_squared() < 0.01:
					push_dir = Vector3.FORWARD
				(enemy as CharacterBody3D).velocity += push_dir.normalized() * (14.0 * falloff) + Vector3(0.0, 7.5 * falloff, 0.0)

	for other in tree.get_nodes_in_group("explosive_barrels"):
		if other == self or not is_instance_valid(other) or not (other is ExplosiveBarrel):
			continue
		var other_barrel := other as ExplosiveBarrel
		if other_barrel._exploded:
			continue
		var dist := blast_pos.distance_to(other_barrel.global_position)
		if dist <= explosion_radius:
			var barrel_ref: WeakRef = weakref(other_barrel)
			var t := tree.create_timer(chain_delay)
			t.timeout.connect(func() -> void:
				var ob := barrel_ref.get_ref() as ExplosiveBarrel
				if ob != null and is_instance_valid(ob):
					ob.detonate()
			)

	var player := tree.get_first_node_in_group("player")
	if player is Node3D and is_instance_valid(player):
		var pdist := blast_pos.distance_to((player as Node3D).global_position)
		if pdist <= explosion_radius * 0.65 and player.has_method("receive_damage"):
			var pdmg := lerpf(24.0, 6.0, pdist / maxf(explosion_radius * 0.65, 0.1))
			player.call("receive_damage", pdmg, WeaponData.Element.INCENDIARY, blast_pos)
