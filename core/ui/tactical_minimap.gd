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
const COLOR_HARVESTER := Color(1.0, 0.14, 0.20)
const COLOR_BIKE := Color(0.18, 0.95, 1.0)
const COLOR_LANDMARK := Color(1.0, 0.82, 0.20)
const COLOR_TERMINAL := Color(1.0, 0.62, 0.16)
const COLOR_CACHE := Color(0.24, 0.94, 0.48)
const COLOR_PINATA := Color(1.0, 0.86, 0.14)
const COLOR_SAFEHOUSE := Color(0.22, 1.0, 0.62)

var _blips: Array[Dictionary] = []
## Extra dim factor (1.0 = normal) applied to blip alpha; e.g. 0.35 during a Grid Surge blackout.
var blip_dim: float = 1.0
var _pulse_time: float = 0.0
var _scan_accum: float = _MINIMAP_INTERVAL


## Rate-limit for group scans + radar redraws (UI churn budget).
const _MINIMAP_INTERVAL := 1.0 / 18.0


## Classifies a world node into a radar blip category.
static func classify_node(node: Node) -> String:
	if node == null:
		return ""
	if node.is_in_group("safehouses"):
		return "safehouse"
	if node.is_in_group("pinata_trucks"):
		return "pinata"
	if node.is_in_group("evil_ai_harvesters"):
		return "harvester"
	if node.is_in_group("hover_bike"):
		return "bike"
	if node.is_in_group("hackable_terminals"):
		return "terminal"
	if node.is_in_group("supply_caches") or node.is_in_group("loot_crate"):
		return "cache"
	if node.is_in_group("governor_npc") or node.is_in_group("governors") or node.is_in_group("landmarks"):
		return "landmark"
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
		"harvester": return COLOR_HARVESTER
		"bike": return COLOR_BIKE
		"landmark": return COLOR_LANDMARK
		"terminal": return COLOR_TERMINAL
		"cache": return COLOR_CACHE
		"pinata": return COLOR_PINATA
		"safehouse": return COLOR_SAFEHOUSE
		"convoy": return COLOR_CONVOY
		"objective": return COLOR_OBJECTIVE
		_: return Color.WHITE


func _ready() -> void:
	custom_minimum_size = Vector2(148, 148)


func _process(delta: float) -> void:
	_pulse_time += delta
	_scan_accum += delta
	if _scan_accum < _MINIMAP_INTERVAL:
		return
	_scan_accum = 0.0
	_refresh_blips()
	queue_redraw()


func _get_mounted_vehicle() -> Node3D:
	if get_tree() == null:
		return null
	for node in get_tree().get_nodes_in_group("vehicles"):
		if not (node is Node3D) or not is_instance_valid(node) or not (node as Node3D).is_inside_tree():
			continue
		var rider: Variant = node.get("_rider")
		if rider != null and is_instance_valid(rider):
			return node as Node3D
	return null


func _refresh_blips() -> void:
	_blips.clear()
	if get_tree() == null:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	var origin := player.global_position
	var yaw := player.global_rotation.y
	var active_veh := _get_mounted_vehicle()
	if active_veh != null:
		origin = active_veh.global_position
		var fwd := -active_veh.global_transform.basis.z
		yaw = atan2(-fwd.x, -fwd.z)

	var seen: Dictionary = {}
	for grp in [
		"safehouses", "pinata_trucks", "evil_ai_harvesters", "enemies", "subverted_allies", "hover_bike",
		"hackable_terminals", "supply_caches", "loot_crate", "governor_npc",
		"governors", "landmarks", "convoy_haulers", "uplink_zones", "relay_towers", "objectives"
	]:
		for n in get_tree().get_nodes_in_group(grp):
			if not (n is Node3D) or not is_instance_valid(n) or not (n as Node3D).is_inside_tree():
				continue
			var nid := n.get_instance_id()
			if seen.has(nid):
				continue
			seen[nid] = true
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

	# Blips clamped to radar radius
	var pulse := 1.0 + sin(_pulse_time * 6.0) * 0.22
	for b in _blips:
		var off: Vector2 = b["offset"]
		if off.length() > 0.90:
			off = off.normalized() * 0.90
		var pos := center + off * r
		var cat := str(b["cat"])
		var col := get_blip_color(cat)
		if blip_dim < 1.0:
			col.a *= blip_dim
		match cat:
			"pinata":
				var pd := 6.5 * pulse
				var diamond_p := PackedVector2Array([
					pos + Vector2(0.0, -pd),
					pos + Vector2(pd, 0.0),
					pos + Vector2(0.0, pd),
					pos + Vector2(-pd, 0.0),
				])
				draw_colored_polygon(diamond_p, col)
				draw_arc(pos, 7.2 * pulse, 0.0, TAU, 10, Color(1.0, 0.28, 0.72, 0.9), 1.5)
			"harvester":
				var d := 6.2 * pulse
				var diamond := PackedVector2Array([
					pos + Vector2(0.0, -d),
					pos + Vector2(d, 0.0),
					pos + Vector2(0.0, d),
					pos + Vector2(-d, 0.0),
				])
				draw_colored_polygon(diamond, col)
			"bike":
				var chev := PackedVector2Array([
					pos + Vector2(0.0, -5.0),
					pos + Vector2(4.5, 4.0),
					pos + Vector2(0.0, 1.8),
					pos + Vector2(-4.5, 4.0),
				])
				draw_colored_polygon(chev, col)
			"terminal", "cache":
				draw_rect(Rect2(pos - Vector2(3.2, 3.2), Vector2(6.4, 6.4)), col)
			"safehouse":
				draw_rect(Rect2(pos - Vector2(4.2, 4.2), Vector2(8.4, 8.4)), col)
				draw_arc(pos, 6.4, 0.0, TAU, 12, Color(1.0, 0.86, 0.28, 0.9), 1.4)
			"landmark":
				draw_circle(pos, 4.4, col)
				draw_arc(pos, 5.6, 0.0, TAU, 12, Color(col.r, col.g, col.b, 0.55), 1.0)
			_:
				var rad := 5.0 if cat == "convoy" else 3.5
				draw_circle(pos, rad, col)

	# Player dot
	draw_circle(center, 4.0, Color.WHITE)
