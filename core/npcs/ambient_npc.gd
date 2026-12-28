class_name AmbientNPC
extends CharacterBody3D

## Ambient & Regional NPC with IQ-tiered AI reactions (IQ 1-12).
## Loads res://packs/base_campaign/assets/models/npcs/<id>.glb if present;
## otherwise renders a crisp stylized ink-outlined humanoid fallback tinted by archetype.

signal interacted(npc: AmbientNPC, archetype: Dictionary)

const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")
const NpcCatalogScript = preload("res://core/npcs/npc_catalog.gd")
const StylizedMaterialLibScript = preload("res://core/visuals/stylized_material_lib.gd")
const StateMapBuilderScript = preload("res://core/world/state_map_builder.gd")
const FactionReputationScript = preload("res://core/rpg/faction_reputation.gd")
const ProceduralLocomotionScript = preload("res://core/visuals/procedural_locomotion.gd")

# --- Perf: distance-based AI tick throttling ---
# <45m: full-rate ticks; 45-95m: half-rate; >95m: quarter-rate.
const AI_FULL_TICK_DISTANCE: float = 45.0
const AI_HALF_TICK_DISTANCE: float = 95.0

enum ChaosState {
	IDLE_WANDER,
	FILM_ON_PHONE,
	PANIC_ZIGZAG,
	SEEK_COVER,
	THROW_DEBRIS,
	TACTICAL_PERK,
}

@export var npc_id: String = "npc_01_goofball"
@export var interact_radius: float = 4.0

var archetype: Dictionary = {}
var hub_id: String = ""
var display_name: String = "Citizen"
var role_name: String = "Local"
var iq_tier: int = 5
var home_anchor: Vector3 = Vector3.ZERO
var wander_radius: float = 9.0

var _visual_root: Node3D = null
var _phone_mesh: MeshInstance3D = null
var _name_label: Label3D = null
var _bubble_label: Label3D = null
var _bubble_timer: float = 0.0

var _state: int = ChaosState.IDLE_WANDER
var _state_timer: float = 0.0
var _threat_pos: Vector3 = Vector3.ZERO
var _wander_target: Vector3 = Vector3.ZERO
var _wander_pause: float = 1.5
var _bob_time: float = 0.0
var _utility_cd: float = 0.0
var _debris_cd: float = 0.0
var _zigzag_sign: float = 1.0
var _zigzag_timer: float = 0.0
var _favor_used_cd: float = 0.0
var _player_in_range: bool = false
var _player_ref: Node3D = null
var _is_talking: bool = false
var _base_visual_y: float = 0.0
var _loco: ProceduralLocomotionScript = ProceduralLocomotionScript.new()

# --- Perf: cached HUD ref + AI tick throttle state ---
var _combat_hud_ref: Node = null
var _ai_tick_scale: float = 1.0
var _ai_tick_phase: float = 0.0
var _ai_full_tick: bool = true


func _ready() -> void:
	add_to_group("ambient_npcs")
	add_to_group("interactables")
	collision_layer = 0
	collision_mask = 1
	_ensure_collision()
	if archetype.is_empty():
		configure(npc_id, hub_id, global_position)


func configure(p_npc_id: String, p_hub_id: String, p_home_pos: Vector3) -> void:
	npc_id = p_npc_id.to_lower().strip_edges()
	hub_id = p_hub_id
	home_anchor = p_home_pos
	archetype = NpcCatalogScript.get_archetype(npc_id)
	if archetype.is_empty():
		archetype = NpcCatalogScript.get_archetype("npc_01_goofball")
		npc_id = "npc_01_goofball"
	display_name = str(archetype.get("name", "Citizen"))
	role_name = str(archetype.get("role", "Local"))
	iq_tier = int(archetype.get("iq_tier", 5))
	name = "AmbientNPC_%s" % npc_id
	_pick_next_wander_target()
	_rebuild_visuals()


func _ensure_collision() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.36
		cap.height = 1.72
		col.shape = cap
		col.position = Vector3(0.0, 0.86, 0.0)
		add_child(col)


