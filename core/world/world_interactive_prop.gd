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
	var reward_mult := 1.0
	if sm != null and sm.has_method("get_radio_tower_reward_mult"):
		reward_mult = float(sm.call("get_radio_tower_reward_mult"))
	var final_credits := int(round(float(credit_amount) * reward_mult))
	if final_credits > 0 and sm != null:
		sm.set("mission_credits", int(sm.get("mission_credits")) + final_credits)
		var mm := sm.get("_mission_manager") as Node
		if mm != null and mm.get("credits") != null:
			mm.set("credits", int(mm.get("credits")) + final_credits)


const ExplosiveBarrelScript = preload("res://core/world/explosive_barrel.gd")
const GLBModelLoader = preload("res://core/world/glb_model_loader.gd")
const SCRAP_SALVAGE_NODE_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_scrap_salvage_node.glb"
const FACTION_BANNER_STAND_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_faction_banner_stand.glb"


static func create_faction_banner_stand(pos: Vector3, accent_color: Color = Color(0.22, 0.94, 1.0)) -> Node3D:
	var root := Node3D.new()
	root.name = "FactionBannerStand"
	root.position = pos
	if ResourceLoader.exists(FACTION_BANNER_STAND_GLB_PATH):
		var glb := GLBModelLoader.load_glb(FACTION_BANNER_STAND_GLB_PATH)
		if glb != null:
			glb.name = "FactionBannerGLB"
			GLBModelLoader.auto_scale_and_ground(glb, 3.2)
			root.add_child(glb)
			return root
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.06
	pm.bottom_radius = 0.09
	pm.height = 3.2
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.20, 0.22, 0.26)
	pole_mat.metallic = 0.78
	pole_mat.roughness = 0.35
	pm.material = pole_mat
	pole.mesh = pm
	pole.position = Vector3(0.0, 1.6, 0.0)
	root.add_child(pole)

	var flag := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.08, 1.15, 0.78)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = accent_color
	fmat.emission_enabled = true
	fmat.emission = accent_color
	fmat.emission_energy_multiplier = 1.6
	fm.material = fmat
	flag.mesh = fm
	flag.position = Vector3(0.0, 2.55, 0.42)
	root.add_child(flag)
	return root


static func create_barrel(pos: Vector3) -> StaticBody3D:
	var b := ExplosiveBarrelScript.new() as StaticBody3D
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


static func create_pirate_radio_tower(pos: Vector3, hub_id: String, state_name: String = "") -> PirateRadioTowerProp:
	var prt := PirateRadioTowerProp.new()
	prt.hub_id = hub_id
	prt.state_name = state_name if not state_name.is_empty() else hub_id.replace("_", " ").capitalize()
	prt.tower_id = "%s_radio_tower" % hub_id.strip_edges().to_lower()
	prt.position = pos
	return prt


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

		var using_glb := false
		if ResourceLoader.exists(SCRAP_SALVAGE_NODE_GLB_PATH):
			var node_glb := GLBModelLoader.load_glb(SCRAP_SALVAGE_NODE_GLB_PATH)
			if node_glb != null:
				node_glb.name = "ScrapSalvageNodeGLB"
				GLBModelLoader.auto_scale_and_ground(node_glb, 1.45)
				add_child(node_glb)
				using_glb = true

		if not using_glb:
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


