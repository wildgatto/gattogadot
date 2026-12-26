class_name GattoFeedUI
extends CanvasLayer

## GattoFeed — In-World Satirical Social & News Feed (Phase 4).
## Toggleable with [J] or from the War-Room Map / Pause Menu.
## Reacts dynamically to player actions across Phases 2A–3 with posts from
## satirical handles tied to all 38 NPC archetypes, Megacorp PR accounts,
## and unlocked US President sidekicks.

signal closed()
signal ticker_headline_posted(headline: String, accent_color: Color)

const SidekickCatalogScript = preload("res://core/companions/sidekick_catalog.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")

const COL_BG := Color(0.032, 0.056, 0.10, 0.96)
const COL_CARD := Color(0.058, 0.095, 0.155, 0.95)
const COL_CARD_CORP := Color(0.11, 0.058, 0.068, 0.95)
const COL_CARD_BOOSTED := Color(0.06, 0.145, 0.15, 0.98)
const COL_BORDER := Color(0.20, 0.88, 1.0, 0.78)
const COL_REBEL := Color(0.22, 0.96, 0.72)
const COL_CORP := Color(1.0, 0.42, 0.30)
const COL_GOLD := Color(1.0, 0.84, 0.28)
const COL_MUTED := Color(0.68, 0.76, 0.86)

const MAX_POSTS: int = 40

## Handles tied to all 38 NPC archetypes in NpcCatalog (100% original satire).
const ARCHETYPE_HANDLES: Dictionary = {
	"npc_01_goofball": {"handle": "@SpatulaBinky", "label": "Town Goofball"},
	"npc_02_conspiracy": {"handle": "@ConspiracyCarl", "label": "Signal Skeptic"},
	"npc_03_diner_clerk": {"handle": "@MargieRefills", "label": "Diner Clerk"},
	"npc_04_construction": {"handle": "@SledgeOSHA", "label": "Steel & Rebar"},
	"npc_05_scrap_hustler": {"handle": "@JinxBolts", "label": "Scrap Hustler"},
	"npc_06_corp_intern": {"handle": "@OmniCorpIntern42", "label": "Unpaid Intern"},
	"npc_07_mechanic": {"handle": "@RosaTorque", "label": "Street Mechanic"},
	"npc_08_it_nerd": {"handle": "@DevonPacketLoss", "label": "Systems Nerd"},
	"npc_09_doctor": {"handle": "@DrVeraPulse", "label": "Field Medic"},
	"npc_10_lawyer": {"handle": "@SterlingBrief", "label": "Defense Counsel"},
	"npc_11_journalist": {"handle": "@MinaPressLive", "label": "Field Reporter"},
	"npc_12_scientist": {"handle": "@ArisQuarkLab", "label": "Applied Physics"},
	"npc_reg_southwest_cowboy": {"handle": "@ColtDusttrail", "label": "Desert Wrangler"},
	"npc_reg_mountain_lumberjack": {"handle": "@BramPineaxe", "label": "Timber Crew"},
	"npc_reg_bayou_captain": {"handle": "@CaptBeauBayou", "label": "Skiff Captain"},
	"npc_reg_coastal_surfer": {"handle": "@KaiSaltbreak", "label": "Wave Report"},
	"npc_reg_plains_farmer": {"handle": "@HarlanWheat", "label": "Plains Grower"},
	"npc_reg_metro_commuter": {"handle": "@SloaneExpress", "label": "Rush Hour"},
	"npc_reg_fl_gator_wrangler": {"handle": "@FL_GatorWrangler", "label": "Swamp Dispatch"},
	"npc_reg_me_lobsterman": {"handle": "@GideonTraps", "label": "Dock Watch"},
	"npc_reg_ny_hotdog_vendor": {"handle": "@NYHotDogKing", "label": "Cart #7 Live"},
	"npc_reg_tn_country_rocker": {"handle": "@JoleneTwang", "label": "Six-String FM"},
	"npc_reg_la_jazz_musician": {"handle": "@MilesBrassNOLA", "label": "Midnight Horn"},
	"npc_reg_nv_high_roller": {"handle": "@VelvetAceNV", "label": "High Table"},
	"npc_reg_ca_tech_founder": {"handle": "@BrynPivotNow", "label": "Seed-Stage"},
	"npc_reg_ca_hollywood_star": {"handle": "@TrixieMarquee", "label": "Backlot Leak"},
	"npc_reg_hi_volcano_surfer": {"handle": "@LaniLavaLine", "label": "Reef & Magma"},
	"npc_reg_wa_coffee_barista": {"handle": "@PipTripleShot", "label": "Roast Watch"},
	"npc_reg_ak_bush_pilot": {"handle": "@BodieFrostwing", "label": "North Runway"},
	"npc_reg_co_snowboarder": {"handle": "@ZanePowderLine", "label": "Ridge Cam"},
	"npc_reg_tx_bbq_pitmaster": {"handle": "@BubbaHickory", "label": "Smoke Ring"},
	"npc_reg_az_desert_prospector": {"handle": "@PecosPickaxe", "label": "Canyon Claim"},
	"npc_reg_wi_cheese_fanatic": {"handle": "@GordyCurdKing", "label": "Dairy Wire"},
	"npc_reg_mi_auto_engineer": {"handle": "@DarnellChassis", "label": "Test Track"},
	"npc_reg_pa_steelworker": {"handle": "@HankGirder", "label": "Foundry Shift"},
	"npc_reg_ma_college_prof": {"handle": "@ProfSyntaxMA", "label": "Tenure Feed"},
	"npc_reg_dc_policy_wonk": {"handle": "@WallStPolicyWonk", "label": "Memo Desk"},
	"npc_reg_ky_derby_aristocrat": {"handle": "@BeaumontFurlong", "label": "Paddock Notes"},
}