func _rebuild_visuals() -> void:
	if _visual_root != null and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)
	_phone_mesh = null

	var glb_path := NpcCatalogScript.resolve_glb_path(npc_id)
	if not glb_path.is_empty():
		var glb := GLBModelLoaderScript.load_glb(glb_path)
		if glb != null:
			GLBModelLoaderScript.auto_scale_and_ground(glb, 1.76)
			glb.rotation.y = PI
			_visual_root.add_child(glb)
			_base_visual_y = _visual_root.position.y
			_loco.reset(Vector3(0.0, _base_visual_y, 0.0), Vector3.ZERO, Vector3.ONE)
			_loco.configure_for_ground(8.4, 0.048, 0.24)
			_loco.bind_animation_player(glb)
			_build_labels()
			return

	_build_fallback_humanoid()
	_loco.reset(Vector3(0.0, _base_visual_y, 0.0), Vector3.ZERO, Vector3.ONE)
	_loco.clear_animation_player()
	_loco.configure_for_ground(8.4, 0.048, 0.24)
	_build_labels()


func _build_fallback_humanoid() -> void:
	var coat_col: Color = archetype.get("coat", Color(0.24, 0.30, 0.40)) as Color
	var accent_col: Color = archetype.get("accent", Color(0.22, 0.82, 1.0)) as Color
	var skin_tones: Array[Color] = [
		Color(0.92, 0.76, 0.62),
		Color(0.84, 0.64, 0.48),
		Color(0.68, 0.48, 0.34),
		Color(0.46, 0.31, 0.22),
	]
	var skin_col: Color = skin_tones[absi(npc_id.hash()) % skin_tones.size()]

	var coat_mat := StandardMaterial3D.new()
	coat_mat.albedo_color = coat_col
	coat_mat.roughness = 0.78

	var pants_mat := StandardMaterial3D.new()
	pants_mat.albedo_color = coat_col.darkened(0.45)
	pants_mat.roughness = 0.85

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = accent_col
	accent_mat.roughness = 0.55

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = skin_col
	skin_mat.roughness = 0.72

	var body := Node3D.new()
	body.name = "FallbackBody"
	_visual_root.add_child(body)

	# Legs
	for sx in [-0.14, 0.14]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.16, 0.72, 0.18)
		lm.material = pants_mat
		leg.mesh = lm
		leg.position = Vector3(sx, 0.36, 0.0)
		body.add_child(leg)

	# Torso + accent stripe
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.48, 0.62, 0.28)
	tm.material = coat_mat
	torso.mesh = tm
	torso.position = Vector3(0.0, 1.03, 0.0)
	body.add_child(torso)

	var badge := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.24, 0.12, 0.04)
	bm.material = accent_mat
	badge.mesh = bm
	badge.position = Vector3(0.0, 1.15, -0.15)
	body.add_child(badge)

	# Arms
	for sx in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.13, 0.54, 0.14)
		am.material = coat_mat
		arm.mesh = am
		arm.position = Vector3(sx * 0.31, 0.98, 0.0)
		body.add_child(arm)

	# Head + eyes
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.30, 0.30, 0.30)
	hm.material = skin_mat
	head.mesh = hm
	head.position = Vector3(0.0, 1.50, 0.0)
	body.add_child(head)

	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.08, 0.09, 0.12)
	for sx in [-0.07, 0.07]:
		var eye := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(0.045, 0.045, 0.03)
		em.material = eye_mat
		eye.mesh = em
		eye.position = Vector3(sx, 1.52, -0.155)
		body.add_child(eye)

	# Archetype hat silhouette
	var hat_style := str(archetype.get("hat_style", "none"))
	match hat_style:
		"hardhat", "cap":
			var cap := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.17
			cm.bottom_radius = 0.18
			cm.height = 0.12
			cm.material = accent_mat
			cap.mesh = cm
			cap.position = Vector3(0.0, 1.67, 0.0)
			body.add_child(cap)
			var brim := MeshInstance3D.new()
			var brm := BoxMesh.new()
			brm.size = Vector3(0.28, 0.03, 0.18)
			brm.material = accent_mat
			brim.mesh = brm
			brim.position = Vector3(0.0, 1.62, -0.12)
			body.add_child(brim)
		"cowboy":
			var brim2 := MeshInstance3D.new()
			var b2m := CylinderMesh.new()
			b2m.top_radius = 0.32
			b2m.bottom_radius = 0.34
			b2m.height = 0.04
			b2m.material = accent_mat
			brim2.mesh = b2m
			brim2.position = Vector3(0.0, 1.65, 0.0)
			body.add_child(brim2)
			var crown := MeshInstance3D.new()
			var crm := CylinderMesh.new()
			crm.top_radius = 0.14
			crm.bottom_radius = 0.17
			crm.height = 0.18
			crm.material = coat_mat.darkened(0.2)
			crown.mesh = crm
			crown.position = Vector3(0.0, 1.74, 0.0)
			body.add_child(crown)
		"cone":
			var cone := MeshInstance3D.new()
			var cnm := CylinderMesh.new()
			cnm.top_radius = 0.01
			cnm.bottom_radius = 0.18
			cnm.height = 0.32
			cnm.material = accent_mat
			cone.mesh = cnm
			cone.position = Vector3(0.0, 1.80, 0.0)
			body.add_child(cone)
		"wedge":
			var wedge := MeshInstance3D.new()
			var wm := PrismMesh.new()
			wm.size = Vector3(0.36, 0.22, 0.32)
			wm.material = accent_mat
			wedge.mesh = wm
			wedge.position = Vector3(0.0, 1.72, 0.0)
			body.add_child(wedge)
		"beanie", "beret", "propeller", "goggles", "headphones", "visor":
			var top_hat := MeshInstance3D.new()
			var thm := BoxMesh.new()
			thm.size = Vector3(0.32, 0.10, 0.32)
			thm.material = accent_mat
			top_hat.mesh = thm
			top_hat.position = Vector3(0.0, 1.67, 0.0)
			body.add_child(top_hat)

	# Phone prop shown when IQ 1-3 NPCs film combat
	_phone_mesh = MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.08, 0.15, 0.025)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.albedo_color = Color(0.35, 0.92, 1.0)
	pmat.emission_enabled = true
	pmat.emission = Color(0.35, 0.92, 1.0)
	pmat.emission_energy_multiplier = 2.6
	pm.material = pmat
	_phone_mesh.mesh = pm
	_phone_mesh.position = Vector3(0.28, 1.32, -0.34)
	_phone_mesh.visible = false
	body.add_child(_phone_mesh)

	StylizedMaterialLibScript.apply_ink_outline_recursive(body, 0.022)


