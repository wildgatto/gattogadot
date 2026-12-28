class_name PirateRadio
extends Node

## In-Vehicle Pirate Radio & Reactive News Bulletins (Phase 4).
## Provides 4 switchable radio stations whenever the player is mounted in a vehicle
## (hover_bike, frontier_rover, vtol_skimmer, or hijacked TrafficVehicle), cycled with
## `[` and `]` (both verified unbound in project.godot):
##   0) Rebel Synth FM            - synth / exploration tracks
##   1) Outlaw Overdrive Radio   - high-energy combat / action tracks
##   2) OmniSynergy Compliance News - satirical corporate spin talk-radio bulletins
##   3) Radio Off                - restores normal adaptive soundtrack
##
## Listens to major gameplay events and pushes timed satirical breaking-news
## bulletin chyrons to CombatHUD while driving (optionally using OllamaBanterClient
## when the player has enabled Local AI Live Banter in Settings).

signal station_changed(station_index: int, station_name: String, subtitle: String)
signal bulletin_triggered(headline: String, station_name: String)

enum Station {
	REBEL_SYNTH = 0,
	OUTLAW_OVERDRIVE = 1,
	COMPLIANCE_NEWS = 2,
	OFF = 3,
}

const STATION_META: Array[Dictionary] = [
	{
		"name": "REBEL SYNTH FM",
		"short": "REBEL SYNTH",
		"color": Color(0.22, 0.94, 1.0),
		"tracks": [
			{"key": "exploration", "title": "Neon Asphalt Drift"},
			{"key": "menu", "title": "Signal Over Horizon"},
			{"key": "victory", "title": "Afterglow Protocol"},
		],
	},
	{
		"name": "OUTLAW OVERDRIVE RADIO",
		"short": "OVERDRIVE",
		"color": Color(1.0, 0.44, 0.22),
		"tracks": [
			{"key": "combat", "title": "Breaker Circuit"},
			{"key": "boss", "title": "Ironclad Static"},
		],
	},
	{
		"name": "OMNISYNERGY COMPLIANCE NEWS",
		"short": "COMPLIANCE NEWS",
		"color": Color(1.0, 0.80, 0.24),
		"tracks": [],
	},
	{
		"name": "RADIO OFF",
		"short": "OFF",
		"color": Color(0.62, 0.68, 0.76),
		"tracks": [],
	},
]

const COMPLIANCE_ROTATION_LINES: Array[String] = [
	"Reminder: Unscheduled joyriding voids your municipal sidewalk warranty.",
	"Synergy Weather: 84% chance of glowing haze and mandatory optimism.",
	"OmniSynergy PR confirms the flaming billboard is a limited-time skylight.",
	"VektorCore announces 'Zero-Delay Commutes' by removing all exit ramps.",
	"NullForge reminds citizens: if it rattles, it's probably load-bearing.",
	"PSA: Please do not trade compliments with rogue chassis units at intersections.",
	"Quarterly mood report: morale is up 4% after subtracting everyone outside.",
	"Traffic Tip: Blinking amber drones are merely aggressive meter readers.",
]

