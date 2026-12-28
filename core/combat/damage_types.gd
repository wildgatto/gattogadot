extends Node
class_name DamageTypes

enum Element {
	KINETIC,
	INCENDIARY,
	SHOCK,
	CORROSIVE,
	CRYO,
	RADIATION
}

## Returns the multiplier for a given element against a target type.
## target_type can be: "BIO", "SHIELD", "ARMOR"
static func get_multiplier(element: Element, target_type: String) -> float:
	match element:
		Element.INCENDIARY:
			if target_type == "BIO": return 1.5
		Element.SHOCK, Element.RADIATION:
			if target_type == "SHIELD": return 1.5
		Element.CORROSIVE, Element.CRYO:
			if target_type == "ARMOR": return 1.5
	return 1.0
