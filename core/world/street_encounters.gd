class_name StreetEncounters
extends Node3D

## Emergent, replayable roadside sandbox events across all 50 US states.
## Max 1 active at a time on a 45-90s cooldown, announced via HUD comms toast
## and minimap marker:
##   1) Megacorp Supply Convoy (moving armored hauler + 2 escort drones)
##   2) Roadside Shakedown (2-3 enforcers cornering a civilian by a stalled car)
##   3) Roadblock Ambush (sparking patrol cruiser + hostile drones + data cache)
##   4) Smuggler Drop Pod (timed rogue crate with glowing beacon + corp squad)

const TrafficVehicleScript = preload("res://core/vehicles/traffic_vehicle.gd")
const EnemyBaseScript = preload("res://core/enemies/enemy_base.gd")
const HackableTerminalScript = preload("res://core/world/hackable_terminal.gd")
const LootCrateScript = preload("res://core/world/loot_crate.gd")
const LootPickupScene: PackedScene = preload("res://core/combat/loot_pickup.tscn")
const StateMapBuilderScript = preload("res://core/world/state_map_builder.gd")
const GLBModelLoaderScript = preload("res://core/world/glb_model_loader.gd")

const JERSEY_BARRIER_GLB_PATH: String = "res://packs/base_campaign/assets/models/props_and_units/prop_concrete_jersey_barrier.glb"

const MAX_ACTIVE_ENCOUNTERS: int = 1
const INITIAL_WARMUP_MIN: float = 60.0
const INITIAL_WARMUP_MAX: float = 95.0
const COOLDOWN_MIN: float = 45.0
const COOLDOWN_MAX: float = 90.0

var active_hub_id: String = ""
var megacorp_name: String = "OmniSynergy Dynamics"
var anchor_y: float = 0.0

var _active: bool = false
var _road_loops: Array = []
var _cooldown_timer: float = 60.0
var _active_encounters: Array[Dictionary] = []
var _serial: int = 0
var _last_type_idx: int = -1


func _ready() -> void:
	add_to_group("street_encounters")


func start_for_hub(hub_id: String, road_loops: Array, p_megacorp: String, p_anchor_y: float = 0.0) -> void:
	clear_all()
	active_hub_id = hub_id
	megacorp_name = p_megacorp if not p_megacorp.is_empty() else "OmniSynergy Dynamics"
	anchor_y = p_anchor_y
	_road_loops = _extract_loops(road_loops, hub_id, p_anchor_y)
	_active = not _road_loops.is_empty()
	_cooldown_timer = randf_range(INITIAL_WARMUP_MIN, INITIAL_WARMUP_MAX)


func clear_all() -> void:
	_active = false
	for enc in _active_encounters:
		var root_node: Node = enc.get("root", null) as Node
		if root_node != null and is_instance_valid(root_node):
			for child in root_node.get_children():
				if child.has_method("is_mounted") and bool(child.call("is_mounted")) and child.has_method("force_dismount"):
					child.call("force_dismount")
			root_node.queue_free()
	_active_encounters.clear()
	for child in get_children():
		if is_instance_valid(child):
			child.queue_free()
	_road_loops.clear()
	active_hub_id = ""


func get_active_encounter_count() -> int:
	return _active_encounters.size()


func _is_mission_or_heist_active() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	var scene := tree.current_scene
	if scene != null:
		if scene.has_method("is_governor_mission_active") and bool(scene.call("is_governor_mission_active")):
			return true
		if scene.has_method("is_heist_active") and bool(scene.call("is_heist_active")):
			return true
		var mm := scene.get_node_or_null("MissionManager")
		if mm != null and is_instance_valid(mm):
			var mm_hub: Variant = mm.get("active_hub_id")
			if mm_hub is String and not (mm_hub as String).is_empty():
				return true
		var hm_child := scene.get_node_or_null("HeistManager")
		if hm_child != null and is_instance_valid(hm_child) and bool(hm_child.get("is_active")):
			return true
	var hm := tree.get_first_node_in_group("heist_manager")
	if hm != null and is_instance_valid(hm) and bool(hm.get("is_active")):
		return true
	return false


