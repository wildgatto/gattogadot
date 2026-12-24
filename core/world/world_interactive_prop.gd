extends RefCounted
class_name WorldInteractiveProps

## Interactive open-world props scattered across every state:
## - ExplosiveBarrel (shootable + [E] ignite + physics blast + chain detonation)
## - RepulsorJumpPad (step-on 18m vertical launch + [E])
## - DataTerminalProp ([E] Decrypt Intel -> XP, Credits, state megacorp log)
## - SalvagePileProp ([E] Salvage -> Credits, crafting resources, shield restore)
## - RechargeStationProp ([E] Recharge Shields & HP)
## - SectorRadarTerminal ([E] Scan Sector atop watchtowers)

const CORP_LOGS: Array[String] = [
	"OMNISYNERGY MEMO: Local compliance drones ordered to ignore wildlife complaints.",
	"VEKTORCORE AUDIT: Cryo-coolant tariffs raised 400% due to 'atmospheric synergy'.",
	"NULLFORGE DISPATCH: Extraction rig quota doubled; safety railings reclassified as luxury.",
	"BOARDROOM BRIEF: Autonomous harvesters now vote in regional zoning boards.",
	"INTERNAL LOG: Unlicensed cat-unit spotted bypassing perimeter security via ladders.",
	"REQUISITION #884: Replacement jump-pads shipped without landing cushions.",
	"SYNERGY ALERT: Quarterly stock projections require 18% more concrete monoliths.",
	"FIELD REPORT: Rogue salvage teams keep detonating plasma drums near guard towers.",
]


static func _get_save_manager(context_node: Node) -> Node:
	if context_node == null or not context_node.is_inside_tree():
		return null
	return context_node.get_node_or_null("/root/SaveManager")


static func _get_audio_manager(context_node: Node) -> Node:
	if context_node == null or not context_node.is_inside_tree():
		return null
	return context_node.get_node_or_null("/root/AudioManager")


static func _award_xp_and_credits(context_node: Node, xp_amount: int, credit_amount: int) -> void:
	if xp_amount > 0 and context_node != null and context_node.get_tree() != null:
		var root := context_node.get_tree().current_scene
		if root != null:
			var st := root.find_child("SkillTree", true, false)
			if st != null and st.has_method("add_xp"):
				st.call("add_xp", xp_amount)
	var sm := _get_save_manager(context_node)
	if credit_amount > 0 and sm != null:
		sm.set("mission_credits", int(sm.get("mission_credits")) + credit_amount)
		var mm := sm.get("_mission_manager") as Node
		if mm != null and mm.get("credits") != null:
			mm.set("credits", int(mm.get("credits")) + credit_amount)


static func create_barrel(pos: Vector3) -> ExplosiveBarrel:
	var b := ExplosiveBarrel.new()
	b.position = pos
	return b


static func create_jump_pad(pos: Vector3, launch_vel: float = 19.2) -> RepulsorJumpPad:
	var jp := RepulsorJumpPad.new()
	jp.launch_velocity = launch_vel
	jp.position = pos
	return jp


static func create_data_terminal(pos: Vector3, state_name: String, seed_idx: int) -> DataTerminalProp:
	var dt := DataTerminalProp.new()
	dt.state_name = state_name
	dt.intel_text = CORP_LOGS[posmod(seed_idx, CORP_LOGS.size())]
	dt.position = pos
	return dt


static func create_salvage_pile(pos: Vector3, seed_idx: int) -> SalvagePileProp:
	var sp := SalvagePileProp.new()
	var resources: Array[String] = ["alloy", "flux", "plasma_cell", "cryo_core"]
	sp.resource_id = resources[posmod(seed_idx, resources.size())]
	sp.position = pos
	return sp


static func create_recharge_station(pos: Vector3) -> RechargeStationProp:
	var rs := RechargeStationProp.new()
	rs.position = pos
	return rs


static func create_radar_terminal(pos: Vector3, state_name: String) -> SectorRadarTerminal:
	var rt := SectorRadarTerminal.new()
	rt.state_name = state_name
	rt.position = pos
	return rt