func _build_labels() -> void:
	_name_label = Label3D.new()
	_name_label.name = "NameLabel"
	_name_label.text = "%s\n[IQ %d]" % [display_name, iq_tier]
	_name_label.position = Vector3(0.0, 2.08, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 20
	_name_label.pixel_size = 0.0055
	_name_label.outline_size = 5
	_name_label.modulate = NpcCatalogScript.get_iq_badge_color(iq_tier)
	_name_label.visible = false
	add_child(_name_label)

	_bubble_label = Label3D.new()
	_bubble_label.name = "SpeechBubble"
	_bubble_label.text = ""
	_bubble_label.position = Vector3(0.0, 2.52, 0.0)
	_bubble_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble_label.font_size = 19
	_bubble_label.pixel_size = 0.0058
	_bubble_label.outline_size = 6
	_bubble_label.modulate = Color(1.0, 0.96, 0.80)
	_bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble_label.width = 240.0
	_bubble_label.visible = false
	add_child(_bubble_label)


func show_callout(text: String, duration: float = 3.2, color: Color = Color(1.0, 0.96, 0.80)) -> void:
	if _bubble_label == null or text.strip_edges().is_empty():
		return
	_bubble_label.text = text.strip_edges()
	_bubble_label.modulate = color
	_bubble_label.visible = true
	_bubble_timer = maxf(duration, 1.0)


func is_player_in_range() -> bool:
	return _player_in_range


func get_interaction_prompt() -> String:
	return "[E] Talk to %s (%s)" % [display_name, role_name]


func get_interact_prompt() -> String:
	return get_interaction_prompt()


func set_talking(talking: bool) -> void:
	_is_talking = talking


func interact(_interactor: Node = null) -> String:
	interacted.emit(self, archetype)
	if get_tree() != null:
		var bar := get_tree().get_first_node_in_group("npc_interaction_bar")
		if bar != null and bar.has_method("open_for_npc"):
			bar.call("open_for_npc", self)
	return "Talking to %s" % display_name


func react_to_chaos(event_type: String, threat_pos: Vector3) -> void:
	_threat_pos = threat_pos
	_loco.trigger_flinch(0.65)
	var line := NpcCatalogScript.pick_random_line(
		archetype.get("chaos_lines", []),
		"Whoa, watch out!"
	)

	# IQ 1-3: Clueless / chaotic reactions
	if iq_tier <= 3:
		if _utility_cd <= 0.0:
			var roll := randf()
			if roll < 0.45:
				_state = ChaosState.FILM_ON_PHONE
				_state_timer = randf_range(3.5, 5.5)
				if _phone_mesh != null:
					_phone_mesh.visible = true
			else:
				_state = ChaosState.PANIC_ZIGZAG
				_state_timer = randf_range(4.0, 6.5)
				_zigzag_timer = 0.0
			_utility_cd = 7.0
			show_callout(line, 3.6, Color(1.0, 0.72, 0.35))
		return

	# IQ 8-12: Smart tactical cover + utility perks
	if iq_tier >= 8:
		_state = ChaosState.SEEK_COVER
		_state_timer = randf_range(4.5, 7.0)
		if _utility_cd <= 0.0:
			_utility_cd = 12.0
			var triggered_msg := _trigger_smart_utility_perk(event_type)
			show_callout(triggered_msg if not triggered_msg.is_empty() else line, 3.8, Color(0.32, 0.98, 0.72))
		return

	# IQ 4-7 & Regional Locals: Seek cover, shout trash talk, occasionally toss wrench/debris
	if _debris_cd <= 0.0 and _find_nearby_enemy(20.0) != null and randf() < 0.48:
		_state = ChaosState.THROW_DEBRIS
		_state_timer = 1.6
		_debris_cd = 9.0
		_toss_debris_at_enemy(_find_nearby_enemy(20.0))
		show_callout(line, 3.4, Color(0.45, 0.90, 1.0))
	else:
		_state = ChaosState.SEEK_COVER
		_state_timer = randf_range(3.8, 6.0)
		if _utility_cd <= 0.0:
			_utility_cd = 8.0
			show_callout(line, 3.4, Color(0.45, 0.90, 1.0))


func _trigger_smart_utility_perk(_event_type: String) -> String:
	var perk := str(archetype.get("utility_perk", ""))
	match perk:
		"disrupt_drone":
			var target := _find_nearby_enemy(26.0)
			if target != null:
				if target.get("_stun_timer") != null:
					target.set("_stun_timer", maxf(float(target.get("_stun_timer")), 2.6))
				_spawn_quick_pulse(target.global_position + Vector3(0.0, 1.0, 0.0), Color(0.22, 0.92, 1.0), 3.4)
				return "DISRUPTING CORP DRONE! (STUN)"
			return "SCANNING DRONE FREQUENCIES!"
		"toss_stim":
			_spawn_stim_pickup()
			return "TOSSING HEAL STIM—DUCK!"
		"cease_desist":
			var target := _find_nearby_enemy(26.0)
			if target != null:
				if target.get("_stun_timer") != null:
					target.set("_stun_timer", maxf(float(target.get("_stun_timer")), 3.0))
				_spawn_quick_pulse(target.global_position + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.84, 0.25), 3.8)
				return "CEASE & DESIST SERVED! (CONFUSED)"
			return "PREPARING INJUNCTION!"
		"livestream_credits":
			if get_tree() != null:
				var mm := get_tree().get_first_node_in_group("mission_manager")
				if mm != null and mm.get("credits") != null:
					mm.set("credits", int(mm.get("credits")) + 15)
				var hud := _combat_hud_ref
				if hud == null or not is_instance_valid(hud):
					hud = get_tree().get_first_node_in_group("combat_hud")
					_combat_hud_ref = hud
				if hud != null and hud.has_method("show_toast"):
					_combat_hud_ref.call("show_toast", "%s LIVESTREAM: +15 CREDITS!" % display_name.to_upper(), 2.8)
			return "LIVE ON AIR! +15 CREDITS!"
	return ""


