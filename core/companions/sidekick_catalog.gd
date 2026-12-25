class_name SidekickCatalog
extends RefCounted

## Single source of truth for all 48 combat sidekicks (3 Core + 45 US Presidents).
## Loads data from presidents_sidekicks.json, resolves .glb models and .jpg portraits
## safely at runtime with in-memory caching, and supports unlocked/era queries.

const PRESIDENTS_JSON_PATH: String = "res://packs/base_campaign/data/presidents_sidekicks.json"
const PRESIDENTS_MODELS_DIR: String = "res://packs/base_campaign/assets/models/sidekicks/presidents"
const PRESIDENTS_PORTRAITS_DIR: String = "res://packs/base_campaign/assets/ui/presidents"

const CORE_IDS: Array[String] = ["scrapjaw", "patch9", "bastionx"]
const ERAS: Array[String] = [
	"Founding",
	"Frontier",
	"Civil & Industrial",
	"Progressive & Deco",
	"Atomic & Space",
	"Modern",
]
const FILTER_TABS: Array[String] = [
	"All",
	"Unlocked",
	"Core",
	"Founding",
	"Frontier",
	"Civil & Industrial",
	"Progressive & Deco",
	"Atomic & Space",
	"Modern",
]

const HEAVY_TALL_DEFAULT_HEIGHT: float = 2.0
const STANDARD_PRESIDENT_HEIGHT: float = 1.75

static var _loaded: bool = false
static var _all_entries: Array[Dictionary] = []
static var _by_id: Dictionary = {}
static var _president_entries: Array[Dictionary] = []
static var _glb_cache: Dictionary = {}
static var _portrait_cache: Dictionary = {}
static var _scanned_model_files: PackedStringArray = PackedStringArray()
static var _scanned_models_done: bool = false
static var _scanned_portrait_files: PackedStringArray = PackedStringArray()
static var _scanned_portraits_done: bool = false