const BREAKING_BULLETINS: Dictionary = {
	"state_liberated": [
		"BREAKING: %s officially rebranded as 'Temporarily Non-Compliant Territory.' Investors advised to breathe slowly.",
		"NEWS FLASH: %s grid flipped offline. Corporate PR blames 'enthusiastic local restructuring.'",
		"BULLETIN: Regional executives vacate %s citing 'sudden allergy to rebel antennas.'",
	],
	"heist_completed": [
		"BREAKING: Vault breach tied to %s! Spokesperson insists missing credits were 'scheduled for spontaneous relocation.'",
		"NEWS FLASH: %s security upgrades delayed indefinitely after someone stole the lockpicker's manual too.",
		"BULLETIN: Audit panic erupts at %s HQ. Interns told to shred anything shaped like a spreadsheet.",
	],
	"stock_crash": [
		"MARKET ALERT: $%s dives off a fiscal cliff! Analysts blame gravity, rumors, and one very loud hover-bike.",
		"BREAKING: $%s trading halted briefly after the chart bent backward through the floor.",
		"NEWS FLASH: $%s sheds double-digit value. Executives pivot to 'bold negative growth.'",
	],
	"pursuit_evaded": [
		"BULLETIN: High-star patrol loses suspect! Task force calls it 'a strategic parking break.'",
		"BREAKING: %d-star pursuit ends in empty alley. Compliance scanners report only tire marks and hubris.",
		"NEWS FLASH: Regional interceptors baffled after fugitive vanishes into civic geometry.",
	],
	"convoy_destroyed": [
		"BREAKING: Corporate supply convoy suffers 'unplanned horizontal disassembly' near highway sector.",
		"NEWS FLASH: Armed hauler converted into roadside confetti. Commuters applaud mildly.",
		"BULLETIN: Cargo dispatch confirms shipment arrived early—mostly across three lanes.",
	],
	"tower_hacked": [
		"SIGNAL HIJACK: %s broadcast tower flipped to pirate frequencies! Static is the sound of freedom.",
		"PIRATE RELAY: %s tower now streaming underground beats. Regional scrap drops boosted & heat slowed!",
		"BREAKING: Corporate jammer in %s replaced by a rebel antenna. Executives furious about the playlist.",
	],
}

const PORTRAIT_DJ_STATIC: String = "radio_dj_static"
const PORTRAIT_DESERT_HAWK: String = "radio_desert_hawk"
const PORTRAIT_FEED_ANCHOR: String = "gattofeed_anchor"
const PORTRAIT_FEED_HACKER: String = "gattofeed_hacker"

const TRACK_ROTATE_INTERVAL: float = 42.0
const NEWS_ROTATE_INTERVAL: float = 9.5
const VEHICLE_POLL_INTERVAL: float = 0.25
const BULLETIN_DISPLAY_TIME: float = 8.2

var current_station: int = Station.REBEL_SYNTH
var is_mounted: bool = false

var _track_indices: Dictionary = {
	Station.REBEL_SYNTH: 0,
	Station.OUTLAW_OVERDRIVE: 0,
}
var _compliance_idx: int = 0
var _track_timer: float = 0.0
var _news_timer: float = 0.0
var _poll_timer: float = 0.0
var _bulletin_timer: float = 0.0
var _active_bulletin: String = ""
var _last_mounted_vehicle: Node = null
var _hud: Node = null
var _market: Node = null
var _heat_mgr: Node = null
var _ollama: Node = null
var _mission_mgr: Node = null
var _overriding_music: bool = false
var _last_crash_bulletin_time: float = -999.0


func _ready() -> void:
	add_to_group("pirate_radio")
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event") and not sb.objective_event.is_connected(_on_objective_event):
		sb.objective_event.connect(_on_objective_event)


func _exit_tree() -> void:
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event") and sb.objective_event.is_connected(_on_objective_event):
		sb.objective_event.disconnect(_on_objective_event)
	_disconnect_bound_signals()
	_restore_adaptive_music()


func bind_dependencies(hud_node: Node, market_node: Node = null, heat_node: Node = null, ollama_node: Node = null, mission_node: Node = null) -> void:
	_disconnect_bound_signals()
	_hud = hud_node
	_market = market_node
	_heat_mgr = heat_node
	_ollama = ollama_node
	_mission_mgr = mission_node

	if _market != null and _market.has_signal("crash_alert") and not _market.crash_alert.is_connected(_on_market_crash):
		_market.crash_alert.connect(_on_market_crash)
	if _mission_mgr != null and _mission_mgr.has_signal("mission_completed") and not _mission_mgr.mission_completed.is_connected(_on_mission_completed):
		_mission_mgr.mission_completed.connect(_on_mission_completed)


