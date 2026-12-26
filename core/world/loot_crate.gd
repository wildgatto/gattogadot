extends StaticBody3D

## Stylized sci-fi armored loot crate with GLB support, procedural fallback,
## and animated pop-open sequence with sparks, chime SFX, and arcing loot launch.

const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
const LOOT_CRATE_GLB_PATH: String = "res://packs/base_campaign/assets/models/props/prop_megacorp_loot_crate.glb"
const LEGENDARY_CHEST_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_loot_chest_legendary.glb"

signal opened(crate: Node3D)

@export var is_legendary: bool = false
var is_opened: bool = false
var _using_glb: bool = false
var _lid_pivot: Node3D = null
var _holo_seal: MeshInstance3D = null
var _beam: MeshInstance3D = null
var _light: OmniLight3D = null
var _label: Label3D = null


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("loot_crate")
	add_to_group("loot_crates")
	_build_collision()
	_build_visuals()
	_build_beacon_and_ui()


func get_interaction_prompt() -> String:
	return "" if is_opened else "[E] OPEN LOOT CRATE"


func interact(_actor: Node = null) -> String:
	if is_opened:
		return ""
	is_opened = true
	remove_from_group("loot_crate")
	remove_from_group("loot_crates")
	remove_from_group("interactables")
	if _label != null:
		_label.visible = false
	_play_open_animation()
	_spawn_sparks()
	_play_chime_sfx()
	if is_inside_tree():
		var gauntlet := get_tree().get_first_node_in_group("harvester_gauntlet")
		if gauntlet != null and not name.begins_with("GauntletLegendaryChest") and gauntlet.get("mutators") is Dictionary and bool((gauntlet.get("mutators") as Dictionary).get("all_mimics", false)):
			var chaos_g := get_tree().get_first_node_in_group("chaos_events")
			if chaos_g != null and chaos_g.has_method("spawn_mimic_bot"):
				chaos_g.call("spawn_mimic_bot", global_position, get_parent())
				opened.emit(self)
				return "ALL MIMICS! Supply Crate turned into a Mimic-Bot!"
		var chaos_mgr := get_tree().get_first_node_in_group("chaos_events")
		if chaos_mgr != null and chaos_mgr.has_method("try_trigger_mimic"):
			if bool(chaos_mgr.call("try_trigger_mimic", global_position, get_parent())):
				opened.emit(self)
				return "AMBUSH! Supply Crate turned into a Mimic-Bot!"
	_launch_loot_pickup()
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("add_salvage_parts"):
		sm.call("add_salvage_parts", randi_range(12, 24))
	opened.emit(self)
	return "Loot Crate opened! (+Salvage Parts)"


func _build_collision() -> void:
	var col := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(1.25, 0.9, 0.9)
	col.shape = bshape
	col.position = Vector3(0.0, 0.45, 0.0)
	add_child(col)


func _build_visuals() -> void:
	var wants_legendary := is_legendary or name.begins_with("GauntletLegendaryChest") or name.to_lower().contains("legendary") or name.to_lower().contains("boss")
	var model: Node3D = null
	if wants_legendary and ResourceLoader.exists(LEGENDARY_CHEST_GLB_PATH):
		model = GLBModelLoader.load_glb(LEGENDARY_CHEST_GLB_PATH)
	if model == null and ResourceLoader.exists(LOOT_CRATE_GLB_PATH):
		model = GLBModelLoader.load_glb(LOOT_CRATE_GLB_PATH)
	if model != null:
		_using_glb = true
		GLBModelLoader.auto_scale_and_ground(model, 1.05 if wants_legendary else 0.9)
		model.name = "CrateGLBModel"
		add_child(model)
		_build_holo_seal()
		return

	_build_procedural_chest()


func _build_holo_seal() -> void:
	var seal := MeshInstance3D.new()
	seal.name = "HoloEnergySeal"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.48
	torus.outer_radius = 0.56
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.80, 0.18, 0.85)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.78, 0.15)
	smat.emission_energy_multiplier = 3.0
	torus.material = smat
	seal.mesh = torus
	seal.position = Vector3(0.0, 0.92, 0.0)
	add_child(seal)
	_holo_seal = seal


