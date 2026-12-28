class_name SidekickAI
extends CharacterBody3D

## Selectable Combat Sidekick AI (in group "allies").
## Supports 3 core archetypes (Scrapjaw, Patch-9, Bastion-X) and all 45 US President
## cyber-sidekicks loaded from presidents_sidekicks.json via SidekickCatalog.
## Auto-swaps .glb models from res://packs/base_campaign/assets/models/sidekicks/presidents/
## when present, with stylized procedural fallback meshes tinted by accent_color.

signal sidekick_changed(sidekick_id: String)
signal status_updated(snapshot: Dictionary)

const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const PresidentPersonaScript = preload("res://core/companions/president_persona_behaviors.gd")
const ProceduralLocomotionScript = preload("res://core/visuals/procedural_locomotion.gd")

const VALID_IDS: Array[String] = ["scrapjaw", "patch9", "bastionx"]
const TELEPORT_DISTANCE: float = 40.0
const STANDARD_PRESIDENT_HEIGHT: float = 1.75
const HEAVY_PRESIDENT_HEIGHT: float = 2.0

@export var sidekick_id: String = "scrapjaw"

var max_hp: float = 180.0
var current_hp: float = 180.0
var status_text: String = "ONLINE"
var is_downed: bool = false

var _spec: Dictionary = {}
var _player: Node3D = null
var _visual_root: Node3D = null
var _ground_ray: RayCast3D = null
var _heal_beam: MeshInstance3D = null
var _target_enemy: Node3D = null

var _attack_cd: float = 0.0
var _special_cd: float = 4.0
var _burst_left: int = 0
var _burst_timer: float = 0.0
var _reboot_timer: float = 0.0
var _hud_timer: float = 0.0
var _bob_time: float = 0.0
var _active_cover: StaticBody3D = null
var _persona: Dictionary = {}
var _ability_cd: float = 6.0
var _in_combat: bool = false
var _combat_calm_timer: float = 0.0
var _banter_cd: float = 0.0
var _idle_banter_timer: float = 32.0
var _seen_boss_ids: Dictionary = {}
var _flank_sign: float = 1.0
var _flank_timer: float = 0.0
var _aura_bonus_timer: float = 0.0
var _last_mounted_state: bool = false
var _callout_label: Label3D = null
var _callout_timer: float = 0.0
var _loco: ProceduralLocomotionScript = ProceduralLocomotionScript.new()
var _hop_cd: float = 0.0
var _prev_sk_y: float = 0.0
var _has_prev_sk_y: bool = false
var _sk_sprinting: bool = false

# Active perk state (zero-leak: cleared & reapplied cleanly on every swap/exit)
var _active_perk_buffs: Dictionary = {}
var _applied_shield_bonus: float = 0.0
var _applied_bonus_to_hc: Node = null


func _ready() -> void:
	add_to_group("allies")
	add_to_group("sidekick")
	collision_layer = 0
	collision_mask = 1
	_ensure_collision()
	_ensure_ground_ray()
	if not _is_id_allowed(sidekick_id):
		sidekick_id = "scrapjaw"
	apply_archetype(sidekick_id)


func _ensure_collision() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.42
		cap.height = 1.45
		col.shape = cap
		col.position = Vector3(0.0, 0.725, 0.0)
		add_child(col)


func _ensure_ground_ray() -> void:
	_ground_ray = get_node_or_null("GroundRay") as RayCast3D
	if _ground_ray == null:
		_ground_ray = RayCast3D.new()
		_ground_ray.name = "GroundRay"
		_ground_ray.position = Vector3(0.0, 1.8, 0.0)
		_ground_ray.target_position = Vector3(0.0, -8.0, 0.0)
		_ground_ray.enabled = true
		add_child(_ground_ray)


func _is_id_allowed(candidate_id: String) -> bool:
	var clean := candidate_id.to_lower().strip_edges()
	if not SidekickCatalogScript.has_sidekick(clean):
		return false
	if SidekickCatalogScript.is_core(clean):
		return true
	var sm := get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if sm != null and sm.has_method("is_sidekick_unlocked"):
		return bool(sm.call("is_sidekick_unlocked", clean))
	return false


func bind_player(player_node: Node3D) -> void:
	if _player != player_node:
		_clear_active_perk_buffs()
	_player = player_node
	if _player != null and is_inside_tree() and _player.is_inside_tree():
		var side_offset := _player.global_transform.basis.x * 3.0 + Vector3(0.0, 0.2, 0.0)
		global_position = _player.global_position + side_offset
		if _player is CollisionObject3D:
			add_collision_exception_with(_player as CollisionObject3D)
	_apply_active_perk_buffs()


func apply_archetype(new_id: String) -> bool:
	var clean_id := new_id.to_lower().strip_edges()
	if not SidekickCatalogScript.has_sidekick(clean_id):
		clean_id = "scrapjaw"
	if not _is_id_allowed(clean_id):
		push_warning("SidekickAI: '%s' is locked; keeping current sidekick '%s'." % [clean_id, sidekick_id])
		if _spec.is_empty():
			clean_id = "scrapjaw"
		else:
			return false

	_clear_active_perk_buffs()

	sidekick_id = clean_id
	_spec = SidekickCatalogScript.get_sidekick(sidekick_id)
	_persona = PresidentPersonaScript.get_profile(sidekick_id)
	max_hp = float(_spec.get("max_hp", 180.0))
	current_hp = max_hp
	is_downed = false
	_reboot_timer = 0.0
	_attack_cd = 0.4
	_special_cd = 5.0 if sidekick_id == "patch9" else 7.0
	_ability_cd = clampf(float(_persona.get("ability_cooldown", 14.0)) * 0.45, 4.0, 7.5)
	_in_combat = false
	_combat_calm_timer = 0.0
	_idle_banter_timer = 26.0
	_aura_bonus_timer = 0.0
	_burst_left = 0
	status_text = "ONLINE"
	_rebuild_visuals(_spec)
	_set_heal_beam_visible(false)
	_apply_active_perk_buffs()
	sidekick_changed.emit(sidekick_id)
	_push_hud()
	return true


func _clear_active_perk_buffs() -> void:
	if _applied_bonus_to_hc != null and is_instance_valid(_applied_bonus_to_hc) and _applied_shield_bonus != 0.0:
		var cur_max := float(_applied_bonus_to_hc.get("max_shield"))
		var cur_val := float(_applied_bonus_to_hc.get("current_shield"))
		var restored_max := maxf(1.0, cur_max - _applied_shield_bonus)
		_applied_bonus_to_hc.set("max_shield", restored_max)
		_applied_bonus_to_hc.set("current_shield", minf(cur_val, restored_max))
		if _applied_bonus_to_hc.has_signal("shield_changed"):
			_applied_bonus_to_hc.emit_signal("shield_changed", float(_applied_bonus_to_hc.get("current_shield")), restored_max)
	_applied_shield_bonus = 0.0
	_applied_bonus_to_hc = null
	_active_perk_buffs.clear()


func _apply_active_perk_buffs() -> void:
	_clear_active_perk_buffs()
	var eff_v: Variant = _spec.get("perk_effect", {})
	if eff_v is Dictionary:
		var eff := eff_v as Dictionary
		var stat := str(eff.get("stat", "")).strip_edges()
		var val := float(eff.get("value", 0.0))
		if not stat.is_empty():
			_active_perk_buffs[stat] = val
		# Apply max_shield_add cleanly with tracked inverse for zero-leak removal
		if stat == "max_shield_add" and val != 0.0 and _player != null and is_instance_valid(_player):
			var hc := _player.get_node_or_null("HealthComponent")
			if hc != null and hc.get("max_shield") != null:
				var new_max := float(hc.get("max_shield")) + val
				hc.set("max_shield", new_max)
				hc.set("current_shield", minf(new_max, float(hc.get("current_shield")) + val))
				_applied_shield_bonus = val
				_applied_bonus_to_hc = hc
				if hc.has_signal("shield_changed"):
					hc.emit_signal("shield_changed", float(hc.get("current_shield")), new_max)