class ExplosiveBarrel extends StaticBody3D:
	var hp: float = 35.0
	var blast_radius: float = 9.5
	var blast_damage: float = 145.0
	var detonated: bool = false
	var _body_mat: StandardMaterial3D = null
	var _glow_mat: StandardMaterial3D = null
	var _label: Label3D = null
	var _col: CollisionShape3D = null

	func _ready() -> void:
		name = "ExplosivePlasmaBarrel"
		add_to_group("interactables")
		add_to_group("explosive_barrels")
		_build_mesh_and_collision()

	func _build_mesh_and_collision() -> void:
		_col = CollisionShape3D.new()
		var cyl_shape := CylinderShape3D.new()
		cyl_shape.radius = 0.44
		cyl_shape.height = 1.25
		_col.shape = cyl_shape
		_col.position = Vector3(0.0, 0.625, 0.0)
		add_child(_col)

		_body_mat = StandardMaterial3D.new()
		_body_mat.albedo_color = Color(0.76, 0.14, 0.12)
		_body_mat.roughness = 0.48
		_body_mat.metallic = 0.35

		var body_mi := MeshInstance3D.new()
		var body_cyl := CylinderMesh.new()
		body_cyl.top_radius = 0.40
		body_cyl.bottom_radius = 0.42
		body_cyl.height = 1.22
		body_cyl.radial_segments = 14
		body_cyl.material = _body_mat
		body_mi.mesh = body_cyl
		body_mi.position = Vector3(0.0, 0.61, 0.0)
		body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(body_mi)

		var dark_mat := StandardMaterial3D.new()
		dark_mat.albedo_color = Color(0.14, 0.15, 0.18)
		dark_mat.metallic = 0.8
		dark_mat.roughness = 0.35
		for ry in [0.12, 1.12]:
			var band := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 0.43
			bm.bottom_radius = 0.43
			bm.height = 0.10
			bm.radial_segments = 14
			bm.material = dark_mat
			band.mesh = bm
			band.position = Vector3(0.0, ry, 0.0)
			add_child(band)

		_glow_mat = StandardMaterial3D.new()
		_glow_mat.albedo_color = Color(1.0, 0.48, 0.10)
		_glow_mat.emission_enabled = true
		_glow_mat.emission = Color(1.0, 0.42, 0.08)
		_glow_mat.emission_energy_multiplier = 2.8

		var hazard_ring := MeshInstance3D.new()
		var hcyl := CylinderMesh.new()
		hcyl.top_radius = 0.425
		hcyl.bottom_radius = 0.425
		hcyl.height = 0.22
		hcyl.radial_segments = 14
		hcyl.material = _glow_mat
		hazard_ring.mesh = hcyl
		hazard_ring.position = Vector3(0.0, 0.62, 0.0)
		add_child(hazard_ring)

		_label = Label3D.new()
		_label.text = "[SHOOT / E] PLASMA DRUM"
		_label.position = Vector3(0.0, 1.55, 0.0)
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 20
		_label.pixel_size = 0.007
		_label.modulate = Color(1.0, 0.52, 0.22, 0.9)
		_label.outline_size = 5
		add_child(_label)

	func get_interaction_prompt() -> String:
		return "" if detonated else "[E] IGNITE PLASMA BARREL"

	func interact(_actor: Node = null) -> String:
		if detonated:
			return ""
		if _glow_mat != null:
			_glow_mat.emission_energy_multiplier = 5.5
		if get_tree() != null:
			get_tree().create_timer(0.32).timeout.connect(detonate)
		else:
			detonate()
		return "Plasma barrel ignited! Clear the blast zone!"

	func take_damage(amount: float, element: int = 0, is_crit: bool = false) -> bool:
		return receive_hit(amount, element, is_crit, global_position + Vector3(0.0, 0.6, 0.0))

	func receive_hit(amount: float, _element: int, _is_crit: bool, _hit_pos: Vector3) -> bool:
		if detonated:
			return false
		hp -= amount
		if _glow_mat != null:
			_glow_mat.emission_energy_multiplier = 5.0
		if hp <= 0.0:
			detonate()
		return true

	func detonate() -> void:
		if detonated:
			return
		detonated = true
		remove_from_group("interactables")
		remove_from_group("explosive_barrels")
		if _col != null:
			_col.set_deferred("disabled", true)
		visible = false

		var pos := global_position
		var tree := get_tree()
		var parent := get_parent() as Node3D
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_explosion"):
			am.call("play_explosion")
		if parent != null and parent.is_inside_tree():
			CombatJuice.spawn_destruction_debris(parent, pos + Vector3(0.0, 0.7, 0.0), Color(1.0, 0.45, 0.12))
			CombatJuice.spawn_muzzle_flash(parent, pos + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.42, 0.10), 0.28)
			_spawn_shockwave(parent, pos + Vector3(0.0, 0.6, 0.0))

		if tree != null:
			for e in tree.get_nodes_in_group("enemies"):
				if not (e is Node3D) or not is_instance_valid(e):
					continue
				var e3 := e as Node3D
				var dist := pos.distance_to(e3.global_position)
				if dist <= blast_radius:
					var falloff := clampf(1.0 - (dist / blast_radius) * 0.65, 0.35, 1.0)
					if e.has_method("receive_hit"):
						e.call("receive_hit", blast_damage * falloff, DamageTypes.Element.INCENDIARY, true, e3.global_position + Vector3(0.0, 0.8, 0.0))
					if e is CharacterBody3D:
						var push_dir := (e3.global_position - pos)
						push_dir.y = 0.0
						if push_dir.length_squared() < 0.01:
							push_dir = Vector3.FORWARD
						(e as CharacterBody3D).velocity += push_dir.normalized() * (14.0 * falloff) + Vector3(0.0, 7.5 * falloff, 0.0)

			var player := tree.get_first_node_in_group("player")
			if player is CharacterBody3D and is_instance_valid(player):
				var p3 := player as CharacterBody3D
				var pdist := pos.distance_to(p3.global_position)
				if pdist <= blast_radius * 0.65:
					var pfall := clampf(1.0 - (pdist / (blast_radius * 0.65)), 0.15, 1.0)
					var pdir := (p3.global_position - pos)
					pdir.y = 0.0
					if pdir.length_squared() < 0.01:
						pdir = Vector3.BACK
					p3.velocity += pdir.normalized() * (11.0 * pfall) + Vector3(0.0, 6.0 * pfall, 0.0)
					if p3.has_method("receive_damage"):
						p3.call("receive_damage", 10.0 * pfall, WeaponData.Element.INCENDIARY)

			for other in tree.get_nodes_in_group("explosive_barrels"):
				if other == self or not is_instance_valid(other) or not (other is ExplosiveBarrel):
					continue
				var ob := other as ExplosiveBarrel
				if not ob.detonated and pos.distance_to(ob.global_position) <= 8.5:
					tree.create_timer(0.12).timeout.connect(func() -> void:
						if is_instance_valid(ob):
							ob.detonate()
					)

		queue_free()

	func _spawn_shockwave(parent: Node3D, center: Vector3) -> void:
		var ball := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 1.0
		sph.height = 2.0
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.45, 0.12, 0.72)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.38, 0.08)
		mat.emission_energy_multiplier = 4.0
		sph.material = mat
		ball.mesh = sph
		parent.add_child(ball)
		ball.global_position = center
		var tw := ball.create_tween()
		tw.set_parallel(true)
		tw.tween_property(ball, "scale", Vector3.ONE * (blast_radius * 0.65), 0.24)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.24)
		tw.chain().tween_callback(ball.queue_free)


