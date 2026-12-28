class_name MegacorpMarket
extends Node

## Live Megacorp Stock Market, Sabotage & Retaliation System (Phase 3).
## Tracks live share prices + 20-point history for:
##   - OMNI (OmniSynergy Dynamics)
##   - VKTR (VektorCore)
##   - NLFG (NullForge)  [legacy alias "NULL" accepted]
##   - SCRP (Rebel Scrap Index)
## Supports Buy Shares, Sell Shares, and Short-Sell / Cover Short.
## Gameplay sabotage (convoy destruction, heists, state liberations) crashes
## the target megacorp (-12% to -30%) and boosts rivals + SCRP.

signal stock_updated(ticker: String, price: float, delta_pct: float)
signal crash_alert(ticker: String, price: float, message: String)
signal short_position_opened(ticker: String, shares: int, entry_price: float)
signal short_position_closed(ticker: String, shares: int, payout: int, profit: int)
signal shares_bought(ticker: String, shares: int, price: float)
signal shares_sold(ticker: String, shares: int, payout: int, profit: int)
signal retaliation_changed(ticker: String, meter: float)
signal retaliation_triggered(ticker: String)
signal market_news(headline: String, ticker: String)

const CORPS: Array[String] = ["OMNI", "VKTR", "NLFG", "SCRP"]
const MEGACORPS_ONLY: Array[String] = ["OMNI", "VKTR", "NLFG"]

const CORP_NAMES: Dictionary = {
	"OMNI": "OmniSynergy Dynamics",
	"VKTR": "VektorCore",
	"NLFG": "NullForge",
	"SCRP": "Rebel Scrap Index",
}

const BASE_PRICES: Dictionary = {
	"OMNI": 120.0,
	"VKTR": 100.0,
	"NLFG": 85.0,
	"SCRP": 65.0,
}

const HISTORY_LENGTH: int = 20
const MIN_PRICE: float = 5.0
const MAX_STATES_PER_CORP: Dictionary = {
	"OMNI": 18,
	"VKTR": 16,
	"NLFG": 16,
	"SCRP": 50,
}

const MAX_DISCOUNT: float = 0.30
const RETALIATION_THRESHOLD: float = 100.0
const RETALIATION_PER_DROP_PCT: float = 2.8
const LIVE_TICK_INTERVAL: float = 3.5

var prices: Dictionary = {}
var price_history: Dictionary = {} # ticker -> Array[float] (up to 20 points)
var states_controlled: Dictionary = {}
var retaliation_meters: Dictionary = {}
var holdings: Dictionary = {} # ticker -> {shares: int, avg_price: float}
var short_positions: Dictionary = {} # ticker -> Array[{shares: int, entry_price: float, collateral: int}]
var active_crash_alerts: Dictionary = {} # ticker -> String
var news_feed: Array[String] = []

var _tick_timer: float = LIVE_TICK_INTERVAL


func _init() -> void:
	reset_market()


func _ready() -> void:
	add_to_group("megacorp_market")
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event") and not sb.objective_event.is_connected(_on_objective_event):
		sb.objective_event.connect(_on_objective_event)


func _exit_tree() -> void:
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event") and sb.objective_event.is_connected(_on_objective_event):
		sb.objective_event.disconnect(_on_objective_event)


static func normalize_ticker(raw: String) -> String:
	var t := raw.to_upper().strip_edges()
	if t == "NULL" or t == "NULLFORGE":
		return "NLFG"
	if t == "OMNISYNERGY":
		return "OMNI"
	if t == "VEKTORCORE" or t == "VEKTOR":
		return "VKTR"
	if t == "REBEL" or t == "SCRAP":
		return "SCRP"
	return t


func reset_market() -> void:
	prices.clear()
	price_history.clear()
	states_controlled.clear()
	retaliation_meters.clear()
	holdings.clear()
	short_positions.clear()
	active_crash_alerts.clear()
	news_feed.clear()

	for ticker in CORPS:
		var base := float(BASE_PRICES.get(ticker, 100.0))
		prices[ticker] = base
		price_history[ticker] = _seed_history(base, ticker.hash())
		states_controlled[ticker] = int(MAX_STATES_PER_CORP.get(ticker, 16))
		retaliation_meters[ticker] = 0.0
		holdings[ticker] = {"shares": 0, "avg_price": base}
		short_positions[ticker] = []
		active_crash_alerts[ticker] = ""
	news_feed.append("MARKET OPEN — OMNI, VKTR, NLFG & SCRP live feeds synchronized.")


