extends SceneTree

## Autonomous Playtest Bot for GattoGadot (6 real gameplay scenarios).
## Run with: godot --path . --script tests/qa/qa_playtest_bot.gd -- --out-dir <dir>
## Headless: godot --headless --path . --script tests/qa/qa_playtest_bot.gd -- --out-dir <dir>

const MAIN_MENU_SCENE_PATH: String = "res://core/ui/main_menu.tscn"
const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const TRAFFIC_VEHICLE_SCRIPT = preload("res://core/vehicles/traffic_vehicle.gd")
const STATE_MAP_BUILDER_SCRIPT = preload("res://core/world/state_map_builder.gd")
const DOOR_TRIGGER_SCRIPT = preload("res://core/world/building_door_trigger.gd")
const ENEMY_BASE_SCRIPT = preload("res://core/enemies/enemy_base.gd")

const TARGET_SIZE: Vector2i = Vector2i(1920, 1080)
const START_HUB_ID: String = "tampa_bay_node"       # FL
const SECOND_HUB_ID: String = "louisville_derby_forge"  # KY
const FPS_THRESHOLD: float = 55.0

var _started: bool = false
var _out_dir: String = ""
var _shot_dir: String = ""
var _report_json_path: String = ""
var _results: Array[Dictionary] = []
var _failure_shots: Array[String] = []
var _passed: int = 0
var _failed: int = 0


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_parse_args()
	_run_async()
	return false


func _parse_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--out-dir" and i + 1 < args.size():
			_out_dir = args[i + 1]
		elif args[i] == "--report-json" and i + 1 < args.size():
			_report_json_path = args[i + 1]
	if _out_dir.is_empty():
		var ts := Time.get_datetime_string_from_system(false, true).replace(":", "").replace("-", "").replace(" ", "_")
		_out_dir = OS.get_environment("HOME").path_join("qa_reports").path_join(ts)
	_shot_dir = _out_dir.path_join("screenshots")
	if _report_json_path.is_empty():
		_report_json_path = _out_dir.path_join("playtest_results.json")


func _record(scenario: String, check_name: String, ok: bool, detail: String = "", fail_slug: String = "") -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		if not fail_slug.is_empty():
			_capture_failure_screenshot(fail_slug)
	_results.append({
		"scenario": scenario,
		"name": check_name,
		"status": "PASS" if ok else "FAIL",
		"detail": detail,
	})


func _capture_failure_screenshot(step_slug: String) -> void:
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	var clean_slug := step_slug.to_lower().replace(" ", "_").replace("/", "_")
	var fname := "fail_%s.png" % clean_slug
	var full_path := _shot_dir.path_join(fname)
	if DisplayServer.get_name() == "headless":
		return
	var tex := root.get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img != null and not img.is_empty() and img.save_png(full_path) == OK:
		_failure_shots.append(fname)
		print("[FAIL-SHOT] Saved %s" % full_path)


func _release_all_inputs() -> void:
	for act in ["move_forward", "move_back", "move_left", "move_right", "sprint", "fire", "alt_fire", "ui_accept", "interact", "dash"]:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			Input.action_release(act)


func _run_async() -> void:
	print("=== GattoGadot Autonomous Playtest Bot ===")
	DirAccess.make_dir_recursive_absolute(_shot_dir)

	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = TARGET_SIZE
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(TARGET_SIZE)

	var host: Node = await _scenario_1_menu_to_world()
	if host != null and is_instance_valid(host):
		var player := host.get_node_or_null("Player") as CharacterBody3D
		if player != null:
			await _scenario_2_kinetic_parkour(player)
			await _scenario_3_combat_and_cover(host, player)
			await _scenario_4_signs_and_buildings(host, player)
			await _scenario_5_highway_driving(host, player)
		await _scenario_6_state_transition(host)
		_release_all_inputs()
		if current_scene == host:
			current_scene = null
		host.queue_free()
		await _wait_frames(3)
	else:
		_release_all_inputs()

	_print_summary()
	_write_report_json()
	quit(0 if _failed == 0 else 1)