func perform_favor(player: Node, mission_mgr: Node, heat_mgr: Node) -> String:
	if _favor_used_cd > 0.0:
		return "Give me a moment (%ds) before asking again!" % int(ceil(_favor_used_cd))
	var ftype := str(archetype.get("favor_type", "corp_tip"))
	_favor_used_cd = 10.0
	var favor_mult := FactionReputationScript.get_perk_mult(get_tree(), "locals_favor")
	FactionReputationScript.grant(get_tree(), "locals", 4, "Local Favor")

	match ftype:
		"med_heal":
			var hp_m := roundf(35.0 * favor_mult)
			var sh_m := roundf(30.0 * favor_mult)
			_heal_player(player, hp_m, sh_m)
			return "Applied a fresh med stim! (+%d HP, +%d Shield)" % [int(hp_m), int(sh_m)]
		"snack_heal":
			var hp_s := roundf(18.0 * favor_mult)
			var sh_s := roundf(8.0 * favor_mult)
			_heal_player(player, hp_s, sh_s)
			return "Enjoy! Warm comfort food patched you up. (+%d HP, +%d Shield)" % [int(hp_s), int(sh_s)]
		"shield_boost":
			var sh_b := roundf(26.0 * favor_mult)
			_heal_player(player, 0.0, sh_b)
			return "Shield cells topped right up! (+%d Shield)" % int(sh_b)
		"speed_boost":
			_heal_player(player, 8.0, 10.0)
			if player != null and is_instance_valid(player):
				player.set_meta("npc_speed_boost_until", Time.get_ticks_msec() * 0.001 + 12.0)
			return "Boosted your momentum & patched you up! (+8 HP, +10 Shield, pep rush)"
		"repair_or_boost":
			var repaired := _repair_nearby_vehicle()
			_heal_player(player, 10.0, 20.0)
			if repaired:
				return "Patched the nearby vehicle's chassis & topped your shield! (+20 Shield)"
			return "No busted rig in reach, so I tuned your suit! (+10 HP, +20 Shield)"
		"reduce_heat":
			if mission_mgr != null and mission_mgr.get("credits") != null:
				var cur_c := int(mission_mgr.get("credits"))
				if cur_c >= 40:
					mission_mgr.set("credits", cur_c - 40)
					if heat_mgr != null and heat_mgr.has_method("add_heat"):
						heat_mgr.call("add_heat", -35.0)
					return "Filed a rush injunction for 40c. Corporate Heat reduced!"
				return "Filing fee is 40 credits—you've only got %dc. Come back flush!" % cur_c
			return "The clerk's office is offline right now."
		"ammo_trade":
			if mission_mgr != null and mission_mgr.get("credits") != null:
				var cur_c := int(mission_mgr.get("credits"))
				if cur_c >= 25:
					mission_mgr.set("credits", cur_c - 25)
					if player != null and player.has_method("add_ammo_to_active_weapon"):
						player.call("add_ammo_to_active_weapon", 36)
					return "Pleasure doing business! Handed over +36 rounds for 25c."
				return "No freebies, pal—need 25 credits for ammo (you have %dc)." % cur_c
			return "My stash crate is empty right now."
		"gamble_credits":
			if mission_mgr != null and mission_mgr.get("credits") != null:
				var cur_c := int(mission_mgr.get("credits"))
				if cur_c < 30:
					return "Minimum table buy-in is 30 credits (you have %dc)." % cur_c
				if randf() < 0.5:
					mission_mgr.set("credits", cur_c + 45)
					return "WINNER! Rolled hot and pocketed +45 net credits!"
				mission_mgr.set("credits", cur_c - 30)
				return "Snake eyes! Dropped 30 credits—house takes this round."
			return "Tables are closed right now."
		"hack_ping", "quantum_ping":
			var enemy_count := _count_nearby_enemies(70.0)
			var crate_count := _count_nearby_crates(85.0)
			var stunned := _find_nearby_enemy(28.0)
			if stunned != null and stunned.get("_stun_timer") != null:
				stunned.set("_stun_timer", maxf(float(stunned.get("_stun_timer")), 2.5))
			return "Telemetry ping: %d hostile(s) & %d loot crate(s) nearby. Nearest drone disrupted!" % [enemy_count, crate_count]
		"press_tip", "scrap_gift":
			var bonus := int(round(20.0 * favor_mult))
			if mission_mgr != null and mission_mgr.get("credits") != null:
				mission_mgr.set("credits", int(mission_mgr.get("credits")) + bonus)
			return "Take +%d credits for the road! Stay sharp out there." % bonus
		"bogus_intel":
			if mission_mgr != null and mission_mgr.get("credits") != null:
				mission_mgr.set("credits", int(mission_mgr.get("credits")) + 1)
			return "TOP SECRET: If you salute a toaster, it gives +100 vibes! (Found 1 lucky credit for ya.)"
		"conspiracy_ping":
			var count := _count_nearby_enemies(65.0)
			return "My detector reads %d 'definitely-not-pigeon' threats within 65 meters!" % count
		_:
			return NpcCatalogScript.pick_random_line(archetype.get("rumors", []), "Keep your eyes peeled on the plaza!")