func _seed_history(base: float, seed_val: int) -> Array[float]:
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(seed_val) + 1337
	var arr: Array[float] = []
	var cur := base * rng.randf_range(0.95, 1.05)
	for i in range(HISTORY_LENGTH - 1):
		var drift := (base - cur) * 0.16 + rng.randf_range(-base * 0.022, base * 0.022)
		cur = clampf(cur + drift, MIN_PRICE, base * 1.45)
		arr.append(snappedf(cur, 0.01))
	arr.append(snappedf(base, 0.01))
	return arr


func _process(delta: float) -> void:
	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer = LIVE_TICK_INTERVAL
		step_live_prices()


func step_live_prices() -> void:
	for ticker in CORPS:
		var base := get_base_price(ticker)
		var prev := get_price(ticker)
		var target := base
		if ticker != "SCRP":
			var max_st := maxf(1.0, float(MAX_STATES_PER_CORP.get(ticker, 16)))
			var ratio := float(get_controlled_states(ticker)) / max_st
			target = maxf(MIN_PRICE, base * (0.12 + 0.88 * ratio))
		var mean_pull := (target - prev) * 0.03
		var jitter := prev * randf_range(-0.016, 0.016)
		var next := maxf(MIN_PRICE, snappedf(prev + mean_pull + jitter, 0.01))
		_set_price_and_push_history(ticker, next)
		var delta_pct := ((next - prev) / maxf(prev, 0.01)) * 100.0
		stock_updated.emit(ticker, next, delta_pct)


func _set_price_and_push_history(ticker: String, new_price: float) -> void:
	var clean := maxf(MIN_PRICE, snappedf(new_price, 0.01))
	prices[ticker] = clean
	var hist_v: Variant = price_history.get(ticker, [])
	var hist: Array = (hist_v as Array).duplicate() if hist_v is Array else []
	hist.append(clean)
	while hist.size() > HISTORY_LENGTH:
		hist.pop_front()
	price_history[ticker] = hist


func get_corp_name(ticker: String) -> String:
	var t := normalize_ticker(ticker)
	return str(CORP_NAMES.get(t, t))


func get_price(ticker: String) -> float:
	var t := normalize_ticker(ticker)
	return float(prices.get(t, 100.0))


func get_base_price(ticker: String) -> float:
	var t := normalize_ticker(ticker)
	return float(BASE_PRICES.get(t, 100.0))


func get_last_delta_pct(ticker: String) -> float:
	var t := normalize_ticker(ticker)
	var hist_v: Variant = price_history.get(t, [])
	if not (hist_v is Array) or (hist_v as Array).size() < 2:
		return 0.0
	var hist := hist_v as Array
	var prev := float(hist[hist.size() - 2])
	var cur := float(hist[hist.size() - 1])
	if prev <= 0.0:
		return 0.0
	return ((cur - prev) / prev) * 100.0


func get_retaliation(ticker: String) -> float:
	var t := normalize_ticker(ticker)
	return float(retaliation_meters.get(t, 0.0))


func get_controlled_states(ticker: String) -> int:
	var t := normalize_ticker(ticker)
	return int(states_controlled.get(t, 0))


func get_shares_owned(ticker: String) -> int:
	var t := normalize_ticker(ticker)
	var h: Dictionary = holdings.get(t, {})
	return maxi(0, int(h.get("shares", 0)))


func get_avg_buy_price(ticker: String) -> float:
	var t := normalize_ticker(ticker)
	var h: Dictionary = holdings.get(t, {})
	return float(h.get("avg_price", get_price(t)))


func get_short_shares(ticker: String) -> int:
	var t := normalize_ticker(ticker)
	var list: Array = short_positions.get(t, [])
	var total := 0
	for pos in list:
		if pos is Dictionary:
			total += maxi(0, int((pos as Dictionary).get("shares", 0)))
	return total


