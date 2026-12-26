class_name MarketTerminalUI
extends CanvasLayer

## Playable Megacorp Stock-Market Sabotage Terminal UI.
## Displays live share prices, 20-point sparkline graphs, retaliation bars,
## holdings, open short positions, and Buy/Sell/Short/Cover controls for
## OMNI, VKTR, NLFG, and SCRP.

signal closed()

const COL_BG := Color(0.032, 0.056, 0.10, 0.97)
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const COL_CARD := Color(0.055, 0.092, 0.155, 0.96)
const COL_BORDER := Color(0.18, 0.85, 1.0, 0.72)
const COL_GAIN := Color(0.24, 0.96, 0.56)
const COL_LOSS := Color(1.0, 0.30, 0.26)
const COL_GOLD := Color(1.0, 0.84, 0.28)
const COL_CYAN := Color(0.22, 0.92, 1.0)

var _market: MegacorpMarket = null
var _trade_qty: int = 5
var _summary_label: Label = null
var _status_label: Label = null
var _news_label: Label = null
var _cards_grid: GridContainer = null
var _qty_buttons: Dictionary = {}


func _ready() -> void:
	layer = 32
	visible = false
	_build_ui()


func bind_market(market_node: MegacorpMarket) -> void:
	if _market != null and is_instance_valid(_market):
		if _market.stock_updated.is_connected(_on_stock_updated):
			_market.stock_updated.disconnect(_on_stock_updated)
		if _market.market_news.is_connected(_on_market_news):
			_market.market_news.disconnect(_on_market_news)
	_market = market_node
	if _market != null:
		if not _market.stock_updated.is_connected(_on_stock_updated):
			_market.stock_updated.connect(_on_stock_updated)
		if not _market.market_news.is_connected(_on_market_news):
			_market.market_news.connect(_on_market_news)
	refresh()


func open_terminal() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()
	GamepadInputManagerScript.focus_first_visible_control(self)


func close_terminal() -> void:
	if not visible:
		return
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_terminal()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func _on_stock_updated(_ticker: String, _price: float, _delta_pct: float) -> void:
	if visible:
		refresh()


func _on_market_news(_headline: String, _ticker: String) -> void:
	if visible:
		refresh()


func _make_style(bg: Color, border: Color, border_w: int = 1, pad: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(pad)
	return sb


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.02, 0.04, 0.84)
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 30)
	add_child(margin)

	var shell := PanelContainer.new()
	shell.add_theme_stylebox_override("panel", _make_style(COL_BG, COL_BORDER, 2, 16))
	margin.add_child(shell)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	shell.add_child(root)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	root.add_child(hdr)

	var title := Label.new()
	title.text = "MEGACORP EXCHANGE // SABOTAGE TERMINAL"
	title.add_theme_font_size_override("font_size", 20)
	title.modulate = COL_CYAN
	hdr.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(spacer)

	var qty_lbl := Label.new()
	qty_lbl.text = "ORDER SIZE:"
	qty_lbl.add_theme_font_size_override("font_size", 12)
	qty_lbl.modulate = Color(0.75, 0.86, 0.96)
	hdr.add_child(qty_lbl)

	for q in [1, 5, 10, 25]:
		var qb := Button.new()
		qb.text = "x%d" % q
		qb.custom_minimum_size = Vector2(46, 28)
		var q_copy: int = int(q)
		qb.pressed.connect(func() -> void:
			_trade_qty = q_copy
			_update_qty_buttons()
		)
		hdr.add_child(qb)
		_qty_buttons[q] = qb
	_update_qty_buttons()

	var close_btn := Button.new()
	close_btn.text = "Close [ESC]"
	close_btn.custom_minimum_size = Vector2(110, 30)
	close_btn.pressed.connect(close_terminal)
	hdr.add_child(close_btn)

	# Summary bar
	var sum_panel := PanelContainer.new()
	sum_panel.add_theme_stylebox_override("panel", _make_style(Color(0.05, 0.085, 0.145, 0.94), Color(0.20, 0.56, 0.78, 0.65), 1, 8))
	root.add_child(sum_panel)

	_summary_label = Label.new()
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_label.add_theme_font_size_override("font_size", 14)
	_summary_label.modulate = Color(0.92, 0.97, 1.0)
	sum_panel.add_child(_summary_label)

	# Tip banner
	var tip := Label.new()
	tip.text = "TIP: Short-sell a Megacorp before destroying their supply convoys, completing a vault heist, or liberating their states to profit from the crash."
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 12)
	tip.modulate = COL_GOLD
	root.add_child(tip)

	# 2x2 Ticker Cards Grid
	_cards_grid = GridContainer.new()
	_cards_grid.columns = 2
	_cards_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cards_grid.add_theme_constant_override("h_separation", 14)
	_cards_grid.add_theme_constant_override("v_separation", 12)
	root.add_child(_cards_grid)

	# Status + News Ticker
	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.modulate = COL_CYAN
	_status_label.text = "Select Buy, Sell, Short, or Cover Short on any ticker."
	root.add_child(_status_label)

	var news_panel := PanelContainer.new()
	news_panel.add_theme_stylebox_override("panel", _make_style(Color(0.04, 0.065, 0.11, 0.95), Color(1.0, 0.56, 0.16, 0.60), 1, 7))
	root.add_child(news_panel)

	_news_label = Label.new()
	_news_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_news_label.add_theme_font_size_override("font_size", 12)
	_news_label.modulate = Color(1.0, 0.84, 0.42)
	news_panel.add_child(_news_label)