func _disconnect_bound_signals() -> void:
	if _market != null and is_instance_valid(_market) and _market.has_signal("crash_alert") and _market.crash_alert.is_connected(_on_market_crash):
		_market.crash_alert.disconnect(_on_market_crash)
	if _mission_mgr != null and is_instance_valid(_mission_mgr) and _mission_mgr.has_signal("mission_completed") and _mission_mgr.mission_completed.is_connected(_on_mission_completed):
		_mission_mgr.mission_completed.disconnect(_on_mission_completed)


func cleanup() -> void:
	_active_bulletin = ""
	_bulletin_timer = 0.0
	_track_timer = 0.0
	_news_timer = 0.0
	_last_mounted_vehicle = null
	if is_mounted:
		is_mounted = false
	_restore_adaptive_music()
	_push_hud_state()


func _unhandled_input(event: InputEvent) -> void:
	if not is_mounted:
		return
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	var scene := get_tree().current_scene if get_tree() != null else null
	if scene != null and scene.has_method("is_overlay_open") and bool(scene.call("is_overlay_open")):
		return
	var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
	if code == KEY_BRACKETLEFT:
		cycle_station(-1)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif code == KEY_BRACKETRIGHT:
		cycle_station(1)
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_poll_timer += delta
	if _poll_timer >= VEHICLE_POLL_INTERVAL:
		_poll_timer = 0.0
		_check_vehicle_mount_state()

	if _bulletin_timer > 0.0:
		_bulletin_timer = maxf(0.0, _bulletin_timer - delta)
		if _bulletin_timer <= 0.0:
			_active_bulletin = ""
			_push_hud_state()

	if not is_mounted:
		return

	if current_station == Station.REBEL_SYNTH or current_station == Station.OUTLAW_OVERDRIVE:
		_track_timer += delta
		if _track_timer >= TRACK_ROTATE_INTERVAL:
			_track_timer = 0.0
			_advance_station_track()
	elif current_station == Station.COMPLIANCE_NEWS:
		_news_timer += delta
		if _news_timer >= NEWS_ROTATE_INTERVAL:
			_news_timer = 0.0
			_compliance_idx = (_compliance_idx + 1) % COMPLIANCE_ROTATION_LINES.size()
			_push_hud_state()


func _check_vehicle_mount_state() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var player := tree.get_first_node_in_group("player")
	var mounted_vehicle: Node = null
	if player != null and is_instance_valid(player):
		for v in tree.get_nodes_in_group("vehicles"):
			if v != null and is_instance_valid(v) and v.get("_rider") == player:
				mounted_vehicle = v
				break
	var now_mounted := mounted_vehicle != null
	if now_mounted != is_mounted or mounted_vehicle != _last_mounted_vehicle:
		is_mounted = now_mounted
		_last_mounted_vehicle = mounted_vehicle
		if is_mounted:
			_apply_current_station(false)
		else:
			_active_bulletin = ""
			_bulletin_timer = 0.0
			_restore_adaptive_music()
			_push_hud_state()


func cycle_station(step: int = 1) -> void:
	var count := STATION_META.size()
	var next_idx := posmod(current_station + step, count)
	set_station(next_idx)


func set_station(idx: int) -> void:
	current_station = clampi(idx, 0, STATION_META.size() - 1)
	_track_timer = 0.0
	_news_timer = 0.0
	if is_mounted:
		_apply_current_station(true)
	else:
		_push_hud_state()