func get_short_profit_estimate(ticker: String) -> int:
	var t := normalize_ticker(ticker)
	var current_price := get_price(t)
	var list: Array = short_positions.get(t, [])
	var total_profit := 0
	for pos in list:
		if pos is Dictionary:
			var shares := int((pos as Dictionary).get("shares", 0))
			var entry := float((pos as Dictionary).get("entry_price", current_price))
			total_profit += int(round((entry - current_price) * float(shares)))
	return total_profit


func get_portfolio_value() -> int:
	var total := 0.0
	for t in CORPS:
		total += float(get_shares_owned(t)) * get_price(t)
	return int(round(total))


func get_total_short_exposure() -> int:
	var total := 0
	for t in CORPS:
		total += calculate_short_payout(t)
	return total


func get_valuation_ratio(ticker: String) -> float:
	var base := get_base_price(ticker)
	if base <= 0.0:
		return 1.0
	return clampf(get_price(ticker) / base, 0.0, 2.0)


func get_workbench_discount(ticker: String) -> float:
	var t := normalize_ticker(ticker)
	if t == "SCRP":
		return 0.0
	var ratio := get_valuation_ratio(t)
	if ratio >= 1.0:
		return 0.0
	var collapse := clampf((1.0 - ratio) / 0.8, 0.0, 1.0)
	return snappedf(collapse * MAX_DISCOUNT, 0.001)


func get_best_workbench_discount() -> float:
	var best := 0.0
	for ticker in MEGACORPS_ONLY:
		best = maxf(best, get_workbench_discount(ticker))
	return best


func get_corp_for_hub(hub_id: String) -> String:
	var h := absi(hub_id.hash())
	return MEGACORPS_ONLY[h % MEGACORPS_ONLY.size()]


func _push_news(headline: String, ticker: String) -> void:
	news_feed.push_front(headline)
	if news_feed.size() > 8:
		news_feed.pop_back()
	market_news.emit(headline, ticker)


func _on_objective_event(event_type: String, object_id: String, tags: PackedStringArray, _actor: Node) -> void:
	var sm := get_node_or_null("/root/SaveManager")
	var ticker := "OMNI"
	for tag in tags:
		var nt := normalize_ticker(str(tag))
		if nt in MEGACORPS_ONLY:
			ticker = nt
			break
	if ticker == "OMNI" and not object_id.is_empty():
		var ol := object_id.to_lower()
		if "vktr" in ol or "vektor" in ol:
			ticker = "VKTR"
		elif "nlfg" in ol or "null" in ol:
			ticker = "NLFG"

	match event_type:
		"convoy_intercepted", "convoy_destroyed":
			crash_corp(ticker, 14.0, "SUPPLY CONVOY DESTROYED", sm)
		"heist_completed":
			crash_corp(ticker, 26.0, "VAULT HEIST BREACH", sm)
		"state_liberated":
			record_state_liberation(ticker, 1, sm)


func crash_corp(ticker: String, pct_drop: float = 18.0, reason: String = "SABOTAGE", save_mgr: Node = null) -> float:
	var t := normalize_ticker(ticker)
	if not prices.has(t):
		return 0.0
	var clamped_drop := clampf(pct_drop, 12.0, 30.0)
	var prev_price := get_price(t)
	var next_price := maxf(MIN_PRICE, prev_price * (1.0 - clamped_drop / 100.0))
	_set_price_and_push_history(t, next_price)

	var actual_drop := ((next_price - prev_price) / maxf(prev_price, 0.01)) * 100.0
	stock_updated.emit(t, prices[t], actual_drop)

	var msg := "CRASH: %s -%.1f%% ($%.2f) — %s" % [t, absf(actual_drop), prices[t], reason]
	active_crash_alerts[t] = msg
	crash_alert.emit(t, prices[t], msg)
	_push_news(msg, t)

	if t in MEGACORPS_ONLY:
		add_retaliation(t, absf(actual_drop) * RETALIATION_PER_DROP_PCT)
		if absf(actual_drop) >= 4.0 and is_inside_tree():
			var fac_script := load("res://core/rpg/faction_reputation.gd") as Script
			if fac_script != null and fac_script.has_method("grant"):
				fac_script.call("grant", get_tree(), "syndicate", 6, "Stock Sabotage")
		# Boost competing megacorps and the Rebel Scrap Index
		for rival in CORPS:
			if rival == t:
				continue
			var r_prev := get_price(rival)
			var boost_pct := randf_range(0.035, 0.075) if rival == "SCRP" else randf_range(0.02, 0.05)
			var r_next := snappedf(r_prev * (1.0 + boost_pct), 0.01)
			_set_price_and_push_history(rival, r_next)
			stock_updated.emit(rival, r_next, boost_pct * 100.0)

	if save_mgr != null and save_mgr.has_method("set_market_state"):
		save_mgr.call("set_market_state", to_save_dict())
	return prices[t]


