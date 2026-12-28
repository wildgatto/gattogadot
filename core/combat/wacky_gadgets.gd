class_name WackyGadgets
extends Node

## Wacky Gadgets, Runaway Loot-Piñata Truck & Big-Head/Shrink-Ray Mutator:
## - [Z]: Cycle active gadget (Disco-Hack Beacon <-> Bounce-Pad Grenade)
## - [T]: Throw active gadget
## - Periodic Runaway Corporate Loot-Piñata Truck (radar group "pinata_trucks")
## - Big-Head Mode settings toggle + cranial_inflation / micro_chassis weapon mutator

signal gadget_changed(gadget_id: String, label: String)
signal gadget_thrown(gadget_id: String, pos: Vector3)
signal pinata_spawned(truck: Node3D)

const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")

const GADGET_IDS: Array[String] = ["disco_beacon", "bounce_pad"]
const GADGET_LABELS: Dictionary = {
	"disco_beacon": "Disco-Hack Beacon",
	"bounce_pad": "Bounce-Pad Grenade",
}
const GADGET_COOLDOWNS: Dictionary = {
	"disco_beacon": 12.0,
	"bounce_pad": 8.0,
}

var active_gadget_idx: int = 0
var big_head_mode: bool = false
var big_head_scale_override: float = 0.0
var chaos_events_enabled: bool = true

var _cooldowns: Dictionary = {
	"disco_beacon": 0.0,
	"bounce_pad": 0.0,
}
var _pinata_timer: float = 135.0
var _active_pinata: Node3D = null
var _big_head_poll_timer: float = 0.0


func _ready() -> void:
	add_to_group("wacky_gadgets")
	_sync_from_settings()
	_pinata_timer = randf_range(120.0, 190.0)


func _sync_from_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		chaos_events_enabled = bool(cfg.get_value("chaos", "chaos_events_enabled", true))
		big_head_mode = bool(cfg.get_value("chaos", "big_head_mode", false))


func set_big_head_mode(enabled: bool) -> void:
	big_head_mode = enabled
	_apply_big_head_to_all_enemies()


func set_chaos_enabled(enabled: bool) -> void:
	chaos_events_enabled = enabled


func get_active_gadget_id() -> String:
	return GADGET_IDS[active_gadget_idx]


func get_active_gadget_label() -> String:
	return str(GADGET_LABELS.get(get_active_gadget_id(), "Gadget"))


func cycle_gadget() -> String:
	active_gadget_idx = (active_gadget_idx + 1) % GADGET_IDS.size()
	var gid := get_active_gadget_id()
	var label := get_active_gadget_label()
	gadget_changed.emit(gid, label)
	if is_inside_tree():
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "Gadget Selected: %s  [T] Throw" % label, 2.2)
	return gid


func throw_active_gadget() -> bool:
	var gid := get_active_gadget_id()
	if float(_cooldowns.get(gid, 0.0)) > 0.0:
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "%s recharging (%.1fs)" % [get_active_gadget_label(), float(_cooldowns[gid])], 1.6)
		return false

	var player := get_tree().get_first_node_in_group("player") as Node3D
	var host := get_tree().current_scene as Node3D
	if player == null or host == null or not player.is_inside_tree():
		return false

	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var drop_pos := player.global_position + fwd * 8.5

	# Raycast down to ground cleanly
	var world_3d := player.get_world_3d()
	if world_3d != null and world_3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(drop_pos + Vector3(0.0, 12.0, 0.0), drop_pos + Vector3(0.0, -24.0, 0.0))
		var hit := world_3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			drop_pos = hit["position"] as Vector3

	_cooldowns[gid] = float(GADGET_COOLDOWNS.get(gid, 10.0))
	if gid == "disco_beacon":
		_deploy_disco_beacon(host, drop_pos)
	else:
		_deploy_bounce_pad(host, drop_pos)
	gadget_thrown.emit(gid, drop_pos)
	return true


