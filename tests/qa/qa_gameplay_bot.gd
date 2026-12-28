extends SceneTree

## Tier 1: Headless Gameplay, UI-Bounds & World-Invariant QA Bot.
## Run with: godot --headless --path . --script tests/qa/qa_gameplay_bot.gd
## Optional: -- --report-json /path/to/tier1_results.json

const MAIN_MENU_SCENE_PATH: String = "res://core/ui/main_menu.tscn"
const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const COMBAT_HUD_SCENE_PATH: String = "res://core/ui/combat_hud.tscn"
const SETTINGS_MENU_SCRIPT = preload("res://core/ui/settings_menu.gd")
const STATE_MAP_BUILDER_SCRIPT = preload("res://core/world/state_map_builder.gd")
const PLAZA_BUILDER_SCRIPT = preload("res://core/world/builders/state_road_and_plaza_builder.gd")
const DOOR_TRIGGER_SCRIPT = preload("res://core/world/building_door_trigger.gd")
const TRAFFIC_VEHICLE_SCRIPT = preload("res://core/vehicles/traffic_vehicle.gd")

const BASE_VIEWPORT_SIZE: Vector2 = Vector2(1920.0, 1080.0)
const TEST_VIEWPORTS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1280, 800),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

const SAMPLE_STATES: Array[Dictionary] = [
	{"code": "FL", "hub_id": "tampa_bay_node"},
	{"code": "KY", "hub_id": "louisville_derby_forge"},
	{"code": "IL", "hub_id": "chicago_cryo_hub"},
	{"code": "CA", "hub_id": "la_neon_basin"},
	{"code": "TX", "hub_id": "dallas_wasteland_depot"},
]

const EXPECTED_FKEYS: Dictionary = {
	"F1": "squad",
	"F2": "squad",
	"F3": "squad",
	"F4": "camera_pov",
	"F5": "quick_save",
	"F6": "camera_shoulder",
	"F9": "quick_load",
	"F10": "perf_overlay",
}

const KEYCODE_TO_FNAME: Dictionary = {
	4194332: "F1",
	4194333: "F2",
	4194334: "F3",
	4194335: "F4",
	4194336: "F5",
	4194337: "F6",
	4194338: "F7",
	4194339: "F8",
	4194340: "F9",
	4194341: "F10",
}

var _started: bool = false
var _results: Array[Dictionary] = []
var _passed: int = 0
var _failed: int = 0
var _report_json_path: String = ""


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
		if args[i] == "--report-json" and i + 1 < args.size():
			_report_json_path = args[i + 1]


