class_name VideoCutscenePlayer
extends CanvasLayer

## Modular full-screen .ogv (VideoStreamTheora) cutscene player.
## Layer 100, PROCESS_MODE_ALWAYS.
## Features:
## - Black letterbox backdrop + aspect-preserving centered VideoStreamPlayer
## - Dynamic comic-styled State Liberation Stamp Overlay (for 100% completions)
## - Bottom-right [SPACE / ESC] Skip hint
## - Safe Music-bus ducking/muting, gameplay pause, and guaranteed restoration
## - Priority resolver for state 100% celebrations:
##   1) cutscene_state_<state_code>.ogv
##   2) cutscene_state_<biome>.ogv
##   3) In-engine 3-landmark flyby reel fallback via CutsceneDirector

signal cutscene_started(cutscene_id: String)
signal cutscene_finished(cutscene_id: String)

const VIDEO_DIR: String = "res://packs/base_campaign/assets/video"
const MUSIC_BUS_NAME: String = "Music"
const VALID_BIOMES: Array[String] = ["desert", "mountain", "bayou", "coastal", "plains", "metro"]

# Complete explicit mapping of all 50 US state codes -> 1 of 6 biome keys.
const STATE_TO_BIOME: Dictionary = {
	# desert (4)
	"AZ": "desert", "NM": "desert", "NV": "desert", "UT": "desert",
	# mountain (8)
	"CO": "mountain", "ID": "mountain", "MT": "mountain", "WY": "mountain",
	"AK": "mountain", "WV": "mountain", "VT": "mountain", "NH": "mountain",
	# bayou (5)
	"LA": "bayou", "MS": "bayou", "AR": "bayou", "AL": "bayou", "SC": "bayou",
	# coastal (12)
	"FL": "coastal", "GA": "coastal", "NC": "coastal", "VA": "coastal",
	"MD": "coastal", "DE": "coastal", "ME": "coastal", "RI": "coastal",
	"HI": "coastal", "CA": "coastal", "OR": "coastal", "WA": "coastal",
	# plains (15)
	"KS": "plains", "NE": "plains", "ND": "plains", "SD": "plains",
	"OK": "plains", "TX": "plains", "IA": "plains", "MO": "plains",
	"MN": "plains", "WI": "plains", "IN": "plains", "KY": "plains",
	"TN": "plains", "OH": "plains", "MI": "plains",
	# metro (6)
	"NY": "metro", "NJ": "metro", "PA": "metro", "CT": "metro",
	"MA": "metro", "IL": "metro",
}

var is_playing: bool = false
var active_cutscene_id: String = ""

var _video_player: VideoStreamPlayer = null
var _stamp_root: Control = null
var _stamp_title: Label = null
var _stamp_details: Label = null
var _skip_label: Label = null

var _prev_paused: bool = false
var _prev_mouse_mode: int = Input.MOUSE_MODE_CAPTURED
var _prev_music_muted: bool = false
var _prev_music_db: float = 0.0
var _did_capture_audio_state: bool = false
var _did_capture_pause_state: bool = false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("video_cutscene_player")
	_build_ui()
	visible = false