func _is_auto_spawn_blocked() -> bool:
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
		var th := scene.get_node_or_null("TutorialHUD")
		if th != null and is_instance_valid(th) and bool(th.get("is_active")):
			return true
	if tree.get_first_node_in_group("tutorial_aggro_paused") != null:
		return true
	return _is_mission_or_heist_active()


func trigger_random_encounter() -> bool:
	if not _active or _active_encounters.size() >= MAX_ACTIVE_ENCOUNTERS or _road_loops.is_empty():
		return false
	if _is_mission_or_heist_active():
		return false
	var type_idx := randi() % 4
	if type_idx == _last_type_idx:
		type_idx = (type_idx + 1) % 4
	_last_type_idx = type_idx
	match type_idx:
		0: return _spawn_supply_convoy()
		1: return _spawn_roadside_shakedown()
		2: return _spawn_roadblock_ambush()
		_: return _spawn_smuggler_drop_pod()


func _extract_loops(raw_loops: Array, hub_id: String, p_anchor_y: float) -> Array:
	var out: Array = []
	for entry in raw_loops:
		if entry is Array and (entry as Array).size() >= 4:
			var pts: Array[Vector3] = []
			for p in (entry as Array):
				if p is Vector3:
					pts.append(p as Vector3)
			if pts.size() >= 4:
				out.append(pts)
	if out.is_empty():
		var fallback: Array[Vector3] = []
		for i in range(16):
			var a := (TAU * float(i)) / 16.0
			var x := cos(a) * 62.0
			var z := sin(a) * 62.0 - 10.0
			var y := StateMapBuilderScript.sample_terrain_height(x, z, hub_id) if not hub_id.is_empty() else p_anchor_y
			fallback.append(Vector3(x, y, z))
		out.append(fallback)
	return out


func _process(delta: float) -> void:
	if not _active:
		return

	_tick_active_encounters(delta)

	if _active_encounters.size() >= MAX_ACTIVE_ENCOUNTERS:
		return
	if _is_auto_spawn_blocked():
		return

	_cooldown_timer -= delta
	if _cooldown_timer <= 0.0:
		_cooldown_timer = randf_range(COOLDOWN_MIN, COOLDOWN_MAX)
		trigger_random_encounter()


func _tick_active_encounters(delta: float) -> void:
	var i := _active_encounters.size() - 1
	while i >= 0:
		var enc: Dictionary = _active_encounters[i]
		var enc_type := str(enc.get("type", ""))
		var done := bool(enc.get("completed", false))
		var root_node := enc.get("root", null) as Node3D

		if root_node == null or not is_instance_valid(root_node):
			_active_encounters.remove_at(i)
			i -= 1
			continue

		if done:
			var cleanup_t := float(enc.get("cleanup_timer", 6.0)) - delta
			enc["cleanup_timer"] = cleanup_t
			_active_encounters[i] = enc
			if cleanup_t <= 0.0:
				root_node.queue_free()
				_active_encounters.remove_at(i)
			i -= 1
			continue

		match enc_type:
			"convoy":
				_update_convoy_encounter(enc, delta)
			"shakedown":
				_update_shakedown_encounter(enc)
			"roadblock":
				_update_roadblock_encounter(enc)
			"smuggler_drop":
				_update_smuggler_encounter(enc, delta)

		_active_encounters[i] = enc
		i -= 1


func _pick_roadside_spot() -> Dictionary:
	var loop_pts: Array[Vector3] = _road_loops[randi() % _road_loops.size()]
	var player := get_tree().get_first_node_in_group("player") as Node3D if get_tree() != null else null
	var ppos := player.global_position if (player != null and is_instance_valid(player)) else Vector3.ZERO
	var chosen_idx := randi() % loop_pts.size()
	for _attempt in range(10):
		var idx := randi() % loop_pts.size()
		var d := loop_pts[idx].distance_to(ppos)
		if d >= 28.0 and d <= 125.0:
			chosen_idx = idx
			break
	var pt := loop_pts[chosen_idx]
	var next_pt := loop_pts[posmod(chosen_idx + 1, loop_pts.size())]
	var fwd := next_pt - pt
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.01 else Vector3.FORWARD
	pt.y = StateMapBuilderScript.sample_terrain_height(pt.x, pt.z, active_hub_id)
	return {"pos": pt, "fwd": fwd, "loop": loop_pts, "index": chosen_idx}


func _create_minimap_marker(parent: Node3D, world_pos: Vector3, label: String, color: Color) -> Node3D:
	var marker := Node3D.new()
	marker.name = "EncounterMarker_%s" % label
	marker.add_to_group("objectives")
	marker.position = world_pos - parent.global_position if parent.is_inside_tree() else world_pos

	var beacon := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.25
	cyl.bottom_radius = 0.25
	cyl.height = 14.0
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(color.r, color.g, color.b, 0.28)
	bmat.emission_enabled = true
	bmat.emission = color
	bmat.emission_energy_multiplier = 2.6
	cyl.material = bmat
	beacon.mesh = cyl
	beacon.position = Vector3(0.0, 7.0, 0.0)
	marker.add_child(beacon)
	parent.add_child(marker)
	return marker


func _spawn_corp_enemy(parent: Node3D, pos: Vector3, is_enforcer: bool, aggro_now: bool = false, role_id: String = "") -> Node3D:
	var pal := TrafficVehicleScript.get_megacorp_palette(megacorp_name)
	var unit := EnemyBaseScript.new()
	var resolved_role := role_id if not role_id.is_empty() else ("corp_heavy_riot" if is_enforcer else "corp_sniper_drone")
	unit.name = "Encounter_%s" % resolved_role
	unit.enemy_id = resolved_role
	unit.faction = "HOSTILE"
	unit.body_color = pal["accent"] as Color
	unit.max_bio = 120.0 if is_enforcer else 78.0
	unit.max_shield = 42.0 if is_enforcer else 26.0
	unit.max_armor = 30.0 if is_enforcer else 0.0
	unit.move_speed = 7.2 if resolved_role == "cyber_hound" else (4.6 if is_enforcer else 6.0)
	unit.body_height = 1.05 if resolved_role == "cyber_hound" else (1.88 if is_enforcer else 1.25)
	unit.body_radius = 0.38 if resolved_role == "cyber_hound" else (0.50 if is_enforcer else 0.42)
	if aggro_now:
		unit.set("_aggro_forced", true)
		unit.set("_spawn_aggro_delay", 0.0)
	parent.add_child(unit)
	unit.global_position = pos
	return unit


func _announce(msg: String) -> void:
	if get_tree() != null:
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", msg, 4.4)
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("ai_log_message"):
		sb.ai_log_message.emit(msg)


func _grant_rewards(xp: int, credits: int, drop_pos: Vector3, drop_weapon: bool) -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if sm.has_method("add_xp"):
			sm.call("add_xp", xp)
		if sm.has_method("add_credits"):
			sm.call("add_credits", credits)
	if drop_weapon and LootPickupScene != null:
		var pickup := LootPickupScene.instantiate() as Node3D
		if pickup != null:
			var w := ProceduralWeaponGenerator.generate()
			if w != null:
				w.rarity = ProceduralWeaponData.Rarity.LEGENDARY if randf() < 0.35 else ProceduralWeaponData.Rarity.EPIC
				pickup.set("weapon", w)
			add_child(pickup)
			pickup.global_position = drop_pos + Vector3(0.0, 0.35, 0.0)


func _is_enemy_alive(node: Variant) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var n := node as Node
	if n.get("_dead") != null and bool(n.get("_dead")):
		return false
	return true


