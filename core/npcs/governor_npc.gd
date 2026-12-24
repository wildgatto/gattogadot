extends Node3D
class_name GovernorNPC

## Stylized cartoon cel-shaded State Governor NPC.
## Uses AssetResolver first if a custom .glb exists under packs/base_campaign/assets/models/<asset_id>;
## otherwise builds a distinct procedural cartoon silhouette from governors.json palette/hat/prop.

signal interacted(governor_data: Dictionary, npc: GovernorNPC)

@export var interact_radius: float = 4.5

var governor_data: Dictionary = {}
var hub_id: String = ""
var npc_name: String = "Gov. Unknown"
var mission_state: String = "available" # "available", "in_progress", "ready_to_turn_in", "completed"

var _player: Node3D = null
var _marker_label: Label3D = null
var _name_label: Label3D = null
var _visual_root: Node3D = null
var _base_visual_y: float = 0.0
var _base_visual_scale_y: float = 1.0
var _bob_time: float = 0.0
var _player_in_range: bool = false
var loaded_glb_path: String = ""
var _prox_area: Area3D = null


func setup(data: Dictionary) -> void:
	governor_data = data.duplicate(true)
	hub_id = str(data.get("hub_id", ""))
	npc_name = str(data.get("name", "Gov. Unknown"))
	name = "GovernorNPC_%s" % hub_id
	_rebuild_visuals()
	_refresh_labels()


func _ready() -> void:
	add_to_group("governors")
	add_to_group("interactables")
	if _visual_root == null:
		_rebuild_visuals()
	_refresh_labels()


func _process(delta: float) -> void:
	_bob_time += delta
	if _visual_root != null:
		# Subtle idle breathing / hover animation
		var breath := 1.0 + sin(_bob_time * 2.2) * 0.015
		_visual_root.scale.y = _base_visual_scale_y * breath
		_visual_root.position.y = _base_visual_y + sin(_bob_time * 2.2) * 0.025
	if _marker_label != null:
		_marker_label.position.y = 3.05 + sin(_bob_time * 3.2) * 0.14
	if _player == null or not is_instance_valid(_player):
		if get_tree() != null:
			_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player != null:
		var to_player := _player.global_position - global_position
		var dist := to_player.length()
		_player_in_range = dist <= interact_radius
		if dist < 24.0:
			var flat := Vector3(to_player.x, 0.0, to_player.z)
			if flat.length_squared() > 0.01:
				var target_yaw := atan2(flat.x, flat.z)
				rotation.y = lerp_angle(rotation.y, target_yaw, minf(delta * 5.0, 1.0))
	else:
		_player_in_range = false


func is_player_in_range() -> bool:
	return _player_in_range


func get_interact_prompt() -> String:
	return "[E] Talk to %s" % npc_name


func get_interaction_prompt() -> String:
	return get_interact_prompt()


func interact() -> void:
	interacted.emit(governor_data, self)


func set_mission_state(new_state: String) -> void:
	mission_state = new_state
	_refresh_labels()


func _refresh_labels() -> void:
	if _name_label != null:
		var state_tag := str(governor_data.get("state", "")).to_upper()
		_name_label.text = "%s\n[%s]" % [npc_name, state_tag]
	if _marker_label != null:
		match mission_state:
			"available":
				_marker_label.text = "!"
				_marker_label.modulate = Color(1.0, 0.88, 0.15)
				_marker_label.visible = true
			"in_progress":
				_marker_label.text = "?"
				_marker_label.modulate = Color(0.70, 0.78, 0.85)
				_marker_label.visible = true
			"ready_to_turn_in":
				_marker_label.text = "?"
				_marker_label.modulate = Color(0.25, 1.0, 0.45)
				_marker_label.visible = true
			"completed":
				_marker_label.text = "✓"
				_marker_label.modulate = Color(0.25, 1.0, 0.45)
				_marker_label.visible = true
			_:
				_marker_label.visible = false


