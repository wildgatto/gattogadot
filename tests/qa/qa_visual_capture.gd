extends SceneTree

## Tier 2: Real-GPU Visual Capture & FPS Harness.
## Run with: godot --path . --script tests/qa/qa_visual_capture.gd -- --out-dir <dir>

const MAIN_MENU_SCENE_PATH: String = "res://core/ui/main_menu.tscn"
const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const TRAFFIC_VEHICLE_SCRIPT = preload("res://core/vehicles/traffic_vehicle.gd")

const TARGET_SIZE: Vector2i = Vector2i(1920, 1080)
const FPS_THRESHOLD: float = 55.0

var _started: bool = false
var _out_dir: String = ""
var _shot_dir: String = ""
var _captures: Array[Dictionary] = []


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
	if _out_dir.is_empty():
		var ts := Time.get_datetime_string_from_system(false, true).replace(":", "").replace("-", "").replace(" ", "_")
		_out_dir = OS.get_environment("HOME").path_join("qa_reports").path_join(ts)
	_shot_dir = _out_dir.path_join("screenshots")


func _run_async() -> void:
	print("=== GattoGadot Tier 2 Visual Capture & FPS Harness ===")
	DirAccess.make_dir_recursive_absolute(_shot_dir)

	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = TARGET_SIZE
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(TARGET_SIZE)

	# 1. Main Menu screenshot
	var mm_scene := load(MAIN_MENU_SCENE_PATH) as PackedScene
	if mm_scene != null:
		var mm := mm_scene.instantiate()
		root.add_child(mm)
		await _wait_frames(12)
		_save_shot("01_main_menu_1080p.png", "Main Menu at 1920x1080 reference resolution")
		mm.queue_free()
		await _wait_frames(4)

	# Load live gameplay scene in Florida (diverse coastal highway + city signs + governor)
	var save_mgr := root.get_node_or_null("/root/SaveManager")
	if save_mgr != null:
		save_mgr.set("pending_start_mode", "normal")
		save_mgr.set("pending_starting_hub_id", "tampa_bay_node")

	var main_scene := load(MAIN_SCENE_PATH) as PackedScene
	if main_scene == null:
		printerr("[FAIL] Could not load %s" % MAIN_SCENE_PATH)
		quit(1)
		return

	var host := main_scene.instantiate()
	root.add_child(host)
	await _wait_frames(30)

	var player := host.get_node_or_null("Player") as CharacterBody3D
	var capture_cam := Camera3D.new()
	capture_cam.name = "QACaptureCamera"
	capture_cam.fov = 65.0
	capture_cam.far = 600.0
	host.add_child(capture_cam)

	# Measure live FPS, frame times, draw calls, VRAM during settled scene rendering
	var metrics := await _sample_performance(45)

	# 2. Highway and City Welcome Sign
	var welcome_sign := _find_first_prefix(host, "CityWelcome_")
	if welcome_sign != null:
		var sign_fwd := (-welcome_sign.global_transform.basis.z).normalized()
		var cam_pos := welcome_sign.global_position - sign_fwd * 14.0 + Vector3(0.0, 4.2, 0.0)
		var look_at_pt := welcome_sign.global_position + Vector3(0.0, 3.8, 0.0)
		capture_cam.current = true
		capture_cam.look_at_from_position(cam_pos, look_at_pt, Vector3.UP)
		await _wait_frames(10)
	_save_shot("02_highway_and_city_sign.png", "State highway facing City Welcome sign")

	# 3. Third-Person POV showing player character + weapon in right hand
	capture_cam.current = false
	if player != null and player.has_method("set_camera_mode"):
		player.call("set_camera_mode", 1, false, true)
		var p_cam := player.get_node_or_null("Head/Camera3D") as Camera3D
		if p_cam != null:
			p_cam.current = true
	await _wait_frames(14)
	_save_shot("03_third_person_weapon.png", "Third-person POV showing player rig and weapon in right hand")

	# 4. Front 3/4 closeup of rigged NPC / Governor
	var gov := _find_first_in_group_under(host, "governors")
	if gov != null:
		var gov_fwd := (gov.global_transform.basis.z).normalized()
		var gov_right := (gov.global_transform.basis.x).normalized()
		var npc_cam_pos := gov.global_position + gov_fwd * 2.6 + gov_right * 1.4 + Vector3(0.0, 1.45, 0.0)
		var npc_look := gov.global_position + Vector3(0.0, 1.25, 0.0)
		capture_cam.current = true
		capture_cam.look_at_from_position(npc_cam_pos, npc_look, Vector3.UP)
		await _wait_frames(10)
	_save_shot("04_npc_closeup.png", "Front 3/4 closeup of rigged Governor NPC")

	# 5. Traffic vehicle on paved highway
	var veh_pos := Vector3(0.0, 1.5, -20.0)
	var veh_found := _find_first_prefix(host, "TrafficVehicle_")
	var spawned_qa_veh: Node3D = null
	if veh_found != null:
		veh_pos = veh_found.global_position
	else:
		spawned_qa_veh = TRAFFIC_VEHICLE_SCRIPT.new() as Node3D
		spawned_qa_veh.name = "QACaptureVehicle"
		host.add_child(spawned_qa_veh)
		if welcome_sign != null:
			var side := welcome_sign.global_transform.basis.x.normalized()
			spawned_qa_veh.global_position = welcome_sign.global_position - side * 8.0 + Vector3(0.0, 0.8, 0.0)
		else:
			spawned_qa_veh.global_position = veh_pos
		var empty_waypoints: Array[Vector3] = []
		if spawned_qa_veh.has_method("configure"):
			spawned_qa_veh.call("configure", TRAFFIC_VEHICLE_SCRIPT.Archetype.CIVILIAN, "OmniSynergy Dynamics", "tampa_bay_node", empty_waypoints, 0, 1, 0.0, false)
		await _wait_frames(6)
		veh_pos = spawned_qa_veh.global_position
	capture_cam.current = true
	capture_cam.look_at_from_position(veh_pos + Vector3(7.5, 3.2, 8.5), veh_pos + Vector3(0.0, 1.0, 0.0), Vector3.UP)
	await _wait_frames(10)
	_save_shot("05_traffic_vehicle.png", "Traffic vehicle on paved highway")
	if spawned_qa_veh != null:
		spawned_qa_veh.queue_free()

	# 6. Night / dusk readability view
	var atm := _find_first_in_group_under(host, "atmosphere_weather_manager")
	if atm != null and atm.has_method("set_time_mode"):
		atm.call("set_time_mode", "neon_night")
	elif host.get_node_or_null("Sun") is DirectionalLight3D:
		var sun := host.get_node("Sun") as DirectionalLight3D
		sun.light_energy = 0.28
		sun.light_color = Color(0.55, 0.65, 1.0)
	if welcome_sign != null:
		var sf := (-welcome_sign.global_transform.basis.z).normalized()
		capture_cam.look_at_from_position(welcome_sign.global_position - sf * 18.0 + Vector3(4.0, 6.0, 0.0), welcome_sign.global_position + Vector3(0.0, 2.5, 0.0), Vector3.UP)
	elif player != null:
		capture_cam.look_at_from_position(player.global_position + Vector3(0.0, 6.0, 16.0), player.global_position + Vector3(0.0, 1.5, -18.0), Vector3.UP)
	await _wait_frames(14)
	_save_shot("06_night_readability.png", "Night/dusk readability view of buildings and road")

	capture_cam.queue_free()
	host.queue_free()
	await _wait_frames(2)

	_write_metrics_json(metrics)
	if bool(metrics.get("below_fps_threshold", false)):
		printerr("[WARN] Average FPS %.1f is below %.1f target!" % [float(metrics["avg_fps"]), FPS_THRESHOLD])
	print("=== Tier 2 Complete: %d screenshots + metrics.json saved to %s ===" % [_captures.size(), _out_dir])
	quit(0)


