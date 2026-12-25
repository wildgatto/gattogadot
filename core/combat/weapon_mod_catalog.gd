class_name WeaponModCatalog
extends RefCounted

## Original catalog of weapon functional mods (4 slots) and paint finishes (1 slot).
## Used by ProceduralWeaponData, WeaponWorkbench, WorkbenchUI, WeaponViewmodel, and CombatHUD.

const MOD_SLOTS: Array[String] = ["barrel", "core", "magazine", "optic"]
const SLOT_LABELS: Dictionary = {
	"barrel": "Barrel",
	"core": "Elemental Core",
	"magazine": "Magazine",
	"optic": "Optic",
	"paint": "Paint Finish",
}

const DISMANTLE_SALVAGE_BY_RARITY: Array[int] = [15, 30, 50, 80, 125]

## Functional mod definitions keyed by mod_id.
const MODS: Dictionary = {
	# --- BARREL ---
	"overclock_barrel": {
		"id": "overclock_barrel",
		"slot": "barrel",
		"name": "Overclock Barrel",
		"short_tag": "OVC",
		"desc": "+18% damage, +10% recoil",
		"credits_cost": 180,
		"salvage_cost": 25,
		"damage_mult": 0.18,
		"recoil_mult": 0.10,
	},
	"stabilizer_comp": {
		"id": "stabilizer_comp",
		"slot": "barrel",
		"name": "Stabilizer Compensator",
		"short_tag": "STB",
		"desc": "-35% recoil, tighter spread",
		"credits_cost": 160,
		"salvage_cost": 22,
		"recoil_mult": -0.35,
		"spread_mult": -0.32,
	},
	"suppressor_shroud": {
		"id": "suppressor_shroud",
		"slot": "barrel",
		"name": "Suppressor Shroud",
		"short_tag": "SUP",
		"desc": "-40% Corporate Heat buildup on kills",
		"credits_cost": 210,
		"salvage_cost": 28,
		"heat_gain_mult": -0.40,
	},
	"heavy_capacitor": {
		"id": "heavy_capacitor",
		"slot": "barrel",
		"name": "Heavy Capacitor",
		"short_tag": "CAP",
		"desc": "+25% crit damage",
		"credits_cost": 220,
		"salvage_cost": 30,
		"crit_damage_add": 0.25,
	},

	# --- ELEMENTAL CORE ---
	"core_plasma": {
		"id": "core_plasma",
		"slot": "core",
		"name": "Plasma Core",
		"short_tag": "PLS",
		"desc": "Converts shots to Plasma burn",
		"credits_cost": 240,
		"salvage_cost": 32,
		"element": DamageTypes.Element.RADIATION,
		"element_label": "PLASMA",
	},
	"core_cryo": {
		"id": "core_cryo",
		"slot": "core",
		"name": "Cryo Core",
		"short_tag": "CRY",
		"desc": "Converts shots to Cryo slow",
		"credits_cost": 240,
		"salvage_cost": 32,
		"element": DamageTypes.Element.CRYO,
		"element_label": "CRYO",
	},
	"core_shock": {
		"id": "core_shock",
		"slot": "core",
		"name": "Shock Core",
		"short_tag": "SHK",
		"desc": "Converts shots to Shock arc / shield shred",
		"credits_cost": 240,
		"salvage_cost": 32,
		"element": DamageTypes.Element.SHOCK,
		"element_label": "SHOCK",
	},
	"core_corrosive": {
		"id": "core_corrosive",
		"slot": "core",
		"name": "Corrosive Core",
		"short_tag": "COR",
		"desc": "Converts shots to Corrosive armor melt",
		"credits_cost": 240,
		"salvage_cost": 32,
		"element": DamageTypes.Element.CORROSIVE,
		"element_label": "CORROSIVE",
	},

	# --- MAGAZINE ---
	"extended_drum": {
		"id": "extended_drum",
		"slot": "magazine",
		"name": "Extended Drum",
		"short_tag": "DRM",
		"desc": "+45% magazine size",
		"credits_cost": 190,
		"salvage_cost": 26,
		"mag_mult": 0.45,
	},
	"quick_eject_rail": {
		"id": "quick_eject_rail",
		"slot": "magazine",
		"name": "Quick-Eject Rail",
		"short_tag": "QER",
		"desc": "-30% reload time",
		"credits_cost": 190,
		"salvage_cost": 26,
		"reload_mult": -0.30,
	},
	"crit_refund_feed": {
		"id": "crit_refund_feed",
		"slot": "magazine",
		"name": "Crit Refund Feed",
		"short_tag": "CRF",
		"desc": "20% chance to refund round on critical hit",
		"credits_cost": 260,
		"salvage_cost": 36,
		"crit_refund_chance": 0.20,
	},

	# --- OPTIC ---
	"reflex_holo": {
		"id": "reflex_holo",
		"slot": "optic",
		"name": "Reflex Holo",
		"short_tag": "HLX",
		"desc": "+15% ADS speed, +10% crit chance",
		"credits_cost": 200,
		"salvage_cost": 26,
		"ads_speed_mult": 0.15,
		"crit_chance_add": 0.10,
	},
	"threat_scanner": {
		"id": "threat_scanner",
		"slot": "optic",
		"name": "Threat Scanner",
		"short_tag": "THR",
		"desc": "+20% crit damage, clearer low-light/weather target highlight",
		"credits_cost": 250,
		"salvage_cost": 34,
		"crit_damage_add": 0.20,
		"threat_highlight": true,
	},
	"rail_sniper_optic": {
		"id": "rail_sniper_optic",
		"slot": "optic",
		"name": "Rail Sniper Optic",
		"short_tag": "RSO",
		"desc": "Stronger ADS zoom + extended range (+35%)",
		"credits_cost": 270,
		"salvage_cost": 36,
		"ads_zoom_bonus": 16.0,
		"range_mult": 0.35,
	},
}