func get_active_perk_bonuses() -> Dictionary:
	return _active_perk_buffs.duplicate()


func get_active_persona() -> Dictionary:
	return _persona.duplicate(true)


func get_perk_bonus(stat_key: String, default_val: float = 0.0) -> float:
	var val := default_val
	if _active_perk_buffs.has(stat_key):
		val = float(_active_perk_buffs[stat_key])
	if stat_key == "damage_mult" and _aura_bonus_timer > 0.0:
		val += 0.18
	return val


func notify_state_arrival(state_name: String) -> void:
	if _persona.is_empty():
		return
	var line := PresidentPersonaScript.get_banter_line(sidekick_id, "state_arrival", "")
	if not line.is_empty():
		_emit_banter("state_arrival", "Just arrived in %s." % state_name, line, 6.0)


func notify_vehicle_hijack() -> void:
	if _persona.is_empty():
		return
	var line := PresidentPersonaScript.get_banter_line(sidekick_id, "vehicle_hijack", "")
	if not line.is_empty():
		_emit_banter("vehicle_hijack", "The player just hijacked a street vehicle.", line, 8.0)


func get_display_name() -> String:
	return SidekickCatalogScript.get_display_label(_spec)


func get_role_label() -> String:
	return str(_spec.get("role_display", str(_spec.get("role", "VANGUARD")).to_upper()))


func get_status_snapshot() -> Dictionary:
	var accent: Color = _spec.get("accent", Color(0.24, 0.86, 1.0)) as Color
	return {
		"id": sidekick_id,
		"name": get_display_name(),
		"role": get_role_label(),
		"perk_name": str(_spec.get("perk_name", "")),
		"hp": current_hp,
		"max_hp": max_hp,
		"status": status_text,
		"downed": is_downed,
		"accent": accent,
		"stance": str(_persona.get("stance", "")),
		"ability_name": str(_persona.get("ability_name", "")),
		"ability_cd": maxf(0.0, _ability_cd),
	}


func receive_damage(amount: float, _element: int = 0, _source_pos: Variant = null) -> void:
	if is_downed or amount <= 0.0:
		return
	current_hp = maxf(0.0, current_hp - amount)
	_loco.trigger_flinch(0.9)
	if current_hp <= 0.0:
		is_downed = true
		_reboot_timer = 10.0
		status_text = "REBOOTING"
		_set_heal_beam_visible(false)
	_push_hud()


func _try_load_custom_glb(spec: Dictionary) -> Node3D:
	var path := SidekickCatalogScript.resolve_glb_path(str(spec.get("id", sidekick_id)))
	if path.is_empty():
		return null
	var model := GLBModelLoaderScript.load_glb(path)
	if model == null:
		return null
	var target_h := float(spec.get("target_height", STANDARD_PRESIDENT_HEIGHT))
	if bool(spec.get("is_president", false)):
		target_h = clampf(target_h, 1.55, 2.25)
	_normalize_scale_ground_and_orient(model, target_h)
	return model


func _normalize_scale_ground_and_orient(model: Node3D, target_height: float) -> void:
	# Compute merged AABB in model local space
	var bounds := AABB()
	var found := false
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null:
				var aabb := mi.mesh.get_aabb()
				var xf := Transform3D.IDENTITY
				var p: Node = mi
				while p != null and p != model:
					if p is Node3D:
						xf = (p as Node3D).transform * xf
					p = p.get_parent()
				for corner in [
					aabb.position,
					aabb.position + Vector3(aabb.size.x, 0.0, 0.0),
					aabb.position + Vector3(0.0, aabb.size.y, 0.0),
					aabb.position + Vector3(0.0, 0.0, aabb.size.z),
					aabb.position + Vector3(aabb.size.x, aabb.size.y, 0.0),
					aabb.position + Vector3(aabb.size.x, 0.0, aabb.size.z),
					aabb.position + Vector3(0.0, aabb.size.y, aabb.size.z),
					aabb.position + aabb.size,
				]:
					var wc: Vector3 = xf * corner
					if not found:
						bounds = AABB(wc, Vector3.ZERO)
						found = true
					else:
						bounds = bounds.expand(wc)
		for ch in cur.get_children():
			stack.append(ch)
	if found and bounds.size.y > 0.001:
		var s := target_height / maxf(bounds.size.y, 0.01)
		model.scale = Vector3.ONE * s
		var center_xz := Vector2(bounds.position.x + bounds.size.x * 0.5, bounds.position.z + bounds.size.z * 0.5)
		model.position = Vector3(-center_xz.x * s, -bounds.position.y * s, -center_xz.y * s)
	# Orient forward toward -Z (standard GLB exports face +Z)
	model.rotation.y = PI


func _rebuild_visuals(spec: Dictionary) -> void:
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)
	_loco.reset(Vector3.ZERO, Vector3.ZERO, Vector3.ONE)
	_loco.clear_animation_player()
	if float(spec.get("hover_offset", 0.0)) > 0.01 or sidekick_id == "patch9":
		_loco.configure_for_hover(2.8, 0.14, 0.08)
		_loco.forward_lean_max = 0.28
		_loco.bank_strength = 0.22
	else:
		_loco.configure_for_ground(10.6 if sidekick_id == "scrapjaw" else 9.0, 0.06, 0.26)
		_loco.bank_strength = 0.16

	var custom := _try_load_custom_glb(spec)
	if custom != null:
		custom.name = "SidekickGLB"
		_visual_root.add_child(custom)
		_loco.bind_animation_player(custom)
		_build_nameplate(spec)
		return

	var accent: Color = spec.get("accent", Color(0.24, 0.86, 1.0)) as Color
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.16, 0.19, 0.24) if sidekick_id != "patch9" else Color(0.86, 0.92, 0.96)
	hull_mat.metallic = 0.68
	hull_mat.roughness = 0.34

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = accent.darkened(0.32)
	trim_mat.metallic = 0.72
	trim_mat.roughness = 0.28

	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = accent
	glow_mat.emission_enabled = true
	glow_mat.emission = accent
	glow_mat.emission_energy_multiplier = 2.6

	match sidekick_id:
		"scrapjaw":
			_build_scrapjaw_mesh(hull_mat, glow_mat)
		"patch9":
			_build_patch9_mesh(hull_mat, glow_mat)
		"bastionx":
			_build_bastionx_mesh(hull_mat, glow_mat)
		_:
			_build_president_fallback_mesh(spec, hull_mat, trim_mat, glow_mat)

	_build_nameplate(spec)


func _build_scrapjaw_mesh(hull_mat: StandardMaterial3D, glow_mat: StandardMaterial3D) -> void:
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.46, 0.38, 0.98)
	tm.material = hull_mat
	torso.mesh = tm
	torso.position = Vector3(0.0, 0.52, 0.0)
	_visual_root.add_child(torso)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.32, 0.28, 0.42)
	hm.material = hull_mat
	head.mesh = hm
	head.position = Vector3(0.0, 0.72, -0.58)
	head.rotation_degrees = Vector3(12.0, 0.0, 0.0)
	_visual_root.add_child(head)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.28, 0.08, 0.08)
	vm.material = glow_mat
	visor.mesh = vm
	visor.position = Vector3(0.0, 0.74, -0.78)
	_visual_root.add_child(visor)

	for sx in [-0.20, 0.20]:
		for sz in [-0.34, 0.34]:
			var leg := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.11, 0.44, 0.14)
			lm.material = hull_mat
			leg.mesh = lm
			leg.position = Vector3(sx, 0.22, sz)
			_visual_root.add_child(leg)

	var tail := MeshInstance3D.new()
	var tailm := BoxMesh.new()
	tailm.size = Vector3(0.06, 0.06, 0.38)
	tailm.material = glow_mat
	tail.mesh = tailm
	tail.position = Vector3(0.0, 0.74, 0.62)
	tail.rotation_degrees = Vector3(36.0, 0.0, 0.0)
	_visual_root.add_child(tail)