func _sample_performance(frame_count: int) -> Dictionary:
	var frame_times_ms: Array[float] = []
	var prev_us := Time.get_ticks_usec()
	for _i in range(frame_count):
		await process_frame
		var now_us := Time.get_ticks_usec()
		frame_times_ms.append(float(now_us - prev_us) / 1000.0)
		prev_us = now_us

	frame_times_ms.sort()
	var sum_ms := 0.0
	for ft in frame_times_ms:
		sum_ms += ft
	var avg_ms := sum_ms / maxf(float(frame_times_ms.size()), 1.0)
	var p95_idx := clampi(int(floor(float(frame_times_ms.size()) * 0.95)), 0, maxi(frame_times_ms.size() - 1, 0))
	var p95_ms := frame_times_ms[p95_idx] if not frame_times_ms.is_empty() else 0.0
	var avg_fps := 1000.0 / maxf(avg_ms, 0.001)
	var engine_fps := float(Engine.get_frames_per_second())
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
	var gpu_name := "Headless" if DisplayServer.get_name() == "headless" else RenderingServer.get_video_adapter_name()
	var below_target := DisplayServer.get_name() != "headless" and avg_fps < FPS_THRESHOLD

	return {
		"gpu_name": gpu_name,
		"display_driver": DisplayServer.get_name(),
		"resolution": "%dx%d" % [TARGET_SIZE.x, TARGET_SIZE.y],
		"samples": frame_times_ms.size(),
		"avg_fps": snappedf(avg_fps, 0.1),
		"engine_fps": snappedf(engine_fps, 0.1),
		"avg_frame_ms": snappedf(avg_ms, 0.01),
		"p95_frame_ms": snappedf(p95_ms, 0.01),
		"draw_calls": draw_calls,
		"vram_mb": snappedf(vram_mb, 0.1),
		"fps_threshold": FPS_THRESHOLD,
		"below_fps_threshold": below_target,
		"status": "WARN" if below_target else "PASS",
	}


func _save_shot(filename: String, description: String) -> void:
	var full_path := _shot_dir.path_join(filename)
	var saved_ok := false
	if DisplayServer.get_name() != "headless":
		var tex := root.get_texture()
		if tex != null:
			var img := tex.get_image()
			if img != null and not img.is_empty():
				saved_ok = (img.save_png(full_path) == OK)
	_captures.append({
		"file": filename,
		"description": description,
		"saved": saved_ok,
	})
	print("[%s] Shot %s (%s)" % ["OK" if saved_ok else "SKIP", filename, description])


func _write_metrics_json(metrics: Dictionary) -> void:
	metrics["screenshots"] = _captures
	metrics["tier"] = 2
	var path := _out_dir.path_join("metrics.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(metrics, "  "))
		f.close()
	else:
		printerr("[WARN] Failed to write metrics.json: %s" % path)


func _find_first_prefix(root_node: Node, prefix: String) -> Node3D:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and n.name.begins_with(prefix):
			return n as Node3D
		for c in n.get_children():
			stack.append(c)
	return null


func _find_first_in_group_under(root_node: Node, group_name: String) -> Node3D:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and n.is_in_group(group_name):
			return n as Node3D
		for c in n.get_children():
			stack.append(c)
	return null


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame
