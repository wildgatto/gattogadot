extends Area3D
class_name BuildingDoorTrigger

## Reusable [E]-interactable doorway trigger positioned cleanly outside a building's
## solid BoxShape3D / GLBBoxCollider front face. Adds a visible glowing entrance
## frame and floating unshaded prompt label so colliders never block interaction.

@export var building_name: String = "Building"
@export var prompt_text: String = ""
@export var trigger_radius: float = 3.5
@export var accent_color: Color = Color(0.18, 0.92, 1.0)

var _interact_callback: Callable = Callable()
var _glow_mat: StandardMaterial3D = null
var _prompt_label: Label3D = null
var _highlighted: bool = false


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("building_doors")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	if prompt_text.is_empty():
		prompt_text = "[E] Enter %s" % building_name
	set_meta("prompt", prompt_text)
	set_meta("building_name", building_name)


func configure(
	p_building_name: String,
	p_prompt_text: String,
	p_accent: Color,
	p_callback: Callable,
	p_radius: float = 3.5,
	p_glow_mat: StandardMaterial3D = null,
	p_prompt_label: Label3D = null
) -> void:
	building_name = p_building_name
	prompt_text = p_prompt_text if not p_prompt_text.is_empty() else ("[E] Enter %s" % p_building_name)
	accent_color = p_accent
	_interact_callback = p_callback
	trigger_radius = maxf(p_radius, 3.2)
	_glow_mat = p_glow_mat
	_prompt_label = p_prompt_label
	set_meta("prompt", prompt_text)
	set_meta("building_name", building_name)


func get_interaction_prompt() -> String:
	return prompt_text if not prompt_text.is_empty() else ("[E] Enter %s" % building_name)


func set_highlighted(enabled: bool) -> void:
	_highlighted = enabled
	if _glow_mat != null:
		_glow_mat.emission_energy_multiplier = 4.2 if enabled else 2.6
	if _prompt_label != null:
		_prompt_label.modulate = Color(1.0, 1.0, 1.0) if enabled else accent_color.lerp(Color.WHITE, 0.45)


func interact(actor: Node = null) -> String:
	if _interact_callback.is_valid():
		var res: Variant = _interact_callback.call(actor)
		return str(res) if res != null else ""
	return "Interacted with %s." % building_name