func _heal_player(player: Node, hp_amt: float, shd_amt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var hc := player.get_node_or_null("HealthComponent")
	if hc == null:
		return
	if hp_amt > 0.0 and hc.has_method("heal"):
		hc.call("heal", hp_amt)
	elif hp_amt > 0.0 and hc.get("current_health") != null and hc.get("max_health") != null:
		hc.set("current_health", minf(float(hc.get("max_health")), float(hc.get("current_health")) + hp_amt))
	if shd_amt > 0.0 and hc.get("current_shield") != null and hc.get("max_shield") != null:
		var new_s := minf(float(hc.get("max_shield")), float(hc.get("current_shield")) + shd_amt)
		hc.set("current_shield", new_s)
		if hc.has_signal("shield_changed"):
			hc.emit_signal("shield_changed", new_s, float(hc.get("max_shield")))


func _repair_nearby_vehicle() -> bool:
	if get_tree() == null:
		return false
	for v in get_tree().get_nodes_in_group("traffic_vehicles"):
		if v is Node3D and is_instance_valid(v):
			if (v as Node3D).global_position.distance_to(global_position) < 22.0:
				if v.get("current_hp") != null and v.get("max_hp") != null:
					v.set("current_hp", float(v.get("max_hp")))
					return true
	return false


func _count_nearby_enemies(radius: float) -> int:
	if get_tree() == null:
		return 0
	var count := 0
	for n in get_tree().get_nodes_in_group("enemies"):
		if n is Node3D and is_instance_valid(n) and (n as Node3D).global_position.distance_to(global_position) <= radius:
			count += 1
	return count


func _count_nearby_crates(radius: float) -> int:
	if get_tree() == null:
		return 0
	var count := 0
	for n in get_tree().get_nodes_in_group("loot_crate"):
		if n is Node3D and is_instance_valid(n) and (n as Node3D).global_position.distance_to(global_position) <= radius:
			count += 1
	return count


func _find_nearby_enemy(radius: float) -> Node3D:
	if get_tree() == null:
		return null
	var best: Node3D = null
	var best_d := radius
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var e := n as Node3D
		if e.get("_dead") != null and bool(e.get("_dead")):
			continue
		var d := e.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func _toss_debris_at_enemy(target: Node3D) -> void:
	if target == null or not is_instance_valid(target) or get_tree() == null or get_tree().current_scene == null:
		return
	_loco.trigger_recoil(0.75)
	var host := get_tree().current_scene
	var proj := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.12, 0.34)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.62, 0.25)
	mat.metallic = 0.6
	bm.material = mat
	proj.mesh = bm
	host.add_child(proj)
	var start_pos := global_position + Vector3(0.0, 1.4, 0.0)
	var end_pos := target.global_position + Vector3(0.0, 1.0, 0.0)
	proj.global_position = start_pos
	var tw := proj.create_tween()
	tw.tween_property(proj, "global_position", end_pos, 0.32)
	tw.tween_callback(func() -> void:
		if is_instance_valid(target) and target.has_method("receive_hit"):
			target.call("receive_hit", 9.0, 0, false, end_pos)
		if is_instance_valid(proj):
			proj.queue_free()
	)