func _process(delta: float) -> void:
	var cd_mult := 1.0
	if get_tree() != null:
		var p := get_tree().get_first_node_in_group("player")
		if p != null and p.has_meta("cooldown_speed_mult"):
			cd_mult = maxf(0.1, float(p.get_meta("cooldown_speed_mult")))
	for k in _cooldowns.keys():
		_cooldowns[k] = maxf(0.0, float(_cooldowns[k]) - delta * cd_mult)

	_big_head_poll_timer += delta
	if _big_head_poll_timer >= 0.75:
		_big_head_poll_timer = 0.0
		_apply_big_head_to_all_enemies()

	if chaos_events_enabled and (_active_pinata == null or not is_instance_valid(_active_pinata)):
		var scene := get_tree().current_scene
		if scene == null or not scene.has_method("is_overlay_open") or not bool(scene.call("is_overlay_open")):
			_pinata_timer -= delta
			if _pinata_timer <= 0.0:
				_pinata_timer = randf_range(140.0, 210.0)
				spawn_pinata_truck_now()


# ---------------------------------------------------------------------------
# 1. Disco-Hack Beacon (6s, 12m radius, 2.0x crit vuln + robot dance)
# ---------------------------------------------------------------------------

func _deploy_disco_beacon(host: Node3D, ground_pos: Vector3) -> void:
	var beacon := DiscoBeaconNode.new()
	beacon.name = "DiscoHackBeacon"
	host.add_child(beacon)
	beacon.global_position = ground_pos
	var am_disco := get_node_or_null("/root/AudioManager")
	if am_disco != null and am_disco.has_method("play_vo_wacky_disco_beacon"):
		am_disco.call("play_vo_wacky_disco_beacon")
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", "DISCO-HACK BEACON DEPLOYED! (2x Crit Vuln)", 2.8)


# ---------------------------------------------------------------------------
# 2. Bounce-Pad Grenade (12s, velocity.y = 22.5 launch + enemy fall stagger)
# ---------------------------------------------------------------------------

func _deploy_bounce_pad(host: Node3D, ground_pos: Vector3) -> void:
	var pad := BouncePadGrenadeNode.new()
	pad.name = "BouncePadGrenade"
	host.add_child(pad)
	pad.global_position = ground_pos + Vector3(0.0, 0.08, 0.0)
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", "BOUNCE-PAD DEPLOYED! Step on it!", 2.4)


# ---------------------------------------------------------------------------
# 3. Runaway Corporate Loot-Piñata Truck
# ---------------------------------------------------------------------------

func spawn_pinata_truck_now() -> Node3D:
	if _active_pinata != null and is_instance_valid(_active_pinata):
		return _active_pinata
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var host := get_tree().current_scene as Node3D
	if player == null or host == null:
		return null

	var truck := PinataTruckNode.new()
	truck.name = "LootPinataTruck"
	host.add_child(truck)
	var right := player.global_transform.basis.x.normalized()
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var start_pos := player.global_position + fwd * 26.0 - right * 24.0
	truck.global_position = Vector3(start_pos.x, player.global_position.y + 0.5, start_pos.z)
	truck.drive_dir = right
	_active_pinata = truck

	var comms := get_tree().get_first_node_in_group("comms_banner")
	if comms != null and comms.has_method("queue_transmission"):
		comms.call("queue_transmission", "LOOT-PIÑATA ALERT", "A runaway megacorp delivery truck is crossing the sector! Shoot its rear doors!", "", "omnisynergy", 4.5)
	pinata_spawned.emit(truck)
	return truck


# ---------------------------------------------------------------------------
# 4. Big-Head / Shrink-Ray Fun Mutator
# ---------------------------------------------------------------------------

func set_big_head_scale_override(scale_val: float) -> void:
	big_head_scale_override = maxf(0.0, scale_val)
	_apply_big_head_to_all_enemies()


func _apply_big_head_to_all_enemies() -> void:
	if get_tree() == null:
		return
	var target_scale := big_head_scale_override if big_head_scale_override > 0.0 else (2.15 if big_head_mode else 1.0)
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var enemy := n as Node3D
		if enemy.is_in_group("pinata_trucks"):
			continue
		apply_head_scale_mutator(enemy, target_scale, false)