func _build_patch9_mesh(hull_mat: StandardMaterial3D, glow_mat: StandardMaterial3D) -> void:
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.38
	sm.height = 0.76
	sm.material = hull_mat
	orb.mesh = sm
	orb.position = Vector3(0.0, 0.2, 0.0)
	_visual_root.add_child(orb)

	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.46
	rm.outer_radius = 0.54
	rm.material = glow_mat
	ring.mesh = rm
	ring.position = Vector3(0.0, 0.2, 0.0)
	_visual_root.add_child(ring)

	var eye := MeshInstance3D.new()
	var em := CylinderMesh.new()
	em.top_radius = 0.14
	em.bottom_radius = 0.14
	em.height = 0.12
	em.material = glow_mat
	eye.mesh = em
	eye.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	eye.position = Vector3(0.0, 0.24, -0.35)
	_visual_root.add_child(eye)


func _build_bastionx_mesh(hull_mat: StandardMaterial3D, glow_mat: StandardMaterial3D) -> void:
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.95, 0.88, 0.82)
	tm.material = hull_mat
	torso.mesh = tm
	torso.position = Vector3(0.0, 1.18, 0.0)
	_visual_root.add_child(torso)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.62, 0.18, 0.08)
	vm.material = glow_mat
	visor.mesh = vm
	visor.position = Vector3(0.0, 1.32, -0.43)
	_visual_root.add_child(visor)

	for sx in [-0.34, 0.34]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.28, 0.78, 0.34)
		lm.material = hull_mat
		leg.mesh = lm
		leg.position = Vector3(sx, 0.39, 0.0)
		_visual_root.add_child(leg)

		var cannon := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.08
		cm.bottom_radius = 0.11
		cm.height = 0.92
		cm.material = glow_mat
		cannon.mesh = cm
		cannon.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		cannon.position = Vector3(sx * 1.9, 1.38, -0.42)
		_visual_root.add_child(cannon)


func _build_president_fallback_mesh(spec: Dictionary, hull_mat: StandardMaterial3D, trim_mat: StandardMaterial3D, glow_mat: StandardMaterial3D) -> void:
	var target_h := float(spec.get("target_height", STANDARD_PRESIDENT_HEIGHT))
	var s := target_h / STANDARD_PRESIDENT_HEIGHT
	var body := Node3D.new()
	body.name = "ProceduralPresidentRig"
	body.scale = Vector3.ONE * s
	_visual_root.add_child(body)

	# Legs
	for sx in [-0.18, 0.18]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.18, 0.74, 0.22)
		lm.material = hull_mat
		leg.mesh = lm
		leg.position = Vector3(sx, 0.37, 0.0)
		body.add_child(leg)

	# Armored torso + glowing chest emblem
	var is_heavy := str(spec.get("role", "")) == "Vanguard" or target_h >= 1.95
	var torso_w := 0.68 if is_heavy else 0.56
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(torso_w, 0.66, 0.34)
	tm.material = trim_mat
	torso.mesh = tm
	torso.position = Vector3(0.0, 1.07, 0.0)
	body.add_child(torso)

	var core := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.18, 0.18, 0.06)
	cm.material = glow_mat
	core.mesh = cm
	core.position = Vector3(0.0, 1.12, -0.19)
	body.add_child(core)

	# Shoulder pauldrons
	for sx in [-1.0, 1.0]:
		var pauldron := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.22, 0.18, 0.30)
		pm.material = glow_mat if str(spec.get("era", "")) == "Progressive & Deco" else hull_mat
		pauldron.mesh = pm
		pauldron.position = Vector3(sx * (torso_w * 0.5 + 0.10), 1.32, 0.0)
		body.add_child(pauldron)

		var arm := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.14, 0.56, 0.16)
		am.material = hull_mat
		arm.mesh = am
		arm.position = Vector3(sx * (torso_w * 0.5 + 0.12), 0.98, -0.06)
		body.add_child(arm)

	# Head + cyber visor
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.30, 0.30, 0.30)
	hm.material = hull_mat
	head.mesh = hm
	head.position = Vector3(0.0, 1.56, 0.0)
	body.add_child(head)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.26, 0.08, 0.06)
	vm.material = glow_mat
	visor.mesh = vm
	visor.position = Vector3(0.0, 1.58, -0.16)
	body.add_child(visor)

	# Iconic hat/crest silhouette cue
	var era := str(spec.get("era", ""))
	if str(spec.get("id", "")) == "pres_16_lincoln":
		var brim := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.24
		bm.bottom_radius = 0.24
		bm.height = 0.03
		bm.material = hull_mat
		brim.mesh = bm
		brim.position = Vector3(0.0, 1.72, 0.0)
		body.add_child(brim)
		var top := MeshInstance3D.new()
		var topm := CylinderMesh.new()
		topm.top_radius = 0.15
		topm.bottom_radius = 0.14
		topm.height = 0.26
		topm.material = hull_mat
		top.mesh = topm
		top.position = Vector3(0.0, 1.85, 0.0)
		body.add_child(top)
	elif era == "Founding":
		var crest := MeshInstance3D.new()
		var crm := BoxMesh.new()
		crm.size = Vector3(0.42, 0.10, 0.22)
		crm.material = trim_mat
		crest.mesh = crm
		crest.position = Vector3(0.0, 1.74, 0.0)
		body.add_child(crest)
	elif era == "Atomic & Space":
		var fin := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(0.06, 0.18, 0.28)
		fm.material = glow_mat
		fin.mesh = fm
		fin.position = Vector3(0.0, 1.76, 0.04)
		body.add_child(fin)
	elif era == "Modern":
		var halo := MeshInstance3D.new()
		var hrm := TorusMesh.new()
		hrm.inner_radius = 0.18
		hrm.outer_radius = 0.22
		hrm.material = glow_mat
		halo.mesh = hrm
		halo.position = Vector3(0.0, 1.78, 0.0)
		body.add_child(halo)

	# Weapon prop on right arm
	var wtype := str(spec.get("weapon_type", "pulse_rifle"))
	var wprop := MeshInstance3D.new()
	match wtype:
		"melee_cleave":
			var blade := BoxMesh.new()
			blade.size = Vector3(0.06, 0.72, 0.12)
			blade.material = glow_mat
			wprop.mesh = blade
			wprop.position = Vector3(torso_w * 0.5 + 0.16, 1.05, -0.34)
			wprop.rotation_degrees = Vector3(48.0, 0.0, 0.0)
		"shield_bash":
			var shd := BoxMesh.new()
			shd.size = Vector3(0.46, 0.64, 0.08)
			shd.material = glow_mat
			wprop.mesh = shd
			wprop.position = Vector3(-(torso_w * 0.5 + 0.16), 1.05, -0.26)
		"mortar_lob":
			var tube := CylinderMesh.new()
			tube.top_radius = 0.10
			tube.bottom_radius = 0.12
			tube.height = 0.65
			tube.material = glow_mat
			wprop.mesh = tube
			wprop.position = Vector3(torso_w * 0.5 + 0.14, 1.44, -0.18)
			wprop.rotation_degrees = Vector3(55.0, 0.0, 0.0)
		_:
			var barrel := BoxMesh.new()
			barrel.size = Vector3(0.10, 0.14, 0.58)
			barrel.material = glow_mat
			wprop.mesh = barrel
			wprop.position = Vector3(torso_w * 0.5 + 0.14, 1.04, -0.36)
	body.add_child(wprop)