func _spawn_stim_pickup() -> void:
	if get_tree() == null or get_tree().current_scene == null or _player_ref == null or not is_instance_valid(_player_ref):
		return
	var host := get_tree().current_scene
	var stim := Area3D.new()
	stim.name = "NpcHealStim"
	var col := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 1.6
	col.shape = sp
	stim.add_child(col)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.20, 1.0, 0.56)
	mat.emission_enabled = true
	mat.emission = Color(0.20, 1.0, 0.56)
	mat.emission_energy_multiplier = 3.0
	sm.material = mat
	mi.mesh = sm
	stim.add_child(mi)
	host.add_child(stim)
	stim.global_position = global_position.lerp(_player_ref.global_position, 0.45) + Vector3(0.0, 0.4, 0.0)
	stim.body_entered.connect(func(body: Node) -> void:
		if body != null and body.is_in_group("player"):
			_heal_player(body, 22.0, 18.0)
			if is_instance_valid(stim):
				stim.queue_free()
	)
	get_tree().create_timer(12.0).timeout.connect(func() -> void:
		if is_instance_valid(stim):
			stim.queue_free()
	)


func _spawn_quick_pulse(pos: Vector3, col: Color, max_scale: float) -> void:
	if get_tree() == null or get_tree().current_scene == null:
		return
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.35
	tm.outer_radius = 0.50
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.0
	tm.material = mat
	ring.mesh = tm
	get_tree().current_scene.add_child(ring)
	ring.global_position = pos
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(max_scale, 1.0, max_scale), 0.32)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.32)
	tw.chain().tween_callback(ring.queue_free)