const CORP_PR_HANDLES: Dictionary = {
	"OMNI": {"handle": "@OmniSynergyPR", "label": "Corporate Comms"},
	"VKTR": {"handle": "@VektorCoreOps", "label": "Operations Desk"},
	"NLFG": {"handle": "@NullForgeExec", "label": "Executive Office"},
}

const EVENT_COPY: Dictionary = {
	"vehicle_hijacked": {
		"rebel": [
			"Just watched a rogue chassis borrow a {target} mid-lane. Honestly smoother than the commute app.",
			"Shoutout to whoever liberated that {target}. Leave the turn signal on for luck!",
			"Dashcam caught a wild {target} requisition. Zero paperwork, 10/10 form.",
		],
		"corp": [
			"That {target} was not stolen. It entered an aggressive peer-to-peer lease program.",
			"Please disregard viral clips of our {target} performing unauthorized donuts.",
		],
		"ticker": "GATTOFEED: Unauthorized {target} test-drive goes viral!",
	},
	"civilian_rescued": {
		"rebel": [
			"Major props to the rebel unit who cleared that roadside shakedown in {target}. Free coffee next stop!",
			"Enforcers bounced off the curb in {target} and the stranded driver kept both shoes. Legend.",
			"Word is travelling fast down the interstate: {target} civilians got backup tonight.",
		],
		"corp": [
			"Clarification: our enforcers in {target} were merely conducting an assertive toll survey.",
		],
		"ticker": "GATTOFEED: Roadside civilian rescued in {target}!",
	},
	"convoy_destroyed": {
		"rebel": [
			"Armored convoy in {target} just became free scrap metal. My wrench is crying tears of joy.",
			"Cargo everywhere on the boulevard! Dibs on the glowing crate that isn't ticking.",
			"Another {corp} hauler folded like a lawn chair in {target}. Love to see it.",
		],
		"corp": [
			"Supply convoy in {target} experienced 'dynamic pallet dispersal.' Deliveries remain mostly conceptual.",
		],
		"ticker": "GATTOFEED: {corp} convoy knocked offline in {target}!",
	},
	"heist_completed": {
		"rebel": [
			"BREAKING: Somebody cleaned out a {corp} vault and didn't even trip the lobby jazz.",
			"Internal memos say the {corp} heist crew left a sticky note reading 'Thanks for the snacks.'",
			"Scrapyard drinks are on whoever just emptied the {corp} ledger!",
		],
		"corp": [
			"Routine audit update: {corp} vault balances are merely resting outside the building.",
		],
		"ticker": "GATTOFEED: Vault breach confirmed against ${corp}!",
	},
	"stock_crash": {
		"rebel": [
			"${corp} chart looks like a ski jump into a toaster. Who shorted that? Buy yourself a yacht-wrench.",
			"Checking the ticker: ${corp} down {delta}%. Interns reportedly trading chairs for soup.",
			"My neighbor's gator predicts better earnings than ${corp} right now.",
		],
		"corp": [
			"Investors: ${corp}'s {delta}% dip is an 'inverted loyalty rally.' Please stop clicking Sell.",
		],
		"ticker": "MARKET: ${corp} plunges {delta}%!",
	},
	"state_liberated": {
		"rebel": [
			"{target} is FREE! Corporate billboards flickering off one skyline at a time!",
			"Every diner jukebox in {target} just cranked to eleven. Signal belongs to the people!",
			"No more compliance drones in {target}! Who's bringing fireworks to the overpass?",
		],
		"corp": [
			"PR Notice: {target} has been granted an indefinite vacation from our synergistic oversight.",
		],
		"ticker": "BREAKING: {target} liberated from corporate grid!",
	},
	"pursuit_evaded": {
		"rebel": [
			"NO WAY. Somebody shook a {stars}-star pursuit and vanished like a cheap Wi-Fi signal.",
			"Scanners across {target} just went blank after a {stars}-star chase. Pure outlaw footwork.",
			"Patrol squad is still circling the block looking for a bumper that left ten minutes ago.",
		],
		"corp": [
			"Our {stars}-star response team concluded its exercise early for 'mandatory tire contemplation.'",
		],
		"ticker": "GATTOFEED: Fugitive evades {stars}-star pursuit in {target}!",
	},
	"market_insider_tip": {
		"rebel": [
			"LEAKED FROM SERVER RACK: ${corp} expected to swing {direction} — {detail}",
			"Quiet whisper from an unlocked floor: watch ${corp} ({direction}). {detail}",
		],
		"corp": [
			"Legal Reminder: reading unguarded blinking racks is rude and hurts executive morale.",
		],
		"ticker": "INSIDER TIP: Watch ${corp} ({direction})!",
	},
	"tower_hacked": {
		"rebel": [
			"Pirate radio tower in {target} just went live! Static cleared, beats pumping, drops boosted.",
			"Shoutout to the signal crew who flipped {target}'s jammer red-to-cyan. Compliance scanners are blind!",
		],
		"corp": [
			"Service Alert: unauthorized jazz and encrypted memos originating from {target}'s broadcast mast.",
		],
		"ticker": "SIGNAL HIJACK: {target} pirate tower online!",
	},
}