func _apply_current_station(play_feedback: bool) -> void:
	var am := get_node_or_null("/root/AudioManager")
	var meta: Dictionary = STATION_META[current_station]
	var sname := str(meta["name"])

	if current_station == Station.OFF:
		_restore_adaptive_music()
	elif current_station == Station.COMPLIANCE_NEWS:
		if am != null and am.has_method("set_adaptive_music_enabled"):
			am.call("set_adaptive_music_enabled", false)
			_overriding_music = true
		if am != null and am.has_method("crossfade_to_track"):
			am.call("crossfade_to_track", "exploration", 1.0)
	else:
		var tracks: Array = meta["tracks"] as Array
		if not tracks.is_empty():
			var t_idx := posmod(int(_track_indices.get(current_station, 0)), tracks.size())
			var track_info: Dictionary = tracks[t_idx] as Dictionary
			if am != null:
				if am.has_method("set_adaptive_music_enabled"):
					am.call("set_adaptive_music_enabled", false)
					_overriding_music = true
				if am.has_method("crossfade_to_track"):
					am.call("crossfade_to_track", str(track_info["key"]), 0.9)

	var sub := get_current_subtitle()
	station_changed.emit(current_station, sname, sub)
	if play_feedback and _hud != null and _hud.has_method("show_toast"):
		_hud.call("show_toast", "RADIO: %s" % sname, 2.2)
	_push_hud_state()


func _advance_station_track() -> void:
	var meta: Dictionary = STATION_META[current_station]
	var tracks: Array = meta["tracks"] as Array
	if tracks.size() <= 1:
		return
	var next_idx := (int(_track_indices.get(current_station, 0)) + 1) % tracks.size()
	_track_indices[current_station] = next_idx
	_apply_current_station(false)


func _restore_adaptive_music() -> void:
	if not _overriding_music:
		return
	_overriding_music = false
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("set_adaptive_music_enabled"):
		am.call("set_adaptive_music_enabled", true)


func get_station_name() -> String:
	return str((STATION_META[current_station] as Dictionary)["name"])


func get_current_subtitle() -> String:
	if not _active_bulletin.is_empty():
		return "BREAKING: " + _active_bulletin
	var meta: Dictionary = STATION_META[current_station]
	if current_station == Station.OFF:
		return "Adaptive soundtrack active"
	if current_station == Station.COMPLIANCE_NEWS:
		return COMPLIANCE_ROTATION_LINES[_compliance_idx % COMPLIANCE_ROTATION_LINES.size()]
	var tracks: Array = meta["tracks"] as Array
	if tracks.is_empty():
		return "Live signal"
	var t_idx := posmod(int(_track_indices.get(current_station, 0)), tracks.size())
	return str((tracks[t_idx] as Dictionary)["title"])


func get_station_avatar_key() -> String:
	match current_station:
		Station.REBEL_SYNTH:
			return PORTRAIT_DJ_STATIC
		Station.OUTLAW_OVERDRIVE:
			return PORTRAIT_DESERT_HAWK
		Station.COMPLIANCE_NEWS:
			return PORTRAIT_FEED_ANCHOR
		_:
			return PORTRAIT_DJ_STATIC


func get_bulletin_avatar_key(event_key: String = "") -> String:
	match event_key:
		"tower_hacked", "heist_completed":
			return PORTRAIT_FEED_HACKER
		"stock_crash", "market_alert":
			return PORTRAIT_FEED_ANCHOR
		"convoy_destroyed", "pursuit_evaded":
			return PORTRAIT_DESERT_HAWK
		"state_liberated":
			return PORTRAIT_DJ_STATIC
		_:
			return get_station_avatar_key()


func _push_hud_state() -> void:
	if _hud == null or not is_instance_valid(_hud):
		return
	if _hud.has_method("update_radio_hud"):
		var meta: Dictionary = STATION_META[current_station]
		_hud.call(
			"update_radio_hud",
			is_mounted,
			str(meta["short"]),
			get_current_subtitle(),
			meta["color"] as Color
		)