func _build_nameplate(spec: Dictionary) -> void:
	var lbl := Label3D.new()
	lbl.text = SidekickCatalogScript.get_display_label(spec)
	var th := float(spec.get("target_height", 1.25))
	lbl.position = Vector3(0.0, th + 0.36, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 22
	lbl.pixel_size = 0.0065
	lbl.outline_size = 5
	lbl.modulate = spec.get("accent", Color(0.24, 0.86, 1.0)) as Color
	_visual_root.add_child(lbl)

	_callout_label = Label3D.new()
	_callout_label.name = "AbilityCallout"
	_callout_label.text = ""
	_callout_label.position = Vector3(0.0, th + 0.84, 0.0)
	_callout_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_callout_label.font_size = 20
	_callout_label.pixel_size = 0.0068
	_callout_label.outline_size = 6
	_callout_label.modulate = Color(1.0, 0.94, 0.62)
	_callout_label.visible = false
	_visual_root.add_child(_callout_label)


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
		_apply_active_perk_buffs()
	if not _player.is_inside_tree():
		return

	_bob_time += delta
	_hop_cd = maxf(0.0, _hop_cd - delta)
	_sk_sprinting = false
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_special_cd = maxf(0.0, _special_cd - delta)
	_ability_cd = maxf(0.0, _ability_cd - delta)
	_banter_cd = maxf(0.0, _banter_cd - delta)
	_aura_bonus_timer = maxf(0.0, _aura_bonus_timer - delta)
	_hud_timer += delta
	if _callout_timer > 0.0:
		_callout_timer -= delta
		if _callout_timer <= 0.0 and _callout_label != null and is_instance_valid(_callout_label):
			_callout_label.visible = false
	_tick_contextual_banter(delta)

	# Safe teleport if stuck > 40m from player
	var dist_to_player := global_position.distance_to(_player.global_position)
	if dist_to_player > TELEPORT_DISTANCE:
		var warp_pos := _player.global_position + _player.global_transform.basis.x * 2.8 + Vector3(0.0, 0.6, 0.0)
		global_position = Vector3(clampf(warp_pos.x, -280.0, 280.0), warp_pos.y, clampf(warp_pos.z, -280.0, 280.0))
		velocity = Vector3.ZERO

	if is_downed:
		_reboot_timer -= delta
		current_hp = minf(max_hp, max_hp * (1.0 - maxf(_reboot_timer, 0.0) / 10.0))
		status_text = "REBOOT %ds" % int(ceil(maxf(_reboot_timer, 0.0)))
		if _reboot_timer <= 0.0:
			is_downed = false
			current_hp = max_hp
			status_text = "ONLINE"
		_follow_player(delta, float(_spec.get("hover_offset", 0.0)))
		if _hud_timer >= 0.2:
			_hud_timer = 0.0
			_push_hud()
		return

	# Slow passive nanite regen on sidekick + player passive perks
	current_hp = minf(max_hp, current_hp + 2.5 * delta)
	_tick_player_passive_perks(delta)

	match sidekick_id:
		"scrapjaw":
			_tick_scrapjaw(delta)
		"patch9":
			_tick_patch9(delta)
		"bastionx":
			_tick_bastionx(delta)
		_:
			_tick_president_ai(delta)

	var is_hover_sk := float(_spec.get("hover_offset", 0.0)) > 0.01 or sidekick_id == "patch9"
	if not is_hover_sk and _has_prev_sk_y and _hop_cd <= 0.0:
		var climb := global_position.y - _prev_sk_y
		if climb > 0.08 * maxf(delta * 10.0, 0.2):
			_loco.trigger_hop(2.8)
			_hop_cd = 0.85
	_prev_sk_y = global_position.y
	_has_prev_sk_y = true
	if _visual_root != null and is_instance_valid(_visual_root):
		_loco.step(delta, _visual_root, velocity, rotation.y, {
			"on_floor": true,
			"max_speed": maxf(float(_spec.get("speed", 9.4)), 1.0),
			"is_sprinting": _sk_sprinting,
			"is_hover": is_hover_sk,
		})

	if _hud_timer >= 0.2:
		_hud_timer = 0.0
		_push_hud()


func _tick_player_passive_perks(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var hc := _player.get_node_or_null("HealthComponent")
	if hc == null:
		return
	var hp_regen := get_perk_bonus("hp_regen_rate", 0.0)
	if hp_regen > 0.0 and hc.has_method("heal"):
		var cur_h := float(hc.get("current_health"))
		var max_h := float(hc.get("max_health"))
		if cur_h > 0.0 and cur_h < max_h:
			hc.call("heal", hp_regen * delta)
	var shd_mult := get_perk_bonus("shield_regen_mult", 0.0)
	if shd_mult > 0.0 and hc.get("current_shield") != null and hc.get("max_shield") != null:
		var base_rate := float(hc.get("shield_regen_rate")) if hc.get("shield_regen_rate") != null else 18.0
		var cur_s := float(hc.get("current_shield"))
		var max_s := float(hc.get("max_shield"))
		if cur_s < max_s:
			var new_s := minf(max_s, cur_s + base_rate * shd_mult * delta)
			hc.set("current_shield", new_s)
			if hc.has_signal("shield_changed"):
				hc.emit_signal("shield_changed", new_s, max_s)


func _find_nearest_enemy(max_range: float) -> Node3D:
	var best: Node3D = null
	var best_d := max_range
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var enemy := n as Node3D
		if not enemy.is_inside_tree():
			continue
		if enemy == _player or enemy.is_in_group("player") or enemy.is_in_group("allies") or enemy.is_in_group("subverted_allies"):
			continue
		if enemy.get("faction") != null and str(enemy.get("faction")) == "ALLY":
			continue
		if enemy.get("_dead") != null and bool(enemy.get("_dead")):
			continue
		var d := global_position.distance_to(enemy.global_position)
		if d < best_d:
			best_d = d
			best = enemy
	return best


func _find_enemies_in_radius(origin: Vector3, radius: float, exclude_node: Node3D = null) -> Array[Node3D]:
	var hits: Array[Node3D] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var enemy := n as Node3D
		if enemy == exclude_node or enemy == _player or not enemy.is_inside_tree():
			continue
		if enemy.is_in_group("player") or enemy.is_in_group("allies") or enemy.is_in_group("subverted_allies"):
			continue
		if enemy.get("faction") != null and str(enemy.get("faction")) == "ALLY":
			continue
		if enemy.get("_dead") != null and bool(enemy.get("_dead")):
			continue
		if enemy.global_position.distance_to(origin) <= radius:
			hits.append(enemy)
	return hits


func _follow_player(delta: float, hover_offset: float = 0.0) -> void:
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree():
		return
	var move_speed := float(_spec.get("speed", 9.4))
	var desired_dist := float(_spec.get("follow_dist", 4.3))
	var offset_dir := (_player.global_transform.basis.x * 0.8 + _player.global_transform.basis.z * 0.6).normalized()
	var target_pos := _player.global_position + offset_dir * desired_dist
	var diff := target_pos - global_position
	var horiz := Vector3(diff.x, 0.0, diff.z)
	if horiz.length() > 1.2:
		var dir := horiz.normalized()
		var dist_h := horiz.length()
		var is_catchup := dist_h > 6.5
		_sk_sprinting = is_catchup
		var spd := move_speed * (1.28 if is_catchup else (1.0 if dist_h > 4.2 else 0.72))
		velocity.x = move_toward(velocity.x, dir.x * spd, 32.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * spd, 32.0 * delta)
		_face_direction(dir, delta)
		if hover_offset <= 0.01 and dist_h > 10.5 and _hop_cd <= 0.0:
			_loco.trigger_hop(3.1)
			_hop_cd = 1.15
	else:
		velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)

	_apply_vertical_grounding(delta, hover_offset)
	move_and_slide()


func _apply_vertical_grounding(delta: float, hover_offset: float) -> void:
	if hover_offset > 0.01:
		var target_y := _player.global_position.y + hover_offset + sin(_bob_time * 3.0) * 0.16
		velocity.y = clampf((target_y - global_position.y) * 8.0, -10.0, 10.0)
	elif _ground_ray != null and _ground_ray.is_colliding():
		var gy := _ground_ray.get_collision_point().y
		velocity.y = clampf((gy - global_position.y) * 14.0, -12.0, 12.0)
	else:
		velocity.y -= 20.0 * delta


func _face_direction(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.001:
		return
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(delta * 8.0, 1.0))


func _tick_scrapjaw(delta: float) -> void:
	_set_heal_beam_visible(false)
	_target_enemy = _find_nearest_enemy(22.0)
	if _target_enemy == null:
		status_text = "FOLLOWING"
		_follow_player(delta)
		return
	var to_enemy := _target_enemy.global_position - global_position
	var horiz := Vector3(to_enemy.x, 0.0, to_enemy.z)
	var dist := horiz.length()
	if dist > 2.4:
		var dir := horiz.normalized()
		var lunge_speed := 15.5 if dist < 12.0 else 11.5
		status_text = "LUNGING" if dist < 12.0 else "PURSUING"
		velocity.x = move_toward(velocity.x, dir.x * lunge_speed, 38.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * lunge_speed, 38.0 * delta)
		_face_direction(dir, delta)
		_apply_vertical_grounding(delta, 0.0)
		move_and_slide()
	else:
		velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 26.0 * delta)
		_apply_vertical_grounding(delta, 0.0)
		move_and_slide()
		if _attack_cd <= 0.0:
			_attack_cd = 1.1
			status_text = "SHREDDING [CORR]"
			_damage_enemy(_target_enemy, 22.0, DamageTypes.Element.CORROSIVE)
			if _target_enemy.get("_target") != null:
				_target_enemy.set("_target", self)


