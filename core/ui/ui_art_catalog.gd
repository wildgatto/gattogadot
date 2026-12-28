class_name UIArtCatalog
extends RefCounted

## Safe loader for 2D UI key art, regional loading screens, megacorp logos,
## and legendary gear / Explorer Codex icons. Uses ResourceLoader.exists() so
## missing local files gracefully return null for procedural fallbacks.

const TITLE_KEY_ART := "res://packs/base_campaign/assets/ui/title_key_art.jpg"

const LOADING_SCREENS: Dictionary = {
	"east_coast": "res://packs/base_campaign/assets/ui/loading_east_coast.jpg",
	"heartland": "res://packs/base_campaign/assets/ui/loading_heartland.jpg",
	"southwest": "res://packs/base_campaign/assets/ui/loading_southwest.jpg",
	"pacific_west": "res://packs/base_campaign/assets/ui/loading_pacific_west.jpg",
}

const CORP_LOGOS: Dictionary = {
	"omnisynergy": "res://packs/base_campaign/assets/icons/corp_omnisynergy.jpg",
	"vektorcore": "res://packs/base_campaign/assets/icons/corp_vektorcore.jpg",
	"nullforge": "res://packs/base_campaign/assets/icons/corp_nullforge.jpg",
}

const GEAR_ICONS: Dictionary = {
	"rifle": "res://packs/base_campaign/assets/icons/icon_legendary_rifle.jpg",
	"shotgun": "res://packs/base_campaign/assets/icons/icon_legendary_shotgun.jpg",
	"shield": "res://packs/base_campaign/assets/icons/icon_legendary_shield.jpg",
	"workbench_mod": "res://packs/base_campaign/assets/icons/icon_workbench_mod.jpg",
	"explorer_codex": "res://packs/base_campaign/assets/icons/badge_explorer_codex.jpg",
}

const FACTION_EMBLEMS: Dictionary = {
	"rebels": "res://packs/base_campaign/assets/ui_art/icon_faction_rebels.jpg",
	"megacorp": "res://packs/base_campaign/assets/ui_art/icon_faction_megacorp.jpg",
	"watchlist": "res://packs/base_campaign/assets/ui_art/icon_faction_megacorp.jpg",
	"wastelanders": "res://packs/base_campaign/assets/ui_art/icon_faction_wastelanders.jpg",
	"locals": "res://packs/base_campaign/assets/ui_art/icon_faction_wastelanders.jpg",
	"syndicate": "res://packs/base_campaign/assets/ui_art/icon_faction_syndicate.jpg",
}

const ELEMENT_EMBLEMS: Dictionary = {
	"plasma": "res://packs/base_campaign/assets/ui_art/icon_elem_plasma.jpg",
	"radiation": "res://packs/base_campaign/assets/ui_art/icon_elem_plasma.jpg",
	"cryo": "res://packs/base_campaign/assets/ui_art/icon_elem_cryo.jpg",
	"volt": "res://packs/base_campaign/assets/ui_art/icon_elem_volt.jpg",
	"shock": "res://packs/base_campaign/assets/ui_art/icon_elem_volt.jpg",
	"corrosive": "res://packs/base_campaign/assets/ui_art/icon_elem_corrosive.jpg",
}

const SKYBOXES: Dictionary = {
	"neon_twilight": "res://packs/base_campaign/assets/ui_art/sky_neon_twilight.jpg",
	"redrock_sunset": "res://packs/base_campaign/assets/ui_art/sky_redrock_sunset.jpg",
	"bayou_storm": "res://packs/base_campaign/assets/ui_art/sky_bayou_storm.jpg",
	"siege_red_eclipse": "res://packs/base_campaign/assets/ui_art/sky_siege_red_eclipse.jpg",
}