# ------------------------------------------------------------------------------
# Scenario 1: Menu-to-World Flow
# ------------------------------------------------------------------------------

func _scenario_1_menu_to_world() -> Node:
	var scenario := "1. Menu-to-World"
	var mm_scene := load(MAIN_MENU_SCENE_PATH) as PackedScene
	if mm_scene == null:
		_record(scenario, "Load main_menu.tscn", false, "Missing scene", "s1_menu_load")
		return null

	var mm := mm_scene.instantiate() as Control
	root.add_child(mm)
	await _wait_frames(6)

	var total_btns := 0
	var clickable_btns := 0
	var unclickable_names: Array[String] = []
	var stack: Array[Node] = [mm]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button and (n as Button).is_visible_in_tree():
			var btn := n as Button
			total_btns += 1
			var is_save_dependent := btn.text in ["Continue", "Load Game"]
			if not btn.disabled or is_save_dependent:
				clickable_btns += 1
			else:
				unclickable_names.append(btn.text)
		for c in n.get_children():
			stack.append(c)

	var btns_ok := total_btns >= 8 and unclickable_names.is_empty()
	_record(scenario, "MainMenu buttons clickable", btns_ok, "clickable=%d/%d blocked=%s" % [clickable_btns, total_btns, str(unclickable_names)], "s1_menu_buttons")

	mm.queue_free()
	await _wait_frames(2)

	var save_mgr := root.get_node_or_null("/root/SaveManager")
	if save_mgr != null:
		save_mgr.set("pending_start_mode", "normal")
		save_mgr.set("pending_starting_hub_id", START_HUB_ID)

	var main_scene := load(MAIN_SCENE_PATH) as PackedScene
	if main_scene == null:
		_record(scenario, "Load main.tscn", false, "Missing scene", "s1_main_load")
		return null

	var host := main_scene.instantiate()
	root.add_child(host)
	current_scene = host
	await _wait_frames(15)
	if str(host.get("_active_hub_id")) != START_HUB_ID and host.has_method("_perform_fast_travel"):
		host.call("_perform_fast_travel", START_HUB_ID, Vector2.ZERO, false)
		await _wait_frames(15)
	await _wait_physics_frames(10)

	var player := host.get_node_or_null("Player") as CharacterBody3D
	var hud := host.get_node_or_null("CombatHUD") as CanvasLayer
	var on_pad := false
	var pos_str := "missing"
	if player != null:
		var p := player.global_position
		pos_str = "(%.1f, %.1f, %.1f) floor=%s" % [p.x, p.y, p.z, str(player.is_on_floor())]
		on_pad = absf(p.x) < 18.0 and absf(p.z) < 18.0 and p.y > -3.0

	var hud_ok := hud != null and hud.visible
	var is_headless := DisplayServer.get_name() == "headless"
	var mouse_ok := is_headless or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var spawn_ok := player != null and on_pad and hud_ok and mouse_ok
	_record(
		scenario,
		"Spawn grounded in FL + HUD + mouse",
		spawn_ok,
		"pos=%s hud=%s mouse=%d headless=%s" % [pos_str, str(hud_ok), Input.mouse_mode, str(is_headless)],
		"s1_spawn"
	)
	return host


# ------------------------------------------------------------------------------
# Scenario 2: Active Kinetic Parkour & Stuck Detection
# ------------------------------------------------------------------------------