func record_state_liberation(ticker: String, states_lost: int = 1, save_mgr: Node = null) -> float:
	var t := normalize_ticker(ticker)
	if not prices.has(t):
		return 0.0
	var prev_price := get_price(t)
	var prev_states := get_controlled_states(t)
	var max_states := maxi(1, int(MAX_STATES_PER_CORP.get(t, 16)))
	var new_states := maxi(0, prev_states - maxi(1, states_lost))
	states_controlled[t] = new_states

	var base := get_base_price(t)
	var control_ratio := float(new_states) / float(max_states)
	var target_price := maxf(MIN_PRICE, base * (0.12 + 0.88 * control_ratio))
	# Ensure noticeable sabotage drop (-12% minimum when states are lost)
	var capped_drop_price := maxf(MIN_PRICE, prev_price * 0.88)
	var final_price := minf(target_price, capped_drop_price) if prev_states > new_states else target_price
	_set_price_and_push_history(t, final_price)

	var drop_pct := 0.0
	if prev_price > 0.0:
		drop_pct = ((prices[t] - prev_price) / prev_price) * 100.0
	stock_updated.emit(t, prices[t], drop_pct)

	if drop_pct <= -4.0:
		var msg := "CRASH ALERT: %s down %.1f%% ($%.2f)" % [t, absf(drop_pct), prices[t]]
		active_crash_alerts[t] = msg
		crash_alert.emit(t, prices[t], msg)
		_push_news(msg, t)

	if drop_pct < 0.0:
		add_retaliation(t, absf(drop_pct) * RETALIATION_PER_DROP_PCT)
		if absf(drop_pct) >= 4.0 and is_inside_tree():
			var fac_script := load("res://core/rpg/faction_reputation.gd") as Script
			if fac_script != null and fac_script.has_method("grant"):
				fac_script.call("grant", get_tree(), "syndicate", 6, "Market Crash")
		# Boost SCRP slightly on rebel state liberation
		if t != "SCRP":
			var s_prev := get_price("SCRP")
			var s_next := snappedf(s_prev * 1.045, 0.01)
			_set_price_and_push_history("SCRP", s_next)
			stock_updated.emit("SCRP", s_next, 4.5)

	if save_mgr != null and save_mgr.has_method("set_market_state"):
		save_mgr.call("set_market_state", to_save_dict())
	return prices[t]


func add_retaliation(ticker: String, amount: float) -> float:
	var t := normalize_ticker(ticker)
	if not retaliation_meters.has(t) or amount <= 0.0:
		return get_retaliation(t)
	var prev := float(retaliation_meters[t])
	var next := clampf(prev + amount, 0.0, RETALIATION_THRESHOLD)
	retaliation_meters[t] = next
	retaliation_changed.emit(t, next)
	if prev < RETALIATION_THRESHOLD and next >= RETALIATION_THRESHOLD:
		retaliation_triggered.emit(t)
	return next


func reset_retaliation(ticker: String) -> void:
	var t := normalize_ticker(ticker)
	if not retaliation_meters.has(t):
		return
	retaliation_meters[t] = 0.0
	retaliation_changed.emit(t, 0.0)


