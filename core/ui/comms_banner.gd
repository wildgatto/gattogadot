class_name CommsBanner
extends CanvasLayer

## Corner Radio/PA Comms HUD banner with speaker name, faction accent bar,
## animated waveform bars, subtitle text, transmission queue, and WAV playback.
## Checks both vo/vo_bosses/ and vo/ folders, falling back gracefully to subtitles-only.

const VO_BOSSES_DIR: String = "res://packs/base_campaign/assets/audio/vo/vo_bosses/"
const VO_DIR: String = "res://packs/base_campaign/assets/audio/vo/"

const FACTION_COLORS: Dictionary = {
	"omnisynergy": Color(1.0, 0.56, 0.14),
	"vektorcore": Color(0.18, 0.88, 1.0),
	"nullforge": Color(1.0, 0.24, 0.36),
	"harvester": Color(1.0, 0.18, 0.22),
	"default": Color(0.24, 0.90, 1.0),
}

const CORP_PA_DATA: Dictionary = {
	"omnisynergy": {
		"speaker": "OMNISYNERGY PA",
		"file": "vo_corp_omnisynergy_pa.wav",
		"subtitle": "Attention citizens: OmniSynergy compliance drones are active in this sector.",
	},
	"vektorcore": {
		"speaker": "VEKTORCORE PA",
		"file": "vo_corp_vektorcore_pa.wav",
		"subtitle": "VektorCore recon grid online. Unauthorized transit will be intercepted.",
	},
	"nullforge": {
		"speaker": "NULLFORGE PA",
		"file": "vo_corp_nullforge_pa.wav",
		"subtitle": "NullForge ordnance perimeter locked. Remain clear of artillery corridors.",
	},
}

const HARVESTER_VO_FILES: Array[String] = [
	"vo_harvester_01_scrapper.wav",
	"vo_harvester_02_broker.wav",
	"vo_harvester_03_warden.wav",
	"vo_harvester_04_siren.wav",
	"vo_harvester_05_foundry.wav",
	"vo_harvester_06_mirage.wav",
	"vo_harvester_07_sovereign.wav",
	"vo_harvester_08_apex.wav",
]

var _panel: PanelContainer = null
var _accent_bar: ColorRect = null
var _speaker_label: Label = null
var _subtitle_label: Label = null
var _waveform_bars: Array[ColorRect] = []
var _audio_player: AudioStreamPlayer = null

var _queue: Array[Dictionary] = []
var _active: bool = false
var _timer: float = 0.0
var _wave_time: float = 0.0
var _played_corp_states: Dictionary = {}


func _ready() -> void:
	layer = 16
	add_to_group("comms_banner")
	_build_ui()
	_audio_player = AudioStreamPlayer.new()
	_audio_player.bus = "Voice" if AudioServer.get_bus_index("Voice") != -1 else "Master"
	add_child(_audio_player)


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "CommsPanel"
	_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_panel.position = Vector2(-420.0, 178.0)
	_panel.custom_minimum_size = Vector2(360.0, 74.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.14, 0.88)
	style.border_color = Color(0.24, 0.90, 1.0, 0.72)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	_panel.add_child(hbox)

	_accent_bar = ColorRect.new()
	_accent_bar.custom_minimum_size = Vector2(5.0, 52.0)
	_accent_bar.color = FACTION_COLORS["default"]
	hbox.add_child(_accent_bar)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	_speaker_label = Label.new()
	_speaker_label.add_theme_font_size_override("font_size", 12)
	_speaker_label.modulate = Color(0.95, 0.98, 1.0)
	_speaker_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_speaker_label)

	var wave_box := HBoxContainer.new()
	wave_box.add_theme_constant_override("separation", 2)
	wave_box.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.add_child(wave_box)

	for _i in range(6):
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(3.0, 12.0)
		bar.color = FACTION_COLORS["default"]
		wave_box.add_child(bar)
		_waveform_bars.append(bar)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 11)
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.modulate = Color(0.86, 0.90, 0.96)
	vbox.add_child(_subtitle_label)

	_panel.visible = false


