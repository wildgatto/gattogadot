class_name VehiclePad
extends StaticBody3D

## Hub Vehicle Summon Pad — interact with [E] to open the vehicle selector menu.

signal pad_activated(actor: Node)


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("vehicle_pads")
	_build_visuals()


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = 1.65
	cyl_shape.height = 0.28
	col.shape = cyl_shape
	col.position = Vector3(0.0, 0.14, 0.0)
	add_child(col)

	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.11, 0.14, 0.19)
	base_mat.metallic = 0.78
	base_mat.roughness = 0.34

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.18, 0.92, 1.0)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.18, 0.92, 1.0)
	ring_mat.emission_energy_multiplier = 2.6

	var pad := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 1.6
	pm.bottom_radius = 1.75
	pm.height = 0.18
	pm.material = base_mat
	pad.mesh = pm
	pad.position = Vector3(0.0, 0.09, 0.0)
	add_child(pad)

	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 1.38
	rm.outer_radius = 1.56
	rm.material = ring_mat
	ring.mesh = rm
	ring.position = Vector3(0.0, 0.19, 0.0)
	add_child(ring)

	var label := Label3D.new()
	label.text = "VEHICLE PAD\n[E] Select / [G] Summon"
	label.position = Vector3(0.0, 1.65, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 24
	label.pixel_size = 0.0075
	label.outline_size = 6
	label.modulate = Color(0.28, 0.95, 1.0)
	add_child(label)


func get_interaction_prompt() -> String:
	return "[E] Open Vehicle Summon Pad"


func set_highlighted(_enabled: bool) -> void:
	pass


func interact(actor: Node) -> String:
	pad_activated.emit(actor)
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("open_vehicle_selector"):
		scene.call("open_vehicle_selector")
		return "[OVERRIDE] Vehicle Summon Pad active."
	if actor != null and actor.has_method("open_vehicle_selector"):
		actor.call("open_vehicle_selector")
		return "[OVERRIDE] Vehicle Summon Pad active."
	return "[OVERRIDE] Vehicle Summon Pad online."