const DESERT_HANDLES: PackedStringArray = [
	"@ColtDusttrail",
	"@PecosPickaxe",
	"@VelvetAceNV",
	"@BubbaHickory",
]

const RADIO_DJ_HANDLES: PackedStringArray = [
	"@JoleneTwang",
	"@MilesBrassNOLA",
	"@FL_GatorWrangler",
	"@NYHotDogKing",
]

var _posts: Array[Dictionary] = []
var _next_post_id: int = 1
var _stock_labels: Dictionary = {}
var _feed_vbox: VBoxContainer = null
var _status_label: Label = null
var _market: Node = null
var _mission_mgr: Node = null
var _last_crash_post_time: Dictionary = {}
var _archetype_ids: Array[String] = []
var _tick_accum: float = 0.0
var _needs_rebuild: bool = false


func _ready() -> void:
	layer = 33
	process_mode = Node.PROCESS_MODE_ALWAYS
	for k in ARCHETYPE_HANDLES.keys():
		_archetype_ids.append(str(k))
	_build_ui()
	_seed_initial_posts()
	visible = false

	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event") and not sb.objective_event.is_connected(_on_objective_event):
		sb.objective_event.connect(_on_objective_event)


func _exit_tree() -> void:
	var sb := get_node_or_null("/root/SignalBus")
	if sb != null and sb.has_signal("objective_event") and sb.objective_event.is_connected(_on_objective_event):
		sb.objective_event.disconnect(_on_objective_event)
	_disconnect_bound_signals()


