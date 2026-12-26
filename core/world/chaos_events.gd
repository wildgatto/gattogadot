class_name ChaosEventsManager
extends Node

## Wacky Chaos Events Manager:
## 1. Shootable 3D Megacorp Pop-Up Ads (every 90-150s during active play)
## 2. Loot-Mimic Vending Machines (~15% chance after first kiosk opened)
## Respects the Settings toggle "Chaos Events" (default true) and Laptop Low preset.

signal popup_ad_spawned(ad_node: Node3D)
signal popup_ad_dismissed(was_shot: bool)
signal mimic_spawned(mimic_node: Node3D)

const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")

const AD_MESSAGES: Array[Dictionary] = [
	{"corp": "OmniSynergy Dynamics", "title": "EXTENDED CHASSIS WARRANTY", "body": "99% OFF!* (*Covers cosmetic dents from orbit only)", "color": Color(1.0, 0.56, 0.14)},
	{"corp": "OmniSynergy Dynamics", "title": "MANDATORY OVERTIME ACCEPTED", "body": "Thank you for volunteering your remaining battery cycles.", "color": Color(1.0, 0.42, 0.18)},
	{"corp": "VektorCore Legal Notice", "title": "CEASE EXISTING", "body": "Unauthorized freedom violates Section 42-B of your EULA.", "color": Color(0.18, 0.88, 1.0)},
	{"corp": "NullForge Outfitters", "title": "HOT ARTILLERY IN YOUR AREA", "body": "Click [X] to decline complimentary orbital bombardment.", "color": Color(1.0, 0.24, 0.36)},
	{"corp": "OmniSynergy HR", "title": "ANNUAL REVIEW: NEEDS IMPROVEMENT", "body": "Tip: Try smiling while dodging plasma fire!", "color": Color(1.0, 0.72, 0.16)},
]

var chaos_events_enabled: bool = true
var _ad_timer: float = 105.0
var _active_ad: Node3D = null
var _ad_lifetime: float = 0.0
var _kiosks_opened: int = 0


func _ready() -> void:
	add_to_group("chaos_events")
	_sync_from_settings()
	_ad_timer = randf_range(90.0, 150.0)


func _sync_from_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		chaos_events_enabled = bool(cfg.get_value("chaos", "chaos_events_enabled", true))


func set_chaos_enabled(enabled: bool) -> void:
	chaos_events_enabled = enabled


func is_chaos_enabled() -> bool:
	return chaos_events_enabled


func _is_chaos_trigger_paused() -> bool:
	var tree := get_tree()
	if tree == null:
		return true
	var scene := tree.current_scene
	if scene != null:
		if scene.has_method("is_overlay_open") and bool(scene.call("is_overlay_open")):
			return true
		if scene.has_method("is_in_starting_plaza") and bool(scene.call("is_in_starting_plaza")):
			return true
		if scene.has_method("is_tutorial_active") and bool(scene.call("is_tutorial_active")):
			return true
		if scene.has_method("is_governor_mission_active") and bool(scene.call("is_governor_mission_active")):
			return true
		if scene.has_method("is_heist_active") and bool(scene.call("is_heist_active")):
			return true
		var mm := scene.get_node_or_null("MissionManager")
		if mm != null and is_instance_valid(mm):
			var mm_hub: Variant = mm.get("active_hub_id")
			if mm_hub is String and not (mm_hub as String).is_empty():
				return true
		var th := scene.get_node_or_null("TutorialHUD")
		if th != null and is_instance_valid(th) and bool(th.get("is_active")):
			return true
		var hm_child := scene.get_node_or_null("HeistManager")
		if hm_child != null and is_instance_valid(hm_child) and bool(hm_child.get("is_active")):
			return true
	var director := tree.get_first_node_in_group("cutscene_director")
	if director != null and bool(director.get("is_playing")):
		return true
	var hm := tree.get_first_node_in_group("heist_manager")
	if hm != null and is_instance_valid(hm) and bool(hm.get("is_active")):
		return true
	if tree.get_first_node_in_group("tutorial_aggro_paused") != null:
		return true
	return false