func _scenario_2_kinetic_parkour(player: CharacterBody3D) -> void:
	var scenario := "2. Kinetic Parkour"
	var start_pos := player.global_position
	var start_xz := Vector2(start_pos.x, start_pos.z)
	var min_y := start_pos.y

	# Aim down an open corridor (+Z slightly right to avoid governor at (0, _, -4.2))
	player.rotation.y = deg_to_rad(180.0)
	var head := player.get_node_or_null("Head") as Node3D
	if head != null:
		head.rotation.x = 0.0

	# Toggle 3rd-person POV (F4) and swap shoulder (F6)
	if player.has_method("set_camera_mode"):
		player.call("set_camera_mode", 1, false, true)
	if player.has_method("toggle_camera_shoulder"):
		player.call("toggle_camera_shoulder")

	Input.action_press("move_forward")
	Input.action_press("sprint")

	var steps_total := 240  # ~4s of simulated physics at 60Hz
	var total_path := 0.0
	var prev_xz := start_xz
	for step in range(steps_total):
		if step == 45 and player.has_method("_start_slide"):
			player.call("_start_slide", -player.global_transform.basis.z, Vector2(0.0, -1.0))
		if step == 60:
			Input.action_press("ui_accept")
		elif step == 64:
			Input.action_release("ui_accept")
		elif step == 82:
			# Double-jump mid-air
			Input.action_press("ui_accept")
		elif step == 86:
			Input.action_release("ui_accept")
		elif step == 140 and player.has_method("_start_slide"):
			player.call("_start_slide", -player.global_transform.basis.z, Vector2(0.0, -1.0))
		elif step == 152:
			Input.action_press("ui_accept")
		elif step == 156:
			Input.action_release("ui_accept")

		await physics_frame
		var cur_p := player.global_position
		var cur_xz := Vector2(cur_p.x, cur_p.z)
		total_path += cur_xz.distance_to(prev_xz)
		prev_xz = cur_xz
		min_y = minf(min_y, cur_p.y)

	_release_all_inputs()
	var end_xz := Vector2(player.global_position.x, player.global_position.z)
	var net_disp := end_xz.distance_to(start_xz)
	var travel_disp := maxf(net_disp, total_path)
	var disp_ok := travel_disp >= 25.0
	_record(scenario, "Displacement >= 25m (no stuck)", disp_ok, "net=%.1fm path=%.1fm" % [net_disp, total_path], "s2_parkour_stuck")

	var ground_ok := min_y > -20.0
	_record(scenario, "Never fell through terrain (Y > -20)", ground_ok, "min_y=%.2f" % min_y, "s2_parkour_fall")

	var bv := player.get("_body_visual") as Node3D
	var bone_ok := false
	var bone_detail := "body_visual missing"
	if bv != null:
		var using_glb := bool(bv.call("is_using_glb")) if bv.has_method("is_using_glb") else false
		var wmount := bv.get("world_weapon_mount") as Node3D
		if using_glb:
			var parent_bone := wmount != null and (wmount.get_parent() is BoneAttachment3D)
			var attached := bool(bv.call("is_weapon_attached_to_bone")) if bv.has_method("is_weapon_attached_to_bone") else false
			bone_ok = parent_bone and attached
			bone_detail = "using_glb=true parent_is_bone=%s bone=%s" % [str(parent_bone), str(bv.call("get_attached_bone_name"))]
		else:
			bone_ok = wmount != null
			bone_detail = "using_glb=false mount=%s" % str(wmount != null)
	_record(scenario, "Weapon stays on rigged right hand", bone_ok, bone_detail, "s2_weapon_bone")


# ------------------------------------------------------------------------------
# Scenario 3: Live Combat, Enemy Damage & Cover/LOS Verification
# ------------------------------------------------------------------------------