func bind_dependencies(market_node: Node = null, mission_node: Node = null) -> void:
	_disconnect_bound_signals()
	_market = market_node
	_mission_mgr = mission_node
	if _market != null and _market.has_signal("crash_alert") and not _market.crash_alert.is_connected(_on_market_crash):
		_market.crash_alert.connect(_on_market_crash)
	if _mission_mgr != null and _mission_mgr.has_signal("mission_completed") and not _mission_mgr.mission_completed.is_connected(_on_mission_completed):
		_mission_mgr.mission_completed.connect(_on_mission_completed)
	_refresh_stock_strip()


func _disconnect_bound_signals() -> void:
	if _market != null and is_instance_valid(_market) and _market.has_signal("crash_alert") and _market.crash_alert.is_connected(_on_market_crash):
		_market.crash_alert.disconnect(_on_market_crash)
	if _mission_mgr != null and is_instance_valid(_mission_mgr) and _mission_mgr.has_signal("mission_completed") and _mission_mgr.mission_completed.is_connected(_on_mission_completed):
		_mission_mgr.mission_completed.disconnect(_on_mission_completed)


func _process(delta: float) -> void:
	if not visible:
		return
	_tick_accum += delta
	if _tick_accum >= 1.0:
		_tick_accum = 0.0
		_refresh_stock_strip()
	if _needs_rebuild:
		_needs_rebuild = false
		_rebuild_feed_cards()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_panel()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
			if code == KEY_ESCAPE:
				close_panel()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()


func open_panel() -> void:
	visible = true
	_refresh_stock_strip()
	_rebuild_feed_cards()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GamepadInputManagerScript.focus_first_visible_control(self)


func close_panel() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func toggle_panel() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


func get_post_count() -> int:
	return _posts.size()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.01, 0.025, 0.05, 0.78)
	root.add_child(dimmer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -430.0
	panel.offset_right = 430.0
	panel.offset_top = -310.0
	panel.offset_bottom = 310.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_BG
	sb.border_color = COL_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)

	var title := Label.new()
	title.text = "GATTOFEED  //  LIVE SIGNAL WIRE"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(0.24, 0.94, 1.0)
	header.add_child(title)

	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh"
	refresh_btn.custom_minimum_size = Vector2(88, 30)
	refresh_btn.pressed.connect(func() -> void:
		_refresh_stock_strip()
		_rebuild_feed_cards()
		if _status_label != null:
			_status_label.text = "Wire synced (%d posts)" % _posts.size()
	)
	header.add_child(refresh_btn)

	var close_btn := Button.new()
	close_btn.text = "Close [J / Esc]"
	close_btn.custom_minimum_size = Vector2(126, 30)
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	# Live Megacorp stock bar
	var stock_panel := PanelContainer.new()
	var sstyle := StyleBoxFlat.new()
	sstyle.bg_color = Color(0.05, 0.085, 0.14, 0.95)
	sstyle.border_color = Color(0.18, 0.65, 0.85, 0.55)
	sstyle.set_border_width_all(1)
	sstyle.set_corner_radius_all(5)
	sstyle.set_content_margin_all(8)
	stock_panel.add_theme_stylebox_override("panel", sstyle)
	vbox.add_child(stock_panel)

	var stock_row := HBoxContainer.new()
	stock_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stock_row.add_theme_constant_override("separation", 24)
	stock_panel.add_child(stock_row)

	for ticker in ["OMNI", "VKTR", "NLFG", "SCRP"]:
		var lbl := Label.new()
		lbl.text = "$%s  --.--  (0.0%%)" % ticker
		lbl.add_theme_font_size_override("font_size", 13)
		stock_row.add_child(lbl)
		_stock_labels[ticker] = lbl

	# Scrollable post list
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_feed_vbox = VBoxContainer.new()
	_feed_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feed_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_feed_vbox)

	# Footer status
	_status_label = Label.new()
	_status_label.text = "Boost rebel posts to amplify the signal (+5 XP per boost)."
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.modulate = COL_MUTED
	vbox.add_child(_status_label)