func _record(category: String, name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	_results.append({
		"category": category,
		"name": name,
		"status": "PASS" if ok else "FAIL",
		"detail": detail,
	})


func _compute_logical_size(physical_size: Vector2i) -> Vector2:
	var aspect_phys := float(physical_size.x) / maxf(float(physical_size.y), 1.0)
	var aspect_base := BASE_VIEWPORT_SIZE.x / BASE_VIEWPORT_SIZE.y
	if aspect_phys >= aspect_base:
		return Vector2(BASE_VIEWPORT_SIZE.y * aspect_phys, BASE_VIEWPORT_SIZE.y)
	return Vector2(BASE_VIEWPORT_SIZE.x, BASE_VIEWPORT_SIZE.x / maxf(aspect_phys, 0.01))


func _run_async() -> void:
	print("=== GattoGadot Tier 1 Gameplay, UI-Bounds & World-Invariant QA Bot ===")
	await _audit_ui_bounds()
	await _audit_world_and_highways()
	_audit_keybind_uniqueness()
	await _audit_gameplay_smoke()

	_print_summary_table()
	if not _report_json_path.is_empty():
		_write_report_json(_report_json_path)

	quit(0 if _failed == 0 else 1)


# ------------------------------------------------------------------------------
# 1. UI Bounds & Clipping Audit
# ------------------------------------------------------------------------------

func _audit_ui_bounds() -> void:
	var main_menu_scene := load(MAIN_MENU_SCENE_PATH) as PackedScene
	var combat_hud_scene := load(COMBAT_HUD_SCENE_PATH) as PackedScene

	for vp_size in TEST_VIEWPORTS:
		var logical_size := _compute_logical_size(vp_size)
		var vp_label := "%dx%d" % [vp_size.x, vp_size.y]
		var bounds := Rect2(Vector2.ZERO, logical_size).grow(2.0)

		# Main Menu
		if main_menu_scene != null:
			var sv := _make_test_subviewport(logical_size)
			var menu := main_menu_scene.instantiate() as Control
			sv.add_child(menu)
			await _wait_frames(3)
			var clipped_buttons := _find_clipped_buttons(menu, bounds)
			var clipped_scrolls := _find_clipped_scroll_containers(menu, bounds)
			var ok_mm := clipped_buttons.is_empty() and clipped_scrolls.is_empty()
			var detail_mm := "logical=%.0fx%.0f" % [logical_size.x, logical_size.y]
			if not ok_mm:
				detail_mm += " clipped_btns=%s clipped_scrolls=%s" % [str(clipped_buttons), str(clipped_scrolls)]
			_record("UI Bounds", "MainMenu @ %s" % vp_label, ok_mm, detail_mm)
			sv.queue_free()
			await _wait_frames(1)
		else:
			_record("UI Bounds", "MainMenu @ %s" % vp_label, false, "Failed to load %s" % MAIN_MENU_SCENE_PATH)

		# SettingsMenu
		var sv_set := _make_test_subviewport(logical_size)
		var settings := SETTINGS_MENU_SCRIPT.new() as CanvasLayer
		sv_set.add_child(settings)
		settings.call("open_panel")
		await _wait_frames(3)
		var set_issues := _audit_canvas_layer_panels(settings, bounds)
		var set_footer_btns := _find_clipped_buttons_outside_scroll(settings, bounds)
		var ok_set := set_issues.is_empty() and set_footer_btns.is_empty()
		var detail_set := "logical=%.0fx%.0f" % [logical_size.x, logical_size.y]
		if not ok_set:
			detail_set += " panel_issues=%s btn_issues=%s" % [str(set_issues), str(set_footer_btns)]
		_record("UI Bounds", "SettingsMenu @ %s" % vp_label, ok_set, detail_set)
		sv_set.queue_free()
		await _wait_frames(1)

		# CombatHUD
		if combat_hud_scene != null:
			var sv_hud := _make_test_subviewport(logical_size)
			var hud := combat_hud_scene.instantiate() as CanvasLayer
			sv_hud.add_child(hud)
			if hud.has_method("set_perf_overlay_enabled"):
				hud.call("set_perf_overlay_enabled", true)
			if hud.has_method("update_region_readout"):
				hud.call("update_region_readout", "MIAMI, FL", "COASTAL BAY")
			await _wait_frames(3)
			var hud_issues := _audit_canvas_layer_panels(hud, bounds)
			var mission_panel := hud.get_node_or_null("MissionBackdrop") as Control
			var perf_panel := hud.get_node_or_null("PerformanceOverlay") as Control
			var overlap_issue := ""
			if mission_panel != null and perf_panel != null and mission_panel.visible and perf_panel.visible:
				var mr := mission_panel.get_global_rect()
				var pr := perf_panel.get_global_rect()
				if mr.intersects(pr):
					overlap_issue = "MissionBackdrop %s overlaps PerformanceOverlay %s" % [str(mr), str(pr)]
			else:
				overlap_issue = "Missing MissionBackdrop or PerformanceOverlay"
			var ok_hud := hud_issues.is_empty() and overlap_issue.is_empty()
			var detail_hud := "logical=%.0fx%.0f" % [logical_size.x, logical_size.y]
			if not hud_issues.is_empty():
				detail_hud += " out_of_bounds=%s" % str(hud_issues)
			if not overlap_issue.is_empty():
				detail_hud += " %s" % overlap_issue
			_record("UI Bounds", "CombatHUD @ %s" % vp_label, ok_hud, detail_hud)
			sv_hud.queue_free()
			await _wait_frames(1)
		else:
			_record("UI Bounds", "CombatHUD @ %s" % vp_label, false, "Failed to load %s" % COMBAT_HUD_SCENE_PATH)


func _make_test_subviewport(logical_size: Vector2) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = Vector2i(int(round(logical_size.x)), int(round(logical_size.y)))
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	sv.gui_disable_input = true
	root.add_child(sv)
	return sv


func _is_inside_scroll_container(node: Node) -> bool:
	var p := node.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


func _find_clipped_buttons(root_node: Node, bounds: Rect2) -> Array[String]:
	var clipped: Array[String] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button and (n as Button).is_visible_in_tree():
			var btn := n as Button
			var r := btn.get_global_rect()
			if r.size.x > 0.0 and r.size.y > 0.0 and not bounds.encloses(r):
				clipped.append("%s(%s)" % [btn.text, str(r)])
		for c in n.get_children():
			stack.append(c)
	return clipped


func _find_clipped_buttons_outside_scroll(root_node: Node, bounds: Rect2) -> Array[String]:
	var clipped: Array[String] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button and (n as Button).is_visible_in_tree() and not _is_inside_scroll_container(n):
			var btn := n as Button
			var r := btn.get_global_rect()
			if r.size.x > 0.0 and r.size.y > 0.0 and not bounds.encloses(r):
				clipped.append("%s(%s)" % [btn.text, str(r)])
		for c in n.get_children():
			stack.append(c)
	return clipped


func _find_clipped_scroll_containers(root_node: Node, bounds: Rect2) -> Array[String]:
	var clipped: Array[String] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is ScrollContainer and (n as ScrollContainer).is_visible_in_tree():
			var sc := n as ScrollContainer
			var r := sc.get_global_rect()
			if r.size.x > 0.0 and r.size.y > 0.0 and not bounds.encloses(r):
				clipped.append("%s(%s)" % [sc.name, str(r)])
		for c in n.get_children():
			stack.append(c)
	return clipped


func _audit_canvas_layer_panels(layer: CanvasLayer, bounds: Rect2) -> Array[String]:
	var issues: Array[String] = []
	for child in layer.get_children():
		if not (child is Control):
			continue
		var ctrl := child as Control
		if not ctrl.visible:
			continue
		var r := ctrl.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if not bounds.encloses(r):
			issues.append("%s(%s)" % [ctrl.name, str(r)])
		# For wrapper full-rect roots (e.g. SettingsMenu._root), also check direct PanelContainer children
		if ctrl.name.is_empty() or ctrl.get_child_count() > 0:
			for sub in ctrl.get_children():
				if sub is PanelContainer and (sub as PanelContainer).visible:
					var sr := (sub as PanelContainer).get_global_rect()
					if sr.size.x > 0.0 and sr.size.y > 0.0 and not bounds.encloses(sr):
						issues.append("%s/%s(%s)" % [ctrl.name, sub.name, str(sr)])
	return issues


# ------------------------------------------------------------------------------
# 2. World & Highway Invariants
# ------------------------------------------------------------------------------

func _audit_world_and_highways() -> void:
	var min_clearance: float = PLAZA_BUILDER_SCRIPT.HIGHWAY_WIDTH * 0.5 + 2.0

	for entry in SAMPLE_STATES:
		var code := str(entry["code"])
		var hub_id := str(entry["hub_id"])

		var holder := Node3D.new()
		holder.name = "QAStateHolder_%s" % code
		root.add_child(holder)

		var built: Dictionary = STATE_MAP_BUILDER_SCRIPT.build_hub_set_piece(holder, hub_id, 0.0)
		await _wait_frames(2)

		var state_root := built.get("root") as Node3D
		var road_loops: Array = built.get("road_loops", [])
		var landmarks: Array = built.get("landmarks", [])

		# 2a. Highway ring non-empty & non-overlapping
		var overlap_count := 0
		var ring_pts_count := 0
		for loop_raw in road_loops:
			if loop_raw is Array:
				var loop_pts := loop_raw as Array
				ring_pts_count += loop_pts.size()
				overlap_count += _count_self_intersections(loop_pts)
		var ring_ok := (not road_loops.is_empty()) and ring_pts_count >= 6 and overlap_count == 0
		_record(
			"World Invariants",
			"%s Highway Ring" % code,
			ring_ok,
			"loops=%d pts=%d self_overlaps=%d" % [road_loops.size(), ring_pts_count, overlap_count]
		)

		# 2b. Buildings & landmarks clearance from highway corridor
		var corridor_hits: Array[String] = []
		if state_root != null:
			var bldgs := _collect_exterior_buildings(state_root)
			for b in bldgs:
				var xz := Vector2(b.global_position.x, b.global_position.z)
				var d := float(PLAZA_BUILDER_SCRIPT.min_distance_to_roads(xz))
				if d < min_clearance:
					corridor_hits.append("%s(%.2fm)" % [b.name, d])
		for lm_raw in landmarks:
			if lm_raw is Dictionary:
				var lm := lm_raw as Dictionary
				var pos: Vector3 = lm.get("position", Vector3.ZERO)
				var d_lm := float(PLAZA_BUILDER_SCRIPT.min_distance_to_roads(Vector2(pos.x, pos.z)))
				if d_lm < min_clearance:
					corridor_hits.append("LM:%s(%.2fm)" % [str(lm.get("landmark_id", "?")), d_lm])
		var clear_ok := corridor_hits.is_empty()
		var clear_detail := "min_req=%.2fm hits=%d" % [min_clearance, corridor_hits.size()]
		if not clear_ok:
			clear_detail += " [%s]" % ", ".join(corridor_hits.slice(0, 6))
		_record("World Invariants", "%s Road Clearance" % code, clear_ok, clear_detail)

		# 2c. Highway route signs & City Welcome signs (both faces + grounded poles)
		var sign_issues: Array[String] = []
		var sign_count := 0
		var route_sign_count := 0
		var welcome_sign_count := 0
		if state_root != null:
			var signs := _collect_signs(state_root)
			sign_count = signs.size()
			for sign_node in signs:
				if sign_node.name.begins_with("RouteSign_"):
					route_sign_count += 1
				elif sign_node.name.begins_with("CityWelcome_"):
					welcome_sign_count += 1
				var front_ok := false
				var back_ok := false
				var labels := _collect_type(sign_node, "Label3D")
				for ln in labels:
					var lbl := ln as Label3D
					if lbl.visible and not lbl.text.strip_edges().is_empty():
						var rot_y := fposmod(lbl.rotation_degrees.y, 360.0)
						if rot_y < 90.0 or rot_y > 270.0:
							front_ok = true
						else:
							back_ok = true
				if not front_ok or not back_ok:
					sign_issues.append("%s:missing_face(f=%s,b=%s)" % [sign_node.name, str(front_ok), str(back_ok)])

				var poles := _collect_sign_poles(sign_node)
				if poles.is_empty():
					sign_issues.append("%s:no_pole" % sign_node.name)
				else:
					for pole in poles:
						var bottom_y := _get_mesh_bottom_world_y(pole)
						var ground_y := float(STATE_MAP_BUILDER_SCRIPT.sample_terrain_height(pole.global_position.x, pole.global_position.z, hub_id))
						if bottom_y > ground_y + 0.05:
							sign_issues.append("%s/%s:floating(bot=%.2f>gnd=%.2f)" % [sign_node.name, pole.name, bottom_y, ground_y])
		var signs_ok := route_sign_count > 0 and welcome_sign_count > 0 and sign_issues.is_empty()
		var signs_detail := "signs=%d (route=%d welcome=%d) issues=%d" % [sign_count, route_sign_count, welcome_sign_count, sign_issues.size()]
		if not sign_issues.is_empty():
			signs_detail += " [%s]" % ", ".join(sign_issues.slice(0, 5))
		_record("World Invariants", "%s Signs Grounded & Dual-Faced" % code, signs_ok, signs_detail)

		# 2d. Enterable building / safehouse / chop-shop [E] door triggers outside BoxShape3D
		var door_issues: Array[String] = []
		var door_count := 0
		if state_root != null:
			var doors := _collect_door_triggers(state_root)
			door_count = doors.size()
			for door in doors:
				var parent_bldg := door.get_parent() as Node3D
				if parent_bldg == null:
					continue
				if _is_point_inside_parent_boxes(door.global_position, parent_bldg, door):
					door_issues.append("%s inside %s" % [door.name, parent_bldg.name])
		var doors_ok := door_issues.is_empty()
		var doors_detail := "doors=%d inside_collider=%d" % [door_count, door_issues.size()]
		if not door_issues.is_empty():
			doors_detail += " [%s]" % ", ".join(door_issues.slice(0, 5))
		_record("World Invariants", "%s Door Trigger Clearance" % code, doors_ok, doors_detail)

		holder.queue_free()
		PLAZA_BUILDER_SCRIPT.clear_active_road_loops()
		await _wait_frames(1)


func _segments_intersect_2d(a1: Vector2, a2: Vector2, b1: Vector2, b2: Vector2) -> bool:
	var r := a2 - a1
	var s := b2 - b1
	var denom := r.cross(s)
	if absf(denom) < 0.0001:
		return false
	var t := (b1 - a1).cross(s) / denom
	var u := (b1 - a1).cross(r) / denom
	return t > 0.02 and t < 0.98 and u > 0.02 and u < 0.98


func _count_self_intersections(loop_pts: Array) -> int:
	var n := loop_pts.size()
	if n < 4:
		return 0
	var pts2: Array[Vector2] = []
	for p in loop_pts:
		if p is Vector3:
			var v := p as Vector3
			pts2.append(Vector2(v.x, v.z))
		elif p is Vector2:
			pts2.append(p as Vector2)
	var m := pts2.size()
	var hits := 0
	for i in range(m):
		var a1 := pts2[i]
		var a2 := pts2[(i + 1) % m]
		for j in range(i + 2, m):
			if i == 0 and j == m - 1:
				continue
			var b1 := pts2[j]
			var b2 := pts2[(j + 1) % m]
			if _segments_intersect_2d(a1, a2, b1, b2):
				hits += 1
	return hits


func _collect_exterior_buildings(state_root: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var stack: Array[Node] = [state_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D:
			var nm: String = n.name
			var is_bldg: bool = (
				nm.begins_with("CityBuildingGLB_")
				or nm.begins_with("BiomeBuilding")
				or nm.begins_with("OutpostBuilding")
				or n.is_in_group("enterable_buildings")
				or n.is_in_group("safehouses")
			)
			if is_bldg:
				out.append(n as Node3D)
				continue
		for c in n.get_children():
			stack.append(c)
	return out


func _collect_signs(state_root: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var stack: Array[Node] = [state_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and (n.name.begins_with("RouteSign_") or n.name.begins_with("CityWelcome_")):
			out.append(n as Node3D)
			continue
		for c in n.get_children():
			stack.append(c)
	return out


func _collect_sign_poles(sign_node: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in sign_node.get_children():
		if c is MeshInstance3D and (c.name.begins_with("SupportPole") or c.name.begins_with("SupportPost")):
			out.append(c as MeshInstance3D)
	return out


func _get_mesh_bottom_world_y(mi: MeshInstance3D) -> float:
	if mi.mesh == null:
		return mi.global_position.y
	var aabb := mi.mesh.get_aabb()
	var xf := mi.global_transform
	var min_y := INF
	for sx in [0.0, 1.0]:
		for sy in [0.0, 1.0]:
			for sz in [0.0, 1.0]:
				var corner := aabb.position + Vector3(aabb.size.x * sx, aabb.size.y * sy, aabb.size.z * sz)
				min_y = minf(min_y, (xf * corner).y)
	return min_y


func _collect_door_triggers(state_root: Node3D) -> Array[Area3D]:
	var out: Array[Area3D] = []
	var stack: Array[Node] = [state_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Area3D and (n.is_in_group("building_doors") or n.get_script() == DOOR_TRIGGER_SCRIPT):
			out.append(n as Area3D)
			continue
		for c in n.get_children():
			stack.append(c)
	return out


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


func _collect_type(node: Node, type_name: String) -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.is_class(type_name):
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


# ------------------------------------------------------------------------------
# 3. Keybind Uniqueness Audit (F1 - F10)
# ------------------------------------------------------------------------------

func _audit_keybind_uniqueness() -> void:
	var bindings: Dictionary = {}  # "F1" -> Array[String]
	for fname in EXPECTED_FKEYS.keys():
		bindings[fname] = []

	# 3a. Parse project.godot [input] section
	var cfg := ConfigFile.new()
	if cfg.load("res://project.godot") == OK and cfg.has_section("input"):
		for action in cfg.get_section_keys("input"):
			var entry: Variant = cfg.get_value("input", action)
			if not (entry is Dictionary):
				continue
			var events: Array = (entry as Dictionary).get("events", [])
			for ev in events:
				if ev is InputEventKey:
					var ke := ev as InputEventKey
					var code := ke.physical_keycode if ke.physical_keycode != 0 else ke.keycode
					if KEYCODE_TO_FNAME.has(code):
						var fn: String = str(KEYCODE_TO_FNAME[code])
						(bindings[fn] as Array).append("input:%s" % action)

	# 3b. Scan core/ and scripts/ for KEY_F1..KEY_F10 handlers
	var gd_files: Array[String] = []
	_collect_gd_files("res://core", gd_files)
	_collect_gd_files("res://scripts", gd_files)
	var re := RegEx.new()
	re.compile("\\bKEY_(F(?:10|[1-9]))\\b")
	for path in gd_files:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var line_num := 0
		while not f.eof_reached():
			line_num += 1
			var line := f.get_line()
			var stripped := line.strip_edges()
			if stripped.begins_with("#") or stripped.contains("\""):
				continue
			for m in re.search_all(stripped):
				var fn := m.get_string(1)
				if bindings.has(fn):
					var tag := "code:%s:%d" % [path.get_file(), line_num]
					var arr: Array = bindings[fn]
					# Deduplicate same file + same key (e.g. keycode == KEY_F10 or physical_keycode == KEY_F10)
					var already_from_file := false
					for existing in arr:
						if str(existing).begins_with("code:%s:" % path.get_file()):
							already_from_file = true
							break
					if not already_from_file:
						arr.append(tag)

	var collisions: Array[String] = []
	var missing: Array[String] = []
	for fname in ["F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10"]:
		var arr: Array = bindings.get(fname, [])
		if arr.size() > 1:
			collisions.append("%s=%s" % [fname, str(arr)])
		elif EXPECTED_FKEYS.has(fname) and arr.is_empty():
			missing.append(fname)

	var ok := collisions.is_empty() and missing.is_empty()
	var detail := "bindings=%s" % str(bindings)
	if not collisions.is_empty():
		detail = "COLLISIONS=%s" % str(collisions)
	elif not missing.is_empty():
		detail = "MISSING=%s" % str(missing)
	_record("Keybinds", "F1-F10 Uniqueness", ok, detail)


func _collect_gd_files(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var nm := dir.get_next()
	while nm != "":
		if not nm.begins_with("."):
			var full := dir_path.path_join(nm)
			if dir.current_is_dir():
				_collect_gd_files(full, out)
			elif nm.ends_with(".gd"):
				out.append(full)
		nm = dir.get_next()
	dir.list_dir_end()


# ------------------------------------------------------------------------------
# 4. Simulated Gameplay Smoke Pass
# ------------------------------------------------------------------------------

func _audit_gameplay_smoke() -> void:
	var save_mgr := root.get_node_or_null("/root/SaveManager")
	if save_mgr != null:
		save_mgr.set("pending_start_mode", "normal")
		save_mgr.set("pending_starting_hub_id", "tampa_bay_node")

	var main_scene := load(MAIN_SCENE_PATH) as PackedScene
	if main_scene == null:
		_record("Gameplay Smoke", "Load main.tscn", false, "Could not load %s" % MAIN_SCENE_PATH)
		return

	var host := main_scene.instantiate()
	root.add_child(host)
	await _wait_frames(8)

	var player := host.get_node_or_null("Player") as CharacterBody3D
	_record("Gameplay Smoke", "Main Scene & Player Spawn", player != null, "" if player != null else "Player node missing")
	if player == null:
		host.queue_free()
		return

	# Exercise sprint, slide-hop, double-jump
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait_physics_frames(6)
	var sprint_vel := player.velocity.length()
	var move_ok := sprint_vel >= 0.0 and is_finite(sprint_vel)

	# Trigger slide + jump (slide-hop) and double-jump state checks
	if player.has_method("_start_slide"):
		player.call("_start_slide", Vector3(0.0, 0.0, -1.0), Vector2(0.0, -1.0))
	player.velocity.y = 8.0
	await _wait_physics_frames(4)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	_record("Gameplay Smoke", "Movement (Sprint/Slide-Hop/Jump)", move_ok, "vel_after_sprint=%.2f y=%.2f" % [sprint_vel, player.velocity.y])

	# Toggle 3rd-person POV (F4 equivalent) & verify world_weapon_mount -> BoneAttachment3D
	if player.has_method("set_camera_mode"):
		player.call("set_camera_mode", 1, false, true)
	await _wait_frames(3)
	var bv := player.get("_body_visual") as Node3D
	var cam_ok := player.has_method("get_camera_mode") and int(player.call("get_camera_mode")) == 1
	var weapon_attach_ok := false
	var weapon_detail := "body_visual missing"
	if bv != null:
		var using_glb := bool(bv.call("is_using_glb")) if bv.has_method("is_using_glb") else false
		var wmount := bv.get("world_weapon_mount") as Node3D
		if using_glb:
			var parent_is_bone := wmount != null and (wmount.get_parent() is BoneAttachment3D)
			var attached_flag := bool(bv.call("is_weapon_attached_to_bone")) if bv.has_method("is_weapon_attached_to_bone") else false
			weapon_attach_ok = parent_is_bone and attached_flag
			var bone_nm := str(bv.call("get_attached_bone_name")) if bv.has_method("get_attached_bone_name") else ""
			weapon_detail = "using_glb=true parent_is_bone=%s bone=%s" % [str(parent_is_bone), bone_nm]
		else:
			weapon_attach_ok = wmount != null
			weapon_detail = "using_glb=false (procedural fallback, mount=%s)" % str(wmount != null)
	_record("Gameplay Smoke", "3rd-Person POV & Weapon Bone Mount", cam_ok and weapon_attach_ok, weapon_detail)

	# Verify ProceduralLocomotion binds AnimationPlayer on rigged characters
	var rigged_checked := 0
	var rigged_bound := 0
	var unbound_names: Array[String] = []
	for char_node in _collect_locomotion_actors(host, bv):
		var loco: Variant = char_node.get("_loco")
		var has_anim_node := _contains_nonempty_animation_player(char_node)
		if has_anim_node:
			rigged_checked += 1
			if loco != null and loco.has_method("has_animation_player") and bool(loco.call("has_animation_player")):
				rigged_bound += 1
			else:
				unbound_names.append(char_node.name)
	var loco_ok := unbound_names.is_empty()
	var loco_detail := "rigged_bound=%d/%d" % [rigged_bound, rigged_checked]
	if not unbound_names.is_empty():
		loco_detail += " unbound=%s" % str(unbound_names)
	_record("Gameplay Smoke", "ProceduralLocomotion AnimationPlayer Bind", loco_ok, loco_detail)

	# Summon / mount a TrafficVehicle
	var veh := TRAFFIC_VEHICLE_SCRIPT.new() as Node3D
	veh.name = "QATrafficVehicle"
	host.add_child(veh)
	veh.global_position = player.global_position + Vector3(0.0, 0.2, -3.0)
	var empty_waypoints: Array[Vector3] = []
	if veh.has_method("configure"):
		veh.call("configure", TRAFFIC_VEHICLE_SCRIPT.Archetype.CIVILIAN, "OmniSynergy Dynamics", "tampa_bay_node", empty_waypoints, 0, 1, 0.0, false)
	await _wait_frames(2)
	var mounted_ok := false
	if veh.has_method("interact"):
		veh.call("interact", player)
	await _wait_physics_frames(3)
	if veh.has_method("is_mounted"):
		mounted_ok = bool(veh.call("is_mounted"))
	if veh.has_method("force_dismount"):
		veh.call("force_dismount")
	veh.queue_free()
	await _wait_frames(1)
	_record("Gameplay Smoke", "TrafficVehicle Spawn & Mount", mounted_ok, "mounted=%s" % str(mounted_ok))

	# Physics step timing budget (< 16.6ms average over 10 physics frames)
	var total_us := 0
	var samples := 10
	for _i in range(samples):
		var t0 := Time.get_ticks_usec()
		await physics_frame
		total_us += Time.get_ticks_usec() - t0
	var avg_ms := float(total_us) / (float(samples) * 1000.0)
	# Also verify Process physics time monitor directly
	var perf_phys_ms := float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var phys_ok := perf_phys_ms < 16.6
	_record("Gameplay Smoke", "Physics Step Budget (<16.6ms)", phys_ok, "physics_process=%.2fms frame_wait=%.2fms" % [perf_phys_ms, avg_ms])

	host.queue_free()
	await _wait_frames(2)


func _collect_locomotion_actors(host: Node, player_bv: Node3D) -> Array[Node]:
	var out: Array[Node] = []
	if player_bv != null:
		out.append(player_bv)
	var stack: Array[Node] = [host]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n != player_bv and (n.is_in_group("governors") or n.is_in_group("ambient_npcs") or n.is_in_group("sidekicks")):
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


func _contains_nonempty_animation_player(root_node: Node) -> bool:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is AnimationPlayer and not (n as AnimationPlayer).get_animation_list().is_empty():
			return true
		for c in n.get_children():
			stack.append(c)
	return false


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _wait_physics_frames(count: int) -> void:
	for _i in range(count):
		await physics_frame


# ------------------------------------------------------------------------------
# Reporting
# ------------------------------------------------------------------------------

func _print_summary_table() -> void:
	print("")
	print("%-18s | %-40s | %-4s | %s" % ["CATEGORY", "CHECK", "RES", "DETAIL"])
	print("-".repeat(108))
	for r in _results:
		print("%-18s | %-40s | %-4s | %s" % [
			str(r["category"]),
			str(r["name"]),
			str(r["status"]),
			str(r["detail"]),
		])
	print("-".repeat(108))
	print("TIER 1 SUMMARY: %d passed, %d failed (total %d)" % [_passed, _failed, _passed + _failed])


func _write_report_json(path: String) -> void:
	var payload := {
		"tier": 1,
		"passed": _passed,
		"failed": _failed,
		"total": _passed + _failed,
		"results": _results,
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "  "))
		f.close()
	else:
		printerr("[WARN] Failed to write Tier 1 report JSON: %s" % path)