# ---------------------------------------------------------------------------
# 1) Megacorp Supply Convoy
# ---------------------------------------------------------------------------

func _spawn_supply_convoy() -> bool:
	var spot := _pick_roadside_spot()
	var loop_pts: Array[Vector3] = spot["loop"]
	var start_idx: int = int(spot["index"])
	var spawn_pos: Vector3 = spot["pos"]
	var fwd: Vector3 = spot["fwd"]

	_serial += 1
	var enc_root := Node3D.new()
	enc_root.name = "Encounter_SupplyConvoy_%d" % _serial
	add_child(enc_root)

	var hauler := TrafficVehicleScript.new()
	hauler.name = "ConvoySupplyHauler"
	hauler.is_encounter_unit = true
	hauler.configure(TrafficVehicleScript.Archetype.HAULER, megacorp_name, active_hub_id, loop_pts, posmod(start_idx + 1, loop_pts.size()), 1, 0.0, false)
	enc_root.add_child(hauler)
	hauler.global_position = spawn_pos + Vector3(0.0, 0.5, 0.0)
	hauler.rotation.y = atan2(-fwd.x, -fwd.z)

	var escorts: Array[Node3D] = []
	for side in [-4.5, 4.5]:
		var right_n := fwd.cross(Vector3.UP).normalized()
		var drone := _spawn_corp_enemy(enc_root, spawn_pos + right_n * side + Vector3(0.0, 2.8, 0.0), false, false)
		escorts.append(drone)

	var marker := _create_minimap_marker(hauler, hauler.global_position, "Convoy", Color(1.0, 0.72, 0.14))
	var pal := TrafficVehicleScript.get_megacorp_palette(megacorp_name)
	_announce("COMMS: %s Supply Convoy spotted! Hijack or destroy the hauler for high-tier loot." % str(pal["short"]))

	_active_encounters.append({
		"type": "convoy",
		"root": enc_root,
		"hauler": hauler,
		"escorts": escorts,
		"marker": marker,
		"completed": false,
		"rewarded": false,
		"cleanup_timer": 10.0,
	})
	return true


func _update_convoy_encounter(enc: Dictionary, delta: float) -> void:
	var hauler := enc.get("hauler", null) as Node3D
	if hauler == null or not is_instance_valid(hauler) or (hauler.has_method("is_dead") and bool(hauler.call("is_dead"))):
		if not bool(enc.get("rewarded", false)):
			enc["rewarded"] = true
			_announce("COMMS: Convoy neutralized — bonus +180 XP & +140 CR transferred!")
			var drop_p := hauler.global_position if (hauler != null and is_instance_valid(hauler)) else global_position
			_grant_rewards(180, 140, drop_p, false)
			var sb_c := get_node_or_null("/root/SignalBus")
			if sb_c != null and sb_c.has_signal("objective_event"):
				sb_c.objective_event.emit("convoy_destroyed", active_hub_id, PackedStringArray(["convoy", megacorp_name]), self)
		enc["completed"] = true
		return

	if hauler.has_method("is_hijacked") and bool(hauler.call("is_hijacked")) and not bool(enc.get("rewarded", false)):
		enc["rewarded"] = true
		if hauler.has_method("drop_cargo_loot"):
			hauler.call("drop_cargo_loot", hauler.global_position + Vector3(0.0, 0.4, 3.8))
		_grant_rewards(180, 140, hauler.global_position, false)
		_announce("COMMS: Convoy hijacked! Corp cargo stashed (+180 XP, +140 CR).")
		var marker := enc.get("marker", null) as Node3D
		if marker != null and is_instance_valid(marker):
			marker.queue_free()
		enc["completed"] = true
		return

	# Keep escort drones tracking alongside the moving hauler.
	var escorts: Array = enc.get("escorts", [])
	for j in range(escorts.size()):
		var d := escorts[j] as Node3D
		if _is_enemy_alive(d):
			var side := -5.0 if j == 0 else 5.0
			var target := hauler.global_position + hauler.transform.basis.x * side + Vector3(0.0, 2.8, 0.0)
			if d.global_position.distance_to(target) > 9.0:
				d.global_position = d.global_position.move_toward(target, 10.5 * delta)


