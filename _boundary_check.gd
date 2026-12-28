extends SceneTree

func _init() -> void:
	var paths := [
		"res://scripts/player.gd",
		"res://core/vehicles/hover_bike.gd",
		"res://core/vehicles/frontier_rover.gd",
		"res://core/vehicles/vtol_skimmer.gd",
		"res://core/vehicles/traffic_vehicle.gd",
		"res://core/world/us_world_map.gd",
	]
	var failed := false
	for p in paths:
		var s: Variant = load(p)
		if s == null:
			failed = true
			print("LOAD FAILED: ", p)
		else:
			print("LOADED OK: ", p)
	if not failed:
		# Functional smoke test of the boundary math.
		var USW := load("res://core/world/us_world_map.gd")
		print("state_has_footprint('birmingham_iron_foundry') = ", USW.state_has_footprint("birmingham_iron_foundry"))
		print("get_state_code('birmingham_iron_foundry') = '", USW.get_state_code("birmingham_iron_foundry"), "'")
		var poly: PackedVector2Array = USW.get_state_outline_poly("birmingham_iron_foundry")
		print("outline points = ", poly.size())
		var center := Vector2.ZERO
		for pt in poly:
			center += pt
		center /= poly.size()
		print("point_in_state_outline(center) = ", USW.point_in_state_outline("birmingham_iron_foundry", center))
		var outside := center + Vector2(5000.0, 5000.0)
		var r: Dictionary = USW.evaluate_state_boundary("birmingham_iron_foundry", outside, 0.1)
		print("evaluate(outside) active=", r.get("active"), " dist=", r.get("outside_dist"), " hard=", r.get("hard"), " correction_len=", Vector2(r.get("correction_xz", Vector2.ZERO)).length())
		var r_in: Dictionary = USW.evaluate_state_boundary("birmingham_iron_foundry", center, 0.1)
		print("evaluate(inside) inside=", r_in.get("inside"), " correction_zero=", Vector2(r_in.get("correction_xz", Vector2.ZERO)).length() == 0.0)
		print("resolve_active_hub_id() = '", USW.resolve_active_hub_id(), "'")
	quit(1 if failed else 0)