func queue_transmission(speaker: String, subtitle: String, wav_filename: String = "", faction: String = "default", duration: float = 4.2) -> void:
	_queue.append({
		"speaker": speaker,
		"subtitle": subtitle,
		"file": wav_filename,
		"faction": faction.to_lower(),
		"duration": maxf(duration, 1.5),
	})
	if not _active:
		_play_next()


func play_corp_pa(corp_name: String, state_id: String = "") -> void:
	var key := corp_name.to_lower()
	var corp_key := "omnisynergy"
	if "null" in key:
		corp_key = "nullforge"
	elif "vektor" in key:
		corp_key = "vektorcore"
	elif "omni" in key:
		corp_key = "omnisynergy"
	var once_key := "%s:%s" % [state_id.to_lower(), corp_key]
	if not state_id.is_empty():
		if _played_corp_states.has(once_key):
			return
		_played_corp_states[once_key] = true
	var info: Dictionary = CORP_PA_DATA.get(corp_key, CORP_PA_DATA["omnisynergy"])
	queue_transmission(str(info["speaker"]), str(info["subtitle"]), str(info["file"]), corp_key, 4.8)


func play_harvester_vo(tier: int, harvester_name: String = "") -> void:
	var idx := clampi(tier - 1, 0, HARVESTER_VO_FILES.size() - 1)
	var fname := HARVESTER_VO_FILES[idx]
	var speaker := harvester_name if not harvester_name.is_empty() else ("EVIL AI HARVESTER T%d" % tier)
	queue_transmission(speaker, "Harvester Tier %d online. Sector extraction authorized." % tier, fname, "harvester", 4.5)


func _resolve_vo_path(wav_filename: String) -> String:
	if wav_filename.is_empty():
		return ""
	var boss_path := VO_BOSSES_DIR + wav_filename
	if ResourceLoader.exists(boss_path):
		return boss_path
	var root_path := VO_DIR + wav_filename
	if ResourceLoader.exists(root_path):
		return root_path
	return ""


func _play_next() -> void:
	if _queue.is_empty():
		_active = false
		if _panel != null:
			var hide_tw := create_tween()
			hide_tw.tween_property(_panel, "position:x", -420.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			hide_tw.tween_callback(func() -> void:
				if not _active and _panel != null:
					_panel.visible = false
			)
		return

	var item: Dictionary = _queue.pop_front()
	_active = true
	_timer = float(item["duration"])
	var fac := str(item["faction"])
	var accent: Color = FACTION_COLORS.get(fac, FACTION_COLORS["default"])
	if _accent_bar != null:
		_accent_bar.color = accent
	for bar in _waveform_bars:
		bar.color = accent
	if _speaker_label != null:
		_speaker_label.text = str(item["speaker"])
		_speaker_label.modulate = accent.lerp(Color.WHITE, 0.35)
	if _subtitle_label != null:
		_subtitle_label.text = str(item["subtitle"])
	if _panel != null:
		_panel.visible = true
		var show_tw := create_tween()
		show_tw.tween_property(_panel, "position:x", 18.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var path := _resolve_vo_path(str(item["file"]))
	if not path.is_empty() and DisplayServer.get_name() != "headless" and _audio_player != null:
		var stream := load(path) as AudioStream
		if stream != null:
			_audio_player.stop()
			_audio_player.stream = stream
			_audio_player.play()
			if stream.get_length() > 0.5:
				_timer = maxf(_timer, stream.get_length() + 0.3)


func _process(delta: float) -> void:
	if not _active:
		return
	_wave_time += delta * 12.0
	for i in range(_waveform_bars.size()):
		var h := 4.0 + absf(sin(_wave_time + float(i) * 0.9)) * 12.0
		_waveform_bars[i].custom_minimum_size.y = h
	_timer -= delta
	if _timer <= 0.0:
		_play_next()