# ---------------------------------------------------------------------------
# 2) Roadside Shakedown
# ---------------------------------------------------------------------------

func _spawn_roadside_shakedown() -> bool:
	var spot := _pick_roadside_spot()
	var pos: Vector3 = spot["pos"]
	var fwd: Vector3 = spot["fwd"]

	_serial += 1
	var enc_root := Node3D.new()
	enc_root.name = "Encounter_RoadsideShakedown_%d" % _serial
	add_child(enc_root)

	var car := TrafficVehicleScript.new()
	car.name = "StalledCivilianCar"
	car.is_encounter_unit = true
	car.configure(TrafficVehicleScript.Archetype.CIVILIAN, megacorp_name, active_hub_id, [], 0, 1, 0.0, false)
	enc_root.add_child(car)
	car.global_position = pos + Vector3(0.0, 0.3, 0.0)
	car.rotation.y = atan2(-fwd.x, -fwd.z) + deg_to_rad(18.0)
	car.set_stalled(true, true)

	var civ := Node3D.new()
	civ.name = "CorneredCivilian"
	enc_root.add_child(civ)
	var civ_pos := pos + fwd.cross(Vector3.UP).normalized() * 3.8
	civ_pos.y = StateMapBuilderScript.sample_terrain_height(civ_pos.x, civ_pos.z, active_hub_id)
	civ.global_position = civ_pos
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.25
	cap.height = 1.2
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.24, 0.72, 0.56)
	cap.material = bmat
	body.mesh = cap
	body.position = Vector3(0.0, 0.8, 0.0)
	civ.add_child(body)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.20
	sph.height = 0.40
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.84, 0.68, 0.56)
	sph.material = hmat
	head.mesh = sph
	head.position = Vector3(0.0, 1.58, 0.0)
	civ.add_child(head)

	var enforcers: Array[Node3D] = []
	var count := randi_range(2, 3)
	for i in range(count):
		var ang := (TAU * float(i)) / float(count)
		var epos := civ_pos + Vector3(cos(ang) * 4.2, 0.0, sin(ang) * 4.2)
		epos.y = StateMapBuilderScript.sample_terrain_height(epos.x, epos.z, active_hub_id) + 0.95
		enforcers.append(_spawn_corp_enemy(enc_root, epos, true, false))

	var marker := _create_minimap_marker(enc_root, civ_pos, "Shakedown", Color(1.0, 0.42, 0.16))
	_announce("COMMS: Roadside Shakedown! Rescue the civilian from megacorp enforcers nearby.")

	_active_encounters.append({
		"type": "shakedown",
		"root": enc_root,
		"enemies": enforcers,
		"civilian": civ,
		"civ_pos": civ_pos,
		"marker": marker,
		"completed": false,
		"cleanup_timer": 8.0,
	})
	return true


func _update_shakedown_encounter(enc: Dictionary) -> void:
	var enemies: Array = enc.get("enemies", [])
	var alive := 0
	for e in enemies:
		if _is_enemy_alive(e):
			alive += 1
	if alive == 0:
		enc["completed"] = true
		var civ_pos: Vector3 = enc.get("civ_pos", global_position)
		_grant_rewards(120, 95, civ_pos, false)
		_announce("[CITIZEN RADIO] Thanks for pulling those goons off me! Sending +95 CR & +120 XP.")
		var sb_r := get_node_or_null("/root/SignalBus")
		if sb_r != null and sb_r.has_signal("objective_event"):
			sb_r.objective_event.emit("civilian_rescued", active_hub_id, PackedStringArray(["rescue", megacorp_name]), self)
		var marker := enc.get("marker", null) as Node3D
		if marker != null and is_instance_valid(marker):
			marker.queue_free()


