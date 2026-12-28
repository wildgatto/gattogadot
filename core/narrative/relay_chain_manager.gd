class_name RelayChainManager
extends Node

## Manages a synchronized 3-relay propaganda hack under a shared countdown.
## Flipping each relay escalates incoming PR-cleanup enemy waves and plunges
## the live OMNI stock ticker value. Reaching 0s resets the chain cleanly.

signal relay_flipped(relay_id: String, hacked_count: int, total_relays: int)
signal stock_ticker_updated(price: float, formatted: String)
signal wave_escalated(wave_level: int)
signal chain_completed(chain_id: String)
signal chain_failed(chain_id: String)
signal timer_updated(remaining_sec: float)

@export var chain_id: String = "omni_broadcast_chain"
@export var total_relays: int = 3
@export var time_limit_sec: float = 90.0
@export var initial_stock_price: float = 420.0

var is_active: bool = false
var is_completed: bool = false
var time_remaining: float = 90.0
var stock_price: float = 420.0
var _hacked_ids: Dictionary = {}


func start_chain() -> void:
	is_active = true
	is_completed = false
	time_remaining = maxf(1.0, time_limit_sec)
	stock_price = initial_stock_price
	_hacked_ids.clear()
	stock_ticker_updated.emit(stock_price, get_ticker_text())
	timer_updated.emit(time_remaining)


func get_hacked_count() -> int:
	return _hacked_ids.size()


func get_ticker_text() -> String:
	return "OMNI: $%.2f" % stock_price


func hack_relay(relay_id: String) -> bool:
	if not is_active or is_completed or relay_id == "" or _hacked_ids.has(relay_id):
		return false
	_hacked_ids[relay_id] = true
	var count := _hacked_ids.size()
	var ratio := clampf(1.0 - float(count) / float(maxi(1, total_relays)), 0.0, 1.0)
	stock_price = initial_stock_price * ratio
	relay_flipped.emit(relay_id, count, total_relays)
	stock_ticker_updated.emit(stock_price, get_ticker_text())
	wave_escalated.emit(count)
	if count >= total_relays:
		is_completed = true
		is_active = false
		chain_completed.emit(chain_id)
		if SignalBus != null:
			SignalBus.objective_event.emit("relay_chain", chain_id, PackedStringArray(["relay_chain"]), self)
	return true


func _process(delta: float) -> void:
	if not is_active or is_completed:
		return
	time_remaining = maxf(0.0, time_remaining - delta)
	timer_updated.emit(time_remaining)
	if time_remaining == 0.0:
		chain_failed.emit(chain_id)
		start_chain()
