extends Node

## Global decoupled event bus for OASIS-scale mod-loaded worlds.

signal objective_event(event_type: String, object_id: String, tags: PackedStringArray, actor: Node)
signal sector_travel_requested(map_id: String, seed_value: int, biome_id: String)
signal ai_log_message(message: String)
signal player_vitals_changed(hp: float, max_hp: float, shield: float, max_shield: float)
signal player_ability_cooldowns_changed(dash_cd: float, dash_max: float, grapple_cd: float, grapple_max: float, ordnance_cd: float, ordnance_max: float, repkit_cd: float, repkit_max: float)
signal sector_loaded(sector_name: String, sector_id: String, seed_value: int, biome_id: String)
signal nexus_terminal_opened(terminal: Node)
signal weapon_loadout_changed(slots: Array, active_slot: int, ammo_in_mag: int, magazine_size: int, reloading: bool, weapon_name: String, rarity_name: String, element_name: String)