static func apply_head_scale_mutator(enemy: Node3D, scale_mult: float, temp_override: bool = false) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var target: Node3D = _find_head_or_visual_proxy(enemy)
	if target == null:
		return
	if not target.has_meta("_orig_scale"):
		target.set_meta("_orig_scale", target.scale)
	var orig: Vector3 = target.get_meta("_orig_scale") as Vector3
	if target.has_meta("_is_whole_body_proxy") and bool(target.get_meta("_is_whole_body_proxy")):
		# Single-mesh GLB fallback: gently stretch upper silhouette without breaking grounding/hitboxes
		var y_stretch := lerpf(1.0, scale_mult, 0.25)
		var xz_stretch := lerpf(1.0, scale_mult, 0.35)
		target.scale = Vector3(orig.x * xz_stretch, orig.y * y_stretch, orig.z * xz_stretch)
	else:
		target.scale = orig * scale_mult
	if temp_override and enemy.is_inside_tree():
		var target_ref: WeakRef = weakref(target)
		var t := enemy.get_tree().create_timer(5.0)
		t.timeout.connect(func() -> void:
			var node := target_ref.get_ref() as Node3D
			if node != null and is_instance_valid(node) and node.has_meta("_orig_scale"):
				node.scale = node.get_meta("_orig_scale") as Vector3
		)


static func _find_head_or_visual_proxy(root: Node3D) -> Node3D:
	var stack: Array[Node] = [root]
	var first_mesh: Node3D = null
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D and cur != root:
			var lname := cur.name.to_lower()
			if "head" in lname or "visor" in lname or "helmet" in lname or "dome" in lname:
				(cur as Node3D).set_meta("_is_whole_body_proxy", false)
				return cur as Node3D
			if first_mesh == null and cur is MeshInstance3D:
				first_mesh = cur as Node3D
		for ch in cur.get_children():
			stack.append(ch)
	if first_mesh != null:
		first_mesh.set_meta("_is_whole_body_proxy", true)
	return first_mesh


# ---------------------------------------------------------------------------
# Inner Gadget & Piñata Nodes (unique names, no class_name shadowing)
# ---------------------------------------------------------------------------

class DiscoBeaconNode extends Node3D:
	var _life: float = 6.0
	var _ball: MeshInstance3D = null
	var _lights_pivot: Node3D = null
	var _affected: Array[Node3D] = []

	func _ready() -> void:
		_lights_pivot = Node3D.new()
		_lights_pivot.position = Vector3(0.0, 2.8, 0.0)
		add_child(_lights_pivot)

		_ball = MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.48
		sp.height = 0.96
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.92, 0.95, 1.0)
		mat.metallic = 1.0
		mat.roughness = 0.08
		mat.emission_enabled = true
		mat.emission = Color(0.85, 0.65, 1.0)
		mat.emission_energy_multiplier = 2.0 if CombatJuice.is_high_quality() else 1.0
		sp.material = mat
		_ball.mesh = sp
		_ball.position = Vector3(0.0, 2.8, 0.0)
		add_child(_ball)

		var beam_colors := [Color(1.0, 0.18, 0.72), Color(0.18, 0.96, 1.0), Color(0.98, 0.88, 0.18), Color(0.32, 1.0, 0.45)]
		var beam_count := 4 if CombatJuice.is_high_quality() else 2
		for i in range(beam_count):
			var cone := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.08
			cm.bottom_radius = 1.8
			cm.height = 3.8
			var cmat := StandardMaterial3D.new()
			cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var c: Color = beam_colors[i % beam_colors.size()]
			cmat.albedo_color = Color(c.r, c.g, c.b, 0.24)
			cm.material = cmat
			cone.mesh = cm
			var ang := float(i) * (TAU / float(beam_count))
			cone.position = Vector3(cos(ang) * 1.8, -1.6, sin(ang) * 1.8)
			cone.rotation_degrees = Vector3(sin(ang) * 32.0, 0.0, -cos(ang) * 32.0)
			_lights_pivot.add_child(cone)

	func _process(delta: float) -> void:
		_life -= delta
		if _ball != null:
			_ball.rotate_y(delta * 4.5)
		if _lights_pivot != null:
			_lights_pivot.rotate_y(delta * 2.8)

		for n in get_tree().get_nodes_in_group("enemies"):
			if not (n is Node3D) or not is_instance_valid(n):
				continue
			var enemy := n as Node3D
			if enemy.global_position.distance_to(global_position) <= 12.0:
				enemy.set_meta("disco_vuln", true)
				if enemy.get("_stun_timer") != null:
					enemy.set("_stun_timer", maxf(float(enemy.get("_stun_timer")), 0.45))
				# Robot-dance bob/spin
				enemy.rotation.y += delta * 5.2
				if not _affected.has(enemy):
					_affected.append(enemy)

		if _life <= 0.0:
			for e in _affected:
				if e != null and is_instance_valid(e):
					e.set_meta("disco_vuln", false)
			queue_free()