class PirateRadioTowerProp extends StaticBody3D:
	signal tower_hacked(tower_id: String, hub_id: String)

	const COLOR_CORP_RED := Color(1.0, 0.16, 0.20)
	const COLOR_PIRATE_CYAN := Color(0.18, 0.94, 1.0)
	const COLOR_PIRATE_MAGENTA := Color(1.0, 0.22, 0.82)

	var hub_id: String = ""
	var state_name: String = ""
	var tower_id: String = ""
	var claimed: bool = false
	var xp_reward: int = 120
	var credit_reward: int = 75

	var _beacon_mat: StandardMaterial3D = null
	var _accent_mat: StandardMaterial3D = null
	var _beacon_light: OmniLight3D = null
	var _label: Label3D = null
	var _pulse_time: float = 0.0

	func _ready() -> void:
		name = "PirateRadioTowerTerminal"
		if tower_id.is_empty():
			tower_id = "%s_radio_tower" % hub_id.strip_edges().to_lower()
		add_to_group("pirate_radio_towers")
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("is_radio_tower_claimed"):
			claimed = bool(sm.call("is_radio_tower_claimed", tower_id))
		if not claimed:
			add_to_group("interactables")
		_build_visuals()
		_apply_beacon_visuals()

	func _process(delta: float) -> void:
		_pulse_time += delta
		if claimed and _beacon_mat != null:
			var t := 0.5 + 0.5 * sin(_pulse_time * 3.0)
			var sig_col := COLOR_PIRATE_CYAN.lerp(COLOR_PIRATE_MAGENTA, t)
			_beacon_mat.albedo_color = sig_col
			_beacon_mat.emission = sig_col
			if _beacon_light != null:
				_beacon_light.light_color = sig_col

	func _build_visuals() -> void:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.1, 2.0, 0.9)
		col.shape = box
		col.position = Vector3(0.0, 1.0, 0.0)
		add_child(col)

		var frame_mat := StandardMaterial3D.new()
		frame_mat.albedo_color = Color(0.14, 0.16, 0.22)
		frame_mat.metallic = 0.78
		frame_mat.roughness = 0.36

		var pedestal := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.95, 1.75, 0.70)
		pm.material = frame_mat
		pedestal.mesh = pm
		pedestal.position = Vector3(0.0, 0.875, 0.0)
		add_child(pedestal)

		_beacon_mat = StandardMaterial3D.new()
		_beacon_mat.albedo_color = COLOR_CORP_RED
		_beacon_mat.emission_enabled = true
		_beacon_mat.emission = COLOR_CORP_RED
		_beacon_mat.emission_energy_multiplier = 3.2

		var orb := MeshInstance3D.new()
		var smesh := SphereMesh.new()
		smesh.radius = 0.36
		smesh.height = 0.72
		smesh.material = _beacon_mat
		orb.mesh = smesh
		orb.position = Vector3(0.0, 2.25, 0.0)
		add_child(orb)

		_accent_mat = StandardMaterial3D.new()
		_accent_mat.albedo_color = COLOR_CORP_RED
		_accent_mat.emission_enabled = true
		_accent_mat.emission = COLOR_CORP_RED
		_accent_mat.emission_energy_multiplier = 2.6

		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.62
		torus.outer_radius = 0.76
		torus.material = _accent_mat
		ring.mesh = torus
		ring.position = Vector3(0.0, 2.25, 0.0)
		add_child(ring)

		_beacon_light = OmniLight3D.new()
		_beacon_light.light_color = COLOR_CORP_RED
		_beacon_light.light_energy = 2.6 if CombatJuice.is_high_quality() else 1.4
		_beacon_light.omni_range = 10.0
		_beacon_light.shadow_enabled = false
		_beacon_light.position = Vector3(0.0, 2.5, 0.0)
		add_child(_beacon_light)

		_label = Label3D.new()
		_label.position = Vector3(0.0, 3.1, 0.0)
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 24
		_label.pixel_size = 0.008
		_label.outline_size = 6
		add_child(_label)

	func _apply_beacon_visuals() -> void:
		if claimed:
			if _beacon_mat != null:
				_beacon_mat.albedo_color = COLOR_PIRATE_CYAN
				_beacon_mat.emission = COLOR_PIRATE_CYAN
			if _accent_mat != null:
				_accent_mat.albedo_color = COLOR_PIRATE_MAGENTA
				_accent_mat.emission = COLOR_PIRATE_MAGENTA
			if _beacon_light != null:
				_beacon_light.light_color = COLOR_PIRATE_CYAN
			if _label != null:
				_label.text = "PIRATE SIGNAL ACTIVE\n(+10% DROPS / -15% HEAT)"
				_label.modulate = COLOR_PIRATE_CYAN
		else:
			if _beacon_mat != null:
				_beacon_mat.albedo_color = COLOR_CORP_RED
				_beacon_mat.emission = COLOR_CORP_RED
			if _accent_mat != null:
				_accent_mat.albedo_color = COLOR_CORP_RED
				_accent_mat.emission = COLOR_CORP_RED
			if _beacon_light != null:
				_beacon_light.light_color = COLOR_CORP_RED
			if _label != null:
				_label.text = "[E] HACK BROADCAST TOWER"
				_label.modulate = COLOR_CORP_RED

	func get_interaction_prompt() -> String:
		if claimed:
			return ""
		return "[E] HACK BROADCAST TOWER"

	func interact(actor: Node = null) -> String:
		if claimed:
			return ""
		claimed = true
		remove_from_group("interactables")
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("claim_radio_tower"):
			sm.call("claim_radio_tower", tower_id)
		_apply_beacon_visuals()

		WorldInteractiveProps._award_xp_and_credits(self, xp_reward, credit_reward)

		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_mission_complete"):
			am.call("play_mission_complete")

		var label := state_name if not state_name.is_empty() else hub_id.replace("_", " ").capitalize()
		var sb := get_node_or_null("/root/SignalBus")
		if sb != null:
			if sb.has_signal("objective_event"):
				sb.objective_event.emit("radio_tower_hacked", hub_id, PackedStringArray(["pirate_radio", hub_id]), actor)
			if sb.has_signal("ai_log_message"):
				sb.ai_log_message.emit("[PIRATE RADIO] %s tower hijacked! +10%% drops & -15%% heat active." % label)
		elif get_tree() != null:
			var radio := get_tree().get_first_node_in_group("pirate_radio")
			if radio != null and radio.has_method("trigger_news_bulletin"):
				radio.call("trigger_news_bulletin", "tower_hacked", label, "A rebel just hacked the %s broadcast tower." % label)
			var feed := get_tree().get_first_node_in_group("gatto_feed_ui")
			if feed != null and feed.has_method("post_event"):
				feed.call("post_event", "tower_hacked", {"target": label, "corp": "OMNI"})

		tower_hacked.emit(tower_id, hub_id)
		return "[BROADCAST HACKED] %s pirate signal online! (+10%% drops, -15%% heat, +%d XP)" % [label, xp_reward]