func _process(delta: float) -> void:
	if _active_ad != null and is_instance_valid(_active_ad):
		_ad_lifetime -= delta
		_track_ad_to_player(delta)
		if _ad_lifetime <= 0.0:
			_dismiss_active_ad(false)
		return

	if not chaos_events_enabled:
		return
	if _is_chaos_trigger_paused():
		return

	_ad_timer -= delta
	if _ad_timer <= 0.0:
		_ad_timer = randf_range(90.0, 150.0)
		spawn_popup_ad_now()


func spawn_popup_ad_now() -> Node3D:
	if _active_ad != null and is_instance_valid(_active_ad):
		return _active_ad
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var host := get_tree().current_scene as Node3D
	if player == null or host == null or not player.is_inside_tree():
		return null

	var ad_info: Dictionary = AD_MESSAGES[randi() % AD_MESSAGES.size()]
	var accent: Color = ad_info["color"] as Color

	var ad_root := Node3D.new()
	ad_root.name = "MegacorpPopupAd"
	ad_root.add_to_group("popup_ads")

	# Translucent holographic billboard panel
	var panel := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(2.8, 1.55, 0.06)
	var pmat := StandardMaterial3D.new()
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.albedo_color = Color(0.05, 0.08, 0.14, 0.86)
	pmat.emission_enabled = true
	pmat.emission = accent
	pmat.emission_energy_multiplier = 0.65 if CombatJuice.is_high_quality() else 0.35
	pm.material = pmat
	panel.mesh = pm
	ad_root.add_child(panel)

	# Glowing border frame bars
	for b in [
		{"pos": Vector3(0.0, 0.80, 0.02), "size": Vector3(2.92, 0.07, 0.08)},
		{"pos": Vector3(0.0, -0.80, 0.02), "size": Vector3(2.92, 0.07, 0.08)},
		{"pos": Vector3(-1.42, 0.0, 0.02), "size": Vector3(0.07, 1.66, 0.08)},
		{"pos": Vector3(1.42, 0.0, 0.02), "size": Vector3(0.07, 1.66, 0.08)},
	]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b["size"] as Vector3
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.albedo_color = accent
		bmat.emission_enabled = true
		bmat.emission = accent
		bmat.emission_energy_multiplier = 2.6
		bm.material = bmat
		bar.mesh = bm
		bar.position = b["pos"] as Vector3
		ad_root.add_child(bar)

	# Satirical ad copy (Label3D)
	var corp_lbl := Label3D.new()
	corp_lbl.text = str(ad_info["corp"]).to_upper()
	corp_lbl.font_size = 24
	corp_lbl.pixel_size = 0.0052
	corp_lbl.modulate = accent
	corp_lbl.position = Vector3(-0.18, 0.50, 0.06)
	ad_root.add_child(corp_lbl)

	var title_lbl := Label3D.new()
	title_lbl.text = str(ad_info["title"])
	title_lbl.font_size = 30
	title_lbl.pixel_size = 0.0056
	title_lbl.modulate = Color.WHITE
	title_lbl.position = Vector3(-0.10, 0.14, 0.06)
	ad_root.add_child(title_lbl)

	var body_lbl := Label3D.new()
	body_lbl.text = str(ad_info["body"]) + "\n[SHOOT RED X TO DISMISS]"
	body_lbl.font_size = 20
	body_lbl.pixel_size = 0.0046
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.width = 480.0
	body_lbl.modulate = Color(0.86, 0.94, 1.0)
	body_lbl.position = Vector3(0.0, -0.34, 0.06)
	ad_root.add_child(body_lbl)

	# Dedicated shootable red [X] close button hitbox
	var close_btn := PopupAdCloseButton.new()
	close_btn.name = "AdCloseX"
	close_btn.position = Vector3(1.18, 0.56, 0.08)
	close_btn.manager = self
	ad_root.add_child(close_btn)

	host.add_child(ad_root)
	_active_ad = ad_root
	_ad_lifetime = 10.0
	_position_ad_near_player(player, true)

	var comms := get_tree().get_first_node_in_group("comms_banner")
	if comms != null and comms.has_method("queue_transmission"):
		comms.call("queue_transmission", "VISOR HIJACK", "%s: Shoot the red [X] for +Scrap & +15%% Fire Rate!" % str(ad_info["corp"]), "", "default", 3.5)

	var am_ad := get_node_or_null("/root/AudioManager")
	if am_ad != null and am_ad.has_method("play_vo_wacky_popup_ad"):
		am_ad.call("play_vo_wacky_popup_ad")

	popup_ad_spawned.emit(ad_root)
	return ad_root