func _tick_patch9(delta: float) -> void:
	_follow_player(delta, 1.85)
	if _visual_root != null:
		_loco.base_rotation.y = wrapf(_loco.base_rotation.y + delta * 0.65, -PI, PI)

	var hc := _player.get_node_or_null("HealthComponent")
	if hc != null and hc.get("current_health") != null and hc.get("max_health") != null:
		var cur_hp := float(hc.get("current_health"))
		var max_p_hp := maxf(float(hc.get("max_health")), 1.0)
		if (cur_hp / max_p_hp) < 0.70 and cur_hp > 0.0:
			status_text = "HEALING"
			if hc.has_method("heal"):
				hc.call("heal", 9.0 * delta)
			_update_heal_beam(_player.global_position + Vector3(0.0, 0.5, 0.0))
			_set_heal_beam_visible(true)
		else:
			status_text = "ESCORTING"
			_set_heal_beam_visible(false)
	else:
		status_text = "ESCORTING"
		_set_heal_beam_visible(false)

	if _special_cd <= 0.0:
		_special_cd = 14.0
		_drop_shield_cell()
		status_text = "SHIELD CELL DROPPED"


func _tick_bastionx(delta: float) -> void:
	_set_heal_beam_visible(false)
	_target_enemy = _find_nearest_enemy(28.0)
	if _burst_left > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0 and _target_enemy != null and is_instance_valid(_target_enemy):
			_burst_left -= 1
			_burst_timer = 0.16
			_fire_plasma_bolt(_target_enemy, 16.0, Color(0.24, 0.92, 1.0), DamageTypes.Element.SHOCK)
	if _target_enemy == null:
		status_text = "FOLLOWING"
		_follow_player(delta)
		return
	var to_enemy := _target_enemy.global_position - global_position
	var horiz := Vector3(to_enemy.x, 0.0, to_enemy.z)
	var dir := horiz.normalized() if horiz.length() > 0.01 else Vector3.FORWARD
	_face_direction(dir, delta)
	if horiz.length() > 16.0:
		_follow_player(delta)
	else:
		# Tactical combat strafe while suppressing so Bastion-X doesn't stand rigidly
		_flank_timer -= delta
		if _flank_timer <= 0.0:
			_flank_timer = randf_range(2.4, 4.0)
			_flank_sign = -_flank_sign
		var side := Vector3(-dir.z, 0.0, dir.x) * _flank_sign
		var strafe_spd := float(_spec.get("speed", 8.0)) * 0.42
		velocity.x = move_toward(velocity.x, side.x * strafe_spd, 18.0 * delta)
		velocity.z = move_toward(velocity.z, side.z * strafe_spd, 18.0 * delta)
		_apply_vertical_grounding(delta, 0.0)
		move_and_slide()

	if _attack_cd <= 0.0:
		_attack_cd = 2.1
		_burst_left = 3
		_burst_timer = 0.0
		status_text = "SUPPRESSING"

	if _special_cd <= 0.0 and (_active_cover == null or not is_instance_valid(_active_cover)):
		_special_cd = 18.0
		_deploy_cover_barrier()
		status_text = "COVER DEPLOYED"


func _tick_president_ai(delta: float) -> void:
	_set_heal_beam_visible(false)
	var role := str(_spec.get("role", "Vanguard"))
	var wtype := str(_spec.get("weapon_type", "pulse_rifle"))
	var accent: Color = _spec.get("accent", Color(0.24, 0.86, 1.0)) as Color
	var dmg_mult := 1.0 + get_perk_bonus("sidekick_damage_mult", 0.0)
	var stance := str(_persona.get("stance", "tactical_commander"))
	var pref_range := float(_persona.get("preferred_range", 13.5))
	var aggression := float(_persona.get("aggression", 1.0))
	var priority := str(_persona.get("target_priority", "nearest"))

	# Support role periodically drops shield cells
	if role == "Support" and _special_cd <= 0.0:
		_special_cd = 16.0
		_drop_shield_cell()
		status_text = "SUPPORT DROP"

	# Acquire target according to persona target_priority
	var engage_range := maxf(30.0 if role == "Artillery" else 26.0, pref_range + 10.0)
	_target_enemy = _find_priority_enemy(engage_range, priority)
	if role == "Vanguard" and _target_enemy != null and _special_cd <= 0.0 and (_active_cover == null or not is_instance_valid(_active_cover)):
		_special_cd = 20.0
		_deploy_cover_barrier()

	if _target_enemy == null:
		if _in_combat:
			_combat_calm_timer += delta
			if _combat_calm_timer > 6.5:
				_in_combat = false
		status_text = "ESCORTING"
		_follow_player(delta)
		return

	# Entered combat -> contextual banter
	if not _in_combat:
		_in_combat = true
		_combat_calm_timer = 0.0
		var start_line := PresidentPersonaScript.get_banter_line(sidekick_id, "combat_start", "")
		if not start_line.is_empty():
			_emit_banter("combat_start", "A firefight just broke out in the plaza.", start_line, 18.0)
	else:
		_combat_calm_timer = 0.0

	# Check burst continuation for suppression volley
	if _burst_left > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			_burst_left -= 1
			_burst_timer = 0.14
			_fire_plasma_bolt(_target_enemy, 15.0 * dmg_mult, accent, DamageTypes.Element.KINETIC)

	# Fire persona Signature Combat Ability on cooldown
	if _ability_cd <= 0.0 and not _persona.is_empty():
		_trigger_signature_ability(_target_enemy, accent, dmg_mult)

	var to_enemy := _target_enemy.global_position - global_position
	var horiz := Vector3(to_enemy.x, 0.0, to_enemy.z)
	var dist := horiz.length()
	var dir := horiz.normalized() if dist > 0.01 else Vector3.FORWARD

	# Persona stance-driven movement & engagement range
	var move_spd := float(_spec.get("speed", 9.4)) * clampf(aggression, 0.8, 1.35)
	if stance == "vanguard_brawler" or wtype in ["melee_cleave", "shield_bash"]:
		if dist > maxf(2.6, pref_range):
			var chase_spd := move_spd * (1.35 if dist < 13.0 else 1.08)
			velocity.x = move_toward(velocity.x, dir.x * chase_spd, 34.0 * delta)
			velocity.z = move_toward(velocity.z, dir.z * chase_spd, 34.0 * delta)
			_face_direction(dir, delta)
			_apply_vertical_grounding(delta, 0.0)
			move_and_slide()
			status_text = "CHARGING"
			return
	elif stance == "guerrilla_flanker":
		_flank_timer -= delta
		if _flank_timer <= 0.0:
			_flank_timer = randf_range(2.2, 3.8)
			_flank_sign = -_flank_sign
		var side := Vector3(-dir.z, 0.0, dir.x) * _flank_sign
		var radial := 0.55 if dist > pref_range + 2.5 else (-0.45 if dist < pref_range - 2.5 else 0.0)
		var move_vec := (dir * radial + side * 0.85).normalized()
		velocity.x = move_toward(velocity.x, move_vec.x * move_spd * 0.92, 28.0 * delta)
		velocity.z = move_toward(velocity.z, move_vec.z * move_spd * 0.92, 28.0 * delta)
		_face_direction(dir, delta)
		_apply_vertical_grounding(delta, 0.0)
		move_and_slide()
	elif dist > pref_range + 4.0:
		velocity.x = move_toward(velocity.x, dir.x * move_spd * 0.88, 26.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * move_spd * 0.88, 26.0 * delta)
		_face_direction(dir, delta)
		_apply_vertical_grounding(delta, 0.0)
		move_and_slide()
	elif dist < maxf(4.5, pref_range * 0.55) and stance in ["sharpshooter", "heavy_artillery", "tech_support"]:
		velocity.x = move_toward(velocity.x, -dir.x * move_spd * 0.72, 24.0 * delta)
		velocity.z = move_toward(velocity.z, -dir.z * move_spd * 0.72, 24.0 * delta)
		_face_direction(dir, delta)
		_apply_vertical_grounding(delta, 0.0)
		move_and_slide()
	else:
		velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
		_face_direction(dir, delta)
		_apply_vertical_grounding(delta, 0.0)
		move_and_slide()

	if _attack_cd > 0.0:
		return

	match wtype:
		"melee_cleave":
			_attack_cd = 1.25
			status_text = "CLEAVING"
			var cleave_targets := _find_enemies_in_radius(global_position + dir * 1.4, 3.6)
			if cleave_targets.is_empty():
				cleave_targets.append(_target_enemy)
			for et in cleave_targets:
				_damage_enemy(et, 24.0 * dmg_mult, DamageTypes.Element.CORROSIVE)
				_apply_knockback(et, 7.0)
				if et.get("_target") != null:
					et.set("_target", self)
		"shield_bash":
			_attack_cd = 1.65
			status_text = "SHIELD BASH"
			_damage_enemy(_target_enemy, 20.0 * dmg_mult, DamageTypes.Element.KINETIC)
			_apply_knockback(_target_enemy, 12.0)
			if _target_enemy.get("_stun_timer") != null:
				_target_enemy.set("_stun_timer", maxf(float(_target_enemy.get("_stun_timer")), 1.1))
			if _target_enemy.get("_target") != null:
				_target_enemy.set("_target", self)
		"arc_beam":
			_attack_cd = 1.55
			status_text = "ARC BEAM"
			_fire_plasma_bolt(_target_enemy, 19.0 * dmg_mult, accent, DamageTypes.Element.SHOCK)
			var chain_targets := _find_enemies_in_radius(_target_enemy.global_position, 8.5, _target_enemy)
			var max_chains := 2 if get_perk_bonus("chain_lightning_chance", 0.0) > 0.0 else 1
			for i in range(mini(max_chains, chain_targets.size())):
				_fire_arc_between(_target_enemy.global_position, chain_targets[i], 11.0 * dmg_mult, accent)
		"sonic_cone":
			_attack_cd = 2.0
			status_text = "SONIC PULSE"
			var cone_hits := _find_enemies_in_radius(global_position + dir * 4.5, 6.2)
			if cone_hits.is_empty():
				cone_hits.append(_target_enemy)
			for et in cone_hits:
				_damage_enemy(et, 16.0 * dmg_mult, DamageTypes.Element.KINETIC)
				_apply_knockback(et, 9.0)
				if et.get("_stun_timer") != null:
					et.set("_stun_timer", maxf(float(et.get("_stun_timer")), 1.35))
			_spawn_sonic_ring(accent)
		"mortar_lob":
			_attack_cd = 2.4
			status_text = "MORTAR VOLLEY"
			_spawn_mortar_blast(_target_enemy.global_position, 28.0 * dmg_mult, accent)
		"rail_pistol":
			_attack_cd = 1.35
			status_text = "RAIL SHOT"
			_fire_plasma_bolt(_target_enemy, 27.0 * dmg_mult, accent, DamageTypes.Element.RADIATION)
		_: # pulse_rifle
			_attack_cd = 1.15
			status_text = "ENGAGING"
			_fire_plasma_bolt(_target_enemy, 16.0 * dmg_mult, accent, DamageTypes.Element.KINETIC)