func _update_qty_buttons() -> void:
	for q in _qty_buttons.keys():
		var btn := _qty_buttons[q] as Button
		if btn != null:
			btn.modulate = COL_GOLD if int(q) == _trade_qty else Color(0.82, 0.88, 0.96)


func refresh() -> void:
	if _cards_grid == null:
		return
	for ch in _cards_grid.get_children():
		_cards_grid.remove_child(ch)
		ch.queue_free()

	if _market == null:
		return

	var sm := get_node_or_null("/root/SaveManager")
	var credits := int(sm.get("mission_credits")) if sm != null else 0
	if _summary_label != null:
		_summary_label.text = "CREDITS: %d CR   |   PORTFOLIO: %d CR   |   SHORT EQUITY: %d CR   |   MAX WORKBENCH DISCOUNT: %.0f%%" % [
			credits,
			_market.get_portfolio_value(),
			_market.get_total_short_exposure(),
			_market.get_best_workbench_discount() * 100.0,
		]

	for snap in _market.get_all_snapshots():
		_cards_grid.add_child(_build_ticker_card(snap, sm))

	if _news_label != null:
		if _market.news_feed.is_empty():
			_news_label.text = "NEWS FEED: Quiet session."
		else:
			_news_label.text = "NEWS: " + str(_market.news_feed[0])


func _build_ticker_card(snap: Dictionary, sm: Node) -> PanelContainer:
	var ticker := str(snap.get("ticker", "OMNI"))
	var corp_name := str(snap.get("name", ticker))
	var price := float(snap.get("price", 100.0))
	var base := float(snap.get("base_price", 100.0))
	var delta_pct := float(snap.get("delta_pct", 0.0))
	var retal := float(snap.get("retaliation", 0.0))
	var owned := int(snap.get("owned_shares", 0))
	var avg_price := float(snap.get("avg_price", price))
	var short_shares := int(snap.get("short_shares", 0))
	var short_profit := int(snap.get("short_profit", 0))
	var discount := float(snap.get("discount", 0.0))
	var history: Array = snap.get("history", []) as Array

	var trend_col := COL_GAIN if delta_pct >= 0.0 else COL_LOSS
	var border_col := Color(0.24, 0.94, 0.62, 0.78) if ticker == "SCRP" else (COL_LOSS if delta_pct <= -4.0 else COL_BORDER)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_style(COL_CARD, border_col, 1, 12))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	# Title row
	var top := HBoxContainer.new()
	vb.add_child(top)
	var t_lbl := Label.new()
	t_lbl.text = "%s  —  %s" % [ticker, corp_name]
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 15)
	t_lbl.modulate = Color.WHITE
	top.add_child(t_lbl)

	var p_lbl := Label.new()
	var sign := "+" if delta_pct >= 0.0 else ""
	p_lbl.text = "$%.2f (%s%.1f%%)" % [price, sign, delta_pct]
	p_lbl.add_theme_font_size_override("font_size", 15)
	p_lbl.modulate = trend_col
	top.add_child(p_lbl)

	# Sparkline graph
	var spark := _SparklineControl.new()
	spark.custom_minimum_size = Vector2(0, 74)
	spark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spark.setup(history, base, trend_col)
	vb.add_child(spark)

	# Holdings / Short stats
	var info := Label.new()
	var hold_pl := int(round((price - avg_price) * float(owned))) if owned > 0 else 0
	var short_str := ("SHORT: %d sh (P/L %+d CR)" % [short_shares, short_profit]) if short_shares > 0 else "SHORT: 0 sh"
	info.text = "OWNED: %d sh (Avg $%.2f | P/L %+d CR)   •   %s" % [owned, avg_price, hold_pl, short_str]
	info.add_theme_font_size_override("font_size", 11)
	info.modulate = Color(0.84, 0.92, 0.98)
	vb.add_child(info)

	# Retaliation meter & discount (for Megacorps)
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 8)
	vb.add_child(meta_row)
	if ticker != "SCRP":
		var rl := Label.new()
		rl.text = "RETAL %.0f%%" % retal
		rl.add_theme_font_size_override("font_size", 11)
		rl.modulate = Color(1.0, 0.54, 0.20)
		meta_row.add_child(rl)

		var rbar := ProgressBar.new()
		rbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rbar.custom_minimum_size = Vector2(0, 8)
		rbar.max_value = 100.0
		rbar.value = retal
		rbar.show_percentage = false
		meta_row.add_child(rbar)

		var dl := Label.new()
		dl.text = "DISC -%.0f%%" % (discount * 100.0)
		dl.add_theme_font_size_override("font_size", 11)
		dl.modulate = COL_GOLD
		meta_row.add_child(dl)
	else:
		var sl := Label.new()
		sl.text = "REBEL INDEX — RISES WHEN MEGACORPS CRASH"
		sl.add_theme_font_size_override("font_size", 11)
		sl.modulate = COL_GAIN
		meta_row.add_child(sl)

	# Trade buttons
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 6)
	vb.add_child(btns)

	var buy_btn := Button.new()
	buy_btn.text = "Buy x%d" % _trade_qty
	buy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_btn.pressed.connect(func() -> void:
		if _market.buy_shares(ticker, _trade_qty, sm):
			_set_status("Bought %d %s @ $%.2f" % [_trade_qty, ticker, _market.get_price(ticker)], COL_GAIN)
		else:
			_set_status("Insufficient credits to buy %d %s." % [_trade_qty, ticker], COL_LOSS)
		refresh()
	)
	btns.add_child(buy_btn)

	var sell_btn := Button.new()
	sell_btn.text = "Sell x%d" % _trade_qty
	sell_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sell_btn.disabled = owned <= 0
	sell_btn.pressed.connect(func() -> void:
		var res: Dictionary = _market.sell_shares(ticker, _trade_qty, sm)
		if int(res.get("shares", 0)) > 0:
			_set_status("Sold %d %s for %d CR (P/L %+d CR)" % [int(res["shares"]), ticker, int(res["payout"]), int(res["profit"])], COL_CYAN)
		refresh()
	)
	btns.add_child(sell_btn)

	var short_btn := Button.new()
	short_btn.text = "Short x%d" % _trade_qty
	short_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	short_btn.pressed.connect(func() -> void:
		if _market.open_short(ticker, _trade_qty, sm):
			_set_status("Shorted %d %s @ $%.2f (25%% collateral)" % [_trade_qty, ticker, _market.get_price(ticker)], COL_GOLD)
		else:
			_set_status("Insufficient credits for short collateral on %s." % ticker, COL_LOSS)
		refresh()
	)
	btns.add_child(short_btn)

	var cover_btn := Button.new()
	cover_btn.text = "Cover Short"
	cover_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cover_btn.disabled = short_shares <= 0
	cover_btn.pressed.connect(func() -> void:
		var res: Dictionary = _market.close_short(ticker, sm)
		if int(res.get("shares", 0)) > 0:
			var prof := int(res.get("profit", 0))
			_set_status("Covered %d %s short: %d CR payout (P/L %+d CR)" % [int(res["shares"]), ticker, int(res["payout"]), prof], COL_GAIN if prof >= 0 else COL_LOSS)
		refresh()
	)
	btns.add_child(cover_btn)

	return card


