class_name HoloStockBillboard
extends Node3D

## Holographic 10m x 6m crashing OMNI stock billboard visible from player spawn.
## Renders a glowing cyan grid, thick neon-red plunging line chart, and downward arrow.

const MegacorpMarketScript = preload("res://core/economy/megacorp_market.gd")

@export var billboard_size: Vector2 = Vector2(10.0, 6.0)
@export var ticker_symbol: String = "OMNI"
@export var stock_price: float = 94.20
@export var crash_alert_text: String = ""

var _viewport: SubViewport = null
var _canvas: Control = null
var _market: Node = null
var _cycle_index: int = 0
var _cycle_timer: float = 0.0
var _price_update_accum: float = 0.5
var _last_drawn_ticker: String = ""
var _last_drawn_price: float = -1.0
var _last_drawn_alert: String = ""
var _price_dirty: bool = false


func _ready() -> void:
	_build_billboard()


func _process(delta: float) -> void:
	if _price_dirty:
		_price_update_accum += delta
		if _price_update_accum >= 0.5:
			_price_update_accum = 0.0
			_price_dirty = false
			_request_redraw()
	else:
		_price_update_accum = minf(_price_update_accum + delta, 0.5)
	if _market == null:
		return
	_cycle_timer += delta
	if _cycle_timer >= 4.0:
		_cycle_timer = 0.0
		_cycle_index = (_cycle_index + 1) % MegacorpMarketScript.CORPS.size()
		var t: String = MegacorpMarketScript.CORPS[_cycle_index]
		update_from_market(_market, t)


func _request_redraw() -> void:
	if (
		ticker_symbol == _last_drawn_ticker
		and is_equal_approx(stock_price, _last_drawn_price)
		and crash_alert_text == _last_drawn_alert
	):
		return
	_last_drawn_ticker = ticker_symbol
	_last_drawn_price = stock_price
	_last_drawn_alert = crash_alert_text
	if _canvas != null:
		_canvas.queue_redraw()
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func bind_market(market: Node) -> void:
	_market = market
	if _market != null:
		if not _market.stock_updated.is_connected(_on_market_stock_updated):
			_market.stock_updated.connect(_on_market_stock_updated)
		if not _market.crash_alert.is_connected(_on_market_crash_alert):
			_market.crash_alert.connect(_on_market_crash_alert)
		update_from_market(_market, ticker_symbol)


func update_from_market(market: Node, ticker: String) -> void:
	ticker_symbol = ticker
	stock_price = float(market.call("get_price", ticker))
	var snap: Dictionary = market.call("get_ticker_snapshot", ticker)
	crash_alert_text = str(snap.get("alert", ""))
	_request_redraw()


func _on_market_stock_updated(ticker: String, price: float, _delta_pct: float) -> void:
	if ticker == ticker_symbol:
		update_price(price)


func _on_market_crash_alert(ticker: String, price: float, message: String) -> void:
	ticker_symbol = ticker
	stock_price = price
	crash_alert_text = message
	_request_redraw()


func update_price(price: float) -> void:
	if is_equal_approx(stock_price, price):
		return
	stock_price = price
	if _price_update_accum >= 0.5:
		_price_update_accum = 0.0
		_price_dirty = false
		_request_redraw()
	else:
		_price_dirty = true


func _build_billboard() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "HoloStockViewport"
	_viewport.size = Vector2i(512, 308)
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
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
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 1
	mat.albedo_color = Color(1.05, 1.12, 1.20, 0.94)
	mat.albedo_texture = _viewport.get_texture()
	quad.material = mat

	var mesh := MeshInstance3D.new()
	mesh.name = "OmniStockBillboard"
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)

	# Dark weathered steel structural frame & backplate so the billboard never looks like a floating white panel
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.11, 0.13, 0.16)
	steel_mat.metallic = 0.72
	steel_mat.roughness = 0.46

	var backplate := MeshInstance3D.new()
	backplate.name = "BillboardBackplate"
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(billboard_size.x + 0.4, billboard_size.y + 0.4, 0.24)
	bmesh.material = steel_mat
	backplate.mesh = bmesh
	backplate.position = Vector3(0.0, 0.0, -0.18)
	add_child(backplate)

	var frame_t := 0.34
	var bars := [
		{"pos": Vector3(0.0, billboard_size.y * 0.5 + frame_t * 0.5, -0.04), "sz": Vector3(billboard_size.x + frame_t * 2.0, frame_t, 0.42)},
		{"pos": Vector3(0.0, -billboard_size.y * 0.5 - frame_t * 0.5, -0.04), "sz": Vector3(billboard_size.x + frame_t * 2.0, frame_t, 0.42)},
		{"pos": Vector3(-billboard_size.x * 0.5 - frame_t * 0.5, 0.0, -0.04), "sz": Vector3(frame_t, billboard_size.y, 0.42)},
		{"pos": Vector3(billboard_size.x * 0.5 + frame_t * 0.5, 0.0, -0.04), "sz": Vector3(frame_t, billboard_size.y, 0.42)},
	]
	for b in bars:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b["sz"]
		bm.material = steel_mat
		bar.mesh = bm
		bar.position = b["pos"]
		add_child(bar)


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
		var alert := String(bb.crash_alert_text) if bb != null else ""
		var font := ThemeDB.fallback_font
		if font != null:
			draw_string(font, Vector2(28, 52), "%s  $%.2f  ▼" % [ticker, price], HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(1.0, 0.28, 0.28, 1.0))
			if not alert.is_empty():
				draw_string(font, Vector2(28, h - 24), alert, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.85, 0.25, 1.0))