func _apply_knockback(enemy: Node3D, base_force: float) -> void:
	if enemy == null or not is_instance_valid(enemy) or not (enemy is CharacterBody3D):
		return
	var mult := 1.0 + get_perk_bonus("knockback_mult", 0.0)
	var push := (enemy.global_position - global_position)
	push.y = 0.0
	if push.length_squared() < 0.001:
		return
	var cb := enemy as CharacterBody3D
	cb.velocity += push.normalized() * base_force * mult


func _damage_enemy(enemy: Node3D, amount: float, element: DamageTypes.Element) -> void:
	if enemy == null or not is_instance_valid(enemy) or enemy == _player or enemy.is_in_group("player"):
		return
	_loco.trigger_recoil(0.75)
	if enemy.has_method("receive_hit"):
		enemy.call("receive_hit", amount, element, false, enemy.global_position + Vector3(0.0, 0.8, 0.0))
	else:
		var hc := enemy.get_node_or_null("HealthComponent")
		if hc != null and hc.has_method("apply_damage"):
			hc.call("apply_damage", amount, element, self)


func _fire_plasma_bolt(target_node: Node3D, dmg: float, bolt_color: Color, element: DamageTypes.Element) -> void:
	if not is_inside_tree() or not target_node.is_inside_tree() or get_tree().current_scene == null:
		return
	if target_node == _player or target_node.is_in_group("player"):
		return
	_loco.trigger_recoil(1.0)
	var origin := global_position + Vector3(0.0, 1.38, 0.0)
	var dest := target_node.global_position + Vector3(0.0, 0.9, 0.0)
	_spawn_beam_vfx(origin, dest, bolt_color, 0.045, 0.14)
	_damage_enemy(target_node, dmg, element)


func _fire_arc_between(from_pos: Vector3, target_node: Node3D, dmg: float, arc_color: Color) -> void:
	if target_node == null or not is_instance_valid(target_node):
		return
	_spawn_beam_vfx(from_pos + Vector3(0.0, 0.9, 0.0), target_node.global_position + Vector3(0.0, 0.9, 0.0), arc_color, 0.03, 0.16)
	_damage_enemy(target_node, dmg, DamageTypes.Element.SHOCK)


func _spawn_beam_vfx(origin: Vector3, dest: Vector3, col: Color, radius: float, duration: float) -> void:
	if get_tree() == null or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var diff := dest - origin
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = clampf(diff.length(), 0.3, 40.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.92)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.5
	cyl.material = mat
	beam.mesh = cyl
	host.add_child(beam)
	beam.global_position = (origin + dest) * 0.5
	if beam.is_inside_tree() and diff.length_squared() > 0.01:
		beam.look_at(dest, Vector3.UP)
		beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.tween_callback(beam.queue_free)


func _spawn_sonic_ring(col: Color) -> void:
	if get_tree() == null or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.6
	tm.outer_radius = 0.85
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.0
	tm.material = mat
	ring.mesh = tm
	host.add_child(ring)
	ring.global_position = global_position + Vector3(0.0, 1.0, 0.0)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(6.5, 1.0, 6.5), 0.28)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.28)
	tw.chain().tween_callback(ring.queue_free)


func _spawn_mortar_blast(target_pos: Vector3, dmg: float, col: Color) -> void:
	if get_tree() == null or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var blast := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.5
	sp.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 4.0
	sp.material = mat
	blast.mesh = sp
	host.add_child(blast)
	blast.global_position = target_pos + Vector3(0.0, 0.5, 0.0)
	var tw := blast.create_tween()
	tw.set_parallel(true)
	tw.tween_property(blast, "scale", Vector3(8.5, 8.5, 8.5), 0.30)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.30)
	tw.chain().tween_callback(blast.queue_free)
	for et in _find_enemies_in_radius(target_pos, 5.5):
		_damage_enemy(et, dmg, DamageTypes.Element.INCENDIARY)


