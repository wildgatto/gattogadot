class_name OutpostOverrideCore
extends StaticBody3D

## Fortified Stage 2 Megacorp Override Core / Relay Bunker.
## Surrounded by an energy barrier while the state's garrison squad holds out.
## Once garrison forces are thinned or eliminated, players can override via [E]
## or shatter the core directly with weapon fire.

signal core_overridden(core: OutpostOverrideCore)

@export var corp_name: String = "OmniSynergy"
@export var accent_color: Color = Color(1.0, 0.56, 0.14)
@export var max_bio: float = 220.0
@export var max_shield: float = 140.0
@export var max_armor: float = 80.0

var health: CoreHealthComponent = null
var is_overridden: bool = false
var garrison_shielded: bool = true

var _shield_dome: MeshInstance3D = null
var _spire_mesh: MeshInstance3D = null
var _spire_mat: StandardMaterial3D = null
var _ring_mesh: MeshInstance3D = null
var _status_label: Label3D = null
var _pulse_time: float = 0.0
var _flash_timer: float = 0.0


func _ready() -> void:
	add_to_group("objectives")
	add_to_group("relay_towers")
	add_to_group("hackable_terminals")
	add_to_group("interactables")
	_build_collision()
	_build_visuals()
	_build_health()
	_refresh_visuals()


func _build_collision() -> void:
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var shape := CylinderShape3D.new()
	shape.radius = 1.65
	shape.height = 4.2
	col.shape = shape
	col.position = Vector3(0.0, 2.1, 0.0)
	add_child(col)


func _build_visuals() -> void:
	# Reinforced octagonal bunker plinth
	var base := MeshInstance3D.new()
	base.name = "BunkerBase"
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 1.85
	bcyl.bottom_radius = 2.35
	bcyl.height = 1.0
	bcyl.radial_segments = 8
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.14, 0.17, 0.22)
	bmat.metallic = 0.65
	bmat.roughness = 0.42
	bcyl.material = bmat
	base.mesh = bcyl
	base.position = Vector3(0.0, 0.5, 0.0)
	add_child(base)

	# Glowing Override Core spire
	_spire_mesh = MeshInstance3D.new()
	_spire_mesh.name = "OverrideSpire"
	var scyl := CylinderMesh.new()
	scyl.top_radius = 0.42
	scyl.bottom_radius = 0.68
	scyl.height = 3.2
	scyl.radial_segments = 8
	_spire_mat = StandardMaterial3D.new()
	_spire_mat.albedo_color = accent_color
	_spire_mat.emission_enabled = true
	_spire_mat.emission = accent_color
	_spire_mat.emission_energy_multiplier = 2.4
	scyl.material = _spire_mat
	_spire_mesh.mesh = scyl
	_spire_mesh.position = Vector3(0.0, 2.4, 0.0)
	add_child(_spire_mesh)

	# Rotating holo ring
	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.name = "CoreHoloRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 1.15
	torus.outer_radius = 1.32
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = accent_color
	rmat.emission_enabled = true
	rmat.emission = accent_color
	rmat.emission_energy_multiplier = 3.0
	torus.material = rmat
	_ring_mesh.mesh = torus
	_ring_mesh.position = Vector3(0.0, 2.8, 0.0)
	add_child(_ring_mesh)

	# Protective garrison shield dome
	_shield_dome = MeshInstance3D.new()
	_shield_dome.name = "GarrisonShieldDome"
	var sphere := SphereMesh.new()
	sphere.radius = 2.95
	sphere.height = 5.2
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.22)
	smat.emission_enabled = true
	smat.emission = accent_color
	smat.emission_energy_multiplier = 1.5
	sphere.material = smat
	_shield_dome.mesh = sphere
	_shield_dome.position = Vector3(0.0, 2.1, 0.0)
	add_child(_shield_dome)

	_status_label = Label3D.new()
	_status_label.name = "CoreStatusLabel"
	_status_label.position = Vector3(0.0, 4.9, 0.0)
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.font_size = 28
	_status_label.pixel_size = 0.0085
	_status_label.outline_size = 6
	add_child(_status_label)