class BouncePadGrenadeNode extends Area3D:
	var _life: float = 12.0
	var _pad_mesh: MeshInstance3D = null
	var _bounce_cd: Dictionary = {}

	func _ready() -> void:
		collision_mask = 0xFFFFFFFF
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 2.0
		cyl.height = 0.8
		col.shape = cyl
		col.position = Vector3(0.0, 0.35, 0.0)
		add_child(col)

		_pad_mesh = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.9
		cm.bottom_radius = 2.1
		cm.height = 0.22
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.24, 1.0, 0.42)
		mat.emission_enabled = true
		mat.emission = Color(0.24, 1.0, 0.42)
		mat.emission_energy_multiplier = 3.0 if CombatJuice.is_high_quality() else 1.6
		cm.material = mat
		_pad_mesh.mesh = cm
		add_child(_pad_mesh)

		body_entered.connect(_on_body_entered)

	func _on_body_entered(body: Node) -> void:
		if body == null or not is_instance_valid(body):
			return
		var bid := body.get_instance_id()
		if _bounce_cd.has(bid):
			return
		if body is CharacterBody3D:
			var cb := body as CharacterBody3D
			cb.velocity.y = maxf(cb.velocity.y, 22.5)
			_bounce_cd[bid] = 0.45
			if body.is_in_group("enemies") and body.get("_stun_timer") != null:
				body.set("_stun_timer", maxf(float(body.get("_stun_timer")), 1.8))
			_play_boing_sfx()
		elif body is RigidBody3D:
			var rb := body as RigidBody3D
			rb.linear_velocity.y = maxf(rb.linear_velocity.y, 22.5)
			_bounce_cd[bid] = 0.45
			_play_boing_sfx()

	func _play_boing_sfx() -> void:
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_jump_pad"):
			am.call("play_jump_pad")
		if _pad_mesh != null:
			var tw := create_tween()
			tw.tween_property(_pad_mesh, "scale", Vector3(1.22, 1.8, 1.22), 0.08)
			tw.tween_property(_pad_mesh, "scale", Vector3.ONE, 0.16)

	func _process(delta: float) -> void:
		_life -= delta
		for k in _bounce_cd.keys():
			var rem := float(_bounce_cd[k]) - delta
			if rem <= 0.0:
				_bounce_cd.erase(k)
			else:
				_bounce_cd[k] = rem
		if _life <= 0.0:
			queue_free()