func _ensure_heal_beam() -> void:
	if _heal_beam != null and is_instance_valid(_heal_beam):
		return
	_heal_beam = MeshInstance3D.new()
	_heal_beam.name = "HealBeam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.065
	cyl.height = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.18, 1.0, 0.48, 0.72)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 1.0, 0.48)
	mat.emission_energy_multiplier = 3.6
	cyl.material = mat
	_heal_beam.mesh = cyl
	_heal_beam.visible = false
	if get_tree().current_scene != null:
		get_tree().current_scene.add_child(_heal_beam)
	else:
		add_child(_heal_beam)


func _set_heal_beam_visible(show_beam: bool) -> void:
	if _heal_beam != null and is_instance_valid(_heal_beam):
		_heal_beam.visible = show_beam


func _update_heal_beam(target_pos: Vector3) -> void:
	_ensure_heal_beam()
	if _heal_beam == null or not is_instance_valid(_heal_beam) or not _heal_beam.is_inside_tree():
		return
	var start_pos := global_position + Vector3(0.0, 0.2, 0.0)
	var diff := target_pos - start_pos
	var len_val := maxf(diff.length(), 0.2)
	_heal_beam.global_position = (start_pos + target_pos) * 0.5
	_heal_beam.scale = Vector3(1.0, len_val, 1.0)
	if diff.length_squared() > 0.01:
		_heal_beam.look_at(target_pos, Vector3.UP)
		_heal_beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)


func _drop_shield_cell() -> void:
	if not is_inside_tree() or get_tree().current_scene == null or _player == null or not _player.is_inside_tree():
		return
	var host := get_tree().current_scene
	var cell := Area3D.new()
	cell.name = "ShieldRechargeCell"
	var col := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 1.6
	col.shape = sp
	cell.add_child(col)

	var mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.26
	sm.height = 0.52
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.18, 0.92, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.92, 1.0)
	mat.emission_energy_multiplier = 3.2
	sm.material = mat
	mesh.mesh = sm
	cell.add_child(mesh)

	host.add_child(cell)
	var drop_pos := _player.global_position + _player.global_transform.basis.x * randf_range(-2.2, 2.2) + Vector3(0.0, 0.35, 0.0)
	cell.global_position = drop_pos
	cell.body_entered.connect(func(body: Node) -> void:
		if body != null and body.is_in_group("player"):
			var hc := body.get_node_or_null("HealthComponent")
			if hc != null and hc.get("current_shield") != null and hc.get("max_shield") != null:
				var cur_s := float(hc.get("current_shield"))
				var max_s := float(hc.get("max_shield"))
				var new_s := minf(max_s, cur_s + 30.0)
				hc.set("current_shield", new_s)
				if hc.has_signal("shield_changed"):
					hc.emit_signal("shield_changed", new_s, max_s)
			if is_instance_valid(cell):
				cell.queue_free()
	)
	get_tree().create_timer(16.0).timeout.connect(func() -> void:
		if is_instance_valid(cell):
			cell.queue_free()
	)


func _deploy_cover_barrier() -> void:
	if not is_inside_tree() or get_tree().current_scene == null or _player == null or not _player.is_inside_tree():
		return
	var host := get_tree().current_scene
	var barrier := StaticBody3D.new()
	barrier.name = "BastionCoverBarrier"
	barrier.add_to_group("cover")
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.4, 1.65, 0.25)
	col.shape = box
	col.position = Vector3(0.0, 0.825, 0.0)
	barrier.add_child(col)

	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.4, 1.65, 0.22)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.18, 0.86, 1.0, 0.36)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.86, 1.0)
	mat.emission_energy_multiplier = 2.0
	bm.material = mat
	mesh.mesh = bm
	mesh.position = Vector3(0.0, 0.825, 0.0)
	barrier.add_child(mesh)

	host.add_child(barrier)
	var fwd := -_player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	barrier.global_position = _player.global_position + fwd * 3.2 - Vector3(0.0, 0.9, 0.0)
	barrier.rotation.y = atan2(-fwd.x, -fwd.z)
	_active_cover = barrier

	get_tree().create_timer(10.0).timeout.connect(func() -> void:
		if is_instance_valid(barrier):
			barrier.queue_free()
	)


func _push_hud() -> void:
	var snap := get_status_snapshot()
	status_updated.emit(snap)
	if not is_inside_tree():
		return
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("update_sidekick_hud"):
		hud.call("update_sidekick_hud", snap)


func _find_priority_enemy(max_range: float, priority: String) -> Node3D:
	if priority == "nearest":
		return _find_nearest_enemy(max_range)
	var candidates := _find_enemies_in_radius(global_position, max_range)
	if candidates.is_empty():
		return null
	var best: Node3D = candidates[0]
	var best_score := -INF
	for e in candidates:
		var d := global_position.distance_to(e.global_position)
		var score := -d
		var hc := e.get_node_or_null("HealthComponent")
		var cur_hp := float(hc.get("current_health")) if (hc != null and hc.get("current_health") != null) else 100.0
		var cur_shd := float(hc.get("current_shield")) if (hc != null and hc.get("current_shield") != null) else 0.0
		match priority:
			"strongest":
				score = cur_hp + cur_shd * 1.2
			"weakest":
				score = -cur_hp - d * 0.4
			"shielded":
				score = (1000.0 + cur_shd) if cur_shd > 1.0 else -d
		if score > best_score:
			best_score = score
			best = e
	return best