func _scenario_3_combat_and_cover(host: Node, player: CharacterBody3D) -> void:
	var scenario := "3. Combat & Cover"
	var enemy := _find_nearest_enemy(host, player.global_position)
	var spawned_qa_enemy := false
	if enemy == null:
		enemy = ENEMY_BASE_SCRIPT.new() as CharacterBody3D
		enemy.name = "QAHostileBot"
		host.add_child(enemy)
		var spawn_pos := player.global_position + Vector3(0.0, 0.2, -12.0)
		var gy := float(STATE_MAP_BUILDER_SCRIPT.sample_terrain_height(spawn_pos.x, spawn_pos.z, START_HUB_ID))
		enemy.global_position = Vector3(spawn_pos.x, maxf(gy, player.global_position.y) + 0.1, spawn_pos.z)
		spawned_qa_enemy = true
		await _wait_physics_frames(4)

	var e_health: Node = enemy.get("health") if enemy != null else null
	var start_total := _get_total_hp(e_health)

	# Position player 9m away in 1st-person with clean aim at enemy chest
	if player.has_method("set_camera_mode"):
		player.call("set_camera_mode", 0, false, true)
	var epos := enemy.global_position
	var stand_xz := Vector2(epos.x, epos.z + 9.0)
	var stand_y := float(STATE_MAP_BUILDER_SCRIPT.sample_terrain_height(stand_xz.x, stand_xz.y, START_HUB_ID))
	player.global_position = Vector3(stand_xz.x, maxf(stand_y, epos.y) + 0.1, stand_xz.y)
	player.velocity = Vector3.ZERO

	# Aim player body + Head straight at enemy center
	_aim_player_at(player, epos + Vector3(0.0, 1.0, 0.0))
	await _wait_physics_frames(3)

	# Fire real weapon shots for up to ~3s (180 physics frames)
	var enemy_damaged := false
	var end_total := start_total
	Input.action_press("fire")
	for _i in range(180):
		if not is_instance_valid(enemy):
			enemy_damaged = true
			end_total = 0.0
			break
		_aim_player_at(player, enemy.global_position + Vector3(0.0, 1.0, 0.0))
		await physics_frame
		if is_instance_valid(enemy) and e_health != null and is_instance_valid(e_health):
			end_total = _get_total_hp(e_health)
			if end_total < start_total - 0.1:
				enemy_damaged = true
	Input.action_release("fire")

	_record(
		scenario,
		"Weapon fire damages/kills enemy",
		enemy_damaged,
		"start=%.1f end=%.1f alive=%s spawned=%s" % [start_total, end_total, str(is_instance_valid(enemy)), str(spawned_qa_enemy)],
		"s3_combat_damage"
	)

	# Cover / LOS verification: place solid building directly between aggroed enemy & player
	var bldg := _find_solid_building(host)
	var cover_ok := false
	var cover_detail := "no solid building found"
	if bldg != null:
		var box_info := _get_first_solid_box_world(bldg)
		if not box_info.is_empty():
			var b_center: Vector3 = box_info["center"]
			var b_fwd: Vector3 = box_info["axis_z"]
			var half_depth: float = float(box_info["half_z"])
			var player_cover_pos := b_center + b_fwd * (half_depth + 2.5)
			var enemy_cover_pos := b_center - b_fwd * (half_depth + 4.5)
			player_cover_pos.y = b_center.y
			enemy_cover_pos.y = b_center.y

			player.global_position = player_cover_pos
			player.velocity = Vector3.ZERO
			player.set("_spawn_invuln_timer", 0.0)

			var occ_enemy: Node3D = enemy if (is_instance_valid(enemy) and enemy is Node3D) else null
			var free_occ := false
			if occ_enemy == null:
				occ_enemy = ENEMY_BASE_SCRIPT.new() as CharacterBody3D
				occ_enemy.name = "QAOccludedEnemy"
				host.add_child(occ_enemy)
				free_occ = true
			occ_enemy.global_position = enemy_cover_pos
			occ_enemy.set("_target", player)
			await _wait_physics_frames(2)

			# Verify world raycast confirms building blocks LOS
			var los_blocked := false
			if occ_enemy.has_method("has_line_of_sight_to"):
				los_blocked = not bool(occ_enemy.call("has_line_of_sight_to", player, enemy_cover_pos + Vector3(0.0, 1.2, 0.0), player_cover_pos + Vector3(0.0, 1.0, 0.0)))

			var p_health: Node = player.get("health_component")
			var p_start := _get_total_hp(p_health)
			# Run 4s of simulated physics (240 ticks)
			for _t in range(240):
				await physics_frame
			var p_end := _get_total_hp(p_health)
			var zero_dmg := p_end >= p_start - 0.01
			cover_ok = los_blocked and zero_dmg
			cover_detail = "bldg=%s los_blocked=%s player_hp_delta=%.2f" % [bldg.name, str(los_blocked), p_end - p_start]
			if free_occ and is_instance_valid(occ_enemy):
				occ_enemy.queue_free()

	if spawned_qa_enemy and is_instance_valid(enemy):
		enemy.queue_free()
	await _wait_frames(2)

	_record(scenario, "Zero damage taken behind cover (LOS)", cover_ok, cover_detail, "s3_cover_los")


