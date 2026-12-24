class_name TacticalMinimap
extends Control

## M5 Phase 5B: Top-left tactical radar showing player facing cone,
## cyan subverted ally drones, red hostile enemies, amber ConvoyHauler,
## and objective markers for UplinkZone / relay towers.

@export var radar_range: float = 55.0

const COLOR_BG := Color(0.05, 0.07, 0.11, 0.82)
const COLOR_BORDER := Color(0.2, 0.82, 0.95, 0.65)
const COLOR_CONE := Color(0.2, 0.9, 1.0, 0.22)
const COLOR_ALLY := Color(0.15, 0.95, 1.0)
const COLOR_HOSTILE := Color(1.0, 0.22, 0.25)
const COLOR_CONVOY := Color(1.0, 0.72, 0.12)
const COLOR_OBJECTIVE := Color(0.95, 0.95, 0.25)

var _blips: Array[Dictionary] = []


## Classifies a world node into a radar blip category.
## Returns: "ally", "hostile", "convoy", "objective", or "".
static func classify_node(node: Node) -> String:
	if node == null:
		return ""
	if node.is_in_group("convoy_haulers") or node.get("is_convoy_hauler") == true:
		return "convoy"
	if node.is_in_group("uplink_zones") or node.is_in_group("relay_towers") or node.is_in_group("objectives"):
		return "objective"
	if node.is_in_group("subverted_allies") or node.get("is_subverted") == true:
		return "ally"
	if node.is_in_group("enemies"):
		return "hostile"
	return ""


static func get_blip_color(category: String) -> Color:
	match category:
		"ally": return COLOR_ALLY
		"hostile": return COLOR_HOSTILE
		"convoy": return COLOR_CONVOY
		"objective": return COLOR_OBJECTIVE
		_: return Color.WHITE


func _ready() -> void:
	custom_minimum_size = Vector2(148, 148)


func _process(_delta: float) -> void:
	_refresh_blips()
	queue_redraw()


func _refresh_blips() -> void:
	_blips.clear()
	if get_tree() == null:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var origin := player.global_position
	var yaw := player.global_rotation.y

	for grp in ["enemies", "subverted_allies", "convoy_haulers", "uplink_zones", "relay_towers", "objectives"]:
		for n in get_tree().get_nodes_in_group(grp):
			if not (n is Node3D):
				continue
			var cat := classify_node(n)
			if cat.is_empty():
				continue
			var rel := (n as Node3D).global_position - origin
			var rotated := Vector2(rel.x, rel.z).rotated(yaw)
			_blips.append({
				"cat": cat,
				"offset": rotated / maxf(radar_range, 1.0),
			})


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	var center := size * 0.5
	draw_circle(center, r, COLOR_BG)
	draw_arc(center, r, 0.0, TAU, 36, COLOR_BORDER, 2.0)
	draw_arc(center, r * 0.5, 0.0, TAU, 24, Color(COLOR_BORDER.r, COLOR_BORDER.g, COLOR_BORDER.b, 0.25), 1.0)

	# Forward facing cone
	var cone_pts := PackedVector2Array([
		center,
		center + Vector2(-r * 0.42, -r * 0.85),
		center + Vector2(r * 0.42, -r * 0.85),
	])
	draw_colored_polygon(cone_pts, COLOR_CONE)

	# Blips
	for b in _blips:
		var off: Vector2 = b["offset"]
		if off.length() > 0.92:
			off = off.normalized() * 0.92
		var pos := center + off * r
		var col := get_blip_color(str(b["cat"]))
		var rad := 5.0 if str(b["cat"]) == "convoy" else 3.5
		draw_circle(pos, rad, col)

	# Player dot
	draw_circle(center, 4.0, Color.WHITE)