## Paint finish definitions keyed by paint_id.
const PAINTS: Dictionary = {
	"rebel_hazard": {
		"id": "rebel_hazard",
		"name": "Rebel Hazard",
		"desc": "Weathered steel with amber & black stripes",
		"credits_cost": 120,
		"salvage_cost": 15,
		"primary_color": Color(0.24, 0.26, 0.29),
		"secondary_color": Color(0.10, 0.10, 0.11),
		"accent_color": Color(1.0, 0.72, 0.10),
		"metallic": 0.62,
		"roughness": 0.48,
		"emission_energy": 1.4,
	},
	"chrome_cyber": {
		"id": "chrome_cyber",
		"name": "Chrome Cyber",
		"desc": "High-metallic silver with cyan glow",
		"credits_cost": 160,
		"salvage_cost": 20,
		"primary_color": Color(0.84, 0.88, 0.93),
		"secondary_color": Color(0.55, 0.62, 0.70),
		"accent_color": Color(0.12, 0.94, 1.0),
		"metallic": 0.96,
		"roughness": 0.16,
		"emission_energy": 2.1,
	},
	"neon_synth": {
		"id": "neon_synth",
		"name": "Neon Synth",
		"desc": "Deep purple/magenta with cyan trim",
		"credits_cost": 150,
		"salvage_cost": 18,
		"primary_color": Color(0.24, 0.08, 0.34),
		"secondary_color": Color(0.86, 0.16, 0.64),
		"accent_color": Color(0.16, 0.96, 0.98),
		"metallic": 0.58,
		"roughness": 0.30,
		"emission_energy": 2.2,
	},
	"presidential_gold": {
		"id": "presidential_gold",
		"name": "Presidential Gold",
		"desc": "Brushed gold with deep navy accents",
		"credits_cost": 220,
		"salvage_cost": 28,
		"primary_color": Color(0.92, 0.74, 0.24),
		"secondary_color": Color(0.08, 0.14, 0.30),
		"accent_color": Color(1.0, 0.86, 0.36),
		"metallic": 0.92,
		"roughness": 0.22,
		"emission_energy": 1.7,
	},
	"black_ops": {
		"id": "black_ops",
		"name": "Black Ops",
		"desc": "Matte charcoal with crimson glow",
		"credits_cost": 140,
		"salvage_cost": 18,
		"primary_color": Color(0.09, 0.10, 0.12),
		"secondary_color": Color(0.16, 0.14, 0.16),
		"accent_color": Color(1.0, 0.16, 0.22),
		"metallic": 0.28,
		"roughness": 0.78,
		"emission_energy": 1.9,
	},
	"bayou_camo": {
		"id": "bayou_camo",
		"name": "Bayou Camo",
		"desc": "Olive & rust weathered rebel finish",
		"credits_cost": 110,
		"salvage_cost": 14,
		"primary_color": Color(0.26, 0.32, 0.20),
		"secondary_color": Color(0.46, 0.26, 0.14),
		"accent_color": Color(0.84, 0.56, 0.20),
		"metallic": 0.24,
		"roughness": 0.72,
		"emission_energy": 1.1,
	},
}


static func get_mod(mod_id: String) -> Dictionary:
	return (MODS.get(mod_id, {}) as Dictionary) if MODS.has(mod_id) else {}


static func has_mod(mod_id: String) -> bool:
	return not mod_id.is_empty() and MODS.has(mod_id)