# ------------------------------------------------------------------------------
# Scenario 4: City History Sign & Building [E] Interaction Loop
# ------------------------------------------------------------------------------

func _scenario_4_signs_and_buildings(host: Node, player: CharacterBody3D) -> void:
	var scenario := "4. Signs & Doors"

	# 4a. Welcome to [City] sign -> [E] -> LandmarkInfoUI opens -> Esc closes
	var sign_trigger := _find_first_in_group_under(host, "city_welcome_signs") as Area3D
	var sign_ok := false
	var sign_detail := "city_welcome_signs empty"
	if sign_trigger != null:
		var sp := sign_trigger.global_position
		player.global_position = Vector3(sp.x, sp.y + 0.2, sp.z)
		player.velocity = Vector3.ZERO
		await _wait_physics_frames(4)
		var interact_msg := str(sign_trigger.call("interact", player)) if sign_trigger.has_method("interact") else ""
		await _wait_frames(3)
		var ui: Node = get_first_node_in_group("landmark_info_ui")
		if ui == null:
			ui = host.get_node_or_null("LandmarkInfoUI")
		var opened := ui != null and bool(ui.get("is_open"))
		var summary_lbl := ui.get("_history_summary") as Label if ui != null else null
		var has_text := summary_lbl != null and not summary_lbl.text.strip_edges().is_empty()

		# Dispatch Esc (ui_cancel) through real input path
		var esc := InputEventAction.new()
		esc.action = "ui_cancel"
		esc.pressed = true
		root.push_input(esc)
		await _wait_frames(3)
		var closed := ui != null and not bool(ui.get("is_open"))
		sign_ok = opened and has_text and closed
		sign_detail = "opened=%s has_text=%s esc_closed=%s msg=%s" % [str(opened), str(has_text), str(closed), interact_msg.substr(0, 48)]

	_record(scenario, "City Welcome sign [E] open & Esc close", sign_ok, sign_detail, "s4_city_sign")

	# 4b. Enterable building / safehouse BuildingDoorTrigger outside BoxShape3D
	var door := _find_first_in_group_under(host, "building_doors") as Area3D
	var door_ok := false
	var door_detail := "building_doors empty"
	if door != null:
		var parent_bldg := door.get_parent() as Node3D
		var inside_box := parent_bldg != null and _is_point_inside_parent_boxes(door.global_position, parent_bldg, door)
		var dp := door.global_position
		player.global_position = Vector3(dp.x, dp.y + 0.2, dp.z)
		player.velocity = Vector3.ZERO
		await _wait_physics_frames(4)
		var prompt := str(door.call("get_interaction_prompt")) if door.has_method("get_interaction_prompt") else ""
		var res_msg := str(door.call("interact", player)) if door.has_method("interact") else ""
		door_ok = (not inside_box) and (not prompt.is_empty()) and (not res_msg.is_empty())
		door_detail = "outside_box=%s prompt='%s' result='%s'" % [str(not inside_box), prompt, res_msg.substr(0, 40)]

	_record(scenario, "Building door trigger [E] outside collider", door_ok, door_detail, "s4_door_trigger")


# ------------------------------------------------------------------------------
# Scenario 5: Real Highway Driving & Vehicle Stability
# ------------------------------------------------------------------------------