func buy_shares(ticker: String, shares: int, save_mgr: Node = null) -> bool:
	var t := normalize_ticker(ticker)
	if not prices.has(t) or shares <= 0:
		return false
	var price := get_price(t)
	var cost := int(ceil(price * float(shares)))
	var sm := save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm != null:
		var cur_credits := int(sm.get("mission_credits"))
		if cur_credits < cost:
			return false
		sm.set("mission_credits", cur_credits - cost)

	var cur_h: Dictionary = holdings.get(t, {"shares": 0, "avg_price": price})
	var old_shares := maxi(0, int(cur_h.get("shares", 0)))
	var old_avg := float(cur_h.get("avg_price", price))
	var new_shares := old_shares + shares
	var new_avg := ((old_avg * float(old_shares)) + (price * float(shares))) / float(new_shares)
	holdings[t] = {"shares": new_shares, "avg_price": snappedf(new_avg, 0.01)}
	shares_bought.emit(t, shares, price)
	if sm != null and sm.has_method("set_market_state"):
		sm.call("set_market_state", to_save_dict())
	return true


func sell_shares(ticker: String, shares: int, save_mgr: Node = null) -> Dictionary:
	var t := normalize_ticker(ticker)
	if not prices.has(t) or shares <= 0:
		return {"shares": 0, "payout": 0, "profit": 0}
	var owned := get_shares_owned(t)
	if owned <= 0:
		return {"shares": 0, "payout": 0, "profit": 0}
	var sell_count := mini(shares, owned)
	var price := get_price(t)
	var avg := get_avg_buy_price(t)
	var payout := int(round(price * float(sell_count)))
	var profit := int(round((price - avg) * float(sell_count)))
	var rem := owned - sell_count
	holdings[t] = {"shares": rem, "avg_price": avg if rem > 0 else price}
	var sm := save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm != null:
		sm.set("mission_credits", int(sm.get("mission_credits")) + payout)
		if sm.has_method("set_market_state"):
			sm.call("set_market_state", to_save_dict())
	shares_sold.emit(t, sell_count, payout, profit)
	return {"shares": sell_count, "payout": payout, "profit": profit}


func open_short(ticker: String, shares: int, save_mgr: Node = null) -> bool:
	var t := normalize_ticker(ticker)
	if not prices.has(t) or shares <= 0:
		return false
	var entry := get_price(t)
	var collateral := int(round(entry * float(shares) * 0.25))
	var sm := save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm != null:
		var cur_credits := int(sm.get("mission_credits"))
		if cur_credits < collateral:
			return false
		sm.set("mission_credits", cur_credits - collateral)
	var list: Array = short_positions.get(t, [])
	list.append({"shares": shares, "entry_price": entry, "collateral": collateral})
	short_positions[t] = list
	short_position_opened.emit(t, shares, entry)
	if sm != null and sm.has_method("set_market_state"):
		sm.call("set_market_state", to_save_dict())
	return true


func calculate_short_payout(ticker: String) -> int:
	var t := normalize_ticker(ticker)
	if not prices.has(t):
		return 0
	var current_price := get_price(t)
	var list: Array = short_positions.get(t, [])
	var total_payout := 0
	for pos in list:
		if not (pos is Dictionary):
			continue
		var shares := int((pos as Dictionary).get("shares", 0))
		var entry := float((pos as Dictionary).get("entry_price", current_price))
		var collateral := int((pos as Dictionary).get("collateral", 0))
		var profit := int(round((entry - current_price) * float(shares)))
		total_payout += maxi(0, collateral + profit)
	return total_payout


func close_short(ticker: String, save_mgr: Node = null) -> Dictionary:
	var t := normalize_ticker(ticker)
	if not prices.has(t):
		return {"shares": 0, "payout": 0, "profit": 0}
	var list: Array = short_positions.get(t, [])
	if list.is_empty():
		return {"shares": 0, "payout": 0, "profit": 0}
	var current_price := get_price(t)
	var total_shares := 0
	var total_payout := 0
	var total_profit := 0
	for pos in list:
		if not (pos is Dictionary):
			continue
		var shares := int((pos as Dictionary).get("shares", 0))
		var entry := float((pos as Dictionary).get("entry_price", current_price))
		var collateral := int((pos as Dictionary).get("collateral", 0))
		var profit := int(round((entry - current_price) * float(shares)))
		total_shares += shares
		total_profit += profit
		total_payout += maxi(0, collateral + profit)
	short_positions[t] = []
	var sm := save_mgr if save_mgr != null else get_node_or_null("/root/SaveManager")
	if sm != null:
		var cur_credits := int(sm.get("mission_credits"))
		sm.set("mission_credits", cur_credits + total_payout)
		if sm.has_method("set_market_state"):
			sm.call("set_market_state", to_save_dict())
	short_position_closed.emit(t, total_shares, total_payout, total_profit)
	return {"shares": total_shares, "payout": total_payout, "profit": total_profit}