func _build_procedural_chest() -> void:
	var gunmetal := StandardMaterial3D.new()
	gunmetal.albedo_color = Color(0.14, 0.16, 0.19)
	gunmetal.metallic = 0.82
	gunmetal.roughness = 0.34

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.28, 0.31, 0.36)
	trim_mat.metallic = 0.90
	trim_mat.roughness = 0.25

	var amber_mat := StandardMaterial3D.new()
	amber_mat.albedo_color = Color(1.0, 0.76, 0.14)
	amber_mat.emission_enabled = true
	amber_mat.emission = Color(1.0, 0.72, 0.12)
	amber_mat.emission_energy_multiplier = 2.8
	amber_mat.roughness = 0.2

	# Main armored lower hull
	var base := MeshInstance3D.new()
	base.name = "ChestBody"
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(1.16, 0.56, 0.80)
	base_mesh.material = gunmetal
	base.mesh = base_mesh
	base.position = Vector3(0.0, 0.28, 0.0)
	add_child(base)

	# Reinforced plinth
	var plinth := MeshInstance3D.new()
	plinth.name = "ChestPlinth"
	var plinth_mesh := BoxMesh.new()
	plinth_mesh.size = Vector3(1.24, 0.08, 0.88)
	plinth_mesh.material = trim_mat
	plinth.mesh = plinth_mesh
	plinth.position = Vector3(0.0, 0.04, 0.0)
	add_child(plinth)

	# Angled corner braces
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var brace := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.14, 0.58, 0.14)
			bm.material = trim_mat
			brace.mesh = bm
			brace.position = Vector3(sx * 0.55, 0.30, sz * 0.37)
			brace.rotation_degrees = Vector3(0.0, 45.0, 0.0)
			add_child(brace)

	# Glowing amber core strips (front, back, sides)
	for sz in [-1.0, 1.0]:
		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.84, 0.07, 0.04)
		sm.material = amber_mat
		strip.mesh = sm
		strip.position = Vector3(0.0, 0.34, sz * 0.405)
		add_child(strip)

	for sx in [-1.0, 1.0]:
		var side_strip := MeshInstance3D.new()
		var ssm := BoxMesh.new()
		ssm.size = Vector3(0.04, 0.07, 0.50)
		ssm.material = amber_mat
		side_strip.mesh = ssm
		side_strip.position = Vector3(sx * 0.585, 0.34, 0.0)
		add_child(side_strip)

	# Hinged top lid pivot at the rear edge
	_lid_pivot = Node3D.new()
	_lid_pivot.name = "LidPivot"
	_lid_pivot.position = Vector3(0.0, 0.56, -0.40)
	add_child(_lid_pivot)

	var lid := MeshInstance3D.new()
	lid.name = "ChestLid"
	var lm := BoxMesh.new()
	lm.size = Vector3(1.20, 0.24, 0.84)
	lm.material = gunmetal
	lid.mesh = lm
	lid.position = Vector3(0.0, 0.12, 0.40)
	_lid_pivot.add_child(lid)

	# Lid crest / beveled cap
	var cap := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.92, 0.08, 0.56)
	cm.material = trim_mat
	cap.mesh = cm
	cap.position = Vector3(0.0, 0.26, 0.40)
	_lid_pivot.add_child(cap)

	# Front amber clasp latch on the lid
	var latch := MeshInstance3D.new()
	var lam := BoxMesh.new()
	lam.size = Vector3(0.24, 0.14, 0.06)
	lam.material = amber_mat
	latch.mesh = lam
	latch.position = Vector3(0.0, 0.06, 0.82)
	_lid_pivot.add_child(latch)