func _refresh_stock_strip() -> void:
	for ticker in ["OMNI", "VKTR", "NLFG", "SCRP"]:
		var lbl := _stock_labels.get(ticker) as Label
		if lbl == null:
			continue
		if _market == null or not is_instance_valid(_market):
			lbl.text = "$%s  N/A" % ticker
			lbl.modulate = COL_MUTED
			continue
		var price := float(_market.call("get_price", ticker)) if _market.has_method("get_price") else 0.0
		var delta_pct := float(_market.call("get_last_delta_pct", ticker)) if _market.has_method("get_last_delta_pct") else 0.0
		var arrow := "▲" if delta_pct >= 0.0 else "▼"
		lbl.text = "$%s  $%.2f  %s%.1f%%" % [ticker, price, arrow, absf(delta_pct)]
		lbl.modulate = COL_REBEL if delta_pct >= 0.0 else COL_CORP


func _seed_initial_posts() -> void:
	_append_raw_post(
		"@FL_GatorWrangler", "Swamp Dispatch",
		"Humidity's at 98%, drones are buzzing low, and somebody parked a hover-bike on my dock again.",
		false, false, 14
	)
	_append_raw_post(
		"@OmniSynergyPR", "Corporate Comms",
		"Friendly reminder: all billboards blinking red mean quarterly synergy is simply passionate.",
		true, false, 2
	)
	_append_raw_post(
		"@NYHotDogKing", "Cart #7 Live",
		"Mustard's fresh, traffic's unhinged, and if a convoy explodes near 5th Ave I'm doubling combo deals.",
		false, false, 29
	)
	_append_raw_post(
		"@ConspiracyCarl", "Signal Skeptic",
		"Check the vending lockers. One blinked back at me in Morse code and asked for my zip code.",
		false, false, 19
	)
	_append_raw_post(
		"@OmniCorpIntern42", "Unpaid Intern",
		"They replaced the breakroom microwave with a compliance scanner. My burrito got audited.",
		false, false, 47
	)
	_append_raw_post(
		"@WallStPolicyWonk", "Memo Desk",
		"Watch $OMNI, $VKTR, and $NLFG closely—rumor says rogue operatives are eyeing interior data racks.",
		false, false, 11
	)


func _append_raw_post(handle: String, role_label: String, body_text: String, is_corp: bool, emit_ticker: bool = false, initial_boosts: int = 0, avatar_key: String = "") -> void:
	var resolved_avatar := avatar_key
	if resolved_avatar.is_empty():
		resolved_avatar = _resolve_post_avatar_key(handle, is_corp, "")
	var post := {
		"id": _next_post_id,
		"handle": handle,
		"role": role_label,
		"body": body_text,
		"is_corp": is_corp,
		"avatar_key": resolved_avatar,
		"boosts": initial_boosts if initial_boosts > 0 else randi_range(3, 38),
		"boosted": false,
		"timestamp": _format_now(),
	}
	_next_post_id += 1
	_posts.push_front(post)
	while _posts.size() > MAX_POSTS:
		_posts.pop_back()
	if visible:
		_needs_rebuild = true
	if emit_ticker:
		var accent := COL_CORP if is_corp else COL_REBEL
		ticker_headline_posted.emit("%s: %s" % [handle, body_text], accent)


