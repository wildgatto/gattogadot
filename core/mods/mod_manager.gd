extends Node

## User Modding Manager (registered as ModManager autoload).
## Manages user://mods/, starter templates, mods_config.json load order and
## enable/disable state, safe .pck/.zip mounting, JSON data merging, and
## active mod asset root overrides for AssetResolver.

signal mods_changed()

const MODS_DIR: String = "user://mods"
const CONFIG_PATH: String = "user://mods/mods_config.json"
const README_PATH: String = "user://mods/README_MODDING.txt"
const EXAMPLE_DIR: String = "user://mods/_example_mod"
const EXAMPLE_MANIFEST_PATH: String = "user://mods/_example_mod/mod.json"

var _mods: Array[Dictionary] = []
var _config: Dictionary = {"order": [], "enabled": {}}
var _mounted_packs: Dictionary = {}
var _pending_pck_restart: bool = false


func _ready() -> void:
	ensure_mods_workspace()
	_load_config()
	reload_mods(true)


func ensure_mods_workspace() -> void:
	var abs_mods := ProjectSettings.globalize_path(MODS_DIR)
	DirAccess.make_dir_recursive_absolute(abs_mods)

	if not FileAccess.file_exists(README_PATH):
		var readme := FileAccess.open(README_PATH, FileAccess.WRITE)
		if readme != null:
			readme.store_string(
				"GATTOGADOT USER MODDING GUIDE\n"
				+ "=============================\n\n"
				+ "1. Folder Mods:\n"
				+ "   Create a subfolder inside user://mods/<your_mod>/ containing a mod.json file.\n"
				+ "   Example manifest fields:\n"
				+ "     id, name, author, version, description, enabled\n\n"
				+ "2. Asset Overrides:\n"
				+ "   Place custom .glb/.gltf models, .ogg/.wav audio, or textures inside:\n"
				+ "     user://mods/<your_mod>/assets/models/...\n"
				+ "   Enabled mods take priority over packs/base_campaign/assets/.\n\n"
				+ "3. Data Overrides (JSON):\n"
				+ "   Place any of the following in user://mods/<your_mod>/data/:\n"
				+ "     weapons.json, missions.json, enemies.json, states.json\n\n"
				+ "4. Packed Mods (.pck / .zip):\n"
				+ "   Drop .pck or .zip archives directly into user://mods/.\n"
				+ "   Restart the game after enabling/disabling .pck/.zip mods.\n"
			)

	var abs_example := ProjectSettings.globalize_path(EXAMPLE_DIR)
	DirAccess.make_dir_recursive_absolute(abs_example)
	if not FileAccess.file_exists(EXAMPLE_MANIFEST_PATH):
		var ex := FileAccess.open(EXAMPLE_MANIFEST_PATH, FileAccess.WRITE)
		if ex != null:
			var template := {
				"id": "example_mod",
				"name": "Example Starter Mod",
				"author": "Community",
				"version": "1.0.0",
				"description": "Disabled starter template. Copy this folder and set enabled to true to build your own mod.",
				"enabled": false,
			}
			ex.store_string(JSON.stringify(template, "\t"))


func _load_config() -> void:
	_config = {"order": [], "enabled": {}}
	if not FileAccess.file_exists(CONFIG_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	if parsed is Dictionary:
		var d := parsed as Dictionary
		if d.get("order") is Array:
			_config["order"] = (d["order"] as Array).duplicate()
		if d.get("enabled") is Dictionary:
			_config["enabled"] = (d["enabled"] as Dictionary).duplicate(true)


func save_config() -> void:
	var order: Array[String] = []
	var enabled_map: Dictionary = {}
	for m in _mods:
		var mid := str(m.get("id", ""))
		if not mid.is_empty():
			order.append(mid)
			enabled_map[mid] = bool(m.get("enabled", false))
	_config["order"] = order
	_config["enabled"] = enabled_map
	var f := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_config, "\t"))


func reload_mods(mount_packs: bool = false) -> void:
	var discovered: Array[Dictionary] = []
	var dir := DirAccess.open(MODS_DIR)
	if dir != null:
		dir.list_dir_begin()
		var entry := dir.get_next()
		while not entry.is_empty():
			if entry.begins_with("."):
				entry = dir.get_next()
				continue
			var full := MODS_DIR.path_join(entry)
			if dir.current_is_dir():
				var manifest_path := full.path_join("mod.json")
				if FileAccess.file_exists(manifest_path):
					var mod_info := _parse_mod_manifest(manifest_path, full, "folder")
					if not mod_info.is_empty():
						discovered.append(mod_info)
			else:
				var lower := entry.to_lower()
				if lower.ends_with(".pck") or lower.ends_with(".zip"):
					var stem := entry.get_basename()
					discovered.append({
						"id": stem,
						"name": stem.replace("_", " ").capitalize(),
						"author": "Pack Archive",
						"version": "1.0.0",
						"description": "Packed resource mod (%s)." % entry,
						"enabled": _resolve_enabled(stem, true),
						"type": "pack",
						"path": full,
						"assets_dir": "",
						"data_dir": "",
					})
			entry = dir.get_next()
		dir.list_dir_end()

	# Apply persisted load order
	var saved_order: Array = _config.get("order", [])
	discovered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ia := saved_order.find(str(a.get("id", "")))
		var ib := saved_order.find(str(b.get("id", "")))
		if ia == -1 and ib == -1:
			return str(a.get("name", "")) < str(b.get("name", ""))
		if ia == -1:
			return false
		if ib == -1:
			return true
		return ia < ib
	)
	_mods = discovered

	if mount_packs:
		for m in _mods:
			if str(m.get("type", "")) == "pack" and bool(m.get("enabled", false)):
				_mount_pack_safely(str(m.get("id", "")), str(m.get("path", "")))

	save_config()
	mods_changed.emit()


