class_name HoloStockBillboard
extends Node3D

## Holographic 10m x 6m crashing OMNI stock billboard visible from player spawn.
## Renders a glowing cyan grid, thick neon-red plunging line chart, and downward arrow.

@export var billboard_size: Vector2 = Vector2(10.0, 6.0)
@export var ticker_symbol: String = "OMNI"
@export var stock_price: float = 94.20

var _viewport: SubViewport = null
var _canvas: Control = null


func _ready() -> void:
	_build_billboard()


func update_price(price: float) -> void:
	stock_price = price
	if _canvas != null:
		_canvas.queue_redraw()


func _build_billboard() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "HoloStockViewport"
	_viewport.size = Vector2i(512, 308)
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	_canvas = _HoloChartControl.new()
	_canvas.size = Vector2(512, 308)
	_canvas.set_meta("billboard", self)
	_viewport.add_child(_canvas)

	var quad := QuadMesh.new()
	quad.size = billboard_size

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 1
	mat.albedo_color = Color(1.6, 1.6, 1.6, 1.0)
	mat.albedo_texture = _viewport.get_texture()
	quad.material = mat

	var mesh := MeshInstance3D.new()
	mesh.name = "OmniStockBillboard"
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


class _HoloChartControl extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.09, 0.14, 0.65), true)
		var cyan := Color(0.18, 0.92, 1.0, 0.72)
		# Grid lines
		for i in range(1, 6):
			var y := h * (float(i) / 6.0)
			draw_line(Vector2(18, y), Vector2(w - 18, y), Color(cyan.r, cyan.g, cyan.b, 0.28), 2.0)
		for j in range(1, 8):
			var x := w * (float(j) / 8.0)
			draw_line(Vector2(x, 18), Vector2(x, h - 18), Color(cyan.r, cyan.g, cyan.b, 0.28), 2.0)
		draw_rect(Rect2(Vector2(10, 10), size - Vector2(20, 20)), cyan, false, 4.0)

		# Thick neon-red plunging line chart
		var pts := PackedVector2Array([
			Vector2(28, 72),
			Vector2(105, 88),
			Vector2(160, 62),
			Vector2(235, 138),
			Vector2(298, 122),
			Vector2(370, 210),
			Vector2(438, 256),
		])
		draw_polyline(pts, Color(1.0, 0.16, 0.2, 1.0), 10.0, true)
		draw_polyline(pts, Color(1.0, 0.6, 0.6, 0.9), 3.0, true)

		# Bold downward arrow at end of crash
		var tip := Vector2(458, 276)
		var tri := PackedVector2Array([tip, tip + Vector2(-36, -12), tip + Vector2(-10, -40)])
		draw_colored_polygon(tri, Color(1.0, 0.16, 0.2, 1.0))

		# Price label
		var bb = get_meta("billboard") if has_meta("billboard") else null
		var ticker := String(bb.ticker_symbol) if bb != null else "OMNI"
		var price := float(bb.stock_price) if bb != null else 94.20
		var font := ThemeDB.fallback_font
		if font != null:
			draw_string(font, Vector2(28, 52), "%s  $%.2f  ▼" % [ticker, price], HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(1.0, 0.28, 0.28, 1.0))