func _scenario_5_highway_driving(host: Node, player: CharacterBody3D) -> void:
	var scenario := "5. Highway Driving"
	var road_loop: Array[Vector3] = _extract_highway_loop(host)
	if road_loop.size() < 4:
		_record(scenario, "Locate highway loop", false, "pts=%d" % road_loop.size(), "s5_no_highway")
		return

	var veh := TRAFFIC_VEHICLE_SCRIPT.new() as CharacterBody3D
	veh.name = "QAPlaytestVehicle"
	host.add_child(veh)
	var start_wp := road_loop[0]
	var next_wp := road_loop[1]
	veh.global_position = start_wp + Vector3(0.0, 0.85, 0.0)
	veh.look_at(Vector3(next_wp.x, veh.global_position.y, next_wp.z), Vector3.UP)
	if veh.has_method("configure"):
		veh.call("configure", TRAFFIC_VEHICLE_SCRIPT.Archetype.CIVILIAN, "OmniSynergy Dynamics", START_HUB_ID, road_loop, 0, 1, 0.0, false)
	await _wait_frames(3)

	var mounted := false
	if veh.has_method("interact"):
		veh.call("interact", player)
	await _wait_physics_frames(3)
	if veh.has_method("is_mounted"):
		mounted = bool(veh.call("is_mounted"))

	var peak_speed := 0.0
	var total_dist := 0.0
	var min_up_y := 1.0
	var fell_through := false
	var prev_pos := veh.global_position
	var wp_idx := 1

	Input.action_press("move_forward")
	Input.action_press("sprint")
	# ~10.5 seconds of simulated highway driving (630 ticks @ 60Hz)
	for _i in range(630):
		var target := road_loop[wp_idx]
		var to_t := Vector3(target.x - veh.global_position.x, 0.0, target.z - veh.global_position.z)
		if to_t.length() < 14.0:
			wp_idx = (wp_idx + 1) % road_loop.size()
			target = road_loop[wp_idx]
			to_t = Vector3(target.x - veh.global_position.x, 0.0, target.z - veh.global_position.z)

		var fwd := -veh.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001 and to_t.length_squared() > 0.001:
			var signed_ang := fwd.normalized().signed_angle_to(to_t.normalized(), Vector3.UP)
			if signed_ang > 0.06:
				Input.action_press("move_left")
				Input.action_release("move_right")
			elif signed_ang < -0.06:
				Input.action_press("move_right")
				Input.action_release("move_left")
			else:
				Input.action_release("move_left")
				Input.action_release("move_right")

		await physics_frame
		var cur := veh.global_position
		total_dist += Vector2(cur.x - prev_pos.x, cur.z - prev_pos.z).length()
		prev_pos = cur
		peak_speed = maxf(peak_speed, Vector2(veh.velocity.x, veh.velocity.z).length())
		min_up_y = minf(min_up_y, veh.global_transform.basis.y.y)
		var ty := float(STATE_MAP_BUILDER_SCRIPT.sample_terrain_height(cur.x, cur.z, START_HUB_ID))
		if cur.y < ty - 4.0:
			fell_through = true

	_release_all_inputs()

	# Dismount cleanly via real [E] key event
	var ev_e := InputEventKey.new()
	ev_e.keycode = KEY_E
	ev_e.physical_keycode = KEY_E
	ev_e.pressed = true
	root.push_input(ev_e)
	await _wait_physics_frames(4)
	var still_mounted := bool(veh.call("is_mounted")) if veh.has_method("is_mounted") else false
	if still_mounted and veh.has_method("force_dismount"):
		veh.call("force_dismount")

	var drive_ok := mounted and peak_speed >= 12.0 and total_dist >= 60.0 and min_up_y > 0.5 and (not fell_through) and (not still_mounted)
	_record(
		scenario,
		"Highway drive (spd>=12 dist>=60 upright dismount)",
		drive_ok,
		"mounted=%s peak=%.1fm/s dist=%.1fm min_up=%.2f fell=%s dismount_ok=%s" % [
			str(mounted), peak_speed, total_dist, min_up_y, str(fell_through), str(not still_mounted)
		],
		"s5_highway_drive"
	)

	veh.queue_free()
	await _wait_frames(2)


# ------------------------------------------------------------------------------
# Scenario 6: State Transition & Performance Stability (KY)
# ------------------------------------------------------------------------------