func _exit_tree() -> void:
	if is_playing:
		stop_cutscene(false)
	else:
		_restore_runtime_state()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	# Full-screen black letterbox backdrop
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color.BLACK
	root.add_child(backdrop)

	# Centered aspect-preserving video container
	var aspect := AspectRatioContainer.new()
	aspect.set_anchors_preset(Control.PRESET_FULL_RECT)
	aspect.ratio = 16.0 / 9.0
	aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	aspect.alignment_horizontal = AspectRatioContainer.ALIGNMENT_CENTER
	aspect.alignment_vertical = AspectRatioContainer.ALIGNMENT_CENTER
	root.add_child(aspect)

	_video_player = VideoStreamPlayer.new()
	_video_player.name = "VideoStreamPlayer"
	_video_player.expand = true
	_video_player.autoplay = false
	_video_player.finished.connect(_on_video_finished)
	aspect.add_child(_video_player)

	# Dynamic comic-styled State Liberation Stamp Overlay (top + bottom banners)
	_stamp_root = Control.new()
	_stamp_root.name = "StateLiberationStampOverlay"
	_stamp_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stamp_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp_root.visible = false
	root.add_child(_stamp_root)

	var top_banner := PanelContainer.new()
	top_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_banner.offset_left = 40.0
	top_banner.offset_right = -40.0
	top_banner.offset_top = 26.0
	top_banner.offset_bottom = 112.0
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.05, 0.10, 0.18, 0.90)
	tsb.border_color = Color(1.0, 0.84, 0.22, 0.96)
	tsb.set_border_width_all(3)
	tsb.set_corner_radius_all(6)
	tsb.set_content_margin_all(12)
	top_banner.add_theme_stylebox_override("panel", tsb)
	_stamp_root.add_child(top_banner)

	_stamp_title = Label.new()
	_stamp_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stamp_title.add_theme_font_size_override("font_size", 34)
	_stamp_title.add_theme_constant_override("outline_size", 6)
	_stamp_title.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.05, 1.0))
	_stamp_title.modulate = Color(1.0, 0.90, 0.28)
	top_banner.add_child(_stamp_title)

	var bottom_banner := PanelContainer.new()
	bottom_banner.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_banner.offset_left = 60.0
	bottom_banner.offset_right = -240.0
	bottom_banner.offset_top = -94.0
	bottom_banner.offset_bottom = -24.0
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.04, 0.08, 0.15, 0.88)
	bsb.border_color = Color(0.18, 0.94, 1.0, 0.92)
	bsb.set_border_width_all(2)
	bsb.set_corner_radius_all(6)
	bsb.set_content_margin_all(10)
	bottom_banner.add_theme_stylebox_override("panel", bsb)
	_stamp_root.add_child(bottom_banner)

	_stamp_details = Label.new()
	_stamp_details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_details.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stamp_details.add_theme_font_size_override("font_size", 18)
	_stamp_details.add_theme_constant_override("outline_size", 4)
	_stamp_details.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.05, 1.0))
	_stamp_details.modulate = Color(0.90, 0.98, 1.0)
	bottom_banner.add_child(_stamp_details)

	# Bottom-right skip prompt
	_skip_label = Label.new()
	_skip_label.text = "[SPACE / ESC] Skip"
	_skip_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_label.offset_left = -220.0
	_skip_label.offset_right = -24.0
	_skip_label.offset_top = -54.0
	_skip_label.offset_bottom = -22.0
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_label.add_theme_font_size_override("font_size", 16)
	_skip_label.add_theme_constant_override("outline_size", 4)
	_skip_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_skip_label.modulate = Color(0.96, 0.98, 1.0, 0.92)
	root.add_child(_skip_label)


func _input(event: InputEvent) -> void:
	if not is_playing:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
			if code == KEY_SPACE or code == KEY_ESCAPE:
				stop_cutscene(true)
				if get_viewport() != null:
					get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Static Resolvers & Discovery
# ---------------------------------------------------------------------------

static func get_biome_for_state(state_code: String) -> String:
	var code := state_code.to_upper().strip_edges()
	return str(STATE_TO_BIOME.get(code, "plains"))


static func get_unmapped_states(state_codes: Array[String]) -> Array[String]:
	var missing: Array[String] = []
	for sc in state_codes:
		var code := sc.to_upper().strip_edges()
		if not STATE_TO_BIOME.has(code) or not (str(STATE_TO_BIOME[code]) in VALID_BIOMES):
			missing.append(code)
	return missing


static func _normalize_video_path(filename_or_path: String) -> String:
	var clean := filename_or_path.strip_edges()
	if clean.is_empty():
		return ""
	if clean.begins_with("res://"):
		return clean
	return VIDEO_DIR.path_join(clean)


static func has_video(filename_or_path: String) -> bool:
	var path := _normalize_video_path(filename_or_path)
	if path.is_empty():
		return false
	return ResourceLoader.exists(path)


static func list_available_videos() -> Array[String]:
	var found: Array[String] = []
	var da := DirAccess.open(VIDEO_DIR)
	if da == null:
		da = DirAccess.open(ProjectSettings.globalize_path(VIDEO_DIR))
	if da == null:
		return found
	da.list_dir_begin()
	var fname := da.get_next()
	while not fname.is_empty():
		if not da.current_is_dir() and fname.to_lower().ends_with(".ogv"):
			found.append(fname)
		fname = da.get_next()
	da.list_dir_end()
	found.sort()
	return found


static func resolve_state_100_video(state_code: String) -> Dictionary:
	var code := state_code.to_lower().strip_edges()
	var biome := get_biome_for_state(state_code)
	var state_path := VIDEO_DIR.path_join("cutscene_state_%s.ogv" % code)
	if not code.is_empty() and ResourceLoader.exists(state_path):
		return {"priority": 1, "path": state_path, "biome": biome}
	var biome_path := VIDEO_DIR.path_join("cutscene_state_%s.ogv" % biome)
	if ResourceLoader.exists(biome_path):
		return {"priority": 2, "path": biome_path, "biome": biome}
	return {"priority": 3, "path": "", "biome": biome}


# ---------------------------------------------------------------------------
# Playback API
# ---------------------------------------------------------------------------

func play_named_video(filename_or_path: String, cutscene_id: String = "", mark_played: bool = false, stamp_data: Dictionary = {}) -> bool:
	var path := _normalize_video_path(filename_or_path)
	var cid := cutscene_id if not cutscene_id.is_empty() else filename_or_path.get_file().get_basename()
	return play_video(cid, path, mark_played, stamp_data)