func trigger_news_bulletin(event_key: String, detail_text: String = "", context_prompt: String = "") -> void:
	var pool_v: Variant = BREAKING_BULLETINS.get(event_key, [])
	var pool: Array = pool_v as Array if pool_v is Array else []
	if pool.is_empty():
		return
	var template := str(pool[randi() % pool.size()])
	var fallback := template
	if template.contains("%s"):
		fallback = template % (detail_text if not detail_text.is_empty() else "OMNI")
	elif template.contains("%d"):
		fallback = template % maxi(4, int(detail_text) if detail_text.is_valid_int() else 4)

	var avatar_key := get_bulletin_avatar_key(event_key)
	var station_label := "UNDERGROUND RELAY" if event_key in ["tower_hacked", "state_liberated", "heist_completed"] else ("FRONTIER DISPATCH" if event_key in ["convoy_destroyed", "pursuit_evaded"] else "OMNISYNERGY BREAKING")
	if _ollama != null and is_instance_valid(_ollama) and _ollama.has_method("is_available") and bool(_ollama.call("is_available")) and not bool(_ollama.call("is_busy")):
		var prompt_ctx := context_prompt if not context_prompt.is_empty() else fallback
		_ollama.call(
			"request_banter",
			"OmniSynergy Compliance Desk",
			"deadpan satirical corporate news anchor",
			prompt_ctx,
			fallback,
			func(line: String) -> void:
				_display_bulletin(line, avatar_key, station_label)
		)
		return
	_display_bulletin(fallback, avatar_key, station_label)


func _display_bulletin(line: String, avatar_key: String = "", station_label: String = "OMNISYNERGY BREAKING") -> void:
	var clean := line.strip_edges()
	if clean.is_empty():
		return
	_active_bulletin = clean
	_bulletin_timer = BULLETIN_DISPLAY_TIME
	bulletin_triggered.emit(clean, station_label)
	if is_mounted and _hud != null and is_instance_valid(_hud):
		if _hud.has_method("show_radio_bulletin"):
			var resolved_avatar := avatar_key if not avatar_key.is_empty() else get_station_avatar_key()
			_hud.call("show_radio_bulletin", clean, station_label, BULLETIN_DISPLAY_TIME, resolved_avatar)
		_push_hud_state()


func _on_objective_event(event_type: String, object_id: String, tags: PackedStringArray, _actor: Node) -> void:
	match event_type:
		"state_liberated":
			var label := object_id.replace("_", " ").to_upper()
			if label.is_empty():
				label = "SECTOR"
			trigger_news_bulletin("state_liberated", label, "A rebel just liberated %s from corporate control." % label)
		"heist_completed":
			var ticker := "OMNI"
			for t in tags:
				var up := str(t).to_upper()
				if up in ["OMNI", "VKTR", "NLFG"]:
					ticker = up
					break
			trigger_news_bulletin("heist_completed", ticker, "A vault heist just drained %s." % ticker)
		"convoy_destroyed", "convoy_intercepted":
			trigger_news_bulletin("convoy_destroyed", "", "An armored megacorp supply convoy was destroyed.")
		"radio_tower_hacked", "tower_hacked":
			var tower_label := object_id.replace("_", " ").to_upper()
			if tower_label.is_empty():
				tower_label = "SECTOR"
			trigger_news_bulletin("tower_hacked", tower_label, "A rebel just hacked the %s pirate radio tower." % tower_label)
		"pursuit_evaded":
			var stars := 0
			for t in tags:
				if str(t).is_valid_int():
					stars = int(str(t))
					break
			if stars >= 4:
				trigger_news_bulletin("pursuit_evaded", str(stars), "A fugitive just evaded a %d-star corporate pursuit." % stars)


func _on_mission_completed(hub_id: String, _mission_id: String, _xp: int, _credits: int) -> void:
	var state_label := hub_id.replace("_", " ").to_upper()
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_state_display_name"):
		state_label = str(sm.call("get_state_display_name", hub_id))
	trigger_news_bulletin("state_liberated", state_label, "The state of %s was just liberated from megacorp control." % state_label)


func _on_market_crash(ticker: String, _price: float, message: String) -> void:
	var now_sec := float(Time.get_ticks_msec()) / 1000.0
	if now_sec - _last_crash_bulletin_time < 6.0:
		return
	_last_crash_bulletin_time = now_sec
	trigger_news_bulletin("stock_crash", ticker, "Megacorp stock alert: %s" % message)