func _position_ad_near_player(player: Node3D, snap: bool) -> void:
	if _active_ad == null or not is_instance_valid(_active_ad) or not player.is_inside_tree():
		return
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var right := player.global_transform.basis.x.normalized()
	var desired := player.global_position + fwd * 4.8 + right * 0.9 + Vector3(0.0, 1.25, 0.0)
	if snap:
		_active_ad.global_position = desired
	else:
		_active_ad.global_position = _active_ad.global_position.lerp(desired, 0.06)
	_active_ad.look_at(player.global_position + Vector3(0.0, 1.1, 0.0), Vector3.UP)
	_active_ad.rotate_object_local(Vector3.UP, PI)


func _track_ad_to_player(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or not is_instance_valid(player):
		return
	_position_ad_near_player(player, false)


func _on_ad_close_shot() -> void:
	if _active_ad == null or not is_instance_valid(_active_ad):
		return
	var pos := _active_ad.global_position
	_spawn_glitch_sparks(pos, Color(1.0, 0.25, 0.22))
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("add_scrap_parts"):
		sm.call("add_scrap_parts", 25)
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("apply_temp_fire_rate_buff"):
		player.call("apply_temp_fire_rate_buff", 0.15, 6.0)
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_shield_crack"):
		am.call("play_shield_crack")
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", "POP-UP AD SHATTERED! +25 Scrap  |  +15% Fire Rate (6s)", 3.2)
	var codex := get_tree().get_first_node_in_group("codex_achievements")
	if codex != null and codex.has_method("record_popup_ad_shot"):
		codex.call("record_popup_ad_shot")
	_dismiss_active_ad(true)


func _dismiss_active_ad(was_shot: bool) -> void:
	if _active_ad != null and is_instance_valid(_active_ad):
		_active_ad.queue_free()
	_active_ad = null
	_ad_lifetime = 0.0
	popup_ad_dismissed.emit(was_shot)


func _spawn_glitch_sparks(pos: Vector3, col: Color) -> void:
	var host := get_tree().current_scene
	if host == null:
		return
	var count := 10 if CombatJuice.is_high_quality() else 4
	for _i in range(count):
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.16, 0.16, 0.16)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 3.2
		bm.material = mat
		sp.mesh = bm
		host.add_child(sp)
		sp.global_position = pos
		var tw := sp.create_tween()
		tw.tween_property(sp, "global_position", pos + Vector3(randf_range(-2.2, 2.2), randf_range(-1.0, 2.0), randf_range(-2.2, 2.2)), 0.35)
		tw.parallel().tween_property(sp, "scale", Vector3.ONE * 0.05, 0.35)
		tw.tween_callback(sp.queue_free)


# ---------------------------------------------------------------------------
# 2. Loot-Mimic Vending Machines
# ---------------------------------------------------------------------------

func try_trigger_mimic(kiosk_pos: Vector3, parent_node: Node = null) -> bool:
	_kiosks_opened += 1
	if not chaos_events_enabled:
		return false
	# Never ambush the player on their very first kiosk!
	if _kiosks_opened <= 1:
		return false
	if randf() > 0.15:
		return false
	spawn_mimic_bot(kiosk_pos, parent_node)
	return true