func _set_status(msg: String, col: Color) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.modulate = col


class _SparklineControl extends Control:
	var _points: Array = []
	var _base_price: float = 100.0
	var _line_color: Color = Color(0.24, 0.96, 0.56)

	func setup(points: Array, base_price: float, line_color: Color) -> void:
		_points = points.duplicate()
		_base_price = base_price
		_line_color = line_color
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.025, 0.042, 0.075, 0.95), true)
		draw_rect(r, Color(0.16, 0.36, 0.54, 0.65), false, 1.0)
		if _points.size() < 2 or size.x < 8.0 or size.y < 8.0:
			return

		var min_v := _base_price * 0.92
		var max_v := _base_price * 1.08
		for pv in _points:
			var v := float(pv)
			min_v = minf(min_v, v)
			max_v = maxf(max_v, v)
		var span := maxf(max_v - min_v, 1.0)
		var pad_x := 8.0
		var pad_y := 8.0
		var usable_w := maxf(size.x - pad_x * 2.0, 1.0)
		var usable_h := maxf(size.y - pad_y * 2.0, 1.0)

		# Baseline reference line
		var base_t := clampf((_base_price - min_v) / span, 0.0, 1.0)
		var base_y := pad_y + (1.0 - base_t) * usable_h
		draw_line(Vector2(pad_x, base_y), Vector2(size.x - pad_x, base_y), Color(1.0, 1.0, 1.0, 0.22), 1.0)

		var poly := PackedVector2Array()
		for i in range(_points.size()):
			var x := pad_x + (float(i) / float(_points.size() - 1)) * usable_w
			var t := clampf((float(_points[i]) - min_v) / span, 0.0, 1.0)
			var y := pad_y + (1.0 - t) * usable_h
			poly.append(Vector2(x, y))

		# Subtle area fill
		var fill_poly := poly.duplicate()
		fill_poly.append(Vector2(poly[poly.size() - 1].x, size.y - pad_y))
		fill_poly.append(Vector2(poly[0].x, size.y - pad_y))
		draw_colored_polygon(fill_poly, Color(_line_color.r, _line_color.g, _line_color.b, 0.14))

		draw_polyline(poly, _line_color, 2.2, true)
		var last := poly[poly.size() - 1]
		draw_circle(last, 3.6, _line_color)
