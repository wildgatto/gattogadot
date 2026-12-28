extends SceneTree

## T18: Comprehensive Headless Automated QA Suite.
## Run with: godot4 --headless -s res://tests/run_all_tests.gd

const WEAPON_PARTS_PATH := "res://packs/base_campaign/loot/weapon_parts.json"
const COMPLIANCE_CAMPAIGN_PATH := "res://packs/base_campaign/campaigns/compliance_override.json"
const GlbModelLoaderScript = preload("res://core/world/glb_model_loader.gd")

var _passed: int = 0
var _failed: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	print("\n=== QA SUITE SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return true


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _run_all() -> void:
	print("=== Starting GattoGadot Headless QA Suite ===")
	_test_json_files()
	_test_weapon_generator()
	_test_damage_types_matrix()
	_test_sector_and_dungeon_cleanup()
	_test_save_manager_roundtrip()
	_test_campaign_runner()
	_test_milestone3_campaigns_and_bounties()
	_test_phase4a_drone_subversion()
	_test_phase4b_convoy_hauler()
	_test_phase4c_mirror_boss()
	_test_phase4d_relay_chain()
	_test_phase4e_singularity_audit()
	_test_evil_ai_harvester_system()
	_test_milestone9_terrain_landmarks_sidemissions()
	_test_milestone10b_multi_landmark_states()
	_test_milestone10_combat_juice_and_abilities()
	_test_milestone11_legendaries_workbench_vehicles()
	_test_milestone12_market_and_endgame()
	_test_phase5a_visuals()
	_test_phase5b_hud_and_feedback()
	_test_phase5c_workbench_escalation_schema()
	_test_phase6b_live_startup_scene()
	_test_phase7a_us_geography()
	_test_phase7b_us_terrain_streaming()
	_test_phase7c_world_map_and_fast_travel()
	_test_phase7d_live_overlays_and_hotkeys()
	_test_milestone8_governors_and_missions()
	_test_glb_loader_upgrades()
	_test_asset_and_scene_integrity()
	_test_grid_surge_overload()
	_test_adaptive_resistance_stacking()
	GlbModelLoaderScript.clear_caches()


func _collect_json_files(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not name.begins_with("."):
			var full := dir_path.path_join(name)
			if dir.current_is_dir():
				_collect_json_files(full, out)
			elif name.ends_with(".json"):
				out.append(full)
		name = dir.get_next()
	dir.list_dir_end()


func _test_json_files() -> void:
	var files: Array[String] = []
	_collect_json_files("res://packs", files)
	_collect_json_files("res://docs/modding", files)
	_assert(files.size() >= 6, "Expected >= 6 JSON files under packs/ and docs/modding/, got %d" % files.size())

	var valid_count := 0
	for path in files:
		var f := FileAccess.open(path, FileAccess.READ)
		_assert(f != null, "Could not open JSON: %s" % path)
		if f == null:
			continue
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		var ok := typeof(parsed) == TYPE_DICTIONARY or typeof(parsed) == TYPE_ARRAY
		_assert(ok, "Malformed JSON: %s" % path)
		if ok:
			valid_count += 1
			if path.ends_with("manifest.json") and parsed is Dictionary:
				var d: Dictionary = parsed
				_assert(d.has("id") and d.has("name") and d.has("version"), "manifest.json missing id/name/version: %s" % path)
	print("[OK] JSON validation: %d/%d parsed cleanly" % [valid_count, files.size()])


func _collect_files_by_ext(dir_path: String, exts: Array[String], out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not name.begins_with("."):
			if name == "addons" or name == "prototypes":
				name = dir.get_next()
				continue
			var full := dir_path.path_join(name)
			if dir.current_is_dir():
				_collect_files_by_ext(full, exts, out)
			else:
				for ext in exts:
					if name.ends_with(ext):
						out.append(full)
						break
		name = dir.get_next()
	dir.list_dir_end()


func _test_glb_loader_upgrades() -> void:
	# 1. Stylized pass clamps roughness/metallic and attaches hull outline next_pass
	var prev_low := bool(GlbModelLoaderScript.laptop_low_mode)
	GlbModelLoaderScript.set_laptop_low_mode(false)
	var holder := Node3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.1
	mat.metallic = 0.95
	box.material = mat
	mi.mesh = box
	holder.add_child(mi)
	GlbModelLoaderScript.apply_stylized_pass(holder, true)
	var styled := mi.get_surface_override_material(0) as BaseMaterial3D
	_assert(styled != null, "apply_stylized_pass should assign duplicated surface override")
	if styled != null:
		_assert(styled.roughness >= 0.319 or is_equal_approx(styled.roughness, 0.32), "Stylized roughness floor should be >= 0.32 (got %.4f)" % styled.roughness)
		_assert(styled.metallic <= 0.781 or is_equal_approx(styled.metallic, 0.78), "Stylized metallic cap should be <= 0.78 (got %.4f)" % styled.metallic)
		_assert(styled.next_pass is ShaderMaterial, "Stylized pass should attach hull_ink_outline ShaderMaterial when enabled")
	holder.free()

	# 2. Laptop low mode skips next_pass assignment
	GlbModelLoaderScript.set_laptop_low_mode(true)
	var holder_low := Node3D.new()
	var mi_low := MeshInstance3D.new()
	var box_low := BoxMesh.new()
	var mat_low := StandardMaterial3D.new()
	mat_low.roughness = 0.2
	mat_low.metallic = 0.9
	box_low.material = mat_low
	mi_low.mesh = box_low
	holder_low.add_child(mi_low)
	GlbModelLoaderScript.apply_stylized_pass(holder_low, true)
	var styled_low := mi_low.get_surface_override_material(0) as BaseMaterial3D
	_assert(styled_low != null and styled_low.next_pass == null, "laptop_low_mode should skip attaching next_pass outline")
	holder_low.free()
	GlbModelLoaderScript.set_laptop_low_mode(prev_low)

	# 3. Smart subfolder fallback finds existing GLB across fallback dirs
	var sample_glb := ""
	for dpath in GlbModelLoaderScript.FALLBACK_MODEL_DIRS:
		var da := DirAccess.open(dpath)
		if da == null:
			continue
		da.list_dir_begin()
		var fn := da.get_next()
		while fn != "":
			if not da.current_is_dir() and fn.to_lower().ends_with(".glb"):
				sample_glb = fn
				break
			fn = da.get_next()
		da.list_dir_end()
		if not sample_glb.is_empty():
			break
	if not sample_glb.is_empty():
		var fake_path := "res://packs/base_campaign/assets/models/wrong_folder/" + sample_glb
		var resolved := str(GlbModelLoaderScript.resolve_glb_path(fake_path))
		_assert(not resolved.is_empty() and resolved.ends_with(sample_glb), "resolve_glb_path should find %s via fallback dir" % sample_glb)
		_assert(bool(GlbModelLoaderScript.glb_exists(fake_path)), "glb_exists should return true via fallback dir")
	_assert(str(GlbModelLoaderScript.resolve_glb_path("res://does_not_exist_xyz_999.glb")).is_empty(), "resolve_glb_path should return empty for missing file")

	# 4. clear_caches frees orphan prototypes and clears dictionaries
	var proto := Node3D.new()
	GlbModelLoaderScript._node_cache["__test_proto__"] = proto
	GlbModelLoaderScript._packed_cache["__test_packed__"] = PackedScene.new()
	GlbModelLoaderScript.clear_caches()
	_assert(not is_instance_valid(proto), "clear_caches should free prototype Node3D in _node_cache")
	_assert(GlbModelLoaderScript._node_cache.is_empty() and GlbModelLoaderScript._packed_cache.is_empty(), "clear_caches should empty both caches")
	print("[OK] GlbModelLoader upgrades: stylized pass, laptop_low_mode, subfolder fallback, clear_caches verified")


func _test_asset_and_scene_integrity() -> void:
	# 1. Scan core/, scripts/, scenes/ (excluding addons/ and prototypes/) for broken preload() / ext_resource paths
	var files: Array[String] = []
	for root_dir in ["res://core", "res://scripts", "res://scenes"]:
		_collect_files_by_ext(root_dir, [".gd", ".tscn"], files)

	var preload_re := RegEx.new()
	preload_re.compile("preload\\(\\s*\"(res://[^\"]+)\"\\s*\\)")
	var ext_re := RegEx.new()
	ext_re.compile("\\[ext_resource[^\\]]*path=\"(res://[^\"]+)\"")

	var checked_refs := 0
	var broken_refs: Array[String] = []
	for fpath in files:
		var f := FileAccess.open(fpath, FileAccess.READ)
		if f == null:
			continue
		var text := f.get_as_text()
		var re := ext_re if fpath.ends_with(".tscn") else preload_re
		for m in re.search_all(text):
			var target := m.get_string(1)
			checked_refs += 1
			var global_target := ProjectSettings.globalize_path(target)
			if not ResourceLoader.exists(target) and not FileAccess.file_exists(global_target):
				broken_refs.append("%s -> %s" % [fpath, target])
	_assert(broken_refs.is_empty(), "Found %d broken asset/scene references: %s" % [broken_refs.size(), ", ".join(broken_refs)])

	# 2. Verify Pack E textures (tex_*.jpg) and Pack J/M UI art (*.jpg) exist and load cleanly
	var tex_dir_path := "res://packs/base_campaign/assets/textures"
	var tex_checked := 0
	var tex_dir := DirAccess.open(tex_dir_path)
	_assert(tex_dir != null, "Textures directory missing: %s" % tex_dir_path)
	if tex_dir != null:
		tex_dir.list_dir_begin()
		var fname := tex_dir.get_next()
		while fname != "":
			if not tex_dir.current_is_dir() and fname.begins_with("tex_") and fname.to_lower().ends_with(".jpg"):
				var p := tex_dir_path.path_join(fname)
				var g := ProjectSettings.globalize_path(p)
				var exists_ok := FileAccess.file_exists(g) or FileAccess.file_exists(p)
				_assert(exists_ok, "Pack E texture missing on disk: %s" % p)
				var loaded := ResourceLoader.load(p) if ResourceLoader.exists(p) else Image.load_from_file(g)
				_assert(loaded != null, "Pack E texture failed to load: %s" % p)
				tex_checked += 1
			fname = tex_dir.get_next()
		tex_dir.list_dir_end()
	_assert(tex_checked > 0, "Expected at least 1 Pack E tex_*.jpg texture")

	var art_dir_path := "res://packs/base_campaign/assets/ui_art"
	var art_checked := 0
	var art_dir := DirAccess.open(art_dir_path)
	_assert(art_dir != null, "UI art directory missing: %s" % art_dir_path)
	if art_dir != null:
		art_dir.list_dir_begin()
		var afname := art_dir.get_next()
		while afname != "":
			if not art_dir.current_is_dir() and afname.to_lower().ends_with(".jpg"):
				var ap := art_dir_path.path_join(afname)
				var ag := ProjectSettings.globalize_path(ap)
				var aexists := FileAccess.file_exists(ag) or FileAccess.file_exists(ap)
				_assert(aexists, "Pack J/M UI art missing on disk: %s" % ap)
				var aloaded := ResourceLoader.load(ap) if ResourceLoader.exists(ap) else Image.load_from_file(ag)
				_assert(aloaded != null, "Pack J/M UI art failed to load: %s" % ap)
				art_checked += 1
			afname = art_dir.get_next()
		art_dir.list_dir_end()
	_assert(art_checked > 0, "Expected at least 1 Pack J/M ui_art/*.jpg asset")

	print("[OK] Asset & Scene Integrity: %d refs scanned (0 broken), %d Pack E textures, %d UI art assets verified" % [checked_refs, tex_checked, art_checked])


func _test_grid_surge_overload() -> void:
	# Grid Surge Overload: 3 rapid terminal hacks -> sector blackout -> cooldown restore
	var ce_script: GDScript = load("res://core/world/chaos_events.gd")
	var ce: Node = ce_script.new()
	ce.set("chaos_events_enabled", true)
	root.add_child(ce)

	var t := HackableTerminal.new()
	t.add_to_group("hackable_terminals")
	root.add_child(t)
	ce._bind_terminal_for_surge(t)
	ce._bind_terminal_for_surge(t)  # duplicate bind must be deduped
	_assert(ce._surge_bound_terminals.size() == 1, "Surge terminal bind should dedupe by instance id")

	# Single hack must NOT trigger the surge
	t._track_surge_chain()
	_assert(float(ce._surge_blackout_remaining) <= 0.0, "Single hack should not trigger grid surge blackout")

	# Third hack within window triggers 18s blackout
	t.surge_chained.emit(3)
	_assert(float(ce._surge_blackout_remaining) > 0.0, "3rd chained hack should start an 18s blackout")
	var remaining_at_trigger := float(ce._surge_blackout_remaining)
	_assert(remaining_at_trigger > 17.0 and remaining_at_trigger <= 18.0, "Blackout should last 18s (got %.2f)" % remaining_at_trigger)

	# Cooldown: immediate re-trigger within 90s must be ignored
	ce._on_terminal_surge_chained(3, t)
	_assert(absf(float(ce._surge_blackout_remaining) - remaining_at_trigger) < 0.001, "90s cooldown should block re-trigger")

	# Ticking past expiry restores lights and clears blackout
	for l in ce._surge_blacked_lights:
		l.visible = false
	ce._tick_surge_blackout(20.0)
	_assert(float(ce._surge_blackout_remaining) <= 0.0, "Blackout should expire after duration")
	_assert(ce._surge_blacked_lights.size() == 0, "Blacked lights should clear on expiry")

	# After cooldown elapses, a new surge is allowed
	ce._surge_last_trigger.clear()
	ce._on_terminal_surge_chained(3, t)
	_assert(float(ce._surge_blackout_remaining) > 0.0, "Surge should re-trigger after cooldown")

	ce._surge_last_trigger.clear()
	ce._tick_surge_blackout(20.0)  # restore lights state for later tests
	root.remove_child(ce)
	ce.free()
	root.remove_child(t)
	t.free()
	print("[OK] Grid Surge Overload: chain threshold, blackout, cooldown, and restore verified")


func _test_weapon_generator() -> void:
	var table: Dictionary = ProceduralWeaponGenerator.get_table()
	_assert(not table.is_empty(), "ProceduralWeaponGenerator failed to load %s" % WEAPON_PARTS_PATH)
	if table.is_empty():
		return

	var ok_count := 0
	var rng := RandomNumberGenerator.new()
	for i in range(500):
		rng.seed = 1000 + i
		var w := ProceduralWeaponGenerator.generate(rng)
		var valid: bool = (
			w != null
			and w.display_name.length() > 0
			and w.damage >= 1.0
			and w.fire_rate > 0.0
			and w.magazine_size >= 1
			and w.reload_time > 0.0
			and w.effective_range >= 5.0
		)
		if valid:
			ok_count += 1
	_assert(ok_count == 500, "Expected 500 valid rolled weapons, got %d" % ok_count)
	print("[OK] ProceduralWeaponGenerator: %d/500 valid weapons" % ok_count)


func _test_damage_types_matrix() -> void:
	var elements := [
		DamageTypes.Element.KINETIC,
		DamageTypes.Element.INCENDIARY,
		DamageTypes.Element.SHOCK,
		DamageTypes.Element.CORROSIVE,
		DamageTypes.Element.CRYO,
		DamageTypes.Element.RADIATION,
	]
	var layers: Array[String] = ["BIO", "SHIELD", "ARMOR"]
	var checked := 0
	for el in elements:
		for layer in layers:
			var mult := DamageTypes.get_multiplier(el, layer)
			_assert(mult > 0.0 and mult <= 3.0, "Unexpected multiplier %.2f for el=%d layer=%s" % [mult, el, layer])
			checked += 1
	_assert(DamageTypes.get_multiplier(DamageTypes.Element.INCENDIARY, "BIO") == 1.5, "INCENDIARY should excel vs BIO")
	_assert(DamageTypes.get_multiplier(DamageTypes.Element.SHOCK, "SHIELD") == 1.5, "SHOCK should excel vs SHIELD")
	_assert(DamageTypes.get_multiplier(DamageTypes.Element.CORROSIVE, "ARMOR") == 1.5, "CORROSIVE should excel vs ARMOR")
	print("[OK] DamageTypes 6x3 matrix: %d/18 valid multipliers" % checked)


func _test_sector_and_dungeon_cleanup() -> void:
	var base_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var biome := BiomeProfile.new()
	biome.prop_count = 10
	biome.grapple_tower_count = 2
	biome.supply_crate_count = 1
	biome.enemy_count = 1

	var sector_gen_script: GDScript = load("res://core/world/sector_generator.gd")
	var sector_gen: Node3D = sector_gen_script.new()
	sector_gen.set("enable_chunk_streaming", false)
	root.add_child(sector_gen)
	for i in range(30):
		for child in sector_gen.get_children():
			sector_gen.remove_child(child)
			child.free()
		var spawn: Vector3 = sector_gen.call("generate_sector", 5000 + i, biome)
		_assert(spawn.is_finite(), "SectorGenerator spawn invalid for seed %d" % (5000 + i))
	root.remove_child(sector_gen)
	sector_gen.free()

	var dungeon_gen_script: GDScript = load("res://core/world/dungeon_generator.gd")
	var dungeon_gen: Node3D = dungeon_gen_script.new()
	root.add_child(dungeon_gen)
	for i in range(10):
		var dspawn: Vector3 = dungeon_gen.call("generate_dungeon", 9000 + i, 1)
		_assert(dspawn.is_finite(), "DungeonGenerator spawn invalid for seed %d" % (9000 + i))
		for child in dungeon_gen.get_children():
			dungeon_gen.remove_child(child)
			child.free()
	root.remove_child(dungeon_gen)
	dungeon_gen.free()

	var end_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var delta_orphans := end_orphans - base_orphans
	_assert(delta_orphans == 0, "Expected 0 leaked orphan nodes after 30 sectors + 10 dungeons, got %d" % delta_orphans)
	print("[OK] SectorGenerator (30) + DungeonGenerator (10): orphan delta = %d" % delta_orphans)


func _test_save_manager_roundtrip() -> void:
	var sm_script: GDScript = load("res://core/autoloads/save_manager.gd")
	var st_script: GDScript = load("res://core/progression/skill_tree.gd")
	var cr_script: GDScript = load("res://core/narrative/campaign_runner.gd")
	var sm: Node = sm_script.new()
	var st: Node = st_script.new()
	var cr: Node = cr_script.new()
	root.add_child(sm)
	root.add_child(st)
	root.add_child(cr)

	st.set("level", 5)
	st.set("xp", 42)
	st.set("skill_points", 3)
	st.set("unlocked", {"sub_1": 2, "bal_1": 1})

	cr.set("campaign_id", "test:roundtrip")
	cr.set("current_mission_index", 2)
	cr.set("objective_progress", {"obj_a": 3})
	cr.set("alignment_flags", {"breached_uplink": true})

	sm.set("_skill_tree", st)
	sm.set("_campaign_runner", cr)
	var snapshot: Dictionary = sm.call("build_save_dict")

	# Mutate and restore
	st.set("level", 1)
	st.set("xp", 0)
	st.set("unlocked", {})
	cr.set("current_mission_index", 0)
	cr.set("alignment_flags", {})

	sm.call("apply_save_dict", snapshot)
	_assert(int(st.get("level")) == 5 and int(st.get("xp")) == 42 and int(st.get("skill_points")) == 3, "SaveManager failed to restore SkillTree stats")
	var st_unlocked: Dictionary = st.get("unlocked")
	_assert(int(st_unlocked.get("sub_1", 0)) == 2, "SaveManager failed to restore unlocked skills")
	_assert(int(cr.get("current_mission_index")) == 2, "SaveManager failed to restore campaign mission index")
	var cr_flags: Dictionary = cr.get("alignment_flags")
	_assert(bool(cr_flags.get("breached_uplink", false)) == true, "SaveManager failed to restore alignment flags")

	root.remove_child(sm)
	root.remove_child(st)
	root.remove_child(cr)
	sm.free()
	st.free()
	cr.free()
	print("[OK] SaveManager round-trip serialization verified")


func _test_campaign_runner() -> void:
	var cr_script: GDScript = load("res://core/narrative/campaign_runner.gd")
	var cr: Node = cr_script.new()
	root.add_child(cr)
	var loaded: bool = bool(cr.call("load_campaign", COMPLIANCE_CAMPAIGN_PATH))
	_assert(loaded, "CampaignRunner failed to load %s" % COMPLIANCE_CAMPAIGN_PATH)
	if loaded:
		var sb := root.get_node_or_null("/root/SignalBus")
		_assert(sb != null, "SignalBus autoload missing")
		_assert(int(cr.get("current_mission_index")) == 0, "Expected mission 0 on start")
		if sb != null:
			sb.emit_signal("objective_event", "interacted", "term_1", PackedStringArray(["terminal"]), cr)
			sb.emit_signal("objective_event", "enemy_killed", "d1", PackedStringArray(["omnisynergy"]), cr)
			sb.emit_signal("objective_event", "enemy_killed", "d2", PackedStringArray(["omnisynergy"]), cr)
			sb.emit_signal("objective_event", "enemy_killed", "d3", PackedStringArray(["omnisynergy"]), cr)
			sb.emit_signal("objective_event", "interacted", "c1", PackedStringArray(["supply_crate"]), cr)
		_assert(int(cr.get("current_mission_index")) == 1, "Expected CampaignRunner to advance to mission 1 after completing Signal Breach")
		var flags: Dictionary = cr.get("alignment_flags")
		_assert(bool(flags.get("breached_uplink", false)) == true, "Expected breached_uplink alignment flag")
	root.remove_child(cr)
	cr.free()
	print("[OK] CampaignRunner objective progression verified")


func _test_milestone3_campaigns_and_bounties() -> void:
	var cr_script: GDScript = load("res://core/narrative/campaign_runner.gd")
	var cr: Node = cr_script.new()
	root.add_child(cr)
	var sb := root.get_node_or_null("/root/SignalBus")

	# Hostile Merger: load, advance through mission 0 & timed mission 1, test choice_branch
	var hm_ok: bool = bool(cr.call("load_campaign", "res://packs/base_campaign/campaigns/hostile_merger.json"))
	_assert(hm_ok, "Failed to load hostile_merger.json")
	if hm_ok and sb != null:
		sb.emit_signal("objective_event", "sector_visited", "neon_megacity_ruins", PackedStringArray([]), cr)
		sb.emit_signal("objective_event", "interacted", "t1", PackedStringArray(["terminal"]), cr)
		for _i in range(3):
			sb.emit_signal("objective_event", "elemental_kill", "e1", PackedStringArray(["element:SHOCK"]), cr)
		_assert(int(cr.get("current_mission_index")) == 1, "Expected hostile_merger to advance to timed mission 1")
		_assert(float(cr.call("get_time_remaining")) > 0.0, "Expected time_limit_sec countdown > 0 on hm_m2_scrapyard_heist")
		sb.emit_signal("objective_event", "sector_visited", "orbital_scrapyard", PackedStringArray([]), cr)
		sb.emit_signal("objective_event", "interacted", "c1", PackedStringArray(["supply_crate"]), cr)
		sb.emit_signal("objective_event", "interacted", "c2", PackedStringArray(["supply_crate"]), cr)
		sb.emit_signal("objective_event", "interacted", "t2", PackedStringArray(["terminal"]), cr)
		_assert(int(cr.get("current_mission_index")) == 2, "Expected hostile_merger to reach choice_branch mission 2")
		var choices: Array = cr.call("get_active_choices")
		_assert(choices.size() == 2, "Expected 2 choices on hm_m3_boardroom_fork")
		var branched: bool = bool(cr.call("select_choice", "leak_patents"))
		_assert(branched, "select_choice('leak_patents') should succeed")
		var flags: Dictionary = cr.get("alignment_flags")
		_assert(bool(flags.get("chaos_broadcaster", false)) == true, "Expected chaos_broadcaster alignment flag")
		_assert(int(cr.get("current_mission_index")) == 3, "Expected branch to jump to hm_m4_vault_breach (index 3)")

	# Thermal Runaway: load cleanly
	var tr_ok: bool = bool(cr.call("load_campaign", "res://packs/base_campaign/campaigns/thermal_runaway.json"))
	_assert(tr_ok, "Failed to load thermal_runaway.json")

	root.remove_child(cr)
	cr.free()

	# BountyGenerator: 50 contracts
	var bg_script: GDScript = load("res://core/narrative/bounty_generator.gd")
	var valid_bounties := 0
	for i in range(50):
		var c: Dictionary = bg_script.call("generate_contract", 7000 + i)
		if c.has("id") and c.has("biome_id") and c.has("reward_xp") and c.get("missions", []).size() == 1:
			valid_bounties += 1
	_assert(valid_bounties == 50, "Expected 50 valid BountyGenerator contracts, got %d" % valid_bounties)
	print("[OK] Milestone 3: hostile_merger, thermal_runaway, choice_branch, timer, and %d/50 bounties verified" % valid_bounties)


func _test_phase4a_drone_subversion() -> void:
	var enemy_script: GDScript = load("res://core/enemies/enemy_base.gd")
	var ally: CharacterBody3D = enemy_script.new()
	var hostile: CharacterBody3D = enemy_script.new()
	ally.set("enemy_id", "corp_drone")
	ally.set("max_shield", 50.0)
	hostile.set("enemy_id", "corp_enforcer")
	hostile.position = Vector3(5.0, 0.0, 0.0)
	root.add_child(ally)
	root.add_child(hostile)

	# Shielded and unshocked: cannot subvert
	_assert(not bool(ally.call("can_subvert")), "Shielded unshocked drone should not be subvertible")
	# SHOCK damage enables subversion
	ally.call("receive_hit", 5.0, DamageTypes.Element.SHOCK, false, Vector3.ZERO)
	_assert(bool(ally.call("can_subvert")), "Shocked drone should be subvertible")
	var flipped: bool = bool(ally.call("subvert"))
	_assert(flipped and str(ally.get("faction")) == "ALLY", "subvert() should flip faction to ALLY")
	var target: Node3D = ally.call("_acquire_target")
	_assert(target == hostile, "Subverted ALLY drone should target nearest HOSTILE enemy")

	# Campaign load and objective completion
	var cr_script: GDScript = load("res://core/narrative/campaign_runner.gd")
	var cr: Node = cr_script.new()
	root.add_child(cr)
	var loaded: bool = bool(cr.call("load_campaign", "res://packs/base_campaign/campaigns/friendly_fire_protocol.json"))
	_assert(loaded, "Failed to load friendly_fire_protocol.json")
	var sb := root.get_node_or_null("/root/SignalBus")
	if loaded and sb != null:
		sb.emit_signal("objective_event", "sector_visited", "toxic_server_swamp", PackedStringArray([]), cr)
		sb.emit_signal("objective_event", "enemy_subverted", "corp_drone", PackedStringArray(["corp_drone", "faction:ALLY"]), cr)
		sb.emit_signal("objective_event", "enemy_subverted", "corp_drone", PackedStringArray(["corp_drone", "faction:ALLY"]), cr)
		_assert(int(cr.get("current_mission_index")) == 1, "Expected friendly_fire_protocol to advance to mission 1 after 2 subversions")

	root.remove_child(cr)
	cr.free()
	root.remove_child(ally)
	ally.free()
	root.remove_child(hostile)
	hostile.free()
	print("[OK] Phase 4A: drone subversion, ally targeting, and friendly_fire_protocol verified")


func _test_phase4b_convoy_hauler() -> void:
	var convoy_script: GDScript = load("res://core/narrative/convoy_hauler.gd")
	var convoy: Node3D = convoy_script.new()
	var pts: Array[Vector3] = [Vector3.ZERO, Vector3(10.0, 0.0, 0.0)]
	convoy.set("waypoints", pts)
	convoy.set("move_speed", 5.0)
	root.add_child(convoy)

	# Travel along waypoints to escape
	convoy.call("_physics_process", 1.0)
	_assert(convoy.global_position.x > 4.0 and not bool(convoy.get("has_escaped")), "Convoy should advance along waypoints")
	convoy.call("_physics_process", 2.0)
	_assert(bool(convoy.get("has_escaped")), "Convoy should escape upon reaching final waypoint")

	# Reset and destroy all 3 shield pylons
	convoy.call("reset_convoy")
	_assert(not bool(convoy.get("has_escaped")) and int(convoy.call("get_remaining_pylons")) == 3, "reset_convoy should restore 3 pylons")
	convoy.call("damage_pylon", 0, 100.0)
	convoy.call("damage_pylon", 1, 100.0)
	convoy.call("damage_pylon", 2, 100.0)
	_assert(bool(convoy.get("is_disabled")) and bool(convoy.get("core_dropped")), "Destroying 3 pylons should disable convoy and drop core")

	# Campaign load & convoy_intercepted completion
	var cr_script: GDScript = load("res://core/narrative/campaign_runner.gd")
	var cr: Node = cr_script.new()
	root.add_child(cr)
	var loaded: bool = bool(cr.call("load_campaign", "res://packs/base_campaign/campaigns/hostile_supply_chain.json"))
	_assert(loaded, "Failed to load hostile_supply_chain.json")
	var sb := root.get_node_or_null("/root/SignalBus")
	if loaded and sb != null:
		sb.emit_signal("objective_event", "sector_visited", "corp_wasteland", PackedStringArray([]), cr)
		sb.emit_signal("objective_event", "convoy_intercepted", "omni_hauler_alpha", PackedStringArray(["convoy", "black_box_core"]), cr)
		_assert(int(cr.get("current_mission_index")) == 1, "Expected hostile_supply_chain to advance to mission 1 after convoy_intercepted")

	root.remove_child(cr)
	cr.free()
	root.remove_child(convoy)
	convoy.free()
	print("[OK] Phase 4B: ConvoyHauler, pylons, escape reset, and hostile_supply_chain verified")


func _test_phase4c_mirror_boss() -> void:
	var boss_script: GDScript = load("res://core/combat/mirror_boss.gd")
	var boss: CharacterBody3D = boss_script.new()
	boss.set("max_bio", 100.0)
	boss.set("max_shield", 0.0)
	boss.set("max_armor", 0.0)
	root.add_child(boss)

	boss.call("adapt_to_element", DamageTypes.Element.SHOCK)
	_assert(int(boss.get("adapted_element")) == DamageTypes.Element.SHOCK, "ARCHON-9 should adapt to SHOCK element")
	# Phase transition at <= 66% HP
	boss.call("receive_hit", 40.0, DamageTypes.Element.CORROSIVE, false, Vector3.ZERO)
	_assert(int(boss.get("current_phase")) == 2, "ARCHON-9 should transition to phase 2 at <= 66% HP")
	_assert(int(boss.get("adapted_element")) == DamageTypes.Element.CORROSIVE, "ARCHON-9 should re-adapt on phase transition")

	# Campaign load, boss_defeated filter, and both choice branch flags
	var cr_script: GDScript = load("res://core/narrative/campaign_runner.gd")
	var cr: Node = cr_script.new()
	root.add_child(cr)
	var loaded: bool = bool(cr.call("load_campaign", "res://packs/base_campaign/campaigns/boardroom_mirror.json"))
	_assert(loaded, "Failed to load boardroom_mirror.json")
	var sb := root.get_node_or_null("/root/SignalBus")
	if loaded and sb != null:
		sb.emit_signal("objective_event", "sector_visited", "neon_megacity_ruins", PackedStringArray([]), cr)
		sb.emit_signal("objective_event", "interacted", "t1", PackedStringArray(["terminal"]), cr)
		sb.emit_signal("objective_event", "interacted", "t2", PackedStringArray(["terminal"]), cr)
		_assert(int(cr.get("current_mission_index")) == 1, "Expected boardroom_mirror mission 1")
		sb.emit_signal("objective_event", "dungeon_breached", "d1", PackedStringArray([]), cr)
		sb.emit_signal("objective_event", "boss_defeated", "archon_9", PackedStringArray(["archon_9", "boss"]), cr)
		_assert(int(cr.get("current_mission_index")) == 2, "Expected boardroom_mirror to reach choice branch after archon_9 defeated")
		cr.call("select_choice", "assimilate_archon")
		var flags: Dictionary = cr.get("alignment_flags")
		_assert(bool(flags.get("cold_takeover", false)) == true, "Expected cold_takeover alignment flag")

	root.remove_child(cr)
	cr.free()
	root.remove_child(boss)
	boss.free()
	print("[OK] Phase 4C: ARCHON-9 adaptation, phases, boss_defeated, and boardroom_mirror verified")


func _test_phase4d_relay_chain() -> void:
	var rcm_script: GDScript = load("res://core/narrative/relay_chain_manager.gd")
	var rcm: Node = rcm_script.new()
	rcm.set("time_limit_sec", 10.0)
	rcm.set("total_relays", 3)
	root.add_child(rcm)

	rcm.call("start_chain")
	_assert(str(rcm.call("get_ticker_text")) == "OMNI: $420.00", "Initial stock ticker should be OMNI: $420.00")
	rcm.call("hack_relay", "r1")
	_assert(is_equal_approx(float(rcm.get("stock_price")), 280.0), "Stock price should drop to $280 after 1/3 relays")
	# Timeout reset
	rcm.call("_process", 15.0)
	_assert(int(rcm.call("get_hacked_count")) == 0 and is_equal_approx(float(rcm.get("stock_price")), 420.0), "Timer expiry should reset relay chain and ticker")
	# Complete chain
	rcm.call("hack_relay", "r1")
	rcm.call("hack_relay", "r2")
	rcm.call("hack_relay", "r3")
	_assert(bool(rcm.get("is_completed")) and is_equal_approx(float(rcm.get("stock_price")), 0.0), "Hacking 3/3 relays should complete chain and crash stock to $0.00")

	var cr_script: GDScript = load("res://core/narrative/campaign_runner.gd")
	var cr: Node = cr_script.new()
	root.add_child(cr)
	var loaded: bool = bool(cr.call("load_campaign", "res://packs/base_campaign/campaigns/quarterly_earnings_sabotage.json"))
	_assert(loaded, "Failed to load quarterly_earnings_sabotage.json")
	var sb := root.get_node_or_null("/root/SignalBus")
	if loaded and sb != null:
		sb.emit_signal("objective_event", "sector_visited", "corp_wasteland", PackedStringArray([]), cr)
		sb.emit_signal("objective_event", "relay_chain", "omni_broadcast_chain", PackedStringArray(["relay_chain"]), cr)
		_assert(int(cr.get("current_mission_index")) == 1, "Expected quarterly_earnings_sabotage to advance after relay_chain")

	root.remove_child(cr)
	cr.free()
	root.remove_child(rcm)
	rcm.free()
	print("[OK] Phase 4D: RelayChainManager, ticker, timeout reset, and quarterly_earnings_sabotage verified")


func _test_phase4e_singularity_audit() -> void:
	var cr_script: GDScript = load("res://core/narrative/campaign_runner.gd")
	var sm_script: GDScript = load("res://core/autoloads/save_manager.gd")
	var cr: Node = cr_script.new()
	var sm: Node = sm_script.new()
	root.add_child(cr)
	root.add_child(sm)

	var loaded: bool = bool(cr.call("load_campaign", "res://packs/base_campaign/campaigns/singularity_audit.json"))
	_assert(loaded, "Failed to load singularity_audit.json")

	# Test all 3 alignment paths
	cr.set("alignment_flags", {"chaos_saboteur": 2, "cold_takeover": 0})
	_assert(str(cr.call("get_dominant_alignment")) == "chaos_saboteur", "Expected chaos_saboteur dominant alignment")
	cr.set("current_mission_index", 1)
	var v_chaos: Dictionary = cr.call("get_active_alignment_variant")
	_assert(str(v_chaos.get("reward_blueprint", "")) == "blueprint_anarchy_arc_cannon", "Expected anarchy arc cannon blueprint for chaos_saboteur")

	cr.set("alignment_flags", {"chaos_saboteur": 1, "cold_takeover": 3})
	_assert(str(cr.call("get_dominant_alignment")) == "cold_takeover", "Expected cold_takeover dominant alignment")
	var v_cold: Dictionary = cr.call("get_active_alignment_variant")
	_assert(str(v_cold.get("reward_blueprint", "")) == "blueprint_monopoly_rail_lance", "Expected monopoly rail lance blueprint for cold_takeover")

	cr.set("alignment_flags", {"chaos_saboteur": 1, "cold_takeover": 1})
	_assert(str(cr.call("get_dominant_alignment")) == "rogue_wild_card", "Expected rogue_wild_card when tied")
	var v_wild: Dictionary = cr.call("get_active_alignment_variant")
	_assert(str(v_wild.get("reward_blueprint", "")) == "blueprint_wildcard_singularity_rifle", "Expected wildcard rifle blueprint for rogue_wild_card")

	# Verify SaveManager persistence of alignment flags
	sm.set("_campaign_runner", cr)
	var snap: Dictionary = sm.call("build_save_dict")
	cr.set("alignment_flags", {})
	sm.call("apply_save_dict", snap)
	var restored: Dictionary = cr.get("alignment_flags")
	_assert(int(restored.get("chaos_saboteur", 0)) == 1 and int(restored.get("cold_takeover", 0)) == 1, "SaveManager should persist alignment flag tallies")

	root.remove_child(sm)
	sm.free()
	root.remove_child(cr)
	cr.free()
	print("[OK] Phase 4E: alignment persistence, 3 endings, and singularity_audit verified")


func _test_phase5a_visuals() -> void:
	var smf: GDScript = load("res://core/visuals/stylized_mesh_factory.gd")
	_assert(smf != null, "stylized_mesh_factory.gd failed to load")

	# Shader compilation/loading
	var ink_shader: Shader = load("res://core/visuals/ink_outline.gdshader")
	var cel_shader: Shader = load("res://core/visuals/cel_material.gdshader")
	_assert(ink_shader != null, "ink_outline.gdshader failed to load")
	_assert(cel_shader != null, "cel_material.gdshader failed to load")

	# StylizedMeshFactory archetypes
	var archetypes: Array[String] = [
		"weapon_viewmodel", "corp_drone", "corp_enforcer",
		"mirror_boss", "hover_bike", "convoy_hauler",
	]
	for arch in archetypes:
		var node: Node3D = smf.call("build", arch)
		_assert(node != null and node.get_child_count() >= 3, "StylizedMeshFactory.%s should produce multi-part node" % arch)
		node.free()

	# Subverted vs hostile drone visor color differs
	var hostile_drone: Node3D = smf.call("build_corp_drone", false)
	var ally_drone: Node3D = smf.call("build_corp_drone", true)
	var h_visor := hostile_drone.get_node_or_null("Visor") as MeshInstance3D
	var a_visor := ally_drone.get_node_or_null("Visor") as MeshInstance3D
	_assert(h_visor != null and a_visor != null, "corp_drone should have Visor node")
	if h_visor and a_visor:
		var h_col: Color = (h_visor.material_override as ShaderMaterial).get_shader_parameter("emission_color")
		var a_col: Color = (a_visor.material_override as ShaderMaterial).get_shader_parameter("emission_color")
		_assert(h_col != a_col, "subverted and hostile corp_drone visors should have distinct colors")
	hostile_drone.free()
	ally_drone.free()

	# Outline toggle state
	var quad: MeshInstance3D = smf.call("create_outline_quad", true)
	_assert(bool(smf.call("is_outline_enabled")) and quad.visible, "Outline quad should start enabled/visible")
	smf.call("apply_outline_toggle", quad, false)
	_assert(not bool(smf.call("is_outline_enabled")) and not quad.visible, "Outline quad should disable cleanly")
	smf.call("apply_outline_toggle", quad, true)
	_assert(bool(smf.call("is_outline_enabled")) and quad.visible, "Outline quad should re-enable cleanly")
	quad.free()

	# Loot pickup beam color mapping & scene nodes
	var seen_colors: Array[Color] = []
	for r in range(5):
		var c := CoreLootPickup.get_rarity_beam_color(r)
		_assert(not seen_colors.has(c), "Rarity %d should have distinct beam color" % r)
		seen_colors.append(c)

	var loot_scene: PackedScene = load("res://core/combat/loot_pickup.tscn")
	_assert(loot_scene != null, "loot_pickup.tscn failed to load")
	if loot_scene:
		var inst := loot_scene.instantiate()
		_assert(inst.get_node_or_null("RarityBeam") != null, "loot_pickup.tscn missing RarityBeam")
		_assert(inst.get_node_or_null("GroundRing") != null, "loot_pickup.tscn missing GroundRing")
		inst.free()

	print("[OK] Phase 5A: shaders, StylizedMeshFactory, outline toggle, and loot beams verified")


func _test_phase5b_hud_and_feedback() -> void:
	# DamageNumber3D color/label resolution
	var dmg_script: GDScript = load("res://core/ui/damage_number.gd")
	_assert(dmg_script != null, "damage_number.gd failed to load")
	_assert(dmg_script.call("get_element_color", "SHOCK") != dmg_script.call("get_element_color", "INCENDIARY"), "SHOCK and INCENDIARY colors should differ")
	_assert(str(dmg_script.call("format_callout", 120.0, true, false, "")).contains("CRIT"), "Crit callout should include CRIT")
	_assert(str(dmg_script.call("format_callout", 95.0, false, true, "")).contains("SHIELD CRITICAL"), "Shield crit callout should include SHIELD CRITICAL")
	_assert(str(dmg_script.call("format_callout", 0.0, false, false, "IMMUNE")) == "IMMUNE", "Immune callout should return IMMUNE")
	_assert(str(dmg_script.call("format_callout", 15.0, false, false, "RESIST")).contains("RESIST"), "Resist callout should include RESIST")

	# TacticalMinimap blip classification
	var map_script: GDScript = load("res://core/ui/tactical_minimap.gd")
	var enemy_node := Node3D.new()
	enemy_node.add_to_group("enemies")
	var ally_node := Node3D.new()
	ally_node.add_to_group("subverted_allies")
	var convoy_node := Node3D.new()
	convoy_node.add_to_group("convoy_haulers")
	var obj_node := Node3D.new()
	obj_node.add_to_group("uplink_zones")
	_assert(str(map_script.call("classify_node", enemy_node)) == "hostile", "Enemy node should classify as hostile")
	_assert(str(map_script.call("classify_node", ally_node)) == "ally", "Subverted ally node should classify as ally")
	_assert(str(map_script.call("classify_node", convoy_node)) == "convoy", "Convoy node should classify as convoy")
	_assert(str(map_script.call("classify_node", obj_node)) == "objective", "UplinkZone node should classify as objective")
	enemy_node.free()
	ally_node.free()
	convoy_node.free()
	obj_node.free()

	# CombatHUD 4-slot sync & vitals
	var hud_scene: PackedScene = load("res://core/ui/combat_hud.tscn")
	_assert(hud_scene != null, "combat_hud.tscn failed to load")
	if hud_scene:
		var hud: Node = hud_scene.instantiate()
		root.add_child(hud)
		hud.call("sync_loadout", [
			{"name": "Arc Rifle", "element": "SHOCK", "ammo": 24, "reserve": 120},
			{"name": "Pyro SMG", "element": "INCENDIARY", "ammo": 30, "reserve": 180},
			{"name": "Acid Shotgun", "element": "CORROSIVE", "ammo": 8, "reserve": 40},
			{"name": "Cryo Lance", "element": "CRYO", "ammo": 10, "reserve": 50},
		], 1)
		_assert(int(hud.get("active_slot")) == 1, "HUD active_slot should sync to 1")
		var ammo_lbl := hud.get_node_or_null("%AmmoLabel") as Label
		_assert(ammo_lbl != null and ammo_lbl.text == "30 / 180", "HUD AmmoLabel should show active slot ammo/reserve")
		hud.call("update_vitals", 75.0, 100.0, 50.0, 100.0)
		hud.call("update_vitals", 75.0, 100.0, 0.0, 100.0)
		_assert(float(hud.get("_shield_break_flash")) > 0.5, "HUD should trigger shield-break flash when shield drops to 0")
		hud.call("update_mission_tracker", "Sabotage Relays", "2 / 3", 64.5)
		var stock_lbl := hud.get_node_or_null("%StockLabel") as Label
		_assert(stock_lbl != null and stock_lbl.visible and stock_lbl.text.contains("64.50"), "HUD StockLabel should display OMNI stock price")
		root.remove_child(hud)
		hud.free()

	# WeaponViewmodel recoil & elemental tint
	var vm_script: GDScript = load("res://core/combat/weapon_viewmodel.gd")
	var vm: Node3D = vm_script.new()
	vm.call("fire")
	_assert(float(vm.get("_recoil")) > 0.0, "WeaponViewmodel.fire() should apply recoil kickback")
	var w := ProceduralWeaponGenerator.generate()
	w.element = DamageTypes.Element.SHOCK
	vm.call("set_weapon", w)
	var ec: Color = vm.get("element_color")
	_assert(ec.b > ec.r, "WeaponViewmodel SHOCK tint should be cyan/blue dominant")
	vm.free()

	print("[OK] Phase 5B: damage numbers, minimap blips, CombatHUD, and weapon viewmodel verified")


func _test_phase5c_workbench_escalation_schema() -> void:
	# WeaponWorkbench salvage, swap & stat recalculation
	var wb_script: GDScript = load("res://core/combat/weapon_workbench.gd")
	var wb: Node = wb_script.new()
	var w_donor := ProceduralWeaponGenerator.generate()
	var w_target := ProceduralWeaponGenerator.generate()
	var extracted: Array = wb.call("salvage_weapon", w_donor)
	_assert(extracted.size() == 5, "Salvaging a weapon should yield 5 procedural parts")
	_assert(int(wb.call("get_total_part_count")) == 5, "Workbench should store 5 salvaged parts")
	var swapped: bool = bool(wb.call("swap_part", w_target, "barrel", 0))
	_assert(swapped, "Swapping salvaged barrel onto target weapon should succeed")

	# EscalationArena wave scaling, modifiers & high score
	var esc_script: GDScript = load("res://core/modes/escalation_arena.gd")
	var esc: Node = esc_script.new()
	esc.call("start_run", "neon_docks")
	_assert(int(esc.get("current_wave")) == 1, "EscalationArena should start on wave 1")
	esc.call("mark_wave_cleared")
	esc.call("advance_wave") # wave 2
	esc.call("advance_wave") # wave 3 -> modifier unlocked
	var mods: Array = esc.get("active_modifiers")
	_assert(mods.size() >= 1, "EscalationArena should activate a corporate modifier at wave 3")
	esc.call("mark_wave_cleared")
	_assert(int(esc.get("best_wave")) == 3, "EscalationArena best_wave should update to 3")

	# SaveManager persistence of salvaged parts & escalation best_wave
	var sm_script: GDScript = load("res://core/autoloads/save_manager.gd")
	var sm: Node = sm_script.new()
	sm.set("_workbench", wb)
	sm.set("_escalation_arena", esc)
	var snap: Dictionary = sm.call("build_save_dict")
	_assert(snap.has("workbench") and snap.has("escalation"), "SaveManager snapshot should include workbench and escalation")
	esc.set("best_wave", 0)
	sm.call("apply_save_dict", snap)
	_assert(int(sm.get("escalation_best_wave")) == 3, "SaveManager should restore escalation_best_wave")
	sm.free()
	wb.free()
	esc.free()

	# campaign.schema.json validation check for M3 & M4 fields
	var sf := FileAccess.open("res://docs/modding/schemas/campaign.schema.json", FileAccess.READ)
	_assert(sf != null, "campaign.schema.json should be readable")
	if sf != null:
		var raw := sf.get_as_text()
		for key in [
			"hold_zone", "time_limit_sec", "choice_branch", "alignment_flag",
			"elemental_kill", "encore_clear", "enemy_subverted",
			"convoy_intercepted", "boss_defeated", "relay_chain",
			"required_alignment", "alignment_variant",
		]:
			_assert(raw.contains(key), "campaign.schema.json missing key: %s" % key)

	# Validate all built-in campaigns parse cleanly
	var campaign_files: Array[String] = []
	_collect_json_files("res://packs/base_campaign/campaigns", campaign_files)
	_assert(campaign_files.size() >= 8, "Expected >= 8 built-in campaigns, got %d" % campaign_files.size())
	for cpath in campaign_files:
		var cf := FileAccess.open(cpath, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(cf.get_as_text()) if cf else null
		_assert(parsed is Dictionary and (parsed as Dictionary).has("id") and (parsed as Dictionary).has("missions"), "Invalid campaign JSON: %s" % cpath)

	print("[OK] Phase 5C: WeaponWorkbench, EscalationArena, SaveManager sync, and campaign schema verified")


func _test_phase7a_us_geography() -> void:
	var us_map := load("res://core/world/us_world_map.gd")
	_assert(us_map != null, "USWorldMap script should load")
	if us_map == null:
		return

	# Lat/lon round-trip conversion
	var nyc_w: Vector2 = us_map.latlon_to_world(40.7128, -74.0060)
	var nyc_ll: Vector2 = us_map.world_to_latlon(nyc_w)
	_assert(absf(nyc_ll.x - 40.7128) < 0.05 and absf(nyc_ll.y - (-74.0060)) < 0.05, "lat/lon round-trip failed for NYC")

	# Elevation sanity: Rockies higher than Great Plains
	var rockies_w: Vector2 = us_map.latlon_to_world(39.7392, -106.0)
	var plains_w: Vector2 = us_map.latlon_to_world(39.0, -96.0)
	var rockies_h: float = us_map.get_height(rockies_w.x, rockies_w.y)
	var plains_h: float = us_map.get_height(plains_w.x, plains_w.y)
	_assert(rockies_h > 0.0 and plains_h > 0.0, "Rockies and Great Plains must have positive elevation")
	_assert(rockies_h > plains_h + 20.0, "Rockies (%.1f) should be higher than Great Plains (%.1f)" % [rockies_h, plains_h])

	# Water detection: Atlantic, Pacific, Gulf, Great Lakes
	var atlantic_w: Vector2 = us_map.latlon_to_world(35.0, -70.0)
	var pacific_w: Vector2 = us_map.latlon_to_world(38.0, -124.8)
	var gulf_w: Vector2 = us_map.latlon_to_world(26.0, -90.0)
	var lake_sup_w: Vector2 = us_map.latlon_to_world(47.4, -87.7)
	_assert(us_map.is_water(atlantic_w.x, atlantic_w.y), "Atlantic Ocean should be water")
	_assert(us_map.is_water(pacific_w.x, pacific_w.y), "Pacific Ocean should be water")
	_assert(us_map.is_water(gulf_w.x, gulf_w.y), "Gulf of Mexico should be water")
	_assert(us_map.is_water(lake_sup_w.x, lake_sup_w.y), "Lake Superior should be water")

	# 50 hubs & biome lookup (48 continental on land; AK/HI use insets)
	var hubs: Array = us_map.get_all_hubs()
	_assert(hubs.size() == 50, "Expected 50 US State Hubs, got %d" % hubs.size())
	for h in hubs:
		var hid: String = str(h.get("id", ""))
		if not str(h.get("inset", "")).is_empty():
			continue
		var wp: Vector2 = us_map.get_hub_world_pos(hid)
		var b: String = us_map.get_biome(wp.x, wp.y)
		_assert(b != "", "Hub %s should have a biome label" % hid)

	# Flat hub-pad blending at nyc_spire
	var nyc_hub_pos: Vector2 = us_map.get_hub_world_pos("nyc_spire")
	var h0: float = us_map.get_height(nyc_hub_pos.x, nyc_hub_pos.y)
	var h40: float = us_map.get_height(nyc_hub_pos.x + 40.0, nyc_hub_pos.y + 40.0)
	_assert(absf(h0 - h40) < 0.01, "NYC Spire hub pad should be flat within 90m radius (%.2f vs %.2f)" % [h0, h40])

	# Nearest hub check
	var nearest: Dictionary = us_map.get_nearest_hub(nyc_hub_pos + Vector2(10.0, 10.0))
	_assert(str(nearest.get("id", "")) == "nyc_spire", "Nearest hub to NYC Spire should be nyc_spire")

	print("[OK] Phase 7A: USWorldMap geography, heightmap, water detection, 12 hubs & flat-pad blending verified")


func _test_phase7b_us_terrain_streaming() -> void:
	var us_map := load("res://core/world/us_world_map.gd")
	var chunk_script := load("res://core/world/us_terrain_chunk.gd")
	var sg_script := load("res://core/world/sector_generator.gd")
	_assert(chunk_script != null and sg_script != null, "USTerrainChunk and SectorGenerator should load")
	if chunk_script == null or sg_script == null:
		return

	# Verify seamless shared-edge heights between adjacent chunks
	var c_size: float = 120.0
	var c0_center: Vector2 = us_map.get_hub_world_pos("denver_cryo_peak")
	var c1_center: Vector2 = c0_center + Vector2(c_size, 0.0)
	var h_left_edge: float = us_map.get_height(c0_center.x + c_size * 0.5, c0_center.y)
	var h_right_edge: float = us_map.get_height(c1_center.x - c_size * 0.5, c1_center.y)
	_assert(absf(h_left_edge - h_right_edge) < 0.0001, "Adjacent chunk edge heights must match seamlessly")

	# Verify water plane generation on an ocean/coastal chunk
	var ocean_center: Vector2 = us_map.latlon_to_world(35.0, -70.0)
	var ocean_chunk: Node3D = chunk_script.new()
	ocean_chunk.call("build", Vector2i(0, 0), c_size, 8, ocean_center)
	_assert(bool(ocean_chunk.get("has_water")), "Ocean chunk must detect water")
	_assert(ocean_chunk.get("water_plane") != null, "Ocean chunk must spawn a water plane")
	ocean_chunk.free()

	# Verify inland mountain chunk has no water plane
	var land_chunk: Node3D = chunk_script.new()
	land_chunk.call("build", Vector2i(0, 0), c_size, 8, c0_center)
	_assert(not bool(land_chunk.get("has_water")), "Denver Cryo-Peak chunk should not have water")
	land_chunk.free()

	# Verify biome transition signal emission
	var sg: Node3D = sg_script.new()
	sg.set("us_world_mode", true)
	sg.set("enable_chunk_streaming", false)
	var fired := {"count": 0, "hub": "", "biome": ""}
	sg.connect("us_region_changed", func(hname: String, bid: String, _blabel: String) -> void:
		fired["count"] = int(fired["count"]) + 1
		fired["hub"] = hname
		fired["biome"] = bid
	)
	sg.call("teleport_to_us_hub", "nyc_spire")
	sg.call("teleport_to_us_hub", "denver_cryo_peak")
	_assert(int(fired["count"]) == 2, "Expected 2 us_region_changed signals, got %d" % int(fired["count"]))
	_assert(str(fired["hub"]) == "Denver Cryo-Peak", "Expected hub 'Denver Cryo-Peak', got '%s'" % str(fired["hub"]))
	sg.free()

	print("[OK] Phase 7B: seamless chunk edges, water plane generation & biome transition signals verified")


func _test_phase7c_world_map_and_fast_travel() -> void:
	var map_scene: PackedScene = load("res://core/ui/world_map_ui.tscn")
	var sg_script: GDScript = load("res://core/world/sector_generator.gd")
	var sm_script: GDScript = load("res://core/autoloads/save_manager.gd")
	_assert(map_scene != null, "WorldMapUI scene should load")
	if map_scene == null:
		return

	var map_ui := map_scene.instantiate()
	var sg: Node3D = sg_script.new()
	sg.set("us_world_mode", true)
	sg.set("enable_chunk_streaming", false)
	var player := Node3D.new()
	map_ui.call("bind_world", sg, player)
	map_ui.call("_ready")

	# Verify toggle (N)
	_assert(not bool(map_ui.get("is_open")), "WorldMapUI should start closed")
	map_ui.call("toggle_map")
	_assert(bool(map_ui.get("is_open")), "WorldMapUI should open when toggled")
	map_ui.call("toggle_map")
	_assert(not bool(map_ui.get("is_open")), "WorldMapUI should close when toggled again")

	# Verify 50 hub markers & highway links
	_assert(int(map_ui.call("get_hub_button_count")) == 50, "WorldMapUI should create 50 hub markers")
	_assert(int(map_ui.call("get_highway_edge_count")) >= 40, "WorldMapUI should have >= 40 highway edges")

	# Fast Travel chain: continental + Alaska + Hawaii hubs
	for hid in ["nyc_spire", "tampa_bay_node", "denver_cryo_peak", "seattle_geothermal_foundry", "anchorage_glacier_fjord", "honolulu_caldera_ring"]:
		var ok: bool = bool(map_ui.call("fast_travel_to", hid))
		_assert(ok, "Fast travel to %s should succeed" % hid)
		_assert(str(map_ui.get("active_hub_id")) == hid, "active_hub_id should update to %s" % hid)

	# Verify SaveManager persistence of discovered hubs
	var sm: Node = sm_script.new()
	sm.call("discover_hub", "tampa_bay_node")
	sm.call("discover_hub", "denver_cryo_peak")
	var snap: Dictionary = sm.call("build_save_dict")
	_assert(snap.has("world"), "SaveManager snapshot should include world section")
	var sm2: Node = sm_script.new()
	sm2.call("apply_save_dict", snap)
	var dh: Array = sm2.get("discovered_hubs")
	_assert(dh.has("tampa_bay_node") and dh.has("denver_cryo_peak"), "SaveManager should restore discovered_hubs")

	sm.free()
	sm2.free()
	player.free()
	sg.free()
	map_ui.free()
	print("[OK] Phase 7C: WorldMapUI toggle, 12 hubs, highways, Fast Travel & SaveManager persistence verified")


func _test_phase6b_live_startup_scene() -> void:
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_assert(main_scene != null, "scenes/main.tscn failed to load")
	if main_scene == null:
		return
	var inst := main_scene.instantiate()
	root.add_child(inst)

	# 1. CombatHUD (not legacy hud.tscn)
	var hud := inst.get_node_or_null("CombatHUD")
	_assert(hud != null, "scenes/main.tscn must instantiate CombatHUD")
	_assert(inst.get_node_or_null("HUD") == null, "scenes/main.tscn must not instantiate legacy HUD")

	# 2. Player auto-equips 4-slot elemental loadout with ammo > 0
	var player := inst.get_node_or_null("Player")
	_assert(player != null, "scenes/main.tscn missing Player")
	if player != null and player.has_method("get_loadout_snapshot"):
		var snap: Array = player.call("get_loadout_snapshot")
		_assert(snap.size() == 4, "Player should auto-equip 4 weapon slots, got %d" % snap.size())
		if snap.size() == 4:
			_assert(int(snap[0].get("ammo", 0)) > 0, "Player active weapon ammo must be > 0")
			_assert(str(snap[0].get("element", "")) == "SHOCK", "Slot 1 should be SHOCK")
			_assert(str(snap[1].get("element", "")) == "INCENDIARY", "Slot 2 should be INCENDIARY")
			_assert(str(snap[2].get("element", "")) == "RADIATION", "Slot 3 should be RADIATION")
			_assert(str(snap[3].get("element", "")) == "CORROSIVE", "Slot 4 should be CORROSIVE")

	# 3. Sunset megacity plaza entities
	var plaza := inst.get_node_or_null("WorldContainer/NeonMegacityRuins")
	_assert(plaza != null, "WorldContainer/NeonMegacityRuins should be spawned on startup")
	if plaza != null:
		var ready_bike := plaza.get_node_or_null("ReadyHoverBike")
		_assert(ready_bike != null, "ReadyHoverBike missing in plaza")
		if ready_bike != null and not AssetResolver.list_models(AssetResolver.DIR_HOVER_BIKE).is_empty():
			for child in ready_bike.get_children():
				if child is MeshInstance3D:
					_assert(not (child as MeshInstance3D).visible, "Procedural fallback MeshInstance3D '%s' should be hidden when custom HoverBike GLB is loaded" % child.name)
		_assert(plaza.get_node_or_null("SubvertedCorpDrone") != null, "SubvertedCorpDrone missing in plaza")
		_assert(plaza.get_node_or_null("CorpEnforcer_0") != null, "CorpEnforcer_0 missing in plaza")
		_assert(plaza.get_node_or_null("CorpEnforcer_1") != null, "CorpEnforcer_1 missing in plaza")
		_assert(plaza.get_node_or_null("CorpEnforcer_2") != null, "CorpEnforcer_2 missing in plaza")
		_assert(plaza.get_node_or_null("ConvoyHauler") != null, "ConvoyHauler missing in plaza")
		var uplink := plaza.get_node_or_null("UplinkZone")
		_assert(uplink != null and uplink.get_node_or_null("HoloStockBillboard/OmniStockBillboard") != null, "UplinkZone stock billboard missing")
		_assert(plaza.get_node_or_null("PlazaLootBeam_0") != null and plaza.get_node_or_null("PlazaLootBeam_1") != null, "Plaza loot beams missing")

	root.remove_child(inst)
	inst.free()
	print("[OK] Phase 6B: live main.tscn CombatHUD, 4-slot loadout, and sunset megacity plaza verified")


func _make_key_event(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	ev.echo = false
	return ev


func _test_phase7d_live_overlays_and_hotkeys() -> void:
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_assert(main_scene != null, "scenes/main.tscn failed to load for Phase 7D")
	if main_scene == null:
		return
	var inst := main_scene.instantiate()
	root.add_child(inst)

	# Dismiss any auto-started intro cutscene so live gameplay hotkeys are active.
	var vcp := inst.get_node_or_null("VideoCutscenePlayer")
	if vcp != null and bool(vcp.get("is_playing")) and vcp.has_method("stop_cutscene"):
		vcp.call("stop_cutscene", false)
	var cd := inst.get_node_or_null("CutsceneDirector")
	if cd != null and bool(cd.get("is_playing")) and cd.has_method("abort_cutscene"):
		cd.call("abort_cutscene", true)

	var map_ui := inst.get_node_or_null("WorldMapUI") as CanvasLayer
	var wb_ui := inst.get_node_or_null("WorkbenchUI") as CanvasLayer
	var player := inst.get_node_or_null("Player")
	var hud := inst.get_node_or_null("CombatHUD")
	_assert(map_ui != null, "scenes/main.tscn must instantiate WorldMapUI")
	_assert(wb_ui != null, "scenes/main.tscn must instantiate WorkbenchUI")
	_assert(map_ui != null and not bool(map_ui.get("is_open")), "WorldMapUI should start closed in main.tscn")
	_assert(wb_ui != null and not wb_ui.visible, "WorkbenchUI should start hidden in main.tscn")

	# N toggles WorldMapUI
	inst.call("_unhandled_input", _make_key_event(KEY_N))
	_assert(map_ui != null and bool(map_ui.get("is_open")), "KEY_N should open WorldMapUI")

	# B switches to WorkbenchUI and hides WorldMapUI
	inst.call("_unhandled_input", _make_key_event(KEY_B))
	_assert(wb_ui != null and wb_ui.visible, "KEY_B should open WorkbenchUI")
	_assert(map_ui != null and not bool(map_ui.get("is_open")), "KEY_B should close WorldMapUI")

	# Escape closes open overlays
	inst.call("_unhandled_input", _make_key_event(KEY_ESCAPE))
	_assert(wb_ui != null and not wb_ui.visible, "KEY_ESCAPE should close WorkbenchUI")
	_assert(map_ui != null and not bool(map_ui.get("is_open")), "KEY_ESCAPE should keep WorldMapUI closed")

	# V summons HoverBike
	if player != null:
		player.call("_unhandled_input", _make_key_event(KEY_V))
		var bike := inst.get_node_or_null("SummonedHoverBike")
		_assert(bike != null, "KEY_V should summon SummonedHoverBike")

		# Tab cycles active weapon slot 0 -> 1
		_assert(int(player.call("get_active_slot")) == 0, "Initial weapon slot should be 0")
		player.call("_unhandled_input", _make_key_event(KEY_TAB))
		_assert(int(player.call("get_active_slot")) == 1, "KEY_TAB should cycle weapon slot to 1")

	# Fast Travel nyc_spire -> tampa_bay_node
	if map_ui != null:
		var ok: bool = bool(map_ui.call("fast_travel_to", "tampa_bay_node"))
		_assert(ok, "Fast travel to tampa_bay_node should succeed from main.tscn")
		_assert(inst.get_node_or_null("WorldContainer/USOpenWorld_tampa_bay_node") != null, "USOpenWorld_tampa_bay_node should be mounted")
		_assert(not bool(map_ui.get("is_open")), "WorldMapUI should close after fast travel")
		if hud != null:
			_assert(str(inst.get("_active_region_banner")).contains("TAMPA BAY NODE"), "Region banner should update to TAMPA BAY NODE")

		# Return to nyc_spire cleanly restores NeonMegacityRuins
		var back_ok: bool = bool(map_ui.call("fast_travel_to", "nyc_spire"))
		_assert(back_ok, "Fast travel back to nyc_spire should succeed")
		_assert(inst.get_node_or_null("WorldContainer/NeonMegacityRuins") != null, "Returning to nyc_spire should restore NeonMegacityRuins")
		_assert(inst.get_node_or_null("WorldContainer/USOpenWorld_tampa_bay_node") == null, "Returning to nyc_spire should clear previous US world node")

	root.remove_child(inst)
	inst.free()
	print("[OK] Phase 7D: live main.tscn overlays (N/B/Esc), HoverBike (V), Weapon Cycle (Tab) & Fast Travel verified")


func _test_milestone8_governors_and_missions() -> void:
	var us_map := load("res://core/world/us_world_map.gd")
	var mm_script := load("res://core/missions/mission_manager.gd")
	var smb_script := load("res://core/world/state_map_builder.gd")
	var sm_script := load("res://core/autoloads/save_manager.gd")
	var gov_scene: PackedScene = load("res://core/npcs/governor_npc.tscn")

	_assert(mm_script != null and smb_script != null and gov_scene != null, "Milestone 8 scripts/scenes should load")
	if mm_script == null or smb_script == null or gov_scene == null:
		return

	var mm: Node = mm_script.new()
	root.add_child(mm)
	mm.call("load_data")

	# 1. All 50 hubs have a valid Governor (with npcs/gov_<xx> asset_id) and Mission
	var hubs: Array = us_map.get_all_hubs()
	_assert(hubs.size() == 50, "Expected 50 US hubs for Milestone 8")
	for h in hubs:
		var hid := str(h.get("id", ""))
		var code := str(h.get("state_code", "")).to_lower()
		var g: Dictionary = mm.call("get_governor", hid)
		var m: Dictionary = mm.call("get_mission", hid)
		_assert(not g.is_empty() and str(g.get("name", "")).length() > 0, "Missing Governor for hub: %s" % hid)
		_assert(str(g.get("asset_id", "")) == "npcs/gov_%s" % code, "Governor %s asset_id should be npcs/gov_%s (got %s)" % [hid, code, str(g.get("asset_id", ""))])
		_assert(not m.is_empty() and str(m.get("title", "")).length() > 0, "Missing Mission for hub: %s" % hid)
		var theme: Dictionary = smb_script.call("get_state_theme", hid)
		_assert(theme.has("sky_top") and theme.has("fog"), "StateMapBuilder theme missing for %s" % hid)

	# 2. Fast travel / set-piece build for continental + Alaska + Hawaii hubs
	var test_parent := Node3D.new()
	root.add_child(test_parent)
	for hid in ["tampa_bay_node", "denver_cryo_peak", "seattle_geothermal_foundry", "anchorage_glacier_fjord", "honolulu_caldera_ring"]:
		var info: Dictionary = smb_script.call("build_hub_set_piece", test_parent, hid, 0.0)
		var sp_root: Node3D = info.get("root", null)
		_assert(sp_root != null, "StateMapBuilder should create set-piece root for %s" % hid)
		_assert(sp_root.get_node_or_null("ArrivalPad") != null, "Set-piece for %s should have ArrivalPad" % hid)
		var npc: Node3D = gov_scene.instantiate()
		test_parent.add_child(npc)
		npc.call("setup", mm.call("get_governor", hid))
		_assert(npc.get_node_or_null("NameLabel") != null, "GovernorNPC for %s should have NameLabel" % hid)
		_assert(npc.get_node_or_null("MissionMarker") != null, "GovernorNPC for %s should have MissionMarker" % hid)
		npc.free()
		sp_root.free()
	root.remove_child(test_parent)
	test_parent.free()

	# 3. Accept mission, advance/complete, turn in, save & reload via SaveManager
	var accepted: bool = bool(mm.call("accept_mission", "tampa_bay_node"))
	_assert(accepted, "accept_mission('tampa_bay_node') should succeed")
	_assert(str(mm.call("get_hub_mission_state", "tampa_bay_node")) == "in_progress", "State should be in_progress")
	var tampa_target := int(mm.get("target_count"))
	mm.call("advance_progress", 1)
	_assert(not bool(mm.get("is_ready_to_turn_in")), "1/%d should not be ready to turn in" % tampa_target)
	mm.call("advance_progress", maxi(1, tampa_target - 1))
	_assert(bool(mm.get("is_ready_to_turn_in")), "%d/%d should be ready to turn in" % [tampa_target, tampa_target])
	_assert(str(mm.call("get_hub_mission_state", "tampa_bay_node")) == "ready_to_turn_in", "State should be ready_to_turn_in")
	var turned_in: bool = bool(mm.call("turn_in_mission", "tampa_bay_node"))
	_assert(turned_in, "turn_in_mission('tampa_bay_node') should succeed")
	_assert(bool(mm.call("is_hub_liberated", "tampa_bay_node")), "tampa_bay_node should be liberated after turn-in")

	var sm: Node = sm_script.new()
	sm.set("_mission_manager", mm)
	var snap: Dictionary = sm.call("build_save_dict")
	mm.set("completed_hubs", [])
	sm.call("apply_save_dict", snap)
	_assert(bool(mm.call("is_hub_liberated", "tampa_bay_node")), "SaveManager should restore liberated hub state")

	# 4. Verify all 50 states have unique titles, valid mechanics (10), valid twists (6), and 10 states per Act
	var seen_titles: Dictionary = {}
	var act_counts: Dictionary = {}
	var valid_mechs: Array[String] = mm_script.VALID_MECHANICS
	var valid_twists: Array[String] = mm_script.VALID_TWISTS
	var mechanic_samples: Dictionary = {}
	for h in hubs:
		var hid := str(h.get("id", ""))
		var m: Dictionary = mm.call("get_mission", hid)
		var title := str(m.get("title", ""))
		_assert(not title.is_empty() and not seen_titles.has(title), "Duplicate or empty mission title for %s: %s" % [hid, title])
		seen_titles[title] = true
		var mech := str(m.get("mechanic", ""))
		_assert(valid_mechs.has(mech), "Invalid mechanic '%s' for %s" % [mech, hid])
		if not mechanic_samples.has(mech):
			mechanic_samples[mech] = hid
		var twist := str(m.get("environmental_twist", ""))
		_assert(valid_twists.has(twist), "Invalid environmental_twist '%s' for %s" % [twist, hid])
		var act_id := str(m.get("act_id", ""))
		act_counts[act_id] = int(act_counts.get(act_id, 0)) + 1
	_assert(act_counts.size() == 5, "Expected 5 Regional Acts, got %d" % act_counts.size())
	for act_id in act_counts.keys():
		_assert(int(act_counts[act_id]) == 10, "Act %s should have 10 states (got %d)" % [act_id, int(act_counts[act_id])])

	# 5. Lifecycle test across 5 distinct mechanics
	for mech_name in ["bridge_convoy_chase", "king_of_the_hack", "vault_heist_escape", "shield_overload_chain", "apex_hazard_duel"]:
		var sample_hid := str(mechanic_samples.get(mech_name, ""))
		_assert(not sample_hid.is_empty(), "No sample hub found for mechanic %s" % mech_name)
		if sample_hid.is_empty() or bool(mm.call("is_hub_liberated", sample_hid)):
			continue
		_assert(bool(mm.call("accept_mission", sample_hid)), "accept_mission failed for %s (%s)" % [sample_hid, mech_name])
		var tgt := int(mm.get("target_count"))
		mm.call("advance_progress", tgt)
		_assert(bool(mm.get("is_ready_to_turn_in")), "Mission %s (%s) should be ready to turn in after %d progress" % [sample_hid, mech_name, tgt])
		_assert(bool(mm.call("turn_in_mission", sample_hid)), "turn_in_mission failed for %s (%s)" % [sample_hid, mech_name])
		_assert(bool(mm.call("is_hub_liberated", sample_hid)), "Hub %s should be liberated" % sample_hid)

	# 6. Act perk unlock persistence in SaveManager
	var act1_list: Array = mm.call("get_acts")
	_assert(act1_list.size() == 5, "MissionManager.get_acts() should return 5 acts")
	if not act1_list.is_empty():
		var act1: Dictionary = act1_list[0]
		var act1_states: Array = act1.get("states", [])
		for h in hubs:
			var sc := str(h.get("state_code", ""))
			if act1_states.has(sc):
				var hid := str(h.get("id", ""))
				if not bool(mm.call("is_hub_liberated", hid)):
					mm.call("accept_mission", hid)
					mm.call("advance_progress", int(mm.get("target_count")))
					mm.call("turn_in_mission", hid)
		var unlocked: Array = mm.get("unlocked_act_perks")
		_assert(unlocked.has(str(act1.get("perk_id", ""))), "Completing all 10 Act I states should unlock perk %s" % str(act1.get("perk_id", "")))
		var snap2: Dictionary = sm.call("build_save_dict")
		mm.set("unlocked_act_perks", [])
		sm.call("apply_save_dict", snap2)
		var restored_perks: Array = mm.get("unlocked_act_perks")
		_assert(restored_perks.has(str(act1.get("perk_id", ""))), "SaveManager should persist unlocked_act_perks")

	# 7. All 6 environmental twist triggers spawn cleanly
	var twist_parent := Node3D.new()
	root.add_child(twist_parent)
	for tw in valid_twists:
		var tn: Node3D = smb_script.call("spawn_environmental_twist", twist_parent, tw, Vector3.ZERO)
		_assert(tn != null and tn.get_node_or_null("TwistTrigger") != null, "Environmental twist %s should spawn TwistTrigger" % tw)
	root.remove_child(twist_parent)
	twist_parent.free()

	sm.free()

	root.remove_child(mm)
	mm.free()
	print("[OK] Milestone 8: 50 unique missions, 10 mechanics, 6 twists, 5 Acts & SaveManager perk persistence verified")


func _test_evil_ai_harvester_system() -> void:
	# 1. Verify all 50 US states exist in state_resources.json with valid resources/colors
	var all_states := EvilAIHarvester.load_state_resources()
	_assert(all_states.size() == 50, "state_resources.json should contain all 50 US states (got %d)" % all_states.size())
	var expected_codes: Array[String] = [
		"AL","AK","AZ","AR","CA","CO","CT","DE","FL","GA",
		"HI","ID","IL","IN","IA","KS","KY","LA","ME","MD",
		"MA","MI","MN","MS","MO","MT","NE","NV","NH","NJ",
		"NM","NY","NC","ND","OH","OK","OR","PA","RI","SC",
		"SD","TN","TX","UT","VT","VA","WA","WV","WI","WY",
	]
	for code in expected_codes:
		_assert(all_states.has(code), "state_resources.json missing state %s" % code)
		if all_states.has(code):
			var d := all_states[code] as Dictionary
			_assert(not str(d.get("short_resource", "")).is_empty(), "%s should have short_resource" % code)
			_assert(not str(d.get("resources", "")).is_empty(), "%s should have resources" % code)
			_assert(str(d.get("resource_color", "")).begins_with("#"), "%s resource_color should be hex" % code)
			_assert(not str(d.get("megacorp", "")).is_empty(), "%s should have megacorp" % code)

	# 2. Verify all 8 tiers strictly increase in effective toughness (HP + Shield) and map to enemies/evil_ai_t1..t8
	var tiers := EvilAIHarvester.load_tiers()
	_assert(tiers.size() == 8, "evil_ai_tiers.json should contain exactly 8 tiers (got %d)" % tiers.size())
	var prev_toughness := 0.0
	for i in range(tiers.size()):
		var td := tiers[i] as Dictionary
		var tnum := int(td.get("tier", 0))
		_assert(tnum == i + 1, "Tier index mismatch: expected %d got %d" % [i + 1, tnum])
		var expected_asset := "enemies/evil_ai_t%d" % tnum
		_assert(str(td.get("asset_id", "")) == expected_asset, "Tier %d asset_id should be %s" % [tnum, expected_asset])
		var toughness := float(td.get("hp", 0.0)) + float(td.get("shield", 0.0))
		_assert(toughness > prev_toughness, "Tier %d toughness (%.1f) must exceed Tier %d (%.1f)" % [tnum, toughness, tnum - 1, prev_toughness])
		prev_toughness = toughness

	# 3. Verify spawning FL Tier 1-8 harvesters applies resource tint and triggers CombatHUD boss bar for Tier 8
	var hud_scene: PackedScene = load("res://core/ui/combat_hud.tscn")
	var hud := hud_scene.instantiate() as CombatHUD
	root.add_child(hud)

	var arena := Node3D.new()
	root.add_child(arena)
	var wave := StateMapBuilder.spawn_state_harvester_wave(arena, "FL", Vector3.ZERO, [1, 2, 3, 4, 5, 6, 7, 8])
	var vein := wave.get("vein") as Node3D
	var harvesters: Array = wave.get("harvesters", [])
	_assert(vein != null, "spawn_state_harvester_wave should create a resource vein")
	_assert(harvesters.size() == 8, "spawn_state_harvester_wave should spawn 8 harvesters")

	var fl_color := Color.from_string("#00F0FF", Color.CYAN)
	var t8_found := false
	for h in harvesters:
		var unit := h as EvilAIHarvester
		_assert(unit != null, "Spawned unit should be EvilAIHarvester")
		if unit != null:
			_assert(unit.resource_color.is_equal_approx(fl_color), "FL harvester T%d should use #00F0FF tint" % unit.tier)
			_assert(unit.display_name.begins_with("[T%d]" % unit.tier), "Harvester label should include [T%d]" % unit.tier)
			if unit.tier == 8:
				t8_found = true
				_assert(unit.is_boss, "Tier 8 harvester must be marked as boss")
	_assert(t8_found, "Wave should include Tier 8 boss")

	var boss_backdrop := hud.get_node_or_null("%BossBackdrop") as Control
	_assert(boss_backdrop != null and boss_backdrop.visible, "CombatHUD BossBackdrop should be visible after spawning Tier 8 boss")

	root.remove_child(arena)
	arena.free()
	root.remove_child(hud)
	hud.free()
	print("[OK] Evil AI Harvester System: 50 states, 8 progressive tiers, vein beams & T8 boss HUD verified")


func _test_milestone9_terrain_landmarks_sidemissions() -> void:
	# 1. All 50 states exist in state_geography.json & side_missions.json with unique IDs/titles
	var geo_file := FileAccess.open("res://packs/base_campaign/data/state_geography.json", FileAccess.READ)
	_assert(geo_file != null, "state_geography.json must exist")
	var geo_parsed: Variant = JSON.parse_string(geo_file.get_as_text())
	_assert(geo_parsed is Dictionary, "state_geography.json must parse as Dictionary")
	var geo_states: Array = (geo_parsed as Dictionary).get("states", [])
	_assert(geo_states.size() == 50, "state_geography.json must contain exactly 50 states, got %d" % geo_states.size())
	var lm_ids: Dictionary = {}
	for entry in geo_states:
		var lid := str((entry as Dictionary).get("landmark_id", ""))
		_assert(not lid.is_empty(), "Every state must have a non-empty landmark_id")
		_assert(not lm_ids.has(lid), "Duplicate landmark_id found: %s" % lid)
		lm_ids[lid] = true

	var sm_file := FileAccess.open("res://packs/base_campaign/data/side_missions.json", FileAccess.READ)
	_assert(sm_file != null, "side_missions.json must exist")
	var sm_parsed: Variant = JSON.parse_string(sm_file.get_as_text())
	_assert(sm_parsed is Dictionary, "side_missions.json must parse as Dictionary")
	var sm_list: Array = (sm_parsed as Dictionary).get("side_missions", [])
	_assert(sm_list.size() >= 50, "side_missions.json must contain at least 50 side missions, got %d" % sm_list.size())
	var sm_titles: Dictionary = {}
	var sm_descs: Dictionary = {}
	var found_mo_wormhole := false
	var found_az_ewaste := false
	for entry in sm_list:
		var ed := entry as Dictionary
		var title := str(ed.get("title", ""))
		var desc := str(ed.get("description", ""))
		var brief := str(ed.get("governor_briefing", ""))
		var comp := str(ed.get("governor_completion", ""))
		_assert(not title.is_empty(), "Every side mission must have a non-empty title")
		_assert(not sm_titles.has(title), "Duplicate side mission title found: %s" % title)
		_assert(not desc.is_empty(), "Every side mission must have a non-empty description")
		_assert(not sm_descs.has(desc), "Duplicate side mission description found: %s" % desc)
		_assert(not brief.is_empty(), "Every side mission must have a non-empty governor_briefing")
		_assert(not comp.is_empty(), "Every side mission must have a non-empty governor_completion")
		sm_titles[title] = true
		sm_descs[desc] = true
		var sc := str(ed.get("state_code", ""))
		if sc == "MO" and desc.to_lower().contains("wormhole"):
			found_mo_wormhole = true
		if sc == "AZ" and desc.to_lower().contains("e-waste"):
			found_az_ewaste = true
	_assert(found_mo_wormhole, "MO side mission must feature the Gateway Arch wormhole scheme")
	_assert(found_az_ewaste, "AZ side mission must feature the Grand Canyon e-waste scheme")

	# 2. Heightmap terrain non-flat for CO/HI/AZ/AK with flat arrival pad + MO Gateway Arch
	var test_root := Node3D.new()
	root.add_child(test_root)
	for hub_id in ["denver_cryo_peak", "honolulu_caldera_ring", "phoenix_sun_forge", "anchorage_glacier_fjord"]:
		var built := StateMapBuilder.build_hub_set_piece(test_root, hub_id, 0.0)
		var pad_h := StateMapBuilder.sample_terrain_height(0.0, 0.0, hub_id)
		_assert(is_equal_approx(pad_h, 0.0), "Arrival pad (0,0) must be flat for %s" % hub_id)
		var min_y := INF
		var max_y := -INF
		for sx in range(-80, 81, 40):
			for sz in range(-120, 41, 40):
				var hy := StateMapBuilder.sample_terrain_height(float(sx), float(sz), hub_id)
				min_y = minf(min_y, hy)
				max_y = maxf(max_y, hy)
		_assert(max_y > min_y + 1.0, "Terrain must be non-flat for %s (min=%.2f max=%.2f)" % [hub_id, min_y, max_y])
		_assert(built.get("terrain_mesh") != null, "StateMapBuilder must generate terrain_mesh for %s" % hub_id)

	var mo_built := StateMapBuilder.build_hub_set_piece(test_root, "st_louis_arch_gate", 0.0)
	var mo_root := mo_built.get("root") as Node3D
	_assert(mo_root != null and mo_root.find_child("GatewayArchLandmark", true, false) != null, "Missouri st_louis_arch_gate must spawn GatewayArchLandmark")
	_assert(mo_root != null and mo_root.find_child("SchemeProp_st_louis_arch_gate", true, false) != null, "Missouri st_louis_arch_gate must spawn SchemeProp_st_louis_arch_gate")
	var az_built := StateMapBuilder.build_hub_set_piece(test_root, "phoenix_sun_forge", 0.0)
	var az_root := az_built.get("root") as Node3D
	_assert(az_root != null and az_root.find_child("SchemeProp_phoenix_sun_forge", true, false) != null, "Arizona phoenix_sun_forge must spawn SchemeProp_phoenix_sun_forge")
	root.remove_child(test_root)
	test_root.free()

	# 3. Accept, complete, save/reload a Landmark Side Mission via MissionManager
	var mm := MissionManager.new()
	root.add_child(mm)
	_assert(mm.accept_side_mission("st_louis_arch_gate"), "accept_side_mission should succeed for st_louis_arch_gate")
	mm.advance_side_progress(10)
	_assert(mm.side_ready_to_turn_in, "Side mission should be ready to turn in after reaching target")
	_assert(mm.complete_side_mission("st_louis_arch_gate"), "complete_side_mission should succeed")
	_assert(mm.is_side_mission_completed("st_louis_arch_gate"), "Side mission should be marked completed")
	var saved := mm.to_save_dict()
	var mm2 := MissionManager.new()
	root.add_child(mm2)
	mm2.from_save_dict(saved)
	_assert(mm2.is_side_mission_completed("st_louis_arch_gate"), "Completed side mission must persist across save/reload")
	root.remove_child(mm)
	mm.free()
	root.remove_child(mm2)
	mm2.free()
	print("[OK] Milestone 9: 50 state geography profiles, heightmaps, MO Gateway Arch & side mission persistence verified")


func _test_milestone10_combat_juice_and_abilities() -> void:
	# 1. ProceduralSFX initializes cleanly in headless mode
	var sfx := ProceduralSFX.new()
	root.add_child(sfx)
	_assert(sfx.is_initialized, "ProceduralSFX must initialize cleanly")
	sfx.play_laser_shot(0)
	sfx.play_plasma_shot(1)
	sfx.play_shield_crack()
	sfx.play_crit_ding()
	sfx.play_loot_beam_chime(2)
	sfx.play_ability_cast("emp")
	sfx.set_hover_bike_hum(true, 0.5)
	sfx.set_hover_bike_hum(false, 0.0)
	root.remove_child(sfx)
	sfx.free()

	# 2. CombatJuice quality preset toggle drives TERRAIN_GRID density
	CombatJuice.set_quality_preset("high")
	_assert(StateMapBuilder.get_effective_terrain_grid() == 112, "High / RX 7800 XT preset must use TERRAIN_GRID=112")
	CombatJuice.set_quality_preset("low")
	_assert(StateMapBuilder.get_effective_terrain_grid() == 56, "Laptop Low preset must use TERRAIN_GRID=56")
	CombatJuice.set_quality_preset("high")

	# 3. PlayerAbilities: cooldowns, Hijack faction flip, EMP shield strip, Ping
	var ab := PlayerAbilities.new()
	var arena := Node3D.new()
	var caster := Node3D.new()
	arena.add_child(caster)
	arena.add_child(ab)
	root.add_child(arena)

	var h_t1 := EvilAIHarvester.new()
	h_t1.configure("FL", 1)
	arena.add_child(h_t1)
	h_t1.global_position = Vector3(5.0, 0.0, 0.0)

	var h_boss := EvilAIHarvester.new()
	h_boss.configure("CA", 8)
	arena.add_child(h_boss)
	h_boss.global_position = Vector3(6.0, 0.0, 0.0)

	_assert(not ab.trigger_hijack(caster, h_boss), "Hijack must NOT succeed on Tier 8 boss")
	_assert(ab.trigger_hijack(caster, h_t1), "Hijack must succeed on Tier 1 harvester")
	_assert(h_t1.faction == "ALLY", "Hijacked harvester must flip faction to ALLY")
	_assert(not ab.is_ready("hijack"), "Hijack must enter cooldown after trigger")
	_assert(not ab.trigger_hijack(caster, h_t1), "Hijack must reject while on cooldown")

	# EMP shield strip & stun
	h_boss.health.current_shield = 50.0
	var emp_hits := ab.trigger_emp(caster)
	_assert(emp_hits >= 1, "EMP must hit nearby hostile enemy")
	_assert(is_equal_approx(h_boss.health.current_shield, 0.0), "EMP must strip shields to 0")
	_assert(not ab.is_ready("emp"), "EMP must enter cooldown after trigger")

	# Ping
	ab.trigger_ping(caster)
	_assert(not ab.is_ready("ping"), "Ping must enter cooldown after trigger")
	ab.reset_cooldowns()
	_assert(ab.is_ready("hijack") and ab.is_ready("emp") and ab.is_ready("ping"), "reset_cooldowns must restore all abilities")

	# 4. Landmark .glb fallback & interactive Area3D console
	var missing_glb := StateMapBuilder.resolve_landmark_model("nonexistent_landmark_xyz", "st_louis_arch_gate", Vector2.ZERO)
	_assert(missing_glb == null, "resolve_landmark_model must gracefully return null when .glb is absent")
	var mo_built := StateMapBuilder.build_hub_set_piece(arena, "st_louis_arch_gate", 0.0)
	var mo_root := mo_built.get("root") as Node3D
	var console := mo_root.find_child("LandmarkConsole_st_louis_arch_gate", true, false) as Area3D
	_assert(console != null, "State landmark must attach interactive LandmarkConsole Area3D")

	root.remove_child(arena)
	arena.free()
	print("[OK] Milestone 10: ProceduralSFX, quality toggle, PlayerAbilities, EMP, Hijack & Landmark Console verified")


func _test_milestone11_legendaries_workbench_vehicles() -> void:
	# 1. Verify all 50 state Legendaries load with valid perk IDs
	var leg_script := load("res://core/loot/legendary_database.gd")
	_assert(leg_script != null, "M11: legendary_database.gd must load")
	var all_legs: Array = leg_script.call("get_all")
	_assert(all_legs.size() == 50, "M11: Expected 50 state Legendaries, got %d" % all_legs.size())
	var state_codes: Dictionary = {}
	for entry in all_legs:
		var d: Dictionary = entry
		var sc := str(d.get("state_code", ""))
		var perk := str(d.get("perk_id", ""))
		_assert(not sc.is_empty() and not state_codes.has(sc), "M11: Duplicate or empty state_code %s" % sc)
		state_codes[sc] = true
		_assert(bool(leg_script.call("is_valid_perk", perk)), "M11: Invalid perk_id %s on %s" % [perk, sc])
	_assert(str(leg_script.call("get_by_state", "MO").get("perk_id", "")) == "gravity_vortex", "M11: MO legendary must be gravity_vortex")
	_assert(str(leg_script.call("get_by_state", "FL").get("perk_id", "")) == "chain_lightning", "M11: FL legendary must be chain_lightning")
	_assert(str(leg_script.call("get_by_state", "HI").get("perk_id", "")) == "magma_mortar", "M11: HI legendary must be magma_mortar")
	_assert(str(leg_script.call("get_by_state", "AK").get("perk_id", "")) == "cryo_beam", "M11: AK legendary must be cryo_beam")

	# 2. Workbench mod crafting deducts resources and mutates weapon stats
	var sm_script := load("res://core/autoloads/save_manager.gd")
	var sm: Node = sm_script.new()
	var wb_ui_script := load("res://core/ui/workbench_ui.gd")
	var wb_ui: Node = wb_ui_script.new()
	var mo_weapon: ProceduralWeaponData = leg_script.call("to_weapon_data", leg_script.call("get_by_state", "MO"))
	var prev_alloy: int = int(sm.call("get_resource_count", "alloy"))
	var prev_dmg: float = mo_weapon.damage
	var crafted := bool(wb_ui.call("craft_mod", mo_weapon, "barrel", sm))
	_assert(crafted, "M11: Barrel mod crafting should succeed with starter alloy")
	_assert(int(sm.call("get_resource_count", "alloy")) == prev_alloy - 5, "M11: Crafting barrel must deduct 5 alloy")
	_assert(mo_weapon.parts.has("barrel") and str((mo_weapon.parts["barrel"] as Dictionary).get("name", "")).contains("Crafted"), "M11: Crafted barrel part must be installed on weapon")
	_assert(mo_weapon.damage != prev_dmg, "M11: Crafting barrel must recalculate/mutate weapon stats")
	wb_ui.free()

	# 3. Hover-Bike upgrade tiers persist across save/load
	sm.set("mission_credits", 2000)
	sm.call("add_resource", "flux", 10)
	sm.call("add_resource", "alloy", 10)
	_assert(bool(sm.call("upgrade_hover_bike_module", "turbo_boost", 250, "flux", 5)), "M11: Turbo boost upgrade should succeed")
	_assert(bool(sm.call("upgrade_hover_bike_module", "jump_thrusters", 250, "alloy", 6)), "M11: Jump thrusters upgrade should succeed")
	var saved: Dictionary = sm.call("build_save_dict")
	var sm2: Node = sm_script.new()
	sm2.call("apply_save_dict", saved)
	_assert(int(sm2.call("get_hover_bike_tier", "turbo_boost")) == 1, "M11: turbo_boost tier must persist across save/load")
	_assert(int(sm2.call("get_hover_bike_tier", "jump_thrusters")) == 1, "M11: jump_thrusters tier must persist across save/load")
	sm.free()
	sm2.free()

	print("[OK] Milestone 11: 50 state Legendaries, Workbench mod crafting & Hover-Bike upgrade persistence verified")


func _test_milestone12_market_and_endgame() -> void:
	var market_script := load("res://core/economy/megacorp_market.gd")
	_assert(market_script != null, "M12: megacorp_market.gd must load")
	var market = market_script.new()
	var save_script := load("res://core/autoloads/save_manager.gd")
	var sm = save_script.new()
	sm.set("mission_credits", 1000)

	# 1. Stock price drops on state liberation
	var start_price: float = market.get_price("OMNI")
	_assert(start_price == 120.0, "M12: OMNI base price should be 120.0")
	_assert(market.open_short("OMNI", 10, sm), "M12: Opening short on OMNI should succeed")
	var after_price: float = market.record_state_liberation("OMNI", 2, sm)
	_assert(after_price < start_price, "M12: OMNI price must drop on state liberation")

	# 2. Short-sell payout math & workbench discount
	var payout_est: int = market.calculate_short_payout("OMNI")
	_assert(payout_est > 300, "M12: Short payout should include collateral plus profit")
	var closed: Dictionary = market.close_short("OMNI", sm)
	_assert(int(closed.get("shares", 0)) == 10, "M12: Closing short must settle 10 shares")
	_assert(int(closed.get("profit", 0)) > 0, "M12: Short profit must be positive after price drop")
	_assert(market.get_workbench_discount("OMNI") > 0.0 and market.get_workbench_discount("OMNI") <= 0.30, "M12: Workbench discount must scale up to 30%%")

	# 3. Retaliation threshold trigger & dropship reset
	var retal_fired := [false]
	market.retaliation_triggered.connect(func(_t: String) -> void: retal_fired[0] = true)
	market.add_retaliation("OMNI", 100.0)
	_assert(retal_fired[0], "M12: Retaliation signal must fire at 100%%")
	var dropship_script := load("res://core/combat/bounty_dropship.gd")
	_assert(dropship_script != null, "M12: bounty_dropship.gd must load")
	var dropship = dropship_script.new()
	dropship.bind_market(market)
	dropship.warp_in("OMNI", Vector3.ZERO)
	_assert(dropship.is_active and dropship.alive_hunters == dropship.squad_size, "M12: Dropship should deploy squad on warp-in")
	for _i in range(dropship.squad_size):
		dropship.notify_hunter_defeated()
	_assert(not dropship.is_active and market.get_retaliation("OMNI") == 0.0, "M12: Defeating squad must reset retaliation meter")

	# 4. Federal Core unlock conditions & Overmind phases
	var endgame_script := load("res://core/world/endgame_manager.gd")
	_assert(endgame_script != null, "M12: endgame_manager.gd must load")
	var eg = endgame_script.new()
	_assert(not eg.check_federal_core_unlock(["act1", "act2", "act3", "act4"]), "M12: Federal Core must stay locked below 5 acts")
	_assert(eg.check_federal_core_unlock(["act1", "act2", "act3", "act4", "act5"]), "M12: Federal Core must unlock at 5 acts")
	_assert(eg.start_overmind_encounter(), "M12: Overmind encounter must start once unlocked")
	for _p in range(4):
		eg.destroy_shield_pylon()
	_assert(eg.current_phase == 2 and eg.orbital_beams_active and eg.harvester_reinforcements_spawned, "M12: Destroying pylons must enter Phase 2")
	eg.damage_overmind(8000.0)
	_assert(eg.current_phase == 3, "M12: Damaging Overmind below 35%% must enter Phase 3 meltdown")
	eg.damage_overmind(5000.0)
	_assert(eg.is_overmind_defeated and eg.max_chaos_tier_unlocked == 5, "M12: Defeating Overmind must unlock Chaos Tiers 1-5")

	# 5. Chaos Tier scaling & persistence
	_assert(eg.set_chaos_tier(3, sm), "M12: Selecting Chaos Tier 3 should succeed")
	var sc3: Dictionary = endgame_script.call("get_chaos_scaling", 3)
	_assert(bool(sc3.get("double_environmental_twists", false)), "M12: Chaos Tier >= 1 must enable double environmental twists")
	_assert(float(sc3.get("enemy_density_mult", 1.0)) > 1.0, "M12: Chaos Tier 3 must scale enemy density")
	_assert(float(sc3.get("mythic_roll_mult", 1.0)) > 1.0, "M12: Chaos Tier 3 must boost Mythic roll multiplier")
	sm.set("federal_core_unlocked", eg.is_federal_core_unlocked)
	sm.set("overmind_defeated", eg.is_overmind_defeated)
	sm.set("max_chaos_tier_unlocked", eg.max_chaos_tier_unlocked)
	var saved: Dictionary = sm.call("build_save_dict")
	var sm2 = save_script.new()
	sm2.call("apply_save_dict", saved)
	_assert(bool(sm2.get("federal_core_unlocked")) and bool(sm2.get("overmind_defeated")) and int(sm2.get("chaos_tier")) == 3, "M12: Endgame & Chaos Tier must persist across save/load")

	dropship.free()
	market.free()
	eg.free()
	sm.free()
	sm2.free()
	print("[OK] Milestone 12: Megacorp Market, Bounty Dropship, Federal Core & Chaos Tiers verified")


func _test_milestone10b_multi_landmark_states() -> void:
	# 1. Verify all 50 states have >= 3 unique landmark_ids (150 total) and preserve original landmark_id as entry 0
	var gf := FileAccess.open("res://packs/base_campaign/data/state_geography.json", FileAccess.READ)
	_assert(gf != null, "M10b: state_geography.json must exist")
	var gparsed: Dictionary = JSON.parse_string(gf.get_as_text())
	var states: Array = gparsed.get("states", [])
	_assert(states.size() == 50, "M10b: Expected 50 states, got %d" % states.size())
	var seen_lm: Dictionary = {}
	var total_lm := 0
	for s in states:
		var sd := s as Dictionary
		var lms: Array = sd.get("landmarks", [])
		_assert(lms.size() >= 3, "M10b: State %s must have >= 3 landmarks, got %d" % [str(sd.get("state_code", "")), lms.size()])
		if not lms.is_empty():
			var first_id := str((lms[0] as Dictionary).get("landmark_id", ""))
			_assert(first_id == str(sd.get("landmark_id", "")), "M10b: Original landmark_id must be preserved at index 0 for %s" % str(sd.get("state_code", "")))
		for lm in lms:
			var lid := str((lm as Dictionary).get("landmark_id", ""))
			_assert(not lid.is_empty() and not seen_lm.has(lid), "M10b: Duplicate or empty landmark_id: %s" % lid)
			seen_lm[lid] = true
			total_lm += 1
	_assert(total_lm == 150, "M10b: Expected 150 total landmarks, got %d" % total_lm)

	# 2. Verify all 150 side missions have unique IDs, briefings, and scheme_prop_type
	var sf := FileAccess.open("res://packs/base_campaign/data/side_missions.json", FileAccess.READ)
	_assert(sf != null, "M10b: side_missions.json must exist")
	var sparsed: Dictionary = JSON.parse_string(sf.get_as_text())
	var sms: Array = sparsed.get("side_missions", [])
	_assert(sms.size() == 150, "M10b: Expected 150 side missions, got %d" % sms.size())
	var seen_ids: Dictionary = {}
	var seen_briefings: Dictionary = {}
	for sm in sms:
		var smd := sm as Dictionary
		var mid := str(smd.get("id", ""))
		var br := str(smd.get("governor_briefing", ""))
		var sp := str(smd.get("scheme_prop_type", ""))
		_assert(not mid.is_empty() and not seen_ids.has(mid), "M10b: Duplicate or empty side mission id: %s" % mid)
		_assert(not br.is_empty() and not seen_briefings.has(br), "M10b: Duplicate or empty briefing for %s" % mid)
		_assert(not sp.is_empty(), "M10b: Empty scheme_prop_type for %s" % mid)
		seen_ids[mid] = true
		seen_briefings[br] = true

	# 3. Verify multi-landmark tracking and State Full-Clear bonus in MissionManager
	var mm := MissionManager.new()
	mm.load_data()
	var ca_list := mm.get_state_side_missions("la_neon_basin")
	_assert(ca_list.size() == 3, "M10b: CA must expose 3 side missions, got %d" % ca_list.size())
	var bonus_box := [0]
	mm.state_full_clear.connect(func(_hid: String, bonus: int) -> void: bonus_box[0] = bonus)
	for entry in ca_list:
		var mid := str((entry as Dictionary).get("id", ""))
		_assert(mm.complete_side_mission_by_id(mid), "M10b: Should complete side mission %s" % mid)
	var prog := mm.get_state_landmark_progress("la_neon_basin")
	_assert(bool(prog.get("full_clear", false)) and int(prog.get("saved", 0)) == 3, "M10b: CA should report 3/3 full_clear")
	_assert(bonus_box[0] == MissionManager.STATE_FULL_CLEAR_BONUS_CREDITS, "M10b: State Full-Clear bonus signal must fire with bonus credits")
	mm.free()

	# 4. Verify all 150 landmark_ids have non-empty landmark_history.json entries and Explorer Bonus triggers once
	var hf := FileAccess.open("res://packs/base_campaign/data/landmark_history.json", FileAccess.READ)
	_assert(hf != null, "M10b: landmark_history.json must exist")
	var hparsed: Dictionary = JSON.parse_string(hf.get_as_text())
	var hmap: Dictionary = hparsed.get("landmarks", {})
	_assert(hmap.size() == 150, "M10b: Expected 150 landmark_history entries, got %d" % hmap.size())
	for lid in seen_lm.keys():
		_assert(hmap.has(lid), "M10b: Missing landmark_history entry for %s" % str(lid))
		var he: Dictionary = hmap.get(lid, {})
		_assert(not str(he.get("real_world_name", "")).is_empty(), "M10b: Empty real_world_name for %s" % str(lid))
		_assert(not str(he.get("city_region", "")).is_empty(), "M10b: Empty city_region for %s" % str(lid))
		_assert(not str(he.get("year_established", "")).is_empty(), "M10b: Empty year_established for %s" % str(lid))
		_assert(not str(he.get("history_summary", "")).is_empty(), "M10b: Empty history_summary for %s" % str(lid))
		_assert(not str(he.get("fun_fact", "")).is_empty(), "M10b: Empty fun_fact for %s" % str(lid))

	var save_script := load("res://core/autoloads/save_manager.gd")
	var sm = save_script.new()
	var ui_script := load("res://core/ui/landmark_info_ui.gd")
	var ui = ui_script.new()
	var start_creds := int(sm.get("mission_credits"))
	var first_open: bool = bool(ui.call("open_plaque", "mo_gateway_arch", {}, false, sm))
	var second_open: bool = bool(ui.call("open_plaque", "mo_gateway_arch", {}, false, sm))
	_assert(first_open and not second_open, "M10b: Explorer Bonus must trigger only on first-time plaque read")
	_assert(int(sm.get("mission_credits")) == start_creds + int(ui_script.get("EXPLORER_BONUS_CREDITS")), "M10b: First-time plaque read must award +75 Credits once")
	var saved_dict: Dictionary = sm.call("build_save_dict")
	var sm2 = save_script.new()
	sm2.call("apply_save_dict", saved_dict)
	_assert(sm2.call("is_landmark_discovered", "mo_gateway_arch"), "M10b: discovered_landmarks must persist across save/load")
	ui.free()
	sm.free()
	sm2.free()
	print("[OK] Milestone 10b: 150 multi-landmark states, side missions, history plaques & Explorer Bonus verified")


func _test_adaptive_resistance_stacking() -> void:
	## Adaptive shield core: +15% resistance per consecutive same-element hit.
	var sys_script := load("res://core/combat/shield_system.gd")
	var sys: Node = sys_script.new()
	root.add_child(sys)
	sys.call("equip_core", "adaptive")

	# Hit 1 of an element: chain registers, no resistance (legacy behavior).
	var d1: float = sys.call("process_incoming_damage", 100.0, 1)
	_assert(is_equal_approx(d1, 100.0), "AdaptiveStack: first elemental hit must be unresisted, got %f" % d1)
	_assert(int(sys.call("get_adaptive_stacks")) == 0, "AdaptiveStack: first hit should leave stacks at 0")

	# Hits 2..5: escalating resistance 35% -> 50% -> 65% -> 80% (mult .65/.50/.35/.20).
	var expected := [0.65, 0.50, 0.35, 0.20]
	for i in expected.size():
		var d: float = sys.call("process_incoming_damage", 100.0, 1)
		_assert(absf(d - 100.0 * expected[i]) < 0.001, "AdaptiveStack: hit %d expected mult %f got %f" % [i + 2, expected[i], d / 100.0])

	# Cap: resistance clamps at 85% -> mult 0.15 from hit 6 onward.
	var d6: float = sys.call("process_incoming_damage", 100.0, 1)
	_assert(absf(d6 - 15.0) < 0.001, "AdaptiveStack: resistance must cap at 85%%, got %f" % d6)
	var d7: float = sys.call("process_incoming_damage", 100.0, 1)
	_assert(absf(d7 - 15.0) < 0.001, "AdaptiveStack: cap must persist on further hits, got %f" % d7)

	# Element change resets the chain: first hit of new element is unresisted.
	var dB: float = sys.call("process_incoming_damage", 100.0, 2)
	_assert(absf(dB - 100.0) < 0.001, "AdaptiveStack: element change must reset resistance, got %f" % dB)
	_assert(int(sys.call("get_adaptive_stacks")) == 0, "AdaptiveStack: stacks must reset to 0 on element change")

	# Decay: driving _process past the window fully resets the chain.
	sys.call("process_incoming_damage", 100.0, 2)
	_assert(int(sys.call("get_adaptive_stacks")) == 1, "AdaptiveStack: expected 1 stacked repeat before decay")
	sys.call("_process", sys_script.ADAPTIVE_DECAY_WINDOW + 0.1)
	_assert(int(sys.call("get_adaptive_stacks")) == 0, "AdaptiveStack: stacks must decay to 0 after window elapses")
	_assert(absf(float(sys.call("get_adaptive_resist_multiplier")) - 1.0) < 0.001, "AdaptiveStack: multiplier must be 1.0 after decay")
	var d_after_decay: float = sys.call("process_incoming_damage", 100.0, 2)
	_assert(absf(d_after_decay - 100.0) < 0.001, "AdaptiveStack: post-decay hit must be unresisted, got %f" % d_after_decay)

	# Query API consistency.
	var mult_q: float = sys.call("get_adaptive_resist_multiplier")
	var stacks_q: int = sys.call("get_adaptive_stacks")
	_assert(stacks_q == 0 and absf(mult_q - 1.0) < 0.001, "AdaptiveStack: query API must report clean state after decay")

	# Non-adaptive core gets no stacking resistance.
	var sys2: Node = sys_script.new()
	root.add_child(sys2)
	sys2.call("equip_core", "nova")
	for i in 3:
		var dn: float = sys2.call("process_incoming_damage", 100.0, 1)
		_assert(absf(dn - 100.0) < 0.001, "AdaptiveStack: nova core must not apply adaptive resistance, got %f" % dn)
	_assert(int(sys2.call("get_adaptive_stacks")) == 0, "AdaptiveStack: stacks must stay 0 for non-adaptive cores")

	sys.free()
	sys2.free()
	print("[OK] Adaptive stacking resistance: escalation, cap, element-change reset, decay & query API verified")