func _build_beacon_and_ui() -> void:
	# 15m-tall golden vertical beacon beam
	var beam := MeshInstance3D.new()
	beam.name = "GoldenBeaconBeam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.14
	cyl.bottom_radius = 0.32
	cyl.height = 15.0
	var bmat := StandardMaterial3D.new()
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(1.0, 0.82, 0.18, 0.42)
	bmat.emission_enabled = true
	bmat.emission = Color(1.0, 0.82, 0.18)
	bmat.emission_energy_multiplier = 3.5
	cyl.material = bmat
	beam.mesh = cyl
	beam.position = Vector3(0.0, 7.5, 0.0)
	add_child(beam)
	_beam = beam

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.82, 0.2)
	light.light_energy = 3.0
	light.omni_range = 8.0
	light.position = Vector3(0.0, 1.4, 0.0)
	add_child(light)
	_light = light

	var area := Area3D.new()
	area.name = "ProximityArea"
	area.collision_layer = 0
	area.collision_mask = 1
	var acol := CollisionShape3D.new()
	var asphere := SphereShape3D.new()
	asphere.radius = 4.0
	acol.shape = asphere
	acol.position = Vector3(0.0, 0.6, 0.0)
	area.add_child(acol)
	add_child(area)

	var label := Label3D.new()
	label.text = "[E] Open Loot Crate"
	label.position = Vector3(0.0, 1.65, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 28
	label.pixel_size = 0.008
	label.modulate = Color(1.0, 0.88, 0.2)
	label.outline_size = 6
	add_child(label)
	_label = label


func _play_open_animation() -> void:
	var tw := create_tween()
	tw.set_parallel(true)

	if _using_glb and _holo_seal != null:
		tw.tween_property(_holo_seal, "position:y", 2.2, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(_holo_seal, "scale", Vector3(1.6, 1.6, 1.6), 0.55).set_ease(Tween.EASE_OUT)
		tw.tween_property(_holo_seal, "rotation:y", PI * 2.0, 0.55)
		var seal_ref: WeakRef = weakref(_holo_seal)
		tw.chain().tween_callback(func() -> void:
			var s := seal_ref.get_ref() as Node3D
			if s != null and is_instance_valid(s):
				s.visible = false
		)
	elif _lid_pivot != null:
		tw.tween_property(_lid_pivot, "rotation_degrees:x", -115.0, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(_lid_pivot, "position:y", 0.64, 0.14).set_ease(Tween.EASE_OUT)
		tw.chain().tween_property(_lid_pivot, "position:y", 0.56, 0.20).set_ease(Tween.EASE_IN)

	if _beam != null:
		tw.tween_property(_beam, "scale", Vector3(0.1, 0.01, 0.1), 0.45).set_ease(Tween.EASE_IN)
	if _light != null:
		tw.tween_property(_light, "light_energy", 7.0, 0.12)
		tw.chain().tween_property(_light, "light_energy", 0.6, 0.55)


func _spawn_sparks() -> void:
	var sparks := CPUParticles3D.new()
	sparks.name = "OpenSparks"
	sparks.position = Vector3(0.0, 0.85, 0.0)
	sparks.emitting = true
	sparks.one_shot = true
	sparks.explosiveness = 0.92
	sparks.amount = 36
	sparks.lifetime = 0.75
	sparks.direction = Vector3(0.0, 1.0, 0.0)
	sparks.spread = 58.0
	sparks.initial_velocity_min = 3.0
	sparks.initial_velocity_max = 6.5
	sparks.gravity = Vector3(0.0, -9.8, 0.0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.07, 0.07, 0.07)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.86, 0.24)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.80, 0.16)
	smat.emission_energy_multiplier = 3.0
	mesh.material = smat
	sparks.mesh = mesh
	add_child(sparks)


func _play_chime_sfx() -> void:
	var audio_mgr := get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method("play_sfx"):
		audio_mgr.play_sfx("loot_open")


func _launch_loot_pickup() -> void:
	if LootPickupScene == null:
		return
	var pickup := LootPickupScene.instantiate()
	if not (pickup is Node3D):
		return
	var p3d := pickup as Node3D
	var parent_node: Node = get_parent() if get_parent() != null else self
	parent_node.add_child(p3d)
	var start_pos := global_position + Vector3(0.0, 0.9, 0.0)
	var land_pos := global_position + Vector3(0.0, 0.35, 1.65)
	p3d.global_position = start_pos

	var arc_tw := p3d.create_tween()
	arc_tw.set_parallel(true)
	arc_tw.tween_property(p3d, "global_position:x", land_pos.x, 0.65).set_ease(Tween.EASE_OUT)
	arc_tw.tween_property(p3d, "global_position:z", land_pos.z, 0.65).set_ease(Tween.EASE_OUT)
	arc_tw.tween_property(p3d, "global_position:y", start_pos.y + 1.8, 0.30).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	arc_tw.chain().tween_property(p3d, "global_position:y", land_pos.y, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BOUNCE)