class RepulsorJumpPad extends StaticBody3D:
	var launch_velocity: float = 19.2
	var _cooldown: float = 0.0
	var _trigger: Area3D = null

	func _ready() -> void:
		name = "RepulsorJumpPad"
		add_to_group("interactables")
		add_to_group("jump_pads")
		_build_pad()

	func _build_pad() -> void:
		var base_col := CollisionShape3D.new()
		var bshape := CylinderShape3D.new()
		bshape.radius = 1.6
		bshape.height = 0.28
		base_col.shape = bshape
		base_col.position = Vector3(0.0, 0.14, 0.0)
		add_child(base_col)

		var frame_mat := StandardMaterial3D.new()
		frame_mat.albedo_color = Color(0.14, 0.18, 0.22)
		frame_mat.metallic = 0.75
		frame_mat.roughness = 0.38
		var base_mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.radial_segments = 8
		cyl.top_radius = 1.55
		cyl.bottom_radius = 1.75
		cyl.height = 0.26
		cyl.material = frame_mat
		base_mi.mesh = cyl
		base_mi.position = Vector3(0.0, 0.13, 0.0)
		add_child(base_mi)

		var cyan_mat := StandardMaterial3D.new()
		cyan_mat.albedo_color = Color(0.16, 0.94, 1.0)
		cyan_mat.emission_enabled = true
		cyan_mat.emission = Color(0.16, 0.94, 1.0)
		cyan_mat.emission_energy_multiplier = 3.2
		var disc := MeshInstance3D.new()
		var dcyl := CylinderMesh.new()
		dcyl.radial_segments = 16
		dcyl.top_radius = 1.15
		dcyl.bottom_radius = 1.20
		dcyl.height = 0.08
		dcyl.material = cyan_mat
		disc.mesh = dcyl
		disc.position = Vector3(0.0, 0.28, 0.0)
		add_child(disc)

		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.85
		torus.outer_radius = 1.0
		torus.material = cyan_mat
		ring.mesh = torus
		ring.position = Vector3(0.0, 0.55, 0.0)
		add_child(ring)

		if CombatJuice.is_high_quality():
			var light := OmniLight3D.new()
			light.light_color = Color(0.16, 0.94, 1.0)
			light.light_energy = 2.0
			light.omni_range = 6.5
			light.shadow_enabled = false
			light.position = Vector3(0.0, 0.8, 0.0)
			add_child(light)

		var lbl := Label3D.new()
		lbl.text = "REPULSOR PAD"
		lbl.position = Vector3(0.0, 1.35, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 20
		lbl.pixel_size = 0.007
		lbl.modulate = Color(0.22, 0.94, 1.0)
		lbl.outline_size = 5
		add_child(lbl)

		_trigger = Area3D.new()
		_trigger.name = "LaunchTrigger"
		_trigger.collision_layer = 0
		_trigger.collision_mask = 1
		var tcol := CollisionShape3D.new()
		var tshape := CylinderShape3D.new()
		tshape.radius = 1.45
		tshape.height = 1.6
		tcol.shape = tshape
		tcol.position = Vector3(0.0, 0.85, 0.0)
		_trigger.add_child(tcol)
		add_child(_trigger)
		_trigger.body_entered.connect(_on_body_entered)

	func _physics_process(delta: float) -> void:
		if _cooldown > 0.0:
			_cooldown = maxf(0.0, _cooldown - delta)

	func _on_body_entered(body: Node) -> void:
		if body is CharacterBody3D and body.is_in_group("player"):
			_launch_actor(body as CharacterBody3D)

	func _launch_actor(actor: CharacterBody3D) -> void:
		if _cooldown > 0.0 or actor == null:
			return
		_cooldown = 0.45
		actor.velocity.y = launch_velocity
		if actor.get("_jumps_left") != null and actor.get("max_jumps") != null:
			actor.set("_jumps_left", actor.get("max_jumps"))
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_jump_pad"):
			am.call("play_jump_pad")
		var parent := get_parent() as Node3D
		if parent != null and parent.is_inside_tree():
			CombatJuice.spawn_shield_shatter_ring(parent, global_position + Vector3(0.0, 0.5, 0.0), Color(0.16, 0.94, 1.0))

	func get_interaction_prompt() -> String:
		return "[E] REPULSOR JUMP PAD"

	func interact(actor: Node = null) -> String:
		if actor is CharacterBody3D:
			_launch_actor(actor as CharacterBody3D)
			return "Repulsor pad fired! Gain high-ground vantage."
		return ""


class DataTerminalProp extends StaticBody3D:
	var state_name: String = ""
	var intel_text: String = ""
	var decrypted: bool = false
	var _screen_mat: StandardMaterial3D = null
	var _label: Label3D = null

	func _ready() -> void:
		name = "DataTerminalProp"
		add_to_group("interactables")
		add_to_group("data_terminals")
		_build_terminal()

	func _build_terminal() -> void:
		var col := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		bshape.size = Vector3(0.95, 1.45, 0.65)
		col.shape = bshape
		col.position = Vector3(0.0, 0.725, 0.0)
		add_child(col)

		var hull_mat := StandardMaterial3D.new()
		hull_mat.albedo_color = Color(0.14, 0.17, 0.22)
		hull_mat.metallic = 0.72
		hull_mat.roughness = 0.36
		var base := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.88, 1.32, 0.54)
		bm.material = hull_mat
		base.mesh = bm
		base.position = Vector3(0.0, 0.66, 0.0)
		base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(base)

		_screen_mat = StandardMaterial3D.new()
		_screen_mat.albedo_color = Color(0.18, 0.90, 1.0)
		_screen_mat.emission_enabled = true
		_screen_mat.emission = Color(0.18, 0.90, 1.0)
		_screen_mat.emission_energy_multiplier = 2.8
		var scr := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.68, 0.44, 0.08)
		sm.material = _screen_mat
		scr.mesh = sm
		scr.position = Vector3(0.0, 1.24, 0.22)
		scr.rotation_degrees.x = -25.0
		add_child(scr)

		_label = Label3D.new()
		_label.text = "[E] DATA TERMINAL"
		_label.position = Vector3(0.0, 1.85, 0.0)
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 22
		_label.pixel_size = 0.007
		_label.modulate = Color(0.22, 0.92, 1.0)
		_label.outline_size = 5
		add_child(_label)

	func get_interaction_prompt() -> String:
		return "" if decrypted else "[E] DECRYPT INTEL"

	func interact(_actor: Node = null) -> String:
		if decrypted:
			return ""
		decrypted = true
		remove_from_group("interactables")
		if _screen_mat != null:
			_screen_mat.albedo_color = Color(0.24, 0.95, 0.48)
			_screen_mat.emission = Color(0.24, 0.95, 0.48)
			_screen_mat.emission_energy_multiplier = 1.6
		if _label != null:
			_label.text = "INTEL DECRYPTED"
			_label.modulate = Color(0.35, 1.0, 0.55, 0.75)
		var root_node := get_tree().current_scene if get_tree() != null else null
		if root_node != null:
			var st := root_node.find_child("SkillTree", true, false)
			if st != null and st.has_method("add_xp"):
				st.call("add_xp", 60)
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null:
			sm.set("mission_credits", int(sm.get("mission_credits")) + 45)
			var mm := sm.get("_mission_manager") as Node
			if mm != null and mm.get("credits") != null:
				mm.set("credits", int(mm.get("credits")) + 45)
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_codex_chime"):
			am.call("play_codex_chime")
		var tag := state_name.to_upper() if not state_name.is_empty() else "SECTOR"
		return "[INTEL // %s] %s (+60 XP, +45 CR)" % [tag, intel_text]