func play_video(cutscene_id: String, res_path: String, mark_played: bool = false, stamp_data: Dictionary = {}) -> bool:
	if res_path.is_empty() or not ResourceLoader.exists(res_path):
		return false
	var stream_res := ResourceLoader.load(res_path)
	var theora := stream_res as VideoStreamTheora
	if theora == null and stream_res is VideoStream:
		# Graceful fallback if imported as generic VideoStream subtype
		pass
	elif theora == null:
		return false

	if is_playing:
		stop_cutscene(false)

	var sm := get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if mark_played and sm != null and sm.has_method("mark_cutscene_played"):
		sm.call("mark_cutscene_played", cutscene_id)

	is_playing = true
	active_cutscene_id = cutscene_id
	_capture_and_suspend_runtime()
	_apply_stamp_overlay(stamp_data)

	visible = true
	if _video_player != null:
		_video_player.stream = stream_res as VideoStream
		_video_player.play()
	cutscene_started.emit(cutscene_id)
	return true


func play_state_100_celebration(state_code: String, state_name: String, landmark_positions: Array[Vector3], stats: Dictionary = {}) -> String:
	var stamp := {
		"state_name": state_name if not state_name.is_empty() else state_code.to_upper(),
		"landmarks_saved": int(stats.get("landmarks_saved", 3)),
		"landmarks_total": int(stats.get("landmarks_total", 3)),
		"governor_defeated": bool(stats.get("governor_defeated", true)),
		"president_label": str(stats.get("president_label", "")),
	}
	var resolved := resolve_state_100_video(state_code)
	var prio := int(resolved.get("priority", 3))
	var path := str(resolved.get("path", ""))
	if prio in [1, 2] and not path.is_empty():
		var cid := "state_100_%s" % state_code.to_lower()
		if play_video(cid, path, false, stamp):
			return "video_p%d" % prio

	# Priority 3: In-engine 3-landmark flyby reel fallback
	if is_inside_tree():
		var cd := get_tree().get_first_node_in_group("cutscene_director")
		if cd != null and cd.has_method("play_state_3_landmark_flyby"):
			cd.call("play_state_3_landmark_flyby", landmark_positions, stamp["state_name"], stamp)
			return "flyby_p3"
	return "none"


func stop_cutscene(emit_signal_flag: bool = true) -> void:
	if _video_player != null and _video_player.is_playing():
		_video_player.stop()
	var finished_id := active_cutscene_id
	var was_playing := is_playing
	is_playing = false
	active_cutscene_id = ""
	visible = false
	if _stamp_root != null:
		_stamp_root.visible = false
	_restore_runtime_state()
	if was_playing and emit_signal_flag:
		cutscene_finished.emit(finished_id)


func _on_video_finished() -> void:
	stop_cutscene(true)


func _apply_stamp_overlay(stamp_data: Dictionary) -> void:
	if _stamp_root == null:
		return
	if stamp_data.is_empty():
		_stamp_root.visible = false
		return
	var sname := str(stamp_data.get("state_name", "STATE")).to_upper()
	var saved := int(stamp_data.get("landmarks_saved", 3))
	var total := int(stamp_data.get("landmarks_total", 3))
	var gov_done := bool(stamp_data.get("governor_defeated", true))
	var pres := str(stamp_data.get("president_label", "")).strip_edges()

	if _stamp_title != null:
		_stamp_title.text = "%s — 100%% LIBERATED!" % sname
	var parts: Array[String] = ["Landmarks Defended: %d/%d" % [saved, total]]
	if gov_done:
		parts.append("Governor Defeated")
	if not pres.is_empty():
		parts.append("Unlocked: %s" % pres)
	if _stamp_details != null:
		_stamp_details.text = "   |   ".join(parts)
	_stamp_root.visible = true


func _capture_and_suspend_runtime() -> void:
	if is_inside_tree() and not _did_capture_pause_state:
		_prev_paused = get_tree().paused
		_prev_mouse_mode = Input.mouse_mode
		_did_capture_pause_state = true
		get_tree().paused = true
	if DisplayServer.get_name() != "headless" and not _did_capture_audio_state:
		var bus_idx := AudioServer.get_bus_index(MUSIC_BUS_NAME)
		if bus_idx != -1:
			_prev_music_muted = AudioServer.is_bus_mute(bus_idx)
			_prev_music_db = AudioServer.get_bus_volume_db(bus_idx)
			AudioServer.set_bus_mute(bus_idx, true)
			_did_capture_audio_state = true


func _restore_runtime_state() -> void:
	Engine.time_scale = 1.0
	if DisplayServer.get_name() != "headless" and _did_capture_audio_state:
		var bus_idx := AudioServer.get_bus_index(MUSIC_BUS_NAME)
		if bus_idx != -1:
			AudioServer.set_bus_mute(bus_idx, _prev_music_muted)
			AudioServer.set_bus_volume_db(bus_idx, _prev_music_db)
		_did_capture_audio_state = false
	if is_inside_tree() and _did_capture_pause_state:
		get_tree().paused = _prev_paused
		Input.mouse_mode = _prev_mouse_mode
		_did_capture_pause_state = false