class PinataTruckNode extends CharacterBody3D:
	var drive_dir: Vector3 = Vector3.RIGHT
	var drive_speed: float = 5.5
	var health: CoreHealthComponent = null
	var display_name: String = "Corporate Loot-Piñata Truck"
	var faction: String = "HOSTILE"
	var _dead: bool = false
	var _life: float = 26.0
	var _horn_timer: float = 3.0
	var _drop_accum: float = 0.0
	var _doors_popped: bool = false
	var _door_left: MeshInstance3D = null
	var _door_right: MeshInstance3D = null

	func _ready() -> void:
		add_to_group("pinata_trucks")
		add_to_group("enemies")
		health = CoreHealthComponent.new()
		health.name = "HealthComponent"
		health.max_bio = 220.0
		health.max_shield = 60.0
		health.max_armor = 60.0
		add_child(health)
		health.died.connect(_on_died)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.4, 2.4, 5.4)
		col.shape = box
		col.position = Vector3(0.0, 1.4, 0.0)
		add_child(col)

		# Festive gilded armored delivery box truck
		var gold_mat := StandardMaterial3D.new()
		gold_mat.albedo_color = Color(1.0, 0.78, 0.16)
		gold_mat.metallic = 0.85
		gold_mat.roughness = 0.25

		var trim_mat := StandardMaterial3D.new()
		trim_mat.albedo_color = Color(1.0, 0.22, 0.62)
		trim_mat.emission_enabled = true
		trim_mat.emission = Color(1.0, 0.22, 0.62)
		trim_mat.emission_energy_multiplier = 2.0

		var cargo := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(2.3, 2.0, 4.0)
		cm.material = gold_mat
		cargo.mesh = cm
		cargo.position = Vector3(0.0, 1.55, 0.5)
		add_child(cargo)

		var cab := MeshInstance3D.new()
		var cabm := BoxMesh.new()
		cabm.size = Vector3(2.1, 1.45, 1.4)
		cabm.material = trim_mat
		cab.mesh = cabm
		cab.position = Vector3(0.0, 1.25, -2.0)
		add_child(cab)

		# Shootable rear cargo doors
		_door_left = MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(1.1, 1.8, 0.12)
		dm.material = trim_mat
		_door_left.mesh = dm
		_door_left.position = Vector3(-0.56, 1.55, 2.54)
		add_child(_door_left)

		_door_right = MeshInstance3D.new()
		_door_right.mesh = dm
		_door_right.position = Vector3(0.56, 1.55, 2.54)
		add_child(_door_right)

		var lbl := Label3D.new()
		lbl.text = "LOOT-PIÑATA TRUCK"
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = Color(1.0, 0.86, 0.18)
		lbl.position = Vector3(0.0, 3.25, 0.0)
		add_child(lbl)

	func get_display_name() -> String:
		return display_name

	func receive_hit(amount: float, element: int = 0, _is_crit: bool = false, _hit_pos: Vector3 = Vector3.ZERO) -> void:
		if _dead or health == null:
			return
		health.apply_damage(amount, clampi(element, 0, 5) as DamageTypes.Element, self)
		if not _doors_popped:
			_doors_popped = true
			if _door_left != null:
				_door_left.rotation_degrees.y = -110.0
			if _door_right != null:
				_door_right.rotation_degrees.y = 110.0
		_drop_accum += amount
		if _drop_accum >= 42.0:
			_drop_accum = 0.0
			_drop_trailing_loot(false)

	func _drop_trailing_loot(high_tier: bool) -> void:
		var host := get_tree().current_scene
		if host == null:
			return
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("add_scrap_parts"):
			sm.call("add_scrap_parts", 60 if high_tier else 15)
		if LootPickupScene != null:
			var count := 2 if high_tier else 1
			for _i in range(count):
				var pickup := LootPickupScene.instantiate() as CoreLootPickup
				if pickup != null:
					var w := ProceduralWeaponGenerator.generate()
					if high_tier:
						w.rarity = ProceduralWeaponData.Rarity.LEGENDARY if randf() < 0.45 else ProceduralWeaponData.Rarity.EPIC
					elif w.rarity < ProceduralWeaponData.Rarity.UNCOMMON:
						w.rarity = ProceduralWeaponData.Rarity.UNCOMMON
					pickup.weapon = w
					host.add_child(pickup)
					pickup.global_position = global_position + Vector3(randf_range(-1.6, 1.6), 1.0, randf_range(-1.6, 1.6))

	func _physics_process(delta: float) -> void:
		if _dead:
			return
		_life -= delta
		if _life <= 0.0:
			queue_free()
			return
		var dir := drive_dir.normalized() if drive_dir.length_squared() > 0.001 else Vector3.RIGHT
		velocity.x = dir.x * drive_speed
		velocity.z = dir.z * drive_speed
		velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
		rotation.y = atan2(-dir.x, -dir.z)
		move_and_slide()

		_horn_timer -= delta
		if _horn_timer <= 0.0:
			_horn_timer = 3.8
			var am := get_node_or_null("/root/AudioManager")
			if am != null and am.has_method("play_loot_drop"):
				am.call("play_loot_drop", 2)

	func _on_died(_owner_node: Node, _killer: Node) -> void:
		if _dead:
			return
		_dead = true
		_drop_trailing_loot(true)
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "PIÑATA TRUCK CRACKED! +60 Scrap & High-Tier Cache!", 4.0)
		var codex := get_tree().get_first_node_in_group("codex_achievements")
		if codex != null and codex.has_method("record_pinata_raided"):
			codex.call("record_pinata_raided")
		queue_free()