func get_ticker_snapshot(ticker: String) -> Dictionary:
	var t := normalize_ticker(ticker)
	return {
		"ticker": t,
		"name": get_corp_name(t),
		"price": get_price(t),
		"base_price": get_base_price(t),
		"delta_pct": get_last_delta_pct(t),
		"states": get_controlled_states(t),
		"discount": get_workbench_discount(t),
		"retaliation": get_retaliation(t),
		"alert": str(active_crash_alerts.get(t, "")),
		"owned_shares": get_shares_owned(t),
		"avg_price": get_avg_buy_price(t),
		"open_shorts": (short_positions.get(t, []) as Array).size(),
		"short_shares": get_short_shares(t),
		"short_profit": get_short_profit_estimate(t),
		"history": (price_history.get(t, []) as Array).duplicate(),
	}


func get_all_snapshots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ticker in CORPS:
		out.append(get_ticker_snapshot(ticker))
	return out


func to_save_dict() -> Dictionary:
	return {
		"prices": prices.duplicate(true),
		"price_history": price_history.duplicate(true),
		"states_controlled": states_controlled.duplicate(true),
		"retaliation_meters": retaliation_meters.duplicate(true),
		"holdings": holdings.duplicate(true),
		"short_positions": short_positions.duplicate(true),
		"active_crash_alerts": active_crash_alerts.duplicate(true),
		"news_feed": news_feed.duplicate(),
	}


func from_save_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	var p_v: Variant = data.get("prices", {})
	if p_v is Dictionary:
		for k in (p_v as Dictionary).keys():
			var t := normalize_ticker(str(k))
			if t in CORPS:
				prices[t] = maxf(MIN_PRICE, float((p_v as Dictionary)[k]))
	var h_v: Variant = data.get("price_history", {})
	if h_v is Dictionary:
		for k in (h_v as Dictionary).keys():
			var t := normalize_ticker(str(k))
			if t in CORPS and (h_v as Dictionary)[k] is Array:
				var arr: Array[float] = []
				for pt in ((h_v as Dictionary)[k] as Array):
					arr.append(maxf(MIN_PRICE, float(pt)))
				if arr.size() > HISTORY_LENGTH:
					arr = arr.slice(arr.size() - HISTORY_LENGTH)
				if not arr.is_empty():
					price_history[t] = arr
	var st_v: Variant = data.get("states_controlled", {})
	if st_v is Dictionary:
		for k in (st_v as Dictionary).keys():
			var t := normalize_ticker(str(k))
			if t in CORPS:
				states_controlled[t] = maxi(0, int((st_v as Dictionary)[k]))
	var r_v: Variant = data.get("retaliation_meters", {})
	if r_v is Dictionary:
		for k in (r_v as Dictionary).keys():
			var t := normalize_ticker(str(k))
			if t in CORPS:
				retaliation_meters[t] = clampf(float((r_v as Dictionary)[k]), 0.0, RETALIATION_THRESHOLD)
	var ho_v: Variant = data.get("holdings", {})
	if ho_v is Dictionary:
		for k in (ho_v as Dictionary).keys():
			var t := normalize_ticker(str(k))
			if t in CORPS and (ho_v as Dictionary)[k] is Dictionary:
				var hd := (ho_v as Dictionary)[k] as Dictionary
				holdings[t] = {
					"shares": maxi(0, int(hd.get("shares", 0))),
					"avg_price": float(hd.get("avg_price", get_price(t))),
				}
	var sp_v: Variant = data.get("short_positions", {})
	if sp_v is Dictionary:
		for k in (sp_v as Dictionary).keys():
			var t := normalize_ticker(str(k))
			if t in CORPS and (sp_v as Dictionary)[k] is Array:
				short_positions[t] = ((sp_v as Dictionary)[k] as Array).duplicate(true)
	var nf_v: Variant = data.get("news_feed", [])
	if nf_v is Array:
		news_feed.clear()
		for item in (nf_v as Array):
			news_feed.append(str(item))