static func ensure_loaded(force_reload: bool = false) -> void:
	if _loaded and not force_reload:
		return
	_loaded = true
	_all_entries.clear()
	_by_id.clear()
	_president_entries.clear()
	_glb_cache.clear()
	_scanned_models_done = false
	_scanned_portraits_done = false

	var core_defs: Array[Dictionary] = [
		{
			"id": "scrapjaw",
			"order": -3,
			"number_label": "CORE",
			"name": "SCRAPJAW",
			"full_name": "Scrapjaw Cyber-Hound",
			"home_state": "US",
			"era": "Core",
			"role": "Striker",
			"role_display": "CYBER-HOUND",
			"weapon_type": "melee_cleave",
			"perk_name": "Corrosive Shred",
			"perk_description": "Lunges to draw aggro and shreds enemy armor.",
			"perk_effect": {"stat": "armor_shred", "value": 0.15},
			"accent_color": "#FF9429",
			"accent": Color(1.0, 0.58, 0.16),
			"max_hp": 180.0,
			"speed": 11.5,
			"follow_dist": 4.2,
			"hover_offset": 0.0,
			"target_height": 0.95,
			"is_president": false,
			"is_core": true,
			"model_prefix": "sidekick_scrapjaw",
			"portrait_prefix": "",
			"models": [
				"res://models/sidekicks/sidekick_scrapjaw.glb",
				"res://models/sidekicks/scrapjaw.glb",
				"res://packs/base_campaign/assets/models/sidekicks/sidekick_scrapjaw.glb",
			],
		},
		{
			"id": "patch9",
			"order": -2,
			"number_label": "CORE",
			"name": "PATCH-9",
			"full_name": "Patch-9 Medic Bot",
			"home_state": "US",
			"era": "Core",
			"role": "Support",
			"role_display": "MEDIC BOT",
			"weapon_type": "arc_beam",
			"perk_name": "Triage Tether",
			"perk_description": "Heals below 70% HP and drops shield recharge cells.",
			"perk_effect": {"stat": "shield_regen_mult", "value": 0.12},
			"accent_color": "#38FF8A",
			"accent": Color(0.22, 1.0, 0.54),
			"max_hp": 140.0,
			"speed": 9.5,
			"follow_dist": 3.4,
			"hover_offset": 1.85,
			"target_height": 0.90,
			"is_president": false,
			"is_core": true,
			"model_prefix": "sidekick_patch9",
			"portrait_prefix": "",
			"models": [
				"res://models/sidekicks/sidekick_patch9.glb",
				"res://models/sidekicks/patch9.glb",
				"res://packs/base_campaign/assets/models/sidekicks/sidekick_patch9.glb",
			],
		},
		{
			"id": "bastionx",
			"order": -1,
			"number_label": "CORE",
			"name": "BASTION-X",
			"full_name": "Bastion-X Heavy Walker",
			"home_state": "US",
			"era": "Core",
			"role": "Vanguard",
			"role_display": "HEAVY WALKER",
			"weapon_type": "pulse_rifle",
			"perk_name": "Deployable Barrier",
			"perk_description": "Suppressing plasma bursts and temporary cover shield.",
			"perk_effect": {"stat": "damage_reduction", "value": 0.08},
			"accent_color": "#3DDBFF",
			"accent": Color(0.24, 0.86, 1.0),
			"max_hp": 290.0,
			"speed": 7.0,
			"follow_dist": 5.2,
			"hover_offset": 0.0,
			"target_height": 1.70,
			"is_president": false,
			"is_core": true,
			"model_prefix": "sidekick_bastionx",
			"portrait_prefix": "",
			"models": [
				"res://models/sidekicks/sidekick_bastionx.glb",
				"res://models/sidekicks/bastionx.glb",
				"res://packs/base_campaign/assets/models/sidekicks/sidekick_bastionx.glb",
			],
		},
	]

	for entry in core_defs:
		_all_entries.append(entry)
		_by_id[str(entry["id"])] = entry

	if FileAccess.file_exists(PRESIDENTS_JSON_PATH):
		var f := FileAccess.open(PRESIDENTS_JSON_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				var list: Variant = (parsed as Dictionary).get("sidekicks", [])
				if list is Array:
					for raw in (list as Array):
						if not (raw is Dictionary):
							continue
						var d := (raw as Dictionary).duplicate(true)
						var sid := str(d.get("id", "")).to_lower().strip_edges()
						if sid.is_empty():
							continue
						d["id"] = sid
						var hex_col := str(d.get("accent_color", "#3DDBFF"))
						d["accent"] = Color.from_string(hex_col, Color(0.24, 0.86, 1.0))
						d["is_president"] = true
						d["is_core"] = false
						d["role_display"] = str(d.get("role", "Vanguard")).to_upper()
						if not d.has("max_hp"):
							d["max_hp"] = 200.0
						if not d.has("speed"):
							d["speed"] = 9.4
						if not d.has("follow_dist"):
							d["follow_dist"] = 4.3
						if not d.has("hover_offset"):
							d["hover_offset"] = 0.0
						if not d.has("target_height"):
							d["target_height"] = _default_height_for_id(sid)
						_all_entries.append(d)
						_president_entries.append(d)
						_by_id[sid] = d

	_president_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("order", 999)) < int(b.get("order", 999))
	)


static func _default_height_for_id(sid: String) -> float:
	if sid in ["pres_16_lincoln", "pres_22_24_cleveland", "pres_27_taft", "pres_36_lbj", "pres_01_washington"]:
		return HEAVY_TALL_DEFAULT_HEIGHT
	return STANDARD_PRESIDENT_HEIGHT


static func get_all_sidekicks() -> Array[Dictionary]:
	ensure_loaded()
	return _all_entries.duplicate(true)


static func get_presidents() -> Array[Dictionary]:
	ensure_loaded()
	return _president_entries.duplicate(true)


static func get_sidekick(sidekick_id: String) -> Dictionary:
	ensure_loaded()
	var clean := sidekick_id.to_lower().strip_edges()
	if _by_id.has(clean):
		return (_by_id[clean] as Dictionary).duplicate(true)
	return {}


static func has_sidekick(sidekick_id: String) -> bool:
	ensure_loaded()
	return _by_id.has(sidekick_id.to_lower().strip_edges())


static func is_core(sidekick_id: String) -> bool:
	return sidekick_id.to_lower().strip_edges() in CORE_IDS


static func is_president(sidekick_id: String) -> bool:
	ensure_loaded()
	var clean := sidekick_id.to_lower().strip_edges()
	if not _by_id.has(clean):
		return false
	return bool((_by_id[clean] as Dictionary).get("is_president", false))


static func get_valid_ids() -> Array[String]:
	ensure_loaded()
	var out: Array[String] = []
	for e in _all_entries:
		out.append(str(e["id"]))
	return out


static func get_president_count() -> int:
	ensure_loaded()
	return _president_entries.size()


