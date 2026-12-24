extends Node

## Loads the base campaign and community .pck/.zip packs through one unified mod pipeline.

const BASE_MANIFEST_PATH: String = "res://packs/base_campaign/manifest.json"
const USER_MODS_DIR: String = "user://mods"
const MODS_CONFIG_PATH: String = "user://mods_config.json"

var _disabled_packs: Dictionary = {}
var _discovered_packs: Array[Dictionary] = []


func _ready() -> void:
	_load_mods_config()
	load_all_packs()


func _load_mods_config() -> void:
	_disabled_packs.clear()
	if not FileAccess.file_exists(MODS_CONFIG_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MODS_CONFIG_PATH))
	if parsed is Dictionary and (parsed as Dictionary).get("disabled") is Array:
		for pid in (parsed as Dictionary)["disabled"]:
			var id_str := str(pid)
			if id_str != "" and id_str != "base_campaign":
				_disabled_packs[id_str] = true


func _save_mods_config() -> void:
	var disabled_list: Array[String] = []
	for pid in _disabled_packs.keys():
		if bool(_disabled_packs[pid]):
			disabled_list.append(str(pid))
	var file := FileAccess.open(MODS_CONFIG_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"disabled": disabled_list}, "\t"))


func is_pack_enabled(pack_id: String) -> bool:
	if pack_id == "base_campaign":
		return true
	return not bool(_disabled_packs.get(pack_id, false))


func set_pack_enabled(pack_id: String, enabled: bool) -> void:
	if pack_id == "base_campaign":
		return
	if enabled:
		_disabled_packs.erase(pack_id)
	else:
		_disabled_packs[pack_id] = true
	_save_mods_config()
	for info in _discovered_packs:
		if str(info.get("id", "")) == pack_id:
			info["enabled"] = enabled


func get_discovered_packs() -> Array[Dictionary]:
	return _discovered_packs


func load_all_packs() -> void:
	# 1. Load official base campaign through the exact same manifest pipeline
	_load_manifest_file(BASE_MANIFEST_PATH, "res://packs/base_campaign")

	# 2. Scan user://mods/ for community .pck / .zip archives
	var abs_dir := ProjectSettings.globalize_path(USER_MODS_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)
		return

	var dir := DirAccess.open(USER_MODS_DIR)
	if dir == null:
		return

	dir.list_dir_begin()
	var file_name := dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir():
			var lower := file_name.to_lower()
			if lower.ends_with(".pck") or lower.ends_with(".zip"):
				var full_path := USER_MODS_DIR.path_join(file_name)
				var loaded := ProjectSettings.load_resource_pack(full_path, false)
				if loaded:
					var pack_stem := file_name.get_basename()
					var mod_manifest := "res://packs/%s/manifest.json" % pack_stem
					if FileAccess.file_exists(mod_manifest):
						_load_manifest_file(mod_manifest, "res://packs/%s" % pack_stem)
					else:
						push_warning("ModLoader: Loaded pack '%s' but no manifest found at %s" % [file_name, mod_manifest])
				else:
					push_warning("ModLoader: Failed to mount pack '%s'" % full_path)
		file_name = dir.get_next()
	dir.list_dir_end()