class SalvagePileProp extends StaticBody3D:
	var resource_id: String = "alloy"
	var salvaged: bool = false
	var _glow_mat: StandardMaterial3D = null
	var _label: Label3D = null

	func _ready() -> void:
		name = "SalvageScrapPile"
		add_to_group("interactables")
		add_to_group("salvage_piles")
		_build_salvage()

	func _build_salvage() -> void:
		var col := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		bshape.size = Vector3(1.5, 0.8, 1.3)
		col.shape = bshape
		col.position = Vector3(0.0, 0.4, 0.0)
		add_child(col)

		var scrap_mat := StandardMaterial3D.new()
		scrap_mat.albedo_color = Color(0.30, 0.32, 0.34)
		scrap_mat.metallic = 0.72
		scrap_mat.roughness = 0.58

		var plate := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(1.35, 0.24, 1.05)
		pm.material = scrap_mat
		plate.mesh = pm
		plate.position = Vector3(0.0, 0.14, 0.0)
		plate.rotation_degrees = Vector3(4.0, 18.0, -3.0)
		add_child(plate)

		var crate := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.65, 0.46, 0.55)
		cm.material = scrap_mat
		crate.mesh = cm
		crate.position = Vector3(-0.22, 0.42, 0.08)
		crate.rotation_degrees = Vector3(0.0, -24.0, 8.0)
		add_child(crate)

		_glow_mat = StandardMaterial3D.new()
		_glow_mat.albedo_color = Color(0.32, 0.96, 0.52)
		_glow_mat.emission_enabled = true
		_glow_mat.emission = Color(0.28, 0.94, 0.48)
		_glow_mat.emission_energy_multiplier = 2.6
		var cell := MeshInstance3D.new()
		var cell_m := CylinderMesh.new()
		cell_m.top_radius = 0.16
		cell_m.bottom_radius = 0.16
		cell_m.height = 0.48
		cell_m.material = _glow_mat
		cell.mesh = cell_m
		cell.position = Vector3(0.30, 0.42, -0.10)
		cell.rotation_degrees = Vector3(12.0, 0.0, -18.0)
		add_child(cell)

		_label = Label3D.new()
		_label.text = "[E] SALVAGE"
		_label.position = Vector3(0.0, 1.25, 0.0)
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 20
		_label.pixel_size = 0.007
		_label.modulate = Color(0.45, 1.0, 0.62)
		_label.outline_size = 5
		add_child(_label)

	func get_interaction_prompt() -> String:
		return "" if salvaged else "[E] SALVAGE SCRAP & SHIELD CELL"

	func interact(actor: Node = null) -> String:
		if salvaged:
			return ""
		salvaged = true
		remove_from_group("interactables")
		if _glow_mat != null:
			_glow_mat.emission_energy_multiplier = 0.25
		if _label != null:
			_label.visible = false
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null:
			if sm.has_method("add_resource"):
				sm.call("add_resource", resource_id, 3)
			sm.set("mission_credits", int(sm.get("mission_credits")) + 35)
			var mm := sm.get("_mission_manager") as Node
			if mm != null and mm.get("credits") != null:
				mm.set("credits", int(mm.get("credits")) + 35)
		var root_node := get_tree().current_scene if get_tree() != null else null
		if root_node != null:
			var st := root_node.find_child("SkillTree", true, false)
			if st != null and st.has_method("add_xp"):
				st.call("add_xp", 25)
		if actor != null:
			var hc := actor.get("health_component") as Node
			if hc != null and hc.get("current_shield") != null and hc.get("max_shield") != null:
				hc.set("current_shield", minf(float(hc.get("max_shield")), float(hc.get("current_shield")) + 25.0))
				if actor.has_method("_on_vitals_changed"):
					actor.call("_on_vitals_changed", 0.0, 0.0)
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_loot_drop"):
			am.call("play_loot_drop", 1)
		return "Salvaged +3 %s, +35 CR & +25 Shield Cell!" % resource_id.replace("_", " ").to_upper()