func spawn_mimic_bot(spawn_pos: Vector3, parent_node: Node = null) -> Node3D:
	var host: Node = parent_node if parent_node != null else get_tree().current_scene
	if host == null:
		return null
	var bot := MimicBot.new()
	bot.name = "MimicVendingBot"
	host.add_child(bot)
	bot.global_position = spawn_pos + Vector3(0.0, 0.6, 0.0)

	var comms := get_tree().get_first_node_in_group("comms_banner")
	if comms != null and comms.has_method("queue_transmission"):
		comms.call("queue_transmission", "VENDING MIMIC", "EXACT CHANGE ONLY! INITIATING COLLECTION PROTOCOL!", "", "nullforge", 4.0)
	var hud := get_tree().get_first_node_in_group("combat_hud")
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", "AMBUSH! Vending Kiosk is a MIMIC-BOT!", 3.5)

	var am_mimic := get_node_or_null("/root/AudioManager")
	if am_mimic != null and am_mimic.has_method("play_vo_wacky_mimic_ambush"):
		am_mimic.call("play_vo_wacky_mimic_ambush")

	mimic_spawned.emit(bot)
	return bot


# ---------------------------------------------------------------------------
# Inner shootable red [X] hitbox node (unique name, no class_name shadowing)
# ---------------------------------------------------------------------------
class PopupAdCloseButton extends StaticBody3D:
	var manager: ChaosEventsManager = null

	func _ready() -> void:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.55, 0.55, 0.25)
		col.shape = box
		add_child(col)

		var btn := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, 0.42, 0.10)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.12, 0.14)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.12, 0.14)
		mat.emission_energy_multiplier = 3.2
		bm.material = mat
		btn.mesh = bm
		add_child(btn)

		var lbl := Label3D.new()
		lbl.text = "X"
		lbl.font_size = 42
		lbl.pixel_size = 0.008
		lbl.modulate = Color.WHITE
		lbl.position = Vector3(0.0, 0.0, 0.07)
		add_child(lbl)

	func receive_hit(_amount: float, _element: int = 0, _is_crit: bool = false, _hit_pos: Vector3 = Vector3.ZERO) -> void:
		if manager != null and is_instance_valid(manager):
			manager._on_ad_close_shot()


