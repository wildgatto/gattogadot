class_name WeaponGenerator
extends RefCounted

const MANUFACTURERS: Array[String] = ["Ironclad", "Voltix", "Krakatoa", "Vektor"]

const PREFIXES: Array[String] = [
	"Hyper", "Savage", "Tactical", "Volatile", "Precision",
	"Relentless", "Overclocked", "Wicked", "Blazing", "Brutal"
]

const TYPE_NOUNS: Dictionary = {
	WeaponData.WeaponType.PISTOL: ["Repeater", "Viper", "Revolver", "Sidearm"],
	WeaponData.WeaponType.SMG: ["Shredder", "Ripper", "Stinger", "Buzzsaw"],
	WeaponData.WeaponType.SHOTGUN: ["Ravager", "Flakker", "Breaker", "Boomstick"],
	WeaponData.WeaponType.ASSAULT_RIFLE: ["Carbine", "Enforcer", "Pulser", "Rifle"],
}


static func generate(level: int = 1, forced_rarity: int = -1) -> WeaponData:
	var w := WeaponData.new()
	w.level = max(1, level)
	w.weapon_type = randi_range(0, 3) as WeaponData.WeaponType
	w.manufacturer = MANUFACTURERS[randi() % MANUFACTURERS.size()]

	if forced_rarity >= 0 and forced_rarity <= 4:
		w.rarity = forced_rarity as WeaponData.Rarity
	else:
		w.rarity = _roll_rarity()

	w.element = _roll_element(w.rarity, w.manufacturer)

	var rarity_mult := 1.0 + float(w.rarity) * 0.28
	var level_mult := pow(1.12, float(w.level - 1))
	var scale := rarity_mult * level_mult

	match w.weapon_type:
		WeaponData.WeaponType.PISTOL:
			w.damage = 22.0 * scale
			w.pellets = 1
			w.fire_rate = 4.2
			w.magazine_size = 12
			w.reload_time = 1.2
			w.spread_deg = 1.2
			w.recoil_kick = 0.045
			w.range_meters = 70.0
		WeaponData.WeaponType.SMG:
			w.damage = 11.5 * scale
			w.pellets = 1
			w.fire_rate = 10.5
			w.magazine_size = 32
			w.reload_time = 1.6
			w.spread_deg = 2.8
			w.recoil_kick = 0.025
			w.range_meters = 55.0
		WeaponData.WeaponType.SHOTGUN:
			w.damage = 11.0 * scale
			w.pellets = 6
			w.fire_rate = 1.35
			w.magazine_size = 6
			w.reload_time = 2.0
			w.spread_deg = 5.5
			w.recoil_kick = 0.11
			w.range_meters = 32.0
		WeaponData.WeaponType.ASSAULT_RIFLE:
			w.damage = 18.0 * scale
			w.pellets = 1
			w.fire_rate = 6.5
			w.magazine_size = 24
			w.reload_time = 1.8
			w.spread_deg = 1.8
			w.recoil_kick = 0.035
			w.range_meters = 90.0

	# Manufacturer quirks
	match w.manufacturer:
		"Ironclad":
			w.damage *= 1.22
			w.fire_rate *= 0.88
			w.recoil_kick *= 1.2
		"Voltix":
			w.fire_rate *= 1.22
			w.magazine_size = int(round(w.magazine_size * 1.15))
		"Krakatoa":
			w.damage *= 1.1
			w.reload_time *= 0.9
		"Vektor":
			w.spread_deg *= 0.55
			w.crit_multiplier = 2.35

	w.damage = snapped(w.damage, 0.1)
	w.fire_rate = snapped(w.fire_rate, 0.05)

	var prefix: String = PREFIXES[randi() % PREFIXES.size()]
	var nouns: Array = TYPE_NOUNS[w.weapon_type]
	var noun: String = nouns[randi() % nouns.size()]
	var elem_tag := ""
	if w.element != WeaponData.Element.KINETIC:
		elem_tag = WeaponData.get_element_name(w.element) + " "
	w.display_name = "%s %s%s" % [prefix, elem_tag, noun]
	return w


static func _roll_rarity() -> WeaponData.Rarity:
	var roll := randf()
	if roll < 0.06:
		return WeaponData.Rarity.LEGENDARY
	if roll < 0.18:
		return WeaponData.Rarity.EPIC
	if roll < 0.40:
		return WeaponData.Rarity.RARE
	if roll < 0.70:
		return WeaponData.Rarity.UNCOMMON
	return WeaponData.Rarity.COMMON


static func _roll_element(rarity: WeaponData.Rarity, manufacturer: String) -> WeaponData.Element:
	var chance := 0.25 + float(rarity) * 0.14
	if manufacturer == "Krakatoa":
		chance += 0.35
	if manufacturer == "Voltix" and randf() < 0.55:
		return WeaponData.Element.SHOCK
	if randf() > chance:
		return WeaponData.Element.KINETIC
	return randi_range(1, 4) as WeaponData.Element