class RechargeStationProp extends StaticBody3D:
	var cooldown_remaining: float = 0.0
	var _arc_mat: StandardMaterial3D = null
	var _label: Label3D = null

	func _ready() -> void:
		name = "ChassisRechargeStation"
		add_to_group("interactables")
		add_to_group("recharge_stations")
		_build_station()

	func _build_station() -> void:
		var col := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		bshape.size = Vector3(1.5, 2.2, 0.9)
		col.shape = bshape
		col.position = Vector3(0.0, 1.1, 0.0)
		add_child(col)

		var hull_mat := StandardMaterial3D.new()
		hull_mat.albedo_color = Color(0.16, 0.20, 0.26)
		hull_mat.metallic = 0.78
		hull_mat.roughness = 0.32
		var plinth := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(1.45, 0.26, 0.85)
		pm.material = hull_mat
		plinth.mesh = pm
		plinth.position = Vector3(0.0, 0.13, 0.0)
		add_child(plinth)

		for sx in [-0.60, 0.60]:
			var post := MeshInstance3D.new()
			var postm := BoxMesh.new()
			postm.size = Vector3(0.20, 2.0, 0.32)
			postm.material = hull_mat
			post.mesh = postm
			post.position = Vector3(sx, 1.15, 0.0)
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(post)

		var header := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(1.40, 0.24, 0.36)
		hm.material = hull_mat
		header.mesh = hm
		header.position = Vector3(0.0, 2.15, 0.0)
		add_child(header)

		_arc_mat = StandardMaterial3D.new()
		_arc_mat.albedo_color = Color(0.18, 0.78, 1.0)
		_arc_mat.emission_enabled = true
		_arc_mat.emission = Color(0.18, 0.78, 1.0)
		_arc_mat.emission_energy_multiplier = 3.2
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.38
		tm.outer_radius = 0.48
		tm.material = _arc_mat
		ring.mesh = tm
		ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		ring.position = Vector3(0.0, 1.18, 0.0)
		add_child(ring)

		if CombatJuice.is_high_quality():
			var light := OmniLight3D.new()
			light.light_color = Color(0.18, 0.80, 1.0)
			light.light_energy = 1.8
			light.omni_range = 6.5
			light.shadow_enabled = false
			light.position = Vector3(0.0, 1.3, 0.0)
			add_child(light)

		_label = Label3D.new()
		_label.text = "[E] RECHARGE STATION"
		_label.position = Vector3(0.0, 2.55, 0.0)
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 22
		_label.pixel_size = 0.007
		_label.modulate = Color(0.24, 0.86, 1.0)
		_label.outline_size = 5
		add_child(_label)

	func _process(delta: float) -> void:
		if cooldown_remaining > 0.0:
			cooldown_remaining = maxf(0.0, cooldown_remaining - delta)
			if cooldown_remaining <= 0.0:
				if _arc_mat != null:
					_arc_mat.emission_energy_multiplier = 3.2
				if _label != null:
					_label.text = "[E] RECHARGE STATION"

	func get_interaction_prompt() -> String:
		if cooldown_remaining > 0.0:
			return "[RECHARGING %ds]" % int(ceil(cooldown_remaining))
		return "[E] RECHARGE SHIELDS & HP"

	func interact(actor: Node = null) -> String:
		if cooldown_remaining > 0.0:
			return "Recharge station cycling (%.0fs remaining)." % cooldown_remaining
		if actor != null:
			var hc := actor.get("health_component") as Node
			if hc != null:
				if hc.get("max_health") != null:
					hc.set("current_health", float(hc.get("max_health")))
				if hc.get("max_shield") != null:
					hc.set("current_shield", float(hc.get("max_shield")))
				if actor.has_method("_on_vitals_changed"):
					actor.call("_on_vitals_changed", 0.0, 0.0)
		cooldown_remaining = 20.0
		if _arc_mat != null:
			_arc_mat.emission_energy_multiplier = 0.6
		if _label != null:
			_label.text = "RECHARGING..."
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_recharge_chime"):
			am.call("play_recharge_chime")
		var parent := get_parent() as Node3D
		if parent != null and parent.is_inside_tree():
			CombatJuice.spawn_shield_shatter_ring(parent, global_position + Vector3(0.0, 1.1, 0.0), Color(0.18, 0.88, 1.0))
		return "Chassis HP & Shields restored to 100%!"