# ---------------------------------------------------------------------------
# 3) Roadblock Ambush
# ---------------------------------------------------------------------------

func _spawn_roadblock_ambush() -> bool:
	var spot := _pick_roadside_spot()
	var pos: Vector3 = spot["pos"]
	var fwd: Vector3 = spot["fwd"]
	var right_n := fwd.cross(Vector3.UP).normalized()

	_serial += 1
	var enc_root := Node3D.new()
	enc_root.name = "Encounter_RoadblockAmbush_%d" % _serial
	add_child(enc_root)

	var cruiser := TrafficVehicleScript.new()
	cruiser.name = "RoadblockCruiser"
	cruiser.is_encounter_unit = true
	cruiser.configure(TrafficVehicleScript.Archetype.PATROL, megacorp_name, active_hub_id, [], 0, 1, 0.0, false)
	enc_root.add_child(cruiser)
	cruiser.global_position = pos + Vector3(0.0, 0.35, 0.0)
	cruiser.rotation.y = atan2(-right_n.x, -right_n.z)
	cruiser.set_stalled(true, true)

	# Concrete hazard barriers flanking the roadblock cruiser (Pack H GLB with procedural fallback).
	var has_jersey_glb := ResourceLoader.exists(JERSEY_BARRIER_GLB_PATH)
	for side_v in [-3.8, 3.8]:
		var side := float(side_v)
		var b_pos: Vector3 = pos + right_n * side
		b_pos.y = StateMapBuilderScript.sample_terrain_height(b_pos.x, b_pos.z, active_hub_id)
		var bar := StaticBody3D.new()
		bar.position = b_pos + Vector3(0.0, 0.0 if has_jersey_glb else 0.6, 0.0)
		bar.rotation.y = atan2(-fwd.x, -fwd.z)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.8, 1.2, 0.7)
		cs.shape = bs
		if has_jersey_glb:
			cs.position = Vector3(0.0, 0.6, 0.0)
		bar.add_child(cs)
		var spawned_glb := false
		if has_jersey_glb:
			var barrier_model := GLBModelLoaderScript.load_glb(JERSEY_BARRIER_GLB_PATH)
			if barrier_model != null:
				GLBModelLoaderScript.auto_scale_and_ground_footprint(barrier_model, 1.2, 2.9, true)
				bar.add_child(barrier_model)
				spawned_glb = true
		if not spawned_glb:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(2.8, 1.2, 0.7)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.28, 0.30, 0.34)
			bm.material = mat
			mi.mesh = bm
			bar.add_child(mi)
		enc_root.add_child(bar)

	var cache_pos := pos - fwd * 3.8
	cache_pos.y = StateMapBuilderScript.sample_terrain_height(cache_pos.x, cache_pos.z, active_hub_id)

	var drones: Array[Node3D] = []
	for i in range(3):
		var ang := (TAU * float(i)) / 3.0
		var dpos := pos + Vector3(cos(ang) * 5.2, 2.5, sin(ang) * 5.2)
		dpos.y = StateMapBuilderScript.sample_terrain_height(dpos.x, dpos.z, active_hub_id) + 2.4
		drones.append(_spawn_corp_enemy(enc_root, dpos, false, false))

	var marker := _create_minimap_marker(enc_root, pos, "Roadblock", Color(1.0, 0.22, 0.28))
	_announce("COMMS: Roadblock Ambush ahead! Clear the drone squad to unlock their data cache.")

	_active_encounters.append({
		"type": "roadblock",
		"root": enc_root,
		"enemies": drones,
		"cache_pos": cache_pos,
		"marker": marker,
		"completed": false,
		"cleanup_timer": 30.0,
	})
	return true