static func get_mods_for_slot(slot_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for mid in MODS:
		var m: Dictionary = MODS[mid]
		if str(m.get("slot", "")) == slot_id:
			result.append(m)
	return result


static func get_paint(paint_id: String) -> Dictionary:
	return (PAINTS.get(paint_id, {}) as Dictionary) if PAINTS.has(paint_id) else {}


static func has_paint(paint_id: String) -> bool:
	return not paint_id.is_empty() and PAINTS.has(paint_id)


static func get_all_paints() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for pid in PAINTS:
		result.append(PAINTS[pid])
	return result


static func get_dismantle_salvage_value(rarity: int) -> int:
	var idx := clampi(rarity, 0, DISMANTLE_SALVAGE_BY_RARITY.size() - 1)
	return DISMANTLE_SALVAGE_BY_RARITY[idx]


static func get_short_tag(mod_id: String) -> String:
	var m := get_mod(mod_id)
	return str(m.get("short_tag", "")) if not m.is_empty() else ""


## Pure, non-mutating computation of effective weapon stats for a given mods dictionary.
## Used for both runtime application on ProceduralWeaponData and Workbench Before -> After previews.
static func compute_effective_stats(weapon: ProceduralWeaponData, mods_override: Dictionary = {}) -> Dictionary:
	if weapon == null:
		return {}
	weapon.capture_base_stats(false)
	var active_mods: Dictionary = mods_override if not mods_override.is_empty() else weapon.installed_mods

	var dmg_mult := 1.0
	var recoil_mult := 1.0
	var spread_mult := 1.0
	var heat_gain_mult := 1.0
	var crit_damage_add := 0.0
	var mag_mult := 1.0
	var reload_mult := 1.0
	var crit_refund_chance := 0.0
	var ads_speed_mult := 1.0
	var crit_chance_add := 0.0
	var ads_zoom_bonus := 0.0
	var range_mult := 1.0
	var threat_highlight := false
	var elem := weapon.base_element

	for slot_id in MOD_SLOTS:
		var mid := str(active_mods.get(slot_id, ""))
		if mid.is_empty():
			continue
		var m := get_mod(mid)
		if m.is_empty():
			continue
		dmg_mult += float(m.get("damage_mult", 0.0))
		recoil_mult += float(m.get("recoil_mult", 0.0))
		spread_mult += float(m.get("spread_mult", 0.0))
		heat_gain_mult += float(m.get("heat_gain_mult", 0.0))
		crit_damage_add += float(m.get("crit_damage_add", 0.0))
		mag_mult += float(m.get("mag_mult", 0.0))
		reload_mult += float(m.get("reload_mult", 0.0))
		crit_refund_chance += float(m.get("crit_refund_chance", 0.0))
		ads_speed_mult += float(m.get("ads_speed_mult", 0.0))
		crit_chance_add += float(m.get("crit_chance_add", 0.0))
		ads_zoom_bonus += float(m.get("ads_zoom_bonus", 0.0))
		range_mult += float(m.get("range_mult", 0.0))
		if bool(m.get("threat_highlight", false)):
			threat_highlight = true
		if m.has("element"):
			elem = int(m["element"]) as DamageTypes.Element

	var eff_dmg := maxf(weapon.base_damage * maxf(dmg_mult, 0.2), 1.0)
	var eff_mag := maxi(int(round(float(weapon.base_magazine_size) * maxf(mag_mult, 0.2))), 1)
	var eff_reload := maxf(weapon.base_reload_time * maxf(reload_mult, 0.25), 0.25)
	var eff_crit := clampf(weapon.base_crit_chance + crit_chance_add, 0.0, 0.95)
	var eff_range := maxf(weapon.base_effective_range * maxf(range_mult, 0.25), 5.0)
	var eff_recoil := maxf(recoil_mult, 0.25)
	var eff_spread := maxf(spread_mult, 0.25)
	var eff_heat := clampf(heat_gain_mult, 0.2, 2.0)

	var elem_label := ProceduralWeaponData.ELEMENT_NAMES[elem] if elem >= 0 and elem < ProceduralWeaponData.ELEMENT_NAMES.size() else "KINETIC"
	if elem == DamageTypes.Element.RADIATION:
		var core_id := str(active_mods.get("core", ""))
		if core_id == "core_plasma":
			elem_label = "PLASMA"

	return {
		"damage": eff_dmg,
		"fire_rate": maxf(weapon.base_fire_rate, 0.5),
		"magazine_size": eff_mag,
		"reload_time": eff_reload,
		"crit_chance": eff_crit,
		"effective_range": eff_range,
		"element": elem,
		"element_name": elem_label,
		"recoil_mult": eff_recoil,
		"spread_mult": eff_spread,
		"heat_gain_mult": eff_heat,
		"crit_damage_bonus": crit_damage_add,
		"crit_refund_chance": clampf(crit_refund_chance, 0.0, 1.0),
		"ads_speed_mult": maxf(ads_speed_mult, 0.5),
		"ads_zoom_bonus": ads_zoom_bonus,
		"threat_highlight": threat_highlight,
	}