class SectorRadarTerminal extends StaticBody3D:
	var state_name: String = ""
	var scanned: bool = false
	var _dish_mat: StandardMaterial3D = null
	var _label: Label3D = null

	func _ready() -> void:
		name = "SectorRadarTerminal"
		add_to_group("interactables")
		add_to_group("sector_radars")
		_build_radar()

	func _build_radar() -> void:
		var col := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		bshape.size = Vector3(1.0, 1.5, 0.8)
		col.shape = bshape
		col.position = Vector3(0.0, 0.75, 0.0)
		add_child(col)

		var base_mat := StandardMaterial3D.new()
		base_mat.albedo_color = Color(0.18, 0.22, 0.28)
		base_mat.metallic = 0.75
		base_mat.roughness = 0.35
		var ped := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.85, 1.25, 0.55)
		bm.material = base_mat
		ped.mesh = bm
		ped.position = Vector3(0.0, 0.625, 0.0)
		add_child(ped)

		_dish_mat = StandardMaterial3D.new()
		_dish_mat.albedo_color = Color(1.0, 0.78, 0.18)
		_dish_mat.emission_enabled = true
		_dish_mat.emission = Color(1.0, 0.74, 0.14)
		_dish_mat.emission_energy_multiplier = 2.8
		var scr := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.68, 0.38, 0.08)
		sm.material = _dish_mat
		scr.mesh = sm
		scr.position = Vector3(0.0, 1.32, 0.22)
		scr.rotation_degrees.x = -22.0
		add_child(scr)

		_label = Label3D.new()
		_label.text = "[E] SCAN SECTOR"
		_label.position = Vector3(0.0, 1.85, 0.0)
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 22
		_label.pixel_size = 0.007
		_label.modulate = Color(1.0, 0.84, 0.24)
		_label.outline_size = 5
		add_child(_label)

	func get_interaction_prompt() -> String:
		return "[E] RE-SCAN SECTOR" if scanned else "[E] SCAN SECTOR"

	func interact(_actor: Node = null) -> String:
		var first_scan := not scanned
		scanned = true
		var tree := get_tree()
		var enemies_count := 0
		var crates_count := 0
		var caches_count := 0
		if tree != null:
			for e in tree.get_nodes_in_group("enemies"):
				if is_instance_valid(e) and str(e.get("faction")) == "HOSTILE":
					enemies_count += 1
			crates_count = tree.get_nodes_in_group("loot_crates").size()
			caches_count = tree.get_nodes_in_group("data_terminals").size() + tree.get_nodes_in_group("salvage_piles").size()
			# Ping nearby crates with temporary aerial pulse rings
			var parent := get_parent() as Node3D
			if parent != null and parent.is_inside_tree():
				CombatJuice.spawn_shield_shatter_ring(parent, global_position + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.82, 0.20))
				for c in tree.get_nodes_in_group("loot_crates"):
					if c is Node3D and is_instance_valid(c):
						CombatJuice.spawn_shield_shatter_ring(parent, (c as Node3D).global_position + Vector3(0.0, 2.0, 0.0), Color(1.0, 0.85, 0.20))
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_radar_scan"):
			am.call("play_radar_scan")
		if first_scan:
			var root_node := tree.current_scene if tree != null else null
			if root_node != null:
				var st := root_node.find_child("SkillTree", true, false)
				if st != null and st.has_method("add_xp"):
					st.call("add_xp", 50)
			var sm := get_node_or_null("/root/SaveManager")
			if sm != null:
				sm.set("mission_credits", int(sm.get("mission_credits")) + 30)
				var mm := sm.get("_mission_manager") as Node
				if mm != null and mm.get("credits") != null:
					mm.set("credits", int(mm.get("credits")) + 30)
			if _dish_mat != null:
				_dish_mat.albedo_color = Color(0.24, 0.94, 0.56)
				_dish_mat.emission = Color(0.24, 0.94, 0.56)
			return "[RADAR PING] %d hostiles, %d crates, %d intel/salvage caches marked (+50 XP, +30 CR)." % [enemies_count, crates_count, caches_count]
		return "[RADAR PING] %d hostiles, %d crates, %d caches active in sector." % [enemies_count, crates_count, caches_count]