func _update_roadblock_encounter(enc: Dictionary) -> void:
	var enemies: Array = enc.get("enemies", [])
	var alive := 0
	for e in enemies:
		if _is_enemy_alive(e):
			alive += 1
	if alive == 0:
		enc["completed"] = true
		var enc_root := enc.get("root", null) as Node3D
		var cache_pos: Vector3 = enc.get("cache_pos", global_position)
		if enc_root != null and is_instance_valid(enc_root):
			var term := HackableTerminalScript.new()
			term.name = "RoadblockDataCache"
			term.hack_duration = 8.0
			term.xp_reward = 160
			term.credit_reward = 115
			term.wave_min = 0
			term.wave_max = 0
			enc_root.add_child(term)
			term.global_position = cache_pos
		_announce("COMMS: Roadblock cleared! Data cache unlocked for hacking.")
		var marker := enc.get("marker", null) as Node3D
		if marker != null and is_instance_valid(marker):
			marker.queue_free()


# ---------------------------------------------------------------------------
# 4) Smuggler Drop Pod
# ---------------------------------------------------------------------------

func _spawn_smuggler_drop_pod() -> bool:
	var spot := _pick_roadside_spot()
	var right_n: Vector3 = (spot["fwd"] as Vector3).cross(Vector3.UP).normalized()
	var drop_pos: Vector3 = (spot["pos"] as Vector3) + right_n * 8.5
	drop_pos.y = StateMapBuilderScript.sample_terrain_height(drop_pos.x, drop_pos.z, active_hub_id)

	_serial += 1
	var enc_root := Node3D.new()
	enc_root.name = "Encounter_SmugglerDrop_%d" % _serial
	add_child(enc_root)

	var crate := LootCrateScript.new()
	crate.name = "SmugglerDropCrate"
	enc_root.add_child(crate)
	crate.global_position = drop_pos

	var marker := _create_minimap_marker(enc_root, drop_pos, "SmugglerDrop", Color(0.18, 0.94, 1.0))

	var drones: Array[Node3D] = []
	for i in range(2):
		var ang := randf() * TAU
		var dpos := drop_pos + Vector3(cos(ang) * 14.0, 2.8, sin(ang) * 14.0)
		dpos.y = StateMapBuilderScript.sample_terrain_height(dpos.x, dpos.z, active_hub_id) + 2.6
		drones.append(_spawn_corp_enemy(enc_root, dpos, false, false))

	_announce("COMMS: Smuggler Drop Pod landed roadside! Grab the crate before corp drones confiscate it (50s).")

	var enc := {
		"type": "smuggler_drop",
		"root": enc_root,
		"crate": crate,
		"drones": drones,
		"drop_pos": drop_pos,
		"marker": marker,
		"time_left": 50.0,
		"completed": false,
		"cleanup_timer": 8.0,
	}
	crate.opened.connect(func(_c: Node3D) -> void:
		if not bool(enc.get("completed", false)):
			enc["completed"] = true
			_grant_rewards(130, 110, drop_pos, false)
			_announce("COMMS: Rogue smuggler cache secured! (+130 XP, +110 CR)")
			if marker != null and is_instance_valid(marker):
				marker.queue_free()
	)
	_active_encounters.append(enc)
	return true


func _update_smuggler_encounter(enc: Dictionary, delta: float) -> void:
	var time_left := float(enc.get("time_left", 0.0)) - delta
	enc["time_left"] = time_left
	var drop_pos: Vector3 = enc.get("drop_pos", global_position)

	var drones: Array = enc.get("drones", [])
	for d in drones:
		if _is_enemy_alive(d):
			var dn := d as Node3D
			var target := drop_pos + Vector3(0.0, 2.2, 0.0)
			if dn.global_position.distance_to(target) > 4.5:
				dn.global_position = dn.global_position.move_toward(target, 3.2 * delta)

	if time_left <= 0.0:
		enc["completed"] = true
		var crate := enc.get("crate", null) as Node3D
		if crate != null and is_instance_valid(crate):
			crate.queue_free()
		var marker := enc.get("marker", null) as Node3D
		if marker != null and is_instance_valid(marker):
			marker.queue_free()
		_announce("COMMS: Smuggler drop pod expired — corp drones confiscated the stash.")