func _scenario_6_state_transition(host: Node) -> void:
	var scenario := "6. State Transition"
	if host.has_method("_perform_fast_travel"):
		host.call("_perform_fast_travel", SECOND_HUB_ID, Vector2.ZERO, false)
	await _wait_frames(15)

	var active_hub := str(host.get("_active_hub_id"))
	var frame_times_ms: Array[float] = []
	var prev_us := Time.get_ticks_usec()
	for _i in range(120):
		await process_frame
		var now_us := Time.get_ticks_usec()
		frame_times_ms.append(float(now_us - prev_us) / 1000.0)
		prev_us = now_us

	frame_times_ms.sort()
	var sum_ms := 0.0
	for ft in frame_times_ms:
		sum_ms += ft
	var avg_ms := sum_ms / maxf(float(frame_times_ms.size()), 1.0)
	var avg_fps := 1000.0 / maxf(avg_ms, 0.001)
	var p95_ms := frame_times_ms[clampi(int(floor(float(frame_times_ms.size()) * 0.95)), 0, maxi(frame_times_ms.size() - 1, 0))]
	var is_headless := DisplayServer.get_name() == "headless"
	var fps_ok := is_headless or avg_fps >= FPS_THRESHOLD
	var ok := (active_hub == SECOND_HUB_ID) and fps_ok
	_record(
		scenario,
		"Warp to KY + 120 frames (avg FPS >= 55)",
		ok,
		"hub=%s avg_fps=%.1f avg_ms=%.2f p95_ms=%.2f headless=%s" % [active_hub, avg_fps, avg_ms, p95_ms, str(is_headless)],
		"s6_state_transition"
	)


# ------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------

func _get_total_hp(health_node: Node) -> float:
	if health_node == null or not is_instance_valid(health_node):
		return 0.0
	var total := 0.0
	var bio: Variant = health_node.get("current_bio")
	if bio != null:
		total += float(bio)
	var hp: Variant = health_node.get("current_health")
	if hp != null:
		total += float(hp)
	var shd: Variant = health_node.get("current_shield")
	if shd != null:
		total += float(shd)
	var arm: Variant = health_node.get("current_armor")
	if arm != null:
		total += float(arm)
	return total


func _aim_player_at(player: CharacterBody3D, target_pt: Vector3) -> void:
	var head := player.get_node_or_null("Head") as Node3D
	var origin := head.global_position if head != null else player.global_position + Vector3(0.0, 0.65, 0.0)
	var diff := target_pt - origin
	var flat_len := Vector2(diff.x, diff.z).length()
	if flat_len > 0.01:
		player.rotation.y = atan2(-diff.x, -diff.z)
	if head != null and flat_len > 0.01:
		head.rotation.x = clampf(atan2(diff.y, flat_len), deg_to_rad(-80.0), deg_to_rad(80.0))


func _find_nearest_enemy(host: Node, origin: Vector3) -> Node3D:
	var best: Node3D = null
	var best_dsq := INF
	var stack: Array[Node] = [host]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and n.is_in_group("enemies") and is_instance_valid(n):
			var dsq := origin.distance_squared_to((n as Node3D).global_position)
			if dsq < best_dsq:
				best_dsq = dsq
				best = n as Node3D
		for c in n.get_children():
			stack.append(c)
	return best


func _find_solid_building(host: Node) -> Node3D:
	var stack: Array[Node] = [host]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D:
			var nm: String = n.name
			var is_candidate := (
				nm.begins_with("CityBuildingGLB_")
				or nm.begins_with("BiomeBuilding")
				or nm.begins_with("Outpost")
				or n.is_in_group("enterable_buildings")
				or n.is_in_group("safehouses")
			)
			if is_candidate and not _get_first_solid_box_world(n as Node3D).is_empty():
				return n as Node3D
		for c in n.get_children():
			stack.append(c)
	return null