func _rebuild_visuals() -> void:
	if _visual_root != null:
		_visual_root.queue_free()
		_visual_root = null

	var palette: Dictionary = governor_data.get("palette", {})
	var primary := Color.from_string(str(palette.get("primary", "#2e4b7a")), Color(0.18, 0.29, 0.48))
	var secondary := Color.from_string(str(palette.get("secondary", "#ffaa22")), Color(1.0, 0.66, 0.13))
	var accent := Color.from_string(str(palette.get("accent", "#00e5ff")), Color(0.0, 0.9, 1.0))
	var hat_kind := str(palette.get("hat", "none"))
	var asset_id := str(governor_data.get("asset_id", ""))
	var state_code := str(governor_data.get("state", "")).to_lower().strip_edges()
	var gov_dir := AssetResolver.MODELS_ROOT.path_join("governors")
	var model_path := ""
	if not state_code.is_empty():
		var gov_candidate := gov_dir.path_join("gov_%s.glb" % state_code)
		if ResourceLoader.exists(gov_candidate) or FileAccess.file_exists(gov_candidate):
			model_path = gov_candidate
	if model_path.is_empty():
		var da := DirAccess.open(gov_dir)
		if da != null:
			da.list_dir_begin()
			var fname := da.get_next()
			while not fname.is_empty():
				if not da.current_is_dir() and fname.to_lower().ends_with(".glb"):
					model_path = gov_dir.path_join(fname)
					break
				fname = da.get_next()
			da.list_dir_end()
	if model_path.is_empty() and not asset_id.is_empty():
		var model_dir := AssetResolver.MODELS_ROOT.path_join(asset_id)
		var listed := AssetResolver.list_models(model_dir)
		if not listed.is_empty():
			model_path = listed[0]

	var built: Node3D = null
	loaded_glb_path = ""
	if not model_path.is_empty():
		built = _load_governor_glb(model_path, 1.9)
		if built != null:
			loaded_glb_path = model_path
			print("[TUTORIAL] Loaded Governor GLB: %s" % model_path)
	if built == null:
		built = _build_procedural_governor(primary, secondary, accent, hat_kind)

	_visual_root = built
	_base_visual_y = _visual_root.position.y
	_base_visual_scale_y = _visual_root.scale.y
	add_child(_visual_root)

	# Proximity Area3D (radius 4.0m) for reliable HUD prompt detection
	if _prox_area == null:
		_prox_area = Area3D.new()
		_prox_area.name = "ProximityArea"
		_prox_area.collision_layer = 0
		_prox_area.collision_mask = 1
		var pcol := CollisionShape3D.new()
		var psphere := SphereShape3D.new()
		psphere.radius = 4.0
		pcol.shape = psphere
		pcol.position = Vector3(0.0, 1.0, 0.0)
		_prox_area.add_child(pcol)
		add_child(_prox_area)

	# Interaction collider so raycast & proximity prompts detect the Governor cleanly
	if get_node_or_null("InteractBody") == null:
		var ibody := StaticBody3D.new()
		ibody.name = "InteractBody"
		var icol := CollisionShape3D.new()
		var icap := CapsuleShape3D.new()
		icap.radius = 0.6
		icap.height = 1.9
		icol.shape = icap
		icol.position = Vector3(0.0, 0.95, 0.0)
		ibody.add_child(icol)
		add_child(ibody)

	# Holographic nameplate
	_name_label = Label3D.new()
	_name_label.name = "NameLabel"
	_name_label.position = Vector3(0.0, 2.45, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 30
	_name_label.pixel_size = 0.008
	_name_label.modulate = accent
	_name_label.outline_size = 6
	add_child(_name_label)

	# Overhead mission icon (! / ? / ✓)
	_marker_label = Label3D.new()
	_marker_label.name = "MissionMarker"
	_marker_label.position = Vector3(0.0, 3.05, 0.0)
	_marker_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker_label.font_size = 64
	_marker_label.pixel_size = 0.011
	_marker_label.outline_size = 10
	add_child(_marker_label)

	# Ground arrival ring under the Governor
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.05
	torus.outer_radius = 1.25
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = accent
	rmat.emission_enabled = true
	rmat.emission = accent
	rmat.emission_energy_multiplier = 2.0
	torus.material = rmat
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.04, 0.0)
	add_child(ring)