func _rebuild_feed_cards() -> void:
	if _feed_vbox == null:
		return
	for ch in _feed_vbox.get_children():
		ch.queue_free()

	for post in _posts:
		var pid := int(post["id"])
		var is_corp := bool(post["is_corp"])
		var boosted := bool(post["boosted"])

		var card := PanelContainer.new()
		var cstyle := StyleBoxFlat.new()
		cstyle.bg_color = COL_CARD_BOOSTED if boosted else (COL_CARD_CORP if is_corp else COL_CARD)
		cstyle.border_color = COL_GOLD if boosted else (Color(1.0, 0.36, 0.24, 0.65) if is_corp else Color(0.18, 0.62, 0.80, 0.50))
		cstyle.set_border_width_all(1)
		cstyle.set_corner_radius_all(6)
		cstyle.set_content_margin_all(10)
		card.add_theme_stylebox_override("panel", cstyle)
		_feed_vbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 8)
		cv.add_child(top_row)

		var avatar_key := str(post.get("avatar_key", ""))
		if avatar_key.is_empty():
			avatar_key = _resolve_post_avatar_key(str(post["handle"]), is_corp, "")
		var avatar_tex := UIArtCatalog.get_avatar(avatar_key)
		if avatar_tex != null:
			var avatar_rect := TextureRect.new()
			avatar_rect.texture = avatar_tex
			avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			avatar_rect.custom_minimum_size = Vector2(28.0, 28.0)
			top_row.add_child(avatar_rect)

		var handle_lbl := Label.new()
		handle_lbl.text = str(post["handle"])
		handle_lbl.add_theme_font_size_override("font_size", 14)
		handle_lbl.modulate = COL_CORP if is_corp else COL_REBEL
		top_row.add_child(handle_lbl)

		var role_lbl := Label.new()
		role_lbl.text = "• %s" % str(post["role"])
		role_lbl.add_theme_font_size_override("font_size", 12)
		role_lbl.modulate = COL_MUTED
		role_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_row.add_child(role_lbl)

		var time_lbl := Label.new()
		time_lbl.text = str(post["timestamp"])
		time_lbl.add_theme_font_size_override("font_size", 11)
		time_lbl.modulate = COL_MUTED
		top_row.add_child(time_lbl)

		var body_lbl := Label.new()
		body_lbl.text = str(post["body"])
		body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body_lbl.add_theme_font_size_override("font_size", 13)
		body_lbl.modulate = Color(0.92, 0.96, 1.0)
		cv.add_child(body_lbl)

		if not is_corp:
			var bot_row := HBoxContainer.new()
			bot_row.alignment = BoxContainer.ALIGNMENT_END
			cv.add_child(bot_row)

			var boost_btn := Button.new()
			boost_btn.custom_minimum_size = Vector2(118, 26)
			boost_btn.disabled = boosted
			boost_btn.text = ("BOOSTED (%d)" % int(post["boosts"])) if boosted else ("Boost (%d)" % int(post["boosts"]))
			boost_btn.modulate = COL_GOLD if boosted else Color(0.84, 1.0, 0.92)
			boost_btn.pressed.connect(func() -> void: _on_boost_pressed(pid))
			bot_row.add_child(boost_btn)


func _on_boost_pressed(post_id: int) -> void:
	for post in _posts:
		if int(post["id"]) == post_id and not bool(post["boosted"]):
			post["boosted"] = true
			post["boosts"] = int(post["boosts"]) + 1
			var sm := get_node_or_null("/root/SaveManager")
			if sm != null and sm.has_method("add_xp"):
				sm.call("add_xp", 5)
			if _status_label != null:
				_status_label.text = "Signal boosted on %s (+5 XP)." % str(post["handle"])
			_rebuild_feed_cards()
			break