const AVATARS: Dictionary = {
	"radio_dj_static": "res://packs/base_campaign/assets/ui_art/avatar_radio_dj_static.jpg",
	"radio_desert_hawk": "res://packs/base_campaign/assets/ui_art/avatar_radio_desert_hawk.jpg",
	"gattofeed_anchor": "res://packs/base_campaign/assets/ui_art/avatar_gattofeed_anchor.jpg",
	"gattofeed_hacker": "res://packs/base_campaign/assets/ui_art/avatar_gattofeed_hacker.jpg",
}

const STATE_REGION_MAP: Dictionary = {
	# East Coast
	"ME": "east_coast", "NH": "east_coast", "VT": "east_coast", "MA": "east_coast",
	"RI": "east_coast", "CT": "east_coast", "NY": "east_coast", "NJ": "east_coast",
	"PA": "east_coast", "DE": "east_coast", "MD": "east_coast", "VA": "east_coast",
	"NC": "east_coast", "SC": "east_coast", "GA": "east_coast", "FL": "east_coast",
	"WV": "east_coast",
	# Heartland
	"OH": "heartland", "IN": "heartland", "IL": "heartland", "MI": "heartland",
	"WI": "heartland", "MN": "heartland", "IA": "heartland", "MO": "heartland",
	"ND": "heartland", "SD": "heartland", "NE": "heartland", "KS": "heartland",
	"KY": "heartland", "TN": "heartland", "AL": "heartland", "MS": "heartland",
	"AR": "heartland", "LA": "heartland",
	# Southwest
	"TX": "southwest", "OK": "southwest", "NM": "southwest", "AZ": "southwest",
	"CO": "southwest", "UT": "southwest", "NV": "southwest",
	# Pacific West & Mountain
	"WA": "pacific_west", "OR": "pacific_west", "CA": "pacific_west",
	"ID": "pacific_west", "MT": "pacific_west", "WY": "pacific_west",
	"AK": "pacific_west", "HI": "pacific_west",
}


static func _safe_load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var res := load(path)
	return res as Texture2D


static func get_title_key_art() -> Texture2D:
	return _safe_load_texture(TITLE_KEY_ART)


static func get_region_for_state(state_code: String) -> String:
	return str(STATE_REGION_MAP.get(state_code.to_upper(), "heartland"))


static func get_loading_screen(state_code: String) -> Texture2D:
	var region := get_region_for_state(state_code)
	return _safe_load_texture(str(LOADING_SCREENS.get(region, "")))


static func get_corp_logo(corp_name: String) -> Texture2D:
	var key := corp_name.to_lower()
	if "omni" in key:
		key = "omnisynergy"
	elif "vektor" in key:
		key = "vektorcore"
	elif "null" in key:
		key = "nullforge"
	else:
		return null
	return _safe_load_texture(str(CORP_LOGOS.get(key, "")))


static func get_gear_icon(slot_key: String) -> Texture2D:
	return _safe_load_texture(str(GEAR_ICONS.get(slot_key.to_lower(), "")))


static func get_faction_emblem(faction_id: String) -> Texture2D:
	var key := faction_id.to_lower().strip_edges()
	if "rebel" in key:
		key = "rebels"
	elif "corp" in key or "watch" in key or "omni" in key or "vektor" in key or "null" in key:
		key = "megacorp"
	elif "waste" in key or "local" in key:
		key = "wastelanders"
	elif "synd" in key or "black" in key:
		key = "syndicate"
	return _safe_load_texture(str(FACTION_EMBLEMS.get(key, "")))


static func get_element_emblem(element_name: String) -> Texture2D:
	var key := element_name.to_lower().strip_edges()
	if key == "rad" or key == "radiation":
		key = "plasma"
	elif key == "shock" or key == "electric":
		key = "volt"
	elif key == "corr":
		key = "corrosive"
	return _safe_load_texture(str(ELEMENT_EMBLEMS.get(key, "")))


static func get_skybox(sky_key: String) -> Texture2D:
	return _safe_load_texture(str(SKYBOXES.get(sky_key.to_lower().strip_edges(), "")))


static func get_avatar(avatar_key: String) -> Texture2D:
	return _safe_load_texture(str(AVATARS.get(avatar_key.to_lower().strip_edges(), "")))