static func _scan_dir_once(dir_path: String, ext: String, out_files: PackedStringArray) -> PackedStringArray:
	out_files.clear()
	var da := DirAccess.open(dir_path)
	if da == null:
		var gdir := ProjectSettings.globalize_path(dir_path)
		da = DirAccess.open(gdir)
	if da == null:
		return out_files
	da.list_dir_begin()
	var fname := da.get_next()
	while not fname.is_empty():
		if not da.current_is_dir() and fname.to_lower().ends_with(ext):
			out_files.append(fname)
		fname = da.get_next()
	da.list_dir_end()
	out_files.sort()
	return out_files


static func invalidate_asset_cache() -> void:
	_glb_cache.clear()
	_scanned_models_done = false
	_scanned_portraits_done = false


static func resolve_glb_path(sidekick_id: String) -> String:
	ensure_loaded()
	var clean := sidekick_id.to_lower().strip_edges()
	if _glb_cache.has(clean):
		return str(_glb_cache[clean])
	if not _by_id.has(clean):
		return ""
	var spec: Dictionary = _by_id[clean]
	var found := ""

	if bool(spec.get("is_core", false)):
		var models: Array = spec.get("models", [])
		for p in models:
			var path := str(p)
			if ResourceLoader.exists(path) or FileAccess.file_exists(ProjectSettings.globalize_path(path)) or FileAccess.file_exists(path):
				found = path
				break
	else:
		var prefix := str(spec.get("model_prefix", "")).to_lower()
		if not prefix.is_empty():
			if not _scanned_models_done:
				_scanned_model_files = _scan_dir_once(PRESIDENTS_MODELS_DIR, ".glb", _scanned_model_files)
				_scanned_models_done = true
			for fname in _scanned_model_files:
				if fname.to_lower().begins_with(prefix):
					var candidate := PRESIDENTS_MODELS_DIR.path_join(fname)
					if ResourceLoader.exists(candidate) or FileAccess.file_exists(ProjectSettings.globalize_path(candidate)) or FileAccess.file_exists(candidate):
						found = candidate
						break

	_glb_cache[clean] = found
	return found


static func has_glb_model(sidekick_id: String) -> bool:
	return not resolve_glb_path(sidekick_id).is_empty()


static func resolve_portrait_path(sidekick_id: String) -> String:
	ensure_loaded()
	var clean := sidekick_id.to_lower().strip_edges()
	if not _by_id.has(clean):
		return ""
	var spec: Dictionary = _by_id[clean]
	if not bool(spec.get("is_president", false)):
		return ""
	var prefix := str(spec.get("portrait_prefix", "")).to_lower()
	if prefix.is_empty():
		return ""
	if not _scanned_portraits_done:
		_scanned_portrait_files = _scan_dir_once(PRESIDENTS_PORTRAITS_DIR, ".jpg", _scanned_portrait_files)
		_scanned_portraits_done = true
	for fname in _scanned_portrait_files:
		if fname.to_lower().begins_with(prefix):
			return PRESIDENTS_PORTRAITS_DIR.path_join(fname)
	return ""


static func load_portrait_texture(sidekick_id: String) -> Texture2D:
	var clean := sidekick_id.to_lower().strip_edges()
	if _portrait_cache.has(clean):
		return _portrait_cache[clean] as Texture2D
	var path := resolve_portrait_path(clean)
	if path.is_empty():
		return null
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		var gpath := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(gpath):
			var img := Image.load_from_file(gpath)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_portrait_cache[clean] = tex
	return tex


static func get_display_label(spec: Dictionary) -> String:
	var num_lbl := str(spec.get("number_label", ""))
	var sname := str(spec.get("name", "SIDEKICK"))
	if bool(spec.get("is_president", false)) and not num_lbl.is_empty():
		return "%s %s" % [num_lbl, sname]
	return sname


static func find_next_president_for_state(state_id: String, already_unlocked: Array[String]) -> Dictionary:
	ensure_loaded()
	var target_state := state_id.to_upper().strip_edges()
	# Step (a): first locked President whose home_state matches state_id
	if not target_state.is_empty():
		for entry in _president_entries:
			var sid := str(entry["id"])
			if not already_unlocked.has(sid) and str(entry.get("home_state", "")).to_upper() == target_state:
				return entry.duplicate(true)
	# Step (b): next locked President in order (#1..#47)
	for entry in _president_entries:
		var sid := str(entry["id"])
		if not already_unlocked.has(sid):
			return entry.duplicate(true)
	# Step (c): all 45 unlocked
	return {}