func _get_first_solid_box_world(bldg_root: Node3D) -> Dictionary:
	var stack: Array = [[bldg_root, false]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var cur: Node = pair[0]
		var in_area: bool = bool(pair[1])
		if cur is Area3D:
			in_area = true
		if not in_area and cur is CollisionShape3D:
			var cs := cur as CollisionShape3D
			if cs.shape is BoxShape3D:
				var bs := cs.shape as BoxShape3D
				if bs.size.x >= 1.5 and bs.size.y >= 2.0 and bs.size.z >= 1.5:
					return {
						"center": cs.global_transform.origin,
						"axis_z": cs.global_transform.basis.z.normalized(),
						"half_z": bs.size.z * 0.5,
					}
		for c in cur.get_children():
			stack.append([c, in_area])
	return {}


func _is_point_inside_parent_boxes(world_pt: Vector3, bldg_root: Node3D, exclude_node: Node) -> bool:
	var stack: Array = [[bldg_root, false]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var cur: Node = pair[0]
		var in_area: bool = bool(pair[1])
		if cur == exclude_node:
			continue
		if cur is Area3D:
			in_area = true
		if not in_area and cur is CollisionShape3D:
			var cs := cur as CollisionShape3D
			if cs.shape is BoxShape3D:
				var bs := cs.shape as BoxShape3D
				var local_pt := cs.global_transform.affine_inverse() * world_pt
				var half := bs.size * 0.5 - Vector3(0.05, 0.05, 0.05)
				if half.x > 0.0 and half.y > 0.0 and half.z > 0.0:
					if absf(local_pt.x) < half.x and absf(local_pt.y) < half.y and absf(local_pt.z) < half.z:
						return true
		for c in cur.get_children():
			stack.append([c, in_area])
	return false


func _extract_highway_loop(host: Node) -> Array[Vector3]:
	var tm := _find_first_in_group_under(host, "traffic_manager")
	if tm != null:
		var loops_var: Variant = tm.get("_road_loops")
		if loops_var is Array and not (loops_var as Array).is_empty():
			var first_loop: Variant = (loops_var as Array)[0]
			if first_loop is Array:
				var out: Array[Vector3] = []
				for p in (first_loop as Array):
					if p is Vector3:
						out.append(p as Vector3)
				if out.size() >= 4:
					return out
	# Fallback ring
	var fallback: Array[Vector3] = []
	for i in range(28):
		var a := (TAU * float(i)) / 28.0
		var x := cos(a) * 80.0
		var z := sin(a) * 80.0 - 14.0
		var y := float(STATE_MAP_BUILDER_SCRIPT.sample_terrain_height(x, z, START_HUB_ID))
		fallback.append(Vector3(x, y, z))
	return fallback


func _find_first_in_group_under(root_node: Node, group_name: String) -> Node3D:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and n.is_in_group(group_name):
			return n as Node3D
		elif n.is_in_group(group_name):
			return n as Node3D
		for c in n.get_children():
			stack.append(c)
	return null


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _wait_physics_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


# ------------------------------------------------------------------------------
# Summary & JSON
# ------------------------------------------------------------------------------

func _print_summary() -> void:
	print("")
	print("%-20s | %-44s | %-4s | %s" % ["SCENARIO", "CHECK", "RES", "DETAIL"])
	print("-".repeat(116))
	for r in _results:
		print("%-20s | %-44s | %-4s | %s" % [
			str(r["scenario"]),
			str(r["name"]),
			str(r["status"]),
			str(r["detail"]),
		])
	print("-".repeat(116))
	print("PLAYTEST SUMMARY: %d passed, %d failed (total %d)" % [_passed, _failed, _passed + _failed])


func _write_report_json() -> void:
	var payload := {
		"bot": "qa_playtest_bot",
		"passed": _passed,
		"failed": _failed,
		"total": _passed + _failed,
		"failure_screenshots": _failure_shots,
		"results": _results,
	}
	var f := FileAccess.open(_report_json_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "  "))
		f.close()
	else:
		printerr("[WARN] Failed to write playtest report JSON: %s" % _report_json_path)