func _load_manifest_file(manifest_path: String, _pack_root: String) -> void:
	if not FileAccess.file_exists(manifest_path):
		push_warning("ModLoader: Manifest not found at %s" % manifest_path)
		return

	var file := FileAccess.open(manifest_path, FileAccess.READ)
	if file == null:
		push_warning("ModLoader: Could not open manifest %s" % manifest_path)
		return

	var json := JSON.new()
	var err := json.parse(file.get_as_text())
	file.close()
	if err != OK:
		push_error("ModLoader: JSON parse error in %s: %s" % [manifest_path, json.get_error_message()])
		return

	var data: Variant = json.data
	if not (data is Dictionary):
		push_error("ModLoader: Manifest root must be a Dictionary: %s" % manifest_path)
		return

	var manifest: Dictionary = data
	var pack_id: String = str(manifest.get("id", "unknown_pack"))
	var enabled: bool = is_pack_enabled(pack_id)
	var valid: bool = manifest.has("id") and manifest.has("name") and manifest.has("version")
	_discovered_packs.append({
		"id": pack_id,
		"name": str(manifest.get("name", pack_id)),
		"version": str(manifest.get("version", "0.0.0")),
		"author": str(manifest.get("author", "Unknown")),
		"maps": (manifest.get("maps", []) as Array).size(),
		"biomes": (manifest.get("biomes", []) as Array).size(),
		"campaigns": (manifest.get("campaigns", []) as Array).size(),
		"loot_tables": (manifest.get("loot_tables", []) as Array).size(),
		"status": "VALID" if valid else "WARN",
		"enabled": enabled,
		"locked": pack_id == "base_campaign",
	})
	if not enabled:
		return
	ContentRegistry.register_pack(pack_id, manifest)

	# Load Biomes
	var biome_entries: Array = manifest.get("biomes", [])
	for entry in biome_entries:
		if entry is Dictionary:
			var res_path: String = str(entry.get("resource_path", ""))
			var biome_id: String = str(entry.get("id", ""))
			if not res_path.is_empty() and ResourceLoader.exists(res_path):
				var res := ResourceLoader.load(res_path)
				if res is BiomeProfile:
					if biome_id.is_empty():
						biome_id = res.biome_id
					ContentRegistry.register_biome(biome_id, res)

	# Load Maps
	var map_entries: Array = manifest.get("maps", [])
	for entry in map_entries:
		if entry is Dictionary:
			var map_id: String = str(entry.get("id", ""))
			var scene_path: String = str(entry.get("scene_path", ""))
			var map_def := MapDefinition.new()
			map_def.map_id = map_id
			map_def.display_name = str(entry.get("display_name", map_id))
			map_def.description = str(entry.get("description", ""))
			map_def.scene_path = scene_path
			map_def.tier = int(entry.get("tier", MapDefinition.MapTier.CAMPAIGN_SCENE))
			map_def.default_biome_id = str(entry.get("biome_id", ""))
			map_def.default_seed = int(entry.get("default_seed", 0))
			map_def.spawn_point = Vector3(
				float(entry.get("spawn_x", 0.0)),
				float(entry.get("spawn_y", 1.2)),
				float(entry.get("spawn_z", 5.0))
			)
			ContentRegistry.register_map(map_id, map_def)

	# Optional default map override
	if manifest.has("default_map_id") and not str(manifest.get("default_map_id", "")).is_empty():
		ContentRegistry.default_map_id = str(manifest.get("default_map_id"))

	# Load Loot Tables (Milestone 2, T02 — e.g. base:weapon_parts)
	var loot_entries: Array = manifest.get("loot_tables", [])
	for entry in loot_entries:
		if entry is Dictionary:
			var table_id: String = str(entry.get("id", ""))
			var table_path: String = str(entry.get("resource_path", ""))
			if table_id.is_empty() or table_path.is_empty():
				continue
			if not FileAccess.file_exists(table_path):
				push_warning("ModLoader: loot table path missing for '%s': %s" % [table_id, table_path])
				continue
			var table_json := JSON.new()
			if table_json.parse(FileAccess.get_file_as_string(table_path)) != OK:
				push_error("ModLoader: JSON parse error in loot table %s: %s" % [table_path, table_json.get_error_message()])
				continue
			if table_json.data is Dictionary:
				ContentRegistry.register_loot_table(table_id, table_json.data)

	# Load Campaigns (Milestone 2, T11 — e.g. base:compliance_override)
	var campaign_entries: Array = manifest.get("campaigns", [])
	for entry in campaign_entries:
		if entry is Dictionary:
			var camp_id: String = str(entry.get("id", ""))
			var camp_path: String = str(entry.get("resource_path", ""))
			if camp_id.is_empty() or camp_path.is_empty():
				continue
			if not FileAccess.file_exists(camp_path):
				push_warning("ModLoader: campaign path missing for '%s': %s" % [camp_id, camp_path])
				continue
			var camp_json := JSON.new()
			if camp_json.parse(FileAccess.get_file_as_string(camp_path)) != OK:
				push_error("ModLoader: JSON parse error in campaign %s: %s" % [camp_path, camp_json.get_error_message()])
				continue
			if camp_json.data is Dictionary:
				ContentRegistry.register_campaign(camp_id, camp_json.data)