func _pick_next_wander_target() -> void:
	var a := randf() * TAU
	var r := randf_range(2.2, wander_radius)
	var cand := home_anchor + Vector3(cos(a) * r, 0.0, sin(a) * r)
	cand.y = StateMapBuilderScript.sample_terrain_height(cand.x, cand.z, hub_id) if not hub_id.is_empty() else home_anchor.y
	_wander_target = cand


func _physics_process(delta: float) -> void:
	_bob_time += delta
	_utility_cd = maxf(0.0, _utility_cd - delta)
	_debris_cd = maxf(0.0, _debris_cd - delta)
	_favor_used_cd = maxf(0.0, _favor_used_cd - delta)

	if _bubble_timer > 0.0:
		_bubble_timer -= delta
		if _bubble_timer <= 0.0 and _bubble_label != null:
			_bubble_label.visible = false

	if _player_ref == null or not is_instance_valid(_player_ref):
		if get_tree() != null:
			_player_ref = get_tree().get_first_node_in_group("player") as Node3D

	if _player_ref != null and is_instance_valid(_player_ref) and _player_ref.is_inside_tree():
		var dist := global_position.distance_to(_player_ref.global_position)
		_player_in_range = dist <= interact_radius
		if _name_label != null:
			_name_label.visible = dist <= 13.0
		_ai_tick_scale = _ai_tick_scale_for_distance(dist)
	else:
		_player_in_range = false
		_ai_tick_scale = 1.0
		if _name_label != null:
			_name_label.visible = false
	_ai_full_tick = _advance_ai_tick_gate()

	if _is_talking and _player_ref != null and is_instance_valid(_player_ref):
		var to_p := _player_ref.global_position - global_position
		to_p.y = 0.0
		if to_p.length_squared() > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(-to_p.x, -to_p.z), minf(delta * 7.0, 1.0))
		_ground_snap(delta)
		if _visual_root != null:
			_loco.step(delta, _visual_root, Vector3.ZERO, rotation.y, {"on_floor": true, "max_speed": 5.4, "anim_state": "idle"})
		return

	# Distance-throttled tick: distant NPCs only settle velocity and keep grounded.
	# Full state machines (wander/zigzag/cover/throw/telegraph) run at the throttled rate.
	if not _ai_full_tick:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
		_ground_snap(delta)
		return

	var move_dir := Vector3.ZERO
	var move_speed := 0.0

	if _state == ChaosState.IDLE_WANDER:
		if _phone_mesh != null:
			_phone_mesh.visible = false
		var to_w := _wander_target - global_position
		to_w.y = 0.0
		if to_w.length() > 0.8:
			move_dir = to_w.normalized()
			move_speed = 1.65
		else:
			_wander_pause -= delta
			if _wander_pause <= 0.0:
				_wander_pause = randf_range(1.6, 4.0)
				_pick_next_wander_target()
	else:
		_state_timer -= delta
		match _state:
			ChaosState.FILM_ON_PHONE:
				var to_t := _threat_pos - global_position
				to_t.y = 0.0
				if to_t.length_squared() > 0.01:
					rotation.y = lerp_angle(rotation.y, atan2(-to_t.x, -to_t.z), minf(delta * 6.0, 1.0))
			ChaosState.PANIC_ZIGZAG:
				_zigzag_timer -= delta
				if _zigzag_timer <= 0.0:
					_zigzag_timer = 0.55
					_zigzag_sign = -_zigzag_sign
				var away := (global_position - _threat_pos)
				away.y = 0.0
				away = away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD
				var side := Vector3(-away.z, 0.0, away.x) * _zigzag_sign
				move_dir = (away * 0.75 + side * 0.65).normalized()
				move_speed = 5.4
			ChaosState.SEEK_COVER:
				var away_c := (global_position - _threat_pos)
				away_c.y = 0.0
				if away_c.length() < 16.0:
					move_dir = away_c.normalized() if away_c.length_squared() > 0.01 else Vector3.BACK
					move_speed = 4.6
				else:
					var face_t := -away_c
					if face_t.length_squared() > 0.01:
						rotation.y = lerp_angle(rotation.y, atan2(-face_t.x, -face_t.z), minf(delta * 5.0, 1.0))
			ChaosState.THROW_DEBRIS:
				var to_th := _threat_pos - global_position
				to_th.y = 0.0
				if to_th.length_squared() > 0.01:
					rotation.y = lerp_angle(rotation.y, atan2(-to_th.x, -to_th.z), minf(delta * 8.0, 1.0))
		if _state_timer <= 0.0:
			_state = ChaosState.IDLE_WANDER
			if _phone_mesh != null:
				_phone_mesh.visible = false
			_pick_next_wander_target()

	velocity.x = move_toward(velocity.x, move_dir.x * move_speed, 16.0 * delta)
	velocity.z = move_toward(velocity.z, move_dir.z * move_speed, 16.0 * delta)
	if move_dir.length_squared() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-move_dir.x, -move_dir.z), minf(delta * 6.5, 1.0))
	elif _state == ChaosState.IDLE_WANDER and _player_ref != null and is_instance_valid(_player_ref) and _player_ref.is_inside_tree():
		var to_p_idle := _player_ref.global_position - global_position
		to_p_idle.y = 0.0
		if to_p_idle.length_squared() < 49.0 and to_p_idle.length_squared() > 0.04:
			rotation.y = lerp_angle(rotation.y, atan2(-to_p_idle.x, -to_p_idle.z), minf(delta * 3.8, 1.0))
	_ground_snap(delta)
	if _visual_root != null:
		var is_fleeing := (_state == ChaosState.PANIC_ZIGZAG or _state == ChaosState.SEEK_COVER) and move_speed > 2.5
		var npc_state := "panic" if is_fleeing else ("walk" if move_speed > 0.2 else "idle")
		_loco.step(delta, _visual_root, velocity, rotation.y, {
			"on_floor": true,
			"max_speed": 5.4 if is_fleeing else 2.2,
			"is_sprinting": is_fleeing,
			"anim_state": npc_state,
		})


## Maps a distance to the AI tick rate: <45m full (1.0), 45-95m half (0.5), >95m quarter (0.25).
func _ai_tick_scale_for_distance(dist: float) -> float:
	if dist < AI_FULL_TICK_DISTANCE:
		return 1.0
	if dist < AI_HALF_TICK_DISTANCE:
		return 0.5
	return 0.25


## Accumulates the scaled tick budget; returns true only on frames where a full
## AI tick should run (every frame at 1x, every other at 0.5x, every fourth at 0.25x).
func _advance_ai_tick_gate() -> bool:
	_ai_tick_phase += _ai_tick_scale
	if _ai_tick_phase >= 1.0:
		_ai_tick_phase = fmod(_ai_tick_phase, 1.0)
		return true
	return false


func _ground_snap(delta: float) -> void:
	if not hub_id.is_empty():
		var gy := StateMapBuilderScript.sample_terrain_height(global_position.x, global_position.z, hub_id)
		velocity.y = 0.0
		global_position.x += velocity.x * delta
		global_position.z += velocity.z * delta
		global_position.y = gy
	else:
		velocity.y -= 18.0 * delta
		move_and_slide()
