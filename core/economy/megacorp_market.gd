class_name MegacorpMarket
extends Node

## Live Megacorp Stock Market & Retaliation System (Milestone 12).
## Tracks share prices for OmniSynergy Dynamics (OMNI), VektorCore (VKTR),
## and NullForge (NULL) based on controlled states, supports short-selling
## for bonus credits, computes black-market Workbench discounts (up to 30%),
## and drives Corporate Hit-Squad Retaliation Meters.

signal stock_updated(ticker: String, price: float, delta_pct: float)
signal crash_alert(ticker: String, price: float, message: String)
signal short_position_opened(ticker: String, shares: int, entry_price: float)
signal short_position_closed(ticker: String, shares: int, payout: int, profit: int)
signal retaliation_changed(ticker: String, meter: float)
signal retaliation_triggered(ticker: String)

const CORPS: Array[String] = ["OMNI", "VKTR", "NULL"]

const CORP_NAMES: Dictionary = {
	"OMNI": "OmniSynergy Dynamics",
	"VKTR": "VektorCore",
	"NULL": "NullForge",
}

const BASE_PRICES: Dictionary = {
	"OMNI": 120.0,
	"VKTR": 100.0,
	"NULL": 85.0,
}

const MIN_PRICE: float = 5.0
const MAX_STATES_PER_CORP: Dictionary = {
	"OMNI": 18,
	"VKTR": 16,
	"NULL": 16,
}

const MAX_DISCOUNT: float = 0.30
const RETALIATION_THRESHOLD: float = 100.0
const RETALIATION_PER_DROP_PCT: float = 2.8

var prices: Dictionary = {}
var price_history: Dictionary = {}
var states_controlled: Dictionary = {}
var retaliation_meters: Dictionary = {}
var short_positions: Dictionary = {} # ticker -> Array[{shares: int, entry_price: float}]
var active_crash_alerts: Dictionary = {} # ticker -> String


func _init() -> void:
	reset_market()


func reset_market() -> void:
	prices.clear()
	price_history.clear()
	states_controlled.clear()
	retaliation_meters.clear()
	short_positions.clear()
	active_crash_alerts.clear()
	for ticker in CORPS:
		var base := float(BASE_PRICES.get(ticker, 100.0))
		prices[ticker] = base
		price_history[ticker] = [base]
		states_controlled[ticker] = int(MAX_STATES_PER_CORP.get(ticker, 16))
		retaliation_meters[ticker] = 0.0
		short_positions[ticker] = []
		active_crash_alerts[ticker] = ""


func get_corp_name(ticker: String) -> String:
	return str(CORP_NAMES.get(ticker, ticker))


func get_price(ticker: String) -> float:
	return float(prices.get(ticker, 100.0))


func get_base_price(ticker: String) -> float:
	return float(BASE_PRICES.get(ticker, 100.0))


func get_retaliation(ticker: String) -> float:
	return float(retaliation_meters.get(ticker, 0.0))


func get_controlled_states(ticker: String) -> int:
	return int(states_controlled.get(ticker, 0))


func get_valuation_ratio(ticker: String) -> float:
	var base := get_base_price(ticker)
	if base <= 0.0:
		return 1.0
	return clampf(get_price(ticker) / base, 0.0, 1.5)


func get_workbench_discount(ticker: String) -> float:
	## Up to 30% discount as a corporation's valuation collapses from 1.0 -> 0.2.
	var ratio := get_valuation_ratio(ticker)
	if ratio >= 1.0:
		return 0.0
	var collapse := clampf((1.0 - ratio) / 0.8, 0.0, 1.0)
	return snappedf(collapse * MAX_DISCOUNT, 0.001)


func get_best_workbench_discount() -> float:
	var best := 0.0
	for ticker in CORPS:
		best = maxf(best, get_workbench_discount(ticker))
	return best


func get_corp_for_hub(hub_id: String) -> String:
	## Deterministic assignment of US state hubs across OMNI, VKTR, and NULL.
	var h := absi(hub_id.hash())
	return CORPS[h % CORPS.size()]