func _build_health() -> void:
	health = CoreHealthComponent.new()
	health.name = "HealthComponent"
	health.max_bio = max_bio
	health.max_shield = max_shield
	health.max_armor = max_armor
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	add_child(health)


func _process(delta: float) -> void:
	if is_overridden or not is_inside_tree():
		return
	_pulse_time += delta
	if _ring_mesh != null:
		_ring_mesh.rotation.y += delta * (1.2 if garrison_shielded else 2.8)
		_ring_mesh.position.y = 2.75 + sin(_pulse_time * 3.0) * 0.16
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _spire_mat != null:
			_spire_mat.emission_energy_multiplier = 6.0 if _flash_timer > 0.0 else (2.4 if garrison_shielded else 3.8)


func set_garrison_shielded(shielded: bool) -> void:
	garrison_shielded = shielded
	if not shielded and health != null:
		health.current_shield = 0.0
	_refresh_visuals()


func _refresh_visuals() -> void:
	if _shield_dome != null:
		_shield_dome.visible = garrison_shielded and not is_overridden
	var active_col := Color(0.20, 0.96, 1.0) if (not garrison_shielded and not is_overridden) else accent_color
	if _spire_mat != null:
		_spire_mat.albedo_color = active_col
		_spire_mat.emission = active_col
		_spire_mat.emission_energy_multiplier = 3.8 if not garrison_shielded else 2.4
	if _status_label != null:
		if is_overridden:
			_status_label.text = "CORE OVERRIDDEN ✓"
			_status_label.modulate = Color(0.25, 1.0, 0.45)
		elif garrison_shielded:
			_status_label.text = "%s OVERRIDE CORE\n[SHIELDED — CLEAR GARRISON]" % corp_name.to_upper()
			_status_label.modulate = accent_color
		else:
			_status_label.text = "%s OVERRIDE CORE\n[E] OVERRIDE OR DESTROY" % corp_name.to_upper()
			_status_label.modulate = Color(0.22, 0.98, 1.0)


func get_interaction_prompt() -> String:
	if is_overridden:
		return ""
	if garrison_shielded:
		return "Shield Locked — Clear %s Garrison First" % corp_name
	return "[E] Override %s Relay Core" % corp_name


func interact(_interactor: Node = null) -> String:
	if is_overridden:
		return ""
	if garrison_shielded:
		return "Core shield still active — neutralize the garrison squad!"
	_complete_override()
	return "%s Relay Core overridden!" % corp_name


func take_damage(amount: float, element: int = 0, is_crit: bool = false) -> bool:
	var pos := global_position + Vector3(0.0, 2.2, 0.0) if is_inside_tree() else Vector3(0.0, 2.2, 0.0)
	return receive_hit(amount, element, is_crit, pos)


func receive_hit(amount: float, element: int, is_crit: bool, hit_pos: Vector3) -> bool:
	if is_overridden or health == null:
		return false
	var scaled := amount * (0.35 if garrison_shielded else 1.0)
	health.apply_damage(scaled, element as DamageTypes.Element, null)
	_flash_timer = 0.08
	if is_inside_tree():
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("spawn_floating_damage"):
			var elem_name := "KINETIC"
			if element >= 0 and element < ProceduralWeaponData.ELEMENT_NAMES.size():
				elem_name = ProceduralWeaponData.ELEMENT_NAMES[element]
			hud.call("spawn_floating_damage", hit_pos, scaled, is_crit, elem_name)
	return is_overridden


func _on_health_changed(_bio: float, _max_bio: float, _shield: float, _max_shield: float, _armor: float, _max_armor: float) -> void:
	_refresh_visuals()


func _on_died(_owner_node: Node, _killer: Node) -> void:
	_complete_override()


func _complete_override() -> void:
	if is_overridden:
		return
	is_overridden = true
	if is_inside_tree():
		ShatterExplosionFX.spawn(self, global_position + Vector3(0.0, 2.0, 0.0), accent_color, false, 1.8)
	_refresh_visuals()
	core_overridden.emit(self)
	queue_free()