func post_event(event_kind: String, context: Dictionary = {}) -> void:
	var spec_v: Variant = EVENT_COPY.get(event_kind, {})
	if not (spec_v is Dictionary):
		return
	var spec := spec_v as Dictionary
	var corp := _normalize_corp_code(str(context.get("corp", "OMNI")))
	var target := str(context.get("target", "this sector"))
	var stars := str(context.get("stars", "4"))
	var delta_txt := str(context.get("delta", "15.0"))
	var direction := str(context.get("direction", "DOWN"))
	var detail := str(context.get("detail", "Heavy volatility expected."))

	var replace_tokens := func(raw: String) -> String:
		return raw.replace("{corp}", corp).replace("{target}", target).replace("{stars}", stars).replace("{delta}", delta_txt).replace("{direction}", direction).replace("{detail}", detail)

	var rebel_pool: Array = spec.get("rebel", []) as Array
	if not rebel_pool.is_empty():
		var author := _pick_rebel_author(event_kind)
		var text: String = replace_tokens.call(str(rebel_pool[randi() % rebel_pool.size()]))
		var rebel_avatar := _resolve_post_avatar_key(str(author["handle"]), false, event_kind)
		_append_raw_post(str(author["handle"]), str(author["label"]), text, false, false, 0, rebel_avatar)

	var corp_pool: Array = spec.get("corp", []) as Array
	if not corp_pool.is_empty() and randf() < 0.72:
		var c_info: Dictionary = CORP_PR_HANDLES.get(corp, CORP_PR_HANDLES["OMNI"]) as Dictionary
		var c_text: String = replace_tokens.call(str(corp_pool[randi() % corp_pool.size()]))
		_append_raw_post(str(c_info["handle"]), str(c_info["label"]), c_text, true, false, 0, "gattofeed_anchor")

	var ticker_tmpl := str(spec.get("ticker", ""))
	if not ticker_tmpl.is_empty():
		var ticker_line: String = replace_tokens.call(ticker_tmpl)
		ticker_headline_posted.emit(ticker_line, COL_GOLD if event_kind == "market_insider_tip" else COL_REBEL)


func _resolve_post_avatar_key(handle: String, is_corp: bool, event_kind: String) -> String:
	if is_corp or event_kind == "stock_crash":
		return "gattofeed_anchor"
	if event_kind in ["market_insider_tip", "tower_hacked", "heist_completed"]:
		return "gattofeed_hacker"
	if handle in DESERT_HANDLES:
		return "radio_desert_hawk"
	if handle in RADIO_DJ_HANDLES or event_kind in ["state_liberated", "convoy_destroyed"]:
		return "radio_dj_static"
	return "gattofeed_hacker"


func post_insider_tip(ticker: String, direction: String, detail: String) -> void:
	post_event("market_insider_tip", {
		"corp": ticker,
		"direction": direction,
		"detail": detail,
	})


func _pick_rebel_author(event_kind: String) -> Dictionary:
	# 25% chance an unlocked US President sidekick chimes in
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and randf() < 0.25 and sm.has_method("get_unlocked_sidekick_ids"):
		var unlocked_v: Variant = sm.call("get_unlocked_sidekick_ids")
		if unlocked_v is Array:
			var pres_candidates: Array[String] = []
			for sid_v in (unlocked_v as Array):
				var sid := str(sid_v)
				if sid.begins_with("pres_"):
					pres_candidates.append(sid)
			if not pres_candidates.is_empty():
				var pick := pres_candidates[randi() % pres_candidates.size()]
				var pdata := SidekickCatalogScript.get_sidekick(pick)
				var pname := str(pdata.get("name", pick.replace("_", " ").capitalize()))
				var handle := "@" + pname.replace(" ", "").replace(".", "").replace("'", "")
				return {"handle": handle, "label": "Unlocked Sidekick"}

	# Prefer fitting archetype handle for key events occasionally
	if event_kind == "stock_crash" or event_kind == "market_insider_tip":
		if randf() < 0.55:
			return ARCHETYPE_HANDLES["npc_reg_dc_policy_wonk"]
	if event_kind == "heist_completed" and randf() < 0.45:
		return ARCHETYPE_HANDLES["npc_06_corp_intern"]

	if _archetype_ids.is_empty():
		return {"handle": "@RebelWire", "label": "Field Source"}
	var aid := _archetype_ids[randi() % _archetype_ids.size()]
	return ARCHETYPE_HANDLES.get(aid, {"handle": "@RebelWire", "label": "Field Source"}) as Dictionary