func record_state_liberation(ticker: String, states_lost: int = 1, save_mgr: Node = null) -> float:
	if not prices.has(ticker):
		return 0.0
	var prev_price := get_price(ticker)
	var prev_states := get_controlled_states(ticker)
	var max_states := maxi(1, int(MAX_STATES_PER_CORP.get(ticker, 16)))
	var new_states := maxi(0, prev_states - maxi(1, states_lost))
	states_controlled[ticker] = new_states

	var base := get_base_price(ticker)
	var control_ratio := float(new_states) / float(max_states)
	var target_price := maxf(MIN_PRICE, base * (0.12 + 0.88 * control_ratio))
	prices[ticker] = snappedf(target_price, 0.01)

	var hist: Array = price_history.get(ticker, [])
	hist.append(prices[ticker])
	if hist.size() > 24:
		hist.pop_front()
	price_history[ticker] = hist

	var drop_pct := 0.0
	if prev_price > 0.0:
		drop_pct = ((prices[ticker] - prev_price) / prev_price) * 100.0
	stock_updated.emit(ticker, prices[ticker], drop_pct)

	if drop_pct <= -4.0:
		var msg := "CRASH ALERT: %s down %.1f%% ($%.2f)" % [ticker, absf(drop_pct), prices[ticker]]
		active_crash_alerts[ticker] = msg
		crash_alert.emit(ticker, prices[ticker], msg)

	# Tanking stock fills the Retaliation Meter
	if drop_pct < 0.0:
		var meter_gain := absf(drop_pct) * RETALIATION_PER_DROP_PCT
		add_retaliation(ticker, meter_gain)

	# Auto-settle any open shorts? Keep manual close available, or callers can invoke close_short.
	if save_mgr != null and save_mgr.has_method("save_profile"):
		pass
	return prices[ticker]


func add_retaliation(ticker: String, amount: float) -> float:
	if not retaliation_meters.has(ticker) or amount <= 0.0:
		return get_retaliation(ticker)
	var prev := float(retaliation_meters[ticker])
	var next := clampf(prev + amount, 0.0, RETALIATION_THRESHOLD)
	retaliation_meters[ticker] = next
	retaliation_changed.emit(ticker, next)
	if prev < RETALIATION_THRESHOLD and next >= RETALIATION_THRESHOLD:
		retaliation_triggered.emit(ticker)
	return next


func reset_retaliation(ticker: String) -> void:
	if not retaliation_meters.has(ticker):
		return
	retaliation_meters[ticker] = 0.0
	retaliation_changed.emit(ticker, 0.0)


func open_short(ticker: String, shares: int, save_mgr: Node = null) -> bool:
	if not prices.has(ticker) or shares <= 0:
		return false
	var entry := get_price(ticker)
	var collateral := int(round(entry * float(shares) * 0.25))
	if save_mgr != null:
		var cur_credits := int(save_mgr.get("mission_credits"))
		if cur_credits < collateral:
			return false
		save_mgr.set("mission_credits", cur_credits - collateral)
	var list: Array = short_positions.get(ticker, [])
	list.append({"shares": shares, "entry_price": entry, "collateral": collateral})
	short_positions[ticker] = list
	short_position_opened.emit(ticker, shares, entry)
	return true


func calculate_short_payout(ticker: String) -> int:
	if not prices.has(ticker):
		return 0
	var current_price := get_price(ticker)
	var list: Array = short_positions.get(ticker, [])
	var total_payout := 0
	for pos in list:
		var shares := int(pos.get("shares", 0))
		var entry := float(pos.get("entry_price", current_price))
		var collateral := int(pos.get("collateral", 0))
		var profit := int(round((entry - current_price) * float(shares)))
		total_payout += maxi(0, collateral + profit)
	return total_payout


func close_short(ticker: String, save_mgr: Node = null) -> Dictionary:
	if not prices.has(ticker):
		return {"shares": 0, "payout": 0, "profit": 0}
	var list: Array = short_positions.get(ticker, [])
	if list.is_empty():
		return {"shares": 0, "payout": 0, "profit": 0}
	var current_price := get_price(ticker)
	var total_shares := 0
	var total_payout := 0
	var total_profit := 0
	for pos in list:
		var shares := int(pos.get("shares", 0))
		var entry := float(pos.get("entry_price", current_price))
		var collateral := int(pos.get("collateral", 0))
		var profit := int(round((entry - current_price) * float(shares)))
		total_shares += shares
		total_profit += profit
		total_payout += maxi(0, collateral + profit)
	short_positions[ticker] = []
	if save_mgr != null:
		var cur_credits := int(save_mgr.get("mission_credits"))
		save_mgr.set("mission_credits", cur_credits + total_payout)
	short_position_closed.emit(ticker, total_shares, total_payout, total_profit)
	return {"shares": total_shares, "payout": total_payout, "profit": total_profit}


func get_ticker_snapshot(ticker: String) -> Dictionary:
	return {
		"ticker": ticker,
		"name": get_corp_name(ticker),
		"price": get_price(ticker),
		"base_price": get_base_price(ticker),
		"states": get_controlled_states(ticker),
		"discount": get_workbench_discount(ticker),
		"retaliation": get_retaliation(ticker),
		"alert": str(active_crash_alerts.get(ticker, "")),
		"open_shorts": (short_positions.get(ticker, []) as Array).size(),
		"history": (price_history.get(ticker, []) as Array).duplicate(),
	}


func get_all_snapshots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ticker in CORPS:
		out.append(get_ticker_snapshot(ticker))
	return out