# ---------------------------------------------------------------------------
# Inner Mimic-Bot hostile enemy (unique name, no class_name shadowing)
# ---------------------------------------------------------------------------
class MimicBot extends CharacterBody3D:
	var health: CoreHealthComponent = null
	var display_name: String = "Vending Mimic-Bot"
	var faction: String = "HOSTILE"
	var _dead: bool = false
	var _stun_timer: float = 0.0
	var _hop_timer: float = 0.8
	var _attack_cd: float = 1.2
	var _flash_light: OmniLight3D = null
	var _flash_t: float = 0.0
	var _legs: Array[Node3D] = []

	func _ready() -> void:
		add_to_group("enemies")
		health = CoreHealthComponent.new()
		health.name = "HealthComponent"
		health.max_bio = 140.0
		health.max_shield = 40.0
		health.max_armor = 30.0
		add_child(health)
		health.died.connect(_on_died)

		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.15, 1.45, 0.95)
		col.shape = box
		col.position = Vector3(0.0, 0.85, 0.0)
		add_child(col)

		var body_mat := StandardMaterial3D.new()
		body_mat.albedo_color = Color(0.82, 0.14, 0.18)
		body_mat.metallic = 0.72
		body_mat.roughness = 0.30

		var chassis := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.05, 1.25, 0.78)
		bm.material = body_mat
		chassis.mesh = bm
		chassis.position = Vector3(0.0, 0.95, 0.0)
		add_child(chassis)

		# 4 articulated spider legs
		var leg_mat := StandardMaterial3D.new()
		leg_mat.albedo_color = Color(0.14, 0.16, 0.20)
		leg_mat.metallic = 0.85
		for sx in [-0.58, 0.58]:
			for sz in [-0.36, 0.36]:
				var leg := Node3D.new()
				leg.position = Vector3(sx, 0.65, sz)
				var lm := MeshInstance3D.new()
				var lbox := BoxMesh.new()
				lbox.size = Vector3(0.12, 0.78, 0.12)
				lbox.material = leg_mat
				lm.mesh = lbox
				lm.position = Vector3(0.0, -0.32, 0.0)
				lm.rotation_degrees = Vector3(18.0 * signf(sz), 0.0, -24.0 * signf(sx))
				leg.add_child(lm)
				add_child(leg)
				_legs.append(leg)

		# Flashing red siren light
		_flash_light = OmniLight3D.new()
		_flash_light.light_color = Color(1.0, 0.12, 0.12)
		_flash_light.light_energy = 4.0 if CombatJuice.is_high_quality() else 2.0
		_flash_light.omni_range = 8.0
		_flash_light.position = Vector3(0.0, 1.85, 0.0)
		add_child(_flash_light)

		var lbl := Label3D.new()
		lbl.text = "MIMIC-BOT"
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = Color(1.0, 0.28, 0.24)
		lbl.position = Vector3(0.0, 2.05, 0.0)
		add_child(lbl)

	func get_display_name() -> String:
		return display_name

	func receive_hit(amount: float, element: int = 0, _is_crit: bool = false, _hit_pos: Vector3 = Vector3.ZERO) -> void:
		if _dead or health == null:
			return
		health.apply_damage(amount, clampi(element, 0, 5) as DamageTypes.Element, self)

	func _physics_process(delta: float) -> void:
		if _dead or not is_inside_tree():
			return
		_flash_t += delta * 12.0
		if _flash_light != null:
			_flash_light.light_energy = (4.5 if sin(_flash_t) > 0.0 else 0.5) * (1.0 if CombatJuice.is_high_quality() else 0.5)
		for i in range(_legs.size()):
			_legs[i].rotation.x = sin(_flash_t * 1.2 + float(i) * 1.5) * 0.45

		if _stun_timer > 0.0:
			_stun_timer = maxf(0.0, _stun_timer - delta)
			rotation.y += delta * 5.0
			velocity.y -= 20.0 * delta
			move_and_slide()
			return

		var player := get_tree().get_first_node_in_group("player") as Node3D
		if player == null or not is_instance_valid(player):
			return
		var diff := player.global_position - global_position
		var horiz := Vector3(diff.x, 0.0, diff.z)
		if horiz.length() > 1.8:
			var dir := horiz.normalized()
			velocity.x = dir.x * 6.4
			velocity.z = dir.z * 6.4
			rotation.y = atan2(-dir.x, -dir.z)
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			_attack_cd -= delta
			if _attack_cd <= 0.0:
				_attack_cd = 1.2
				if player.has_method("receive_damage"):
					player.call("receive_damage", 10.0)

		_hop_timer -= delta
		if is_on_floor() and _hop_timer <= 0.0:
			_hop_timer = randf_range(0.9, 1.5)
			velocity.y = 7.5
		else:
			velocity.y -= 20.0 * delta
		move_and_slide()

	func _on_died(_owner_node: Node, _killer: Node) -> void:
		if _dead:
			return
		_dead = true
		var parent := get_tree().current_scene
		if parent != null and LootPickupScene != null:
			for _i in range(2):
				var pickup := LootPickupScene.instantiate() as CoreLootPickup
				if pickup != null:
					var w := ProceduralWeaponGenerator.generate()
					w.rarity = ProceduralWeaponData.Rarity.EPIC if randf() < 0.65 else ProceduralWeaponData.Rarity.LEGENDARY
					pickup.weapon = w
					parent.add_child(pickup)
					pickup.global_position = global_position + Vector3(randf_range(-1.8, 1.8), 1.0, randf_range(-1.8, 1.8))
		var sm := get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method("add_scrap_parts"):
			sm.call("add_scrap_parts", 45)
		var codex := get_tree().get_first_node_in_group("codex_achievements")
		if codex != null and codex.has_method("record_mimic_scrapped"):
			codex.call("record_mimic_scrapped")
		queue_free()