func _normalize_corp_code(raw: String) -> String:
	var up := raw.to_upper().strip_edges()
	if "VKTR" in up or "VEKTOR" in up:
		return "VKTR"
	if "NLFG" in up or "NULL" in up:
		return "NLFG"
	return "OMNI"


func _format_now() -> String:
	var t := Time.get_time_dict_from_system()
	return "%02d:%02d" % [int(t.get("hour", 0)), int(t.get("minute", 0))]


func _on_objective_event(event_type: String, object_id: String, tags: PackedStringArray, _actor: Node) -> void:
	var corp := "OMNI"
	var stars := 4
	for tag in tags:
		var ts := str(tag)
		if ts.to_upper() in ["OMNI", "VKTR", "NLFG", "OMNISYNERGY", "VEKTORCORE", "NULLFORGE"]:
			corp = _normalize_corp_code(ts)
		elif ts.is_valid_int():
			stars = int(ts)

	match event_type:
		"vehicle_hijacked":
			post_event("vehicle_hijacked", {"target": object_id if not object_id.is_empty() else "Patrol Cruiser", "corp": corp})
		"civilian_rescued":
			post_event("civilian_rescued", {"target": _pretty_hub(object_id), "corp": corp})
		"convoy_destroyed", "convoy_intercepted":
			post_event("convoy_destroyed", {"target": _pretty_hub(object_id), "corp": corp})
		"heist_completed":
			post_event("heist_completed", {"corp": corp, "target": _pretty_hub(object_id)})
		"state_liberated":
			post_event("state_liberated", {"target": _pretty_hub(object_id), "corp": corp})
		"radio_tower_hacked", "tower_hacked":
			post_event("tower_hacked", {"target": _pretty_hub(object_id), "corp": corp})
		"pursuit_evaded":
			if stars >= 3:
				post_event("pursuit_evaded", {"stars": str(stars), "target": _pretty_hub(object_id), "corp": corp})


func _on_mission_completed(hub_id: String, _mission_id: String, _xp: int, _credits: int) -> void:
	post_event("state_liberated", {"target": _pretty_hub(hub_id), "corp": _corp_for_hub(hub_id)})


func _on_market_crash(ticker: String, _price: float, _message: String) -> void:
	var now_sec := float(Time.get_ticks_msec()) / 1000.0
	var last_t := float(_last_crash_post_time.get(ticker, -999.0))
	if now_sec - last_t < 6.0:
		return
	_last_crash_post_time[ticker] = now_sec
	var delta_val := 15.0
	if _market != null and _market.has_method("get_last_delta_pct"):
		delta_val = absf(float(_market.call("get_last_delta_pct", ticker)))
	post_event("stock_crash", {"corp": ticker, "delta": "%.1f" % maxf(delta_val, 8.0)})


func _pretty_hub(hub_id: String) -> String:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_state_display_name") and not hub_id.is_empty():
		var nm := str(sm.call("get_state_display_name", hub_id))
		if not nm.is_empty():
			return nm
	return hub_id.replace("_", " ").capitalize() if not hub_id.is_empty() else "Sector"


func _corp_for_hub(hub_id: String) -> String:
	if _market != null and _market.has_method("get_corp_for_hub"):
		return str(_market.call("get_corp_for_hub", hub_id))
	return "OMNI"
