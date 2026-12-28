class_name WeaponData
extends Resource

enum WeaponType { PISTOL, SMG, SHOTGUN, ASSAULT_RIFLE }
enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }
enum Element { KINETIC, INCENDIARY, SHOCK, CORROSIVE, CRYO }

@export var display_name: String = "Rusty Sidearm"
@export var manufacturer: String = "Ironclad"
@export var weapon_type: WeaponType = WeaponType.PISTOL
@export var rarity: Rarity = Rarity.COMMON
@export var element: Element = Element.KINETIC
@export var level: int = 1

@export var damage: float = 18.0
@export var pellets: int = 1
@export var fire_rate: float = 4.0 # shots per second
@export var magazine_size: int = 12
@export var reload_time: float = 1.4
@export var spread_deg: float = 1.2
@export var recoil_kick: float = 0.04
@export var range_meters: float = 80.0
@export var crit_multiplier: float = 2.0


static func get_rarity_color(r: Rarity) -> Color:
	match r:
		Rarity.COMMON:
			return Color(0.88, 0.88, 0.88)
		Rarity.UNCOMMON:
			return Color(0.25, 0.90, 0.35)
		Rarity.RARE:
			return Color(0.25, 0.58, 1.0)
		Rarity.EPIC:
			return Color(0.75, 0.32, 0.98)
		Rarity.LEGENDARY:
			return Color(1.0, 0.58, 0.08)
	return Color.WHITE


static func get_rarity_name(r: Rarity) -> String:
	match r:
		Rarity.COMMON: return "Common"
		Rarity.UNCOMMON: return "Uncommon"
		Rarity.RARE: return "Rare"
		Rarity.EPIC: return "Epic"
		Rarity.LEGENDARY: return "Legendary"
	return "Common"


static func get_element_name(e: Element) -> String:
	match e:
		Element.KINETIC: return "Kinetic"
		Element.INCENDIARY: return "Incendiary"
		Element.SHOCK: return "Shock"
		Element.CORROSIVE: return "Corrosive"
		Element.CRYO: return "Cryo"
	return "Kinetic"


static func get_element_color(e: Element) -> Color:
	match e:
		Element.KINETIC: return Color(1.0, 1.0, 1.0)
		Element.INCENDIARY: return Color(1.0, 0.38, 0.15)
		Element.SHOCK: return Color(0.3, 0.82, 1.0)
		Element.CORROSIVE: return Color(0.55, 1.0, 0.2)
		Element.CRYO: return Color(0.72, 0.95, 1.0)
	return Color.WHITE


static func get_type_name(t: WeaponType) -> String:
	match t:
		WeaponType.PISTOL: return "Pistol"
		WeaponType.SMG: return "SMG"
		WeaponType.SHOTGUN: return "Shotgun"
		WeaponType.ASSAULT_RIFLE: return "Assault Rifle"
	return "Weapon"


func get_dps() -> float:
	return damage * float(pellets) * fire_rate