func _trigger_signature_ability(target: Node3D, accent: Color, dmg_mult: float) -> void:
	var ab_name := str(_persona.get("ability_name", "Executive Surge"))
	var ab_type := str(_persona.get("ability_type", "suppression_volley"))
	var ab_cd := float(_persona.get("ability_cooldown", 14.0))
	var callout := str(_persona.get("ability_callout", ""))
	_ability_cd = maxf(8.0, ab_cd)
	status_text = ab_name.to_upper()
	_show_callout(ab_name.to_upper() + "!")
	_loco.trigger_recoil(1.25)

	match ab_type:
		"rally_aura":
			_aura_bonus_timer = 8.0
			_restore_player_vitals(0.0, 20.0)
			_spawn_sonic_ring(Color(1.0, 0.84, 0.25))
		"emp_shockwave":
			_spawn_sonic_ring(Color(0.22, 0.90, 1.0))
			for et in _find_enemies_in_radius(global_position, 12.0):
				_damage_enemy(et, 22.0 * dmg_mult, DamageTypes.Element.SHOCK)
				if et.get("_stun_timer") != null:
					et.set("_stun_timer", maxf(float(et.get("_stun_timer")), 2.6))
		"bull_charge":
			_restore_player_vitals(0.0, 24.0)
			if target != null and is_instance_valid(target):
				var push := (target.global_position - global_position).normalized()
				global_position = global_position.lerp(target.global_position - push * 1.8, 0.55)
				_damage_enemy(target, 38.0 * dmg_mult, DamageTypes.Element.KINETIC)
				_apply_knockback(target, 16.0)
			_spawn_sonic_ring(accent)
		"artillery_barrage":
			var base_pos := target.global_position if (target != null and is_instance_valid(target)) else global_position + Vector3(0.0, 0.0, -8.0)
			for i in range(3):
				var off := Vector3(randf_range(-3.6, 3.6), 0.0, randf_range(-3.6, 3.6))
				get_tree().create_timer(float(i) * 0.24).timeout.connect(func() -> void:
					if is_inside_tree():
						_spawn_mortar_blast(base_pos + off, 28.0 * dmg_mult, accent)
				)
		"mortar_salvo":
			var m_pos := target.global_position if (target != null and is_instance_valid(target)) else global_position
			_spawn_mortar_blast(m_pos, 34.0 * dmg_mult, accent)
			_spawn_mortar_blast(m_pos + Vector3(2.8, 0.0, 1.6), 24.0 * dmg_mult, accent)
		"shield_turret":
			_spawn_shield_turret(accent, dmg_mult)
		"rail_beam":
			if target != null and is_instance_valid(target):
				_spawn_beam_vfx(global_position + Vector3(0.0, 1.4, 0.0), target.global_position + Vector3(0.0, 0.9, 0.0), accent, 0.14, 0.36)
				_damage_enemy(target, 54.0 * dmg_mult, DamageTypes.Element.RADIATION)
		"orbital_laser":
			if target != null and is_instance_valid(target):
				var tpos := target.global_position
				_spawn_beam_vfx(tpos + Vector3(0.0, 34.0, 0.0), tpos, Color(1.0, 0.62, 0.18), 0.48, 0.55)
				_spawn_mortar_blast(tpos, 52.0 * dmg_mult, Color(1.0, 0.58, 0.14))
		"suppression_volley":
			_burst_left = 4
			_burst_timer = 0.0
		"golden_barricade":
			_deploy_cover_barrier()
			_restore_player_vitals(0.0, 22.0)
			_spawn_sonic_ring(Color(1.0, 0.84, 0.28))
		"drone_strike":
			var targets := _find_enemies_in_radius(global_position, 32.0)
			if targets.is_empty() and target != null:
				targets.append(target)
			for i in range(mini(3, targets.size())):
				var et := targets[i]
				_spawn_beam_vfx(et.global_position + Vector3(randf_range(-2.0, 2.0), 16.0, randf_range(-2.0, 2.0)), et.global_position + Vector3(0.0, 0.8, 0.0), accent, 0.09, 0.28)
				_damage_enemy(et, 32.0 * dmg_mult, DamageTypes.Element.SHOCK)
		"healing_pulse":
			_restore_player_vitals(32.0, 35.0)
			_spawn_sonic_ring(Color(0.22, 1.0, 0.56))
		"shield_dome":
			_restore_player_vitals(0.0, 45.0)
			_spawn_sonic_ring(Color(0.22, 0.90, 1.0))
		"sonic_decree":
			_spawn_sonic_ring(accent)
			for et in _find_enemies_in_radius(global_position, 13.0):
				_damage_enemy(et, 24.0 * dmg_mult, DamageTypes.Element.KINETIC)
				_apply_knockback(et, 12.0)
				if et.get("_stun_timer") != null:
					et.set("_stun_timer", maxf(float(et.get("_stun_timer")), 2.0))
		"chain_arc":
			if target != null and is_instance_valid(target):
				_fire_plasma_bolt(target, 26.0 * dmg_mult, accent, DamageTypes.Element.SHOCK)
				var chained := _find_enemies_in_radius(target.global_position, 12.0, target)
				for i in range(mini(3, chained.size())):
					_fire_arc_between(target.global_position, chained[i], 18.0 * dmg_mult, accent)
		"smoke_flank":
			_spawn_sonic_ring(Color(0.68, 0.72, 0.82))
			if target != null and is_instance_valid(target):
				var side := (target.global_position - global_position).cross(Vector3.UP).normalized()
				global_position = global_position + side * 4.5
				_fire_plasma_bolt(target, 38.0 * dmg_mult, accent, DamageTypes.Element.RADIATION)

	if get_tree() != null:
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			var msg := "[%s] %s" % [get_display_name(), ab_name.to_upper()]
			if not callout.is_empty():
				msg += " — %s" % callout
			hud.call("show_toast", msg, 3.2)


func _spawn_shield_turret(accent: Color, dmg_mult: float) -> void:
	if get_tree() == null or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var turret := Node3D.new()
	turret.name = "PresidentShieldTurret"
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.36
	cyl.height = 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = accent
	mat.emission_enabled = true
	mat.emission = accent
	mat.emission_energy_multiplier = 2.0
	cyl.material = mat
	base.mesh = cyl
	base.position = Vector3(0.0, 0.45, 0.0)
	turret.add_child(base)
	host.add_child(turret)
	turret.global_position = global_position + Vector3(1.6, 0.0, -1.2)
	for i in range(5):
		get_tree().create_timer(1.4 * float(i + 1)).timeout.connect(func() -> void:
			if is_instance_valid(turret) and is_inside_tree():
				var e := _find_nearest_enemy(26.0)
				if e != null:
					_spawn_beam_vfx(turret.global_position + Vector3(0.0, 0.85, 0.0), e.global_position + Vector3(0.0, 0.9, 0.0), accent, 0.05, 0.16)
					_damage_enemy(e, 14.0 * dmg_mult, DamageTypes.Element.SHOCK)
		)
	get_tree().create_timer(9.5).timeout.connect(func() -> void:
		if is_instance_valid(turret):
			turret.queue_free()
	)


func _restore_player_vitals(hp_amt: float, shd_amt: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var hc := _player.get_node_or_null("HealthComponent")
	if hc == null:
		return
	if hp_amt > 0.0 and hc.has_method("heal"):
		hc.call("heal", hp_amt)
	if shd_amt > 0.0 and hc.get("current_shield") != null and hc.get("max_shield") != null:
		var new_s := minf(float(hc.get("max_shield")), float(hc.get("current_shield")) + shd_amt)
		hc.set("current_shield", new_s)
		if hc.has_signal("shield_changed"):
			hc.emit_signal("shield_changed", new_s, float(hc.get("max_shield")))


func _show_callout(text: String, duration: float = 2.6) -> void:
	if _callout_label == null or not is_instance_valid(_callout_label):
		return
	_callout_label.text = text
	_callout_label.visible = true
	_callout_timer = duration


func _tick_contextual_banter(delta: float) -> void:
	if _persona.is_empty() or get_tree() == null:
		return

	# Detect vehicle hijack / mount transition
	var mounted_now := false
	for v in get_tree().get_nodes_in_group("traffic_vehicles"):
		if v != null and is_instance_valid(v) and v.has_method("is_mounted") and bool(v.call("is_mounted")):
			mounted_now = true
			break
	if mounted_now and not _last_mounted_state:
		notify_vehicle_hijack()
	_last_mounted_state = mounted_now

	# Detect boss spawn
	for grp in ["boss", "harvester"]:
		for n in get_tree().get_nodes_in_group(grp):
			if n != null and is_instance_valid(n):
				var iid := n.get_instance_id()
				if not _seen_boss_ids.has(iid):
					_seen_boss_ids[iid] = true
					var bline := PresidentPersonaScript.get_banter_line(sidekick_id, "boss_spawn", "")
					if not bline.is_empty():
						_emit_banter("boss_spawn", "A massive boss enemy just spawned!", bline, 10.0)

	# Idle quirk banter when calm
	if not _in_combat:
		_idle_banter_timer -= delta
		if _idle_banter_timer <= 0.0:
			_idle_banter_timer = randf_range(42.0, 68.0)
			var iline := PresidentPersonaScript.get_banter_line(sidekick_id, "idle", "")
			if not iline.is_empty():
				_emit_banter("idle", "Standing by quietly in the city plaza.", iline, 16.0)


func _emit_banter(event_key: String, context_prompt: String, fallback_line: String, cooldown_sec: float = 12.0) -> void:
	if _banter_cd > 0.0 or fallback_line.is_empty() or get_tree() == null:
		return
	_banter_cd = cooldown_sec
	var speaker := get_display_name().to_upper()
	var client := get_tree().get_first_node_in_group("ollama_banter_client")
	if client != null and client.has_method("is_available") and bool(client.call("is_available")):
		var p_role := "%s %s" % [str(_spec.get("era", "")), str(_spec.get("role", "Sidekick"))]
		client.call("request_banter", get_display_name(), p_role, context_prompt, fallback_line, func(final_line: String) -> void:
			_deliver_banter_line(speaker, final_line, event_key)
		)
	else:
		_deliver_banter_line(speaker, fallback_line, event_key)


func _deliver_banter_line(speaker: String, line: String, event_key: String) -> void:
	if get_tree() == null or line.strip_edges().is_empty():
		return
	if event_key in ["boss_spawn", "state_arrival", "vehicle_hijack", "combat_start"]:
		var comms := get_tree().get_first_node_in_group("comms_banner")
		if comms != null and comms.has_method("queue_transmission"):
			comms.call("queue_transmission", speaker, line, "", "default", 3.8)
			return
	_show_callout("\"%s\"" % line, 3.0)


func _exit_tree() -> void:
	_clear_active_perk_buffs()
	if _heal_beam != null and is_instance_valid(_heal_beam) and _heal_beam.get_parent() != self:
		_heal_beam.queue_free()