func _build_procedural_governor(primary: Color, secondary: Color, accent: Color, hat_kind: String) -> Node3D:
	var root := Node3D.new()

	var pmat := _make_mat(primary)
	var smat := _make_mat(secondary)
	var skin := _make_mat(Color(0.95, 0.80, 0.68))
	var amat := _make_emissive_mat(accent, 2.2)

	# Boots / legs
	for lx in [-0.18, 0.18]:
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.11
		lm.bottom_radius = 0.13
		lm.height = 0.68
		lm.material = smat
		leg.mesh = lm
		leg.position = Vector3(lx, 0.34, 0.0)
		root.add_child(leg)

	# Torso (stylized exaggerated cartoon coat/parka/shirt)
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.78, 0.82, 0.46)
	tm.material = pmat
	torso.mesh = tm
	torso.position = Vector3(0.0, 1.08, 0.0)
	root.add_child(torso)

	# Sash / lapel stripe
	var stripe := MeshInstance3D.new()
	var st_m := BoxMesh.new()
	st_m.size = Vector3(0.82, 0.14, 0.50)
	st_m.material = amat
	stripe.mesh = st_m
	stripe.position = Vector3(0.0, 1.24, 0.0)
	root.add_child(stripe)

	# Head
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.28
	hm.height = 0.56
	hm.material = skin
	head.mesh = hm
	head.position = Vector3(0.0, 1.76, 0.0)
	root.add_child(head)

	# Cartoon sunglasses / visor
	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.42, 0.12, 0.14)
	vm.material = amat
	visor.mesh = vm
	visor.position = Vector3(0.0, 1.80, 0.24)
	root.add_child(visor)

	# Hat / silhouette modifier
	match hat_kind:
		"cowboy":
			_add_box_part(root, Vector3(0.95, 0.08, 0.95), Vector3(0.0, 2.02, 0.0), smat)
			_add_box_part(root, Vector3(0.48, 0.28, 0.48), Vector3(0.0, 2.16, 0.0), smat)
		"fedora", "flatcap":
			_add_box_part(root, Vector3(0.68, 0.06, 0.68), Vector3(0.0, 2.00, 0.0), smat)
			_add_box_part(root, Vector3(0.42, 0.20, 0.42), Vector3(0.0, 2.12, 0.0), pmat)
		"tricorne":
			_add_box_part(root, Vector3(0.76, 0.12, 0.72), Vector3(0.0, 2.04, 0.0), pmat)
			_add_box_part(root, Vector3(0.46, 0.18, 0.46), Vector3(0.0, 2.16, 0.0), smat)
		"beanie":
			_add_box_part(root, Vector3(0.56, 0.22, 0.56), Vector3(0.0, 2.02, 0.0), smat)
		"goggles":
			_add_box_part(root, Vector3(0.58, 0.16, 0.58), Vector3(0.0, 2.00, 0.0), pmat)
			_add_box_part(root, Vector3(0.46, 0.14, 0.16), Vector3(0.0, 2.02, 0.26), amat)
		"crown":
			_add_box_part(root, Vector3(0.52, 0.24, 0.52), Vector3(0.0, 2.08, 0.0), smat)
		"sunhat":
			_add_box_part(root, Vector3(1.02, 0.06, 1.02), Vector3(0.0, 2.02, 0.0), smat)
			_add_box_part(root, Vector3(0.44, 0.20, 0.44), Vector3(0.0, 2.14, 0.0), pmat)
		_:
			pass

	# Floating cartoon prop beside the Governor (pelican drone / coffee cup / dice / etc.)
	var prop := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.28, 0.28, 0.28)
	pm.material = amat
	prop.mesh = pm
	prop.position = Vector3(0.72, 1.85, 0.15)
	prop.rotation_degrees = Vector3(15.0, 35.0, 20.0)
	root.add_child(prop)

	return root


func _add_box_part(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)


func _make_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.55
	return m


func _make_emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


func _load_governor_glb(path: String, target_height: float) -> Node3D:
	var scene: Node = null
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is PackedScene:
			scene = (res as PackedScene).instantiate()
	if scene == null and FileAccess.file_exists(path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path(path), state) == OK:
			scene = doc.generate_scene(state)
	if scene == null or not (scene is Node3D):
		return null

	var root := Node3D.new()
	root.name = "GovernorGLBRoot"
	var model := scene as Node3D
	root.add_child(model)

	# Compute bounds to normalize height to ~target_height and snap feet to y = 0
	var min_y := INF
	var max_y := -INF
	var found := false
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb := mi.mesh.get_aabb()
				var xf := model.global_transform.affine_inverse() * mi.global_transform if mi.is_inside_tree() else mi.transform
				var b_min := xf * aabb.position
				var b_max := xf * (aabb.position + aabb.size)
				min_y = minf(min_y, minf(b_min.y, b_max.y))
				max_y = maxf(max_y, maxf(b_min.y, b_max.y))
				found = true
		for ch in cur.get_children():
			stack.append(ch)
	if found and max_y > min_y:
		var raw_h := max_y - min_y
		var s := target_height / maxf(raw_h, 0.01)
		model.scale = Vector3.ONE * s
		model.position.y = -min_y * s
	return root