## Computes the front-most (+Z) face of all solid BoxShape3D colliders under root
## in root's local space, ignoring Area3D triggers so solid GLB colliders never
## swallow doorway prompts.
static func compute_front_collider_z(root: Node3D, fallback_front_z: float = 0.5) -> float:
	if root == null:
		return fallback_front_z
	var max_z := fallback_front_z
	var stack: Array = [[root, Transform3D.IDENTITY, false]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Node = item[0]
		var parent_xf: Transform3D = item[1]
		var in_area: bool = bool(item[2])
		if cur is Area3D:
			in_area = true
		var cur_xf := parent_xf
		if cur != root and cur is Node3D:
			cur_xf = parent_xf * (cur as Node3D).transform
		if not in_area and cur is CollisionShape3D:
			var cs := cur as CollisionShape3D
			if cs.shape is BoxShape3D:
				var bs := cs.shape as BoxShape3D
				var h := bs.size * 0.5
				for sx in [-1.0, 1.0]:
					for sy in [-1.0, 1.0]:
						for sz in [-1.0, 1.0]:
							var corner := cur_xf * Vector3(sx * h.x, sy * h.y, sz * h.z)
							max_z = maxf(max_z, corner.z)
			elif cs.shape is CylinderShape3D:
				var cyl := cs.shape as CylinderShape3D
				var center := cur_xf.origin
				max_z = maxf(max_z, center.z + cyl.radius)
		for child in cur.get_children():
			stack.append([child, cur_xf, in_area])
	return max_z


## Attaches a glowing doorway entrance frame, unshaded floating [E] label, and
## generous ground-level Area3D interaction trigger cleanly outside front_face_z.
static func attach_doorway_and_trigger(
	parent: Node3D,
	building_name: String,
	prompt_text: String,
	accent: Color,
	callback: Callable,
	options: Dictionary = {}
) -> Area3D:
	if parent == null:
		return null
	var fallback_front_z := float(options.get("fallback_front_z", 0.5))
	var front_z := compute_front_collider_z(parent, fallback_front_z)
	if options.has("front_face_z_override"):
		front_z = maxf(front_z, float(options["front_face_z_override"]))
	var trigger_offset := maxf(float(options.get("trigger_offset", 1.4)), 1.2)
	var trigger_z := front_z + trigger_offset
	if options.has("exact_trigger_z"):
		trigger_z = float(options["exact_trigger_z"])
	var trigger_radius := maxf(float(options.get("trigger_radius", 3.5)), 3.2)
	var frame_width := float(options.get("frame_width", 2.8))
	var frame_height := float(options.get("frame_height", 2.8))
	var label_y := float(options.get("label_y", frame_height + 0.85))
	var add_frame := bool(options.get("add_frame", true))
	var add_label := bool(options.get("add_label", true))
	var label_text := str(options.get("label_text", prompt_text if not prompt_text.is_empty() else "[E] Enter %s" % building_name))
	var node_name := str(options.get("node_name", "BuildingDoorTrigger"))
	var frame_z := float(options.get("frame_z", front_z + 0.14))
	var add_floor_pad := bool(options.get("add_floor_pad", true))

	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = accent
	glow_mat.emission_enabled = true
	glow_mat.emission = accent
	glow_mat.emission_energy_multiplier = 2.6

	if add_frame:
		var frame_root := Node3D.new()
		frame_root.name = "DoorwayGlowFrame"
		frame_root.position = Vector3(0.0, 0.0, frame_z)

		var lintel := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(frame_width + 0.36, 0.18, 0.16)
		lm.material = glow_mat
		lintel.mesh = lm
		lintel.position = Vector3(0.0, frame_height + 0.09, 0.0)
		lintel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frame_root.add_child(lintel)

		for sx in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.16, frame_height, 0.16)
			pm.material = glow_mat
			post.mesh = pm
			post.position = Vector3(sx * (frame_width * 0.5 + 0.08), frame_height * 0.5, 0.0)
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			frame_root.add_child(post)

		if add_floor_pad:
			var pad := MeshInstance3D.new()
			var pad_m := BoxMesh.new()
			pad_m.size = Vector3(frame_width + 0.6, 0.06, 1.8)
			var pad_mat := StandardMaterial3D.new()
			pad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			pad_mat.albedo_color = Color(accent.r, accent.g, accent.b, 0.28)
			pad_mat.emission_enabled = true
			pad_mat.emission = accent
			pad_mat.emission_energy_multiplier = 1.4
			pad_m.material = pad_mat
			pad.mesh = pad_m
			pad.position = Vector3(0.0, 0.05, 0.95)
			pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			frame_root.add_child(pad)

		parent.add_child(frame_root)

	var self_script := load("res://core/world/building_door_trigger.gd") as GDScript
	var trigger := self_script.new() as Area3D
	trigger.name = node_name
	trigger.position = Vector3(0.0, 0.0, trigger_z)

	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = trigger_radius
	cs.shape = sph
	cs.position = Vector3(0.0, 1.4, 0.0)
	trigger.add_child(cs)

	var prompt_lbl: Label3D = null
	if add_label:
		prompt_lbl = Label3D.new()
		prompt_lbl.name = "DoorPromptLabel"
		prompt_lbl.text = label_text
		prompt_lbl.position = Vector3(0.0, label_y, 0.0)
		prompt_lbl.font_size = 32
		prompt_lbl.pixel_size = 0.0085
		prompt_lbl.shaded = false
		prompt_lbl.modulate = accent.lerp(Color.WHITE, 0.45)
		prompt_lbl.outline_size = 10
		prompt_lbl.outline_modulate = Color(0.02, 0.05, 0.08)
		prompt_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		prompt_lbl.no_depth_test = false
		prompt_lbl.render_priority = 2
		prompt_lbl.outline_render_priority = 1
		trigger.add_child(prompt_lbl)

	trigger.configure(building_name, prompt_text, accent, callback, trigger_radius, glow_mat, prompt_lbl)
	parent.add_child(trigger)
	return trigger