func _parse_mod_manifest(manifest_path: String, folder_path: String, mod_type: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(manifest_path)
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		push_warning("ModManager: Invalid JSON in %s" % manifest_path)
		return {}
	var d := parsed as Dictionary
	var mid := str(d.get("id", folder_path.get_file()))
	var default_en := bool(d.get("enabled", false))
	var assets_dir := folder_path.path_join("assets")
	var data_dir := folder_path.path_join("data")
	return {
		"id": mid,
		"name": str(d.get("name", mid)),
		"author": str(d.get("author", "Unknown")),
		"version": str(d.get("version", "0.1.0")),
		"description": str(d.get("description", "")),
		"enabled": _resolve_enabled(mid, default_en),
		"type": mod_type,
		"path": folder_path,
		"assets_dir": assets_dir if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(assets_dir)) else "",
		"data_dir": data_dir if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(data_dir)) else "",
	}


func _resolve_enabled(mod_id: String, default_value: bool) -> bool:
	var en_map: Dictionary = _config.get("enabled", {})
	if en_map.has(mod_id):
		return bool(en_map[mod_id])
	return default_value


func _mount_pack_safely(mod_id: String, pack_path: String) -> void:
	if _mounted_packs.has(mod_id):
		return
	var ok := ProjectSettings.load_resource_pack(pack_path, true)
	if ok:
		_mounted_packs[mod_id] = true
		print("ModManager: Mounted pack '%s' (%s)" % [mod_id, pack_path])
	else:
		push_warning("ModManager: Failed to mount pack '%s' (%s)" % [mod_id, pack_path])


func get_mods() -> Array[Dictionary]:
	return _mods


func needs_restart() -> bool:
	return _pending_pck_restart


func set_mod_enabled(mod_id: String, enabled: bool) -> void:
	for m in _mods:
		if str(m.get("id", "")) == mod_id:
			var was_enabled := bool(m.get("enabled", false))
			if was_enabled == enabled:
				return
			m["enabled"] = enabled
			if str(m.get("type", "")) == "pack":
				_pending_pck_restart = true
			save_config()
			mods_changed.emit()
			return


func move_mod(mod_id: String, delta: int) -> bool:
	var idx := -1
	for i in range(_mods.size()):
		if str(_mods[i].get("id", "")) == mod_id:
			idx = i
			break
	if idx == -1:
		return false
	var new_idx := clampi(idx + delta, 0, _mods.size() - 1)
	if new_idx == idx:
		return false
	var item := _mods[idx]
	_mods.remove_at(idx)
	_mods.insert(new_idx, item)
	save_config()
	mods_changed.emit()
	return true


func open_mods_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path(MODS_DIR))


## Returns active mod asset roots in priority order (enabled mods override base_campaign).
func get_active_asset_roots() -> Array[String]:
	var roots: Array[String] = []
	for m in _mods:
		if bool(m.get("enabled", false)):
			var ad := str(m.get("assets_dir", ""))
			if not ad.is_empty():
				roots.append(ad)
	return roots


## Merges JSON data overrides (weapons.json, missions.json, enemies.json, states.json)
## from enabled mods on top of base_data in load order.
func load_merged_json(file_name: String, base_data: Variant) -> Variant:
	var allowed := ["weapons.json", "missions.json", "enemies.json", "states.json"]
	if not allowed.has(file_name):
		return base_data
	var result: Variant = base_data.duplicate(true) if (base_data is Dictionary or base_data is Array) else base_data
	for m in _mods:
		if not bool(m.get("enabled", false)):
			continue
		var data_dir := str(m.get("data_dir", ""))
		if data_dir.is_empty():
			continue
		var fpath := data_dir.path_join(file_name)
		if not FileAccess.file_exists(fpath):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(fpath))
		if parsed is Dictionary and result is Dictionary:
			_deep_merge_dict(result as Dictionary, parsed as Dictionary)
		elif parsed is Array and result is Array:
			(result as Array).append_array(parsed as Array)
	return result


static func _deep_merge_dict(target: Dictionary, patch: Dictionary) -> void:
	for k in patch.keys():
		if target.has(k) and target[k] is Dictionary and patch[k] is Dictionary:
			_deep_merge_dict(target[k] as Dictionary, patch[k] as Dictionary)
		else:
			target[k] = patch[k]
