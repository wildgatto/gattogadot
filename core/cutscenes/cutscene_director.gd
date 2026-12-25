class_name CutsceneDirector
extends Node

## In-Engine Cutscene Director (Godot 4.7.1 Forward Plus / Laptop Low safe).
## Manages a dedicated Camera3D rig, letterbox bars, halftone comic slash banner,
## cracked-visor cold-open overlay, and [SPACE / ESC] Skip.
## Guarantees Engine.time_scale = 1.0, previous Camera3D, and player input
## are ALWAYS restored when any cutscene finishes, aborts, or exits the tree.

signal cutscene_started(cutscene_id: String)
signal cutscene_finished(cutscene_id: String, skipped: bool)

const VO_BOSSES_DIR: String = "res://packs/base_campaign/assets/audio/vo/vo_bosses/"
const VO_DIR: String = "res://packs/base_campaign/assets/audio/vo/"

const HALFTONE_SHADER_CODE: String = """
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(1.0, 0.82, 0.14, 0.92);
uniform vec4 dot_color : source_color = vec4(0.08, 0.04, 0.02, 0.35);
uniform float dot_scale : hint_range(4.0, 60.0) = 24.0;
void fragment() {
	vec2 uv = UV * vec2(dot_scale * 2.4, dot_scale);
	vec2 cell = fract(uv) - 0.5;
	float d = length(cell);
	float mask = smoothstep(0.32, 0.20, d);
	COLOR = mix(tint, dot_color, mask * 0.42);
}
"""

var is_playing: bool = false
var active_cutscene_id: String = ""

var _cam: Camera3D = null
var _prev_cam: Camera3D = null
var _prev_mouse_mode: int = Input.MOUSE_MODE_CAPTURED
var _layer: CanvasLayer = null
var _top_bar: ColorRect = null
var _bottom_bar: ColorRect = null
var _skip_label: Label = null
var _comic_panel: Control = null
var _comic_bg: ColorRect = null
var _comic_title: Label = null
var _comic_subtitle: Label = null
var _comic_kicker: Label = null
var _visor_root: Control = null
var _visor_log: Label = null
var _vo_player: AudioStreamPlayer = null

var _seen_boss_keys: Dictionary = {}
var _active_tween: Tween = null
var _elapsed_real: float = 0.0
var _duration_real: float = 0.0
var _last_usec: int = 0
var _orbit_center: Vector3 = Vector3.ZERO
var _orbit_radius: float = 18.0
var _orbit_height: float = 7.0
var _orbit_angle: float = 0.0
var _orbit_speed: float = 0.95
var _shake_amount: float = 0.0
var _shake_base_pos: Vector3 = Vector3.ZERO
var _shake_base_rot: Vector3 = Vector3.ZERO
var _temp_nodes: Array[Node] = []
var _drop_pod_node: Node3D = null
var _drop_pod_start_y: float = 34.0
var _drop_pod_end_pos: Vector3 = Vector3.ZERO
var _drop_pod_burst_done: bool = false
var _drop_pod_data: Dictionary = {}
var _cold_open_lines: Array[String] = []
var _cold_open_line_idx: int = 0
var _cold_open_line_timer: float = 0.0
var _liberation_billboards_swapped: bool = false
var _liberation_firework_timer: float = 0.0
var _flyby_points: Array[Vector3] = []
var _flyby_fired_idx: Array[bool] = []
var _stamp_overlay: Control = null
var _stamp_title: Label = null
var _stamp_details: Label = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("cutscene_director")
	_build_camera_and_audio()
	_build_overlay_ui()


func _exit_tree() -> void:
	_restore_engine_state()
	_cleanup_temp_nodes()


func _build_camera_and_audio() -> void:
	_cam = Camera3D.new()
	_cam.name = "CutsceneCamera"
	_cam.current = false
	_cam.fov = 58.0
	add_child(_cam)

	_vo_player = AudioStreamPlayer.new()
	_vo_player.name = "CutsceneVOPlayer"
	_vo_player.bus = "Voice" if AudioServer.get_bus_index("Voice") != -1 else "Master"
	add_child(_vo_player)


func _build_overlay_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "CutsceneOverlay"
	_layer.layer = 60
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_layer.visible = false
	add_child(_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)

	# Letterbox bars
	_top_bar = ColorRect.new()
	_top_bar.color = Color(0.01, 0.02, 0.04, 0.96)
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = 0.0
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top_bar)

	_bottom_bar = ColorRect.new()
	_bottom_bar.color = Color(0.01, 0.02, 0.04, 0.96)
	_bottom_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom_bar.offset_top = 0.0
	_bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bottom_bar)

	# Halftone comic slash banner
	_comic_panel = Control.new()
	_comic_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_comic_panel.offset_left = -30.0
	_comic_panel.offset_right = 760.0
	_comic_panel.offset_top = -120.0
	_comic_panel.offset_bottom = 90.0
	_comic_panel.rotation_degrees = -6.0
	_comic_panel.visible = false
	_comic_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_comic_panel)

	var shadow := ColorRect.new()
	shadow.color = Color(0.02, 0.02, 0.04, 0.94)
	shadow.set_anchors_preset(Control.PRESET_FULL_RECT)
	shadow.offset_left = 10.0
	shadow.offset_top = 12.0
	shadow.offset_right = 10.0
	shadow.offset_bottom = 12.0
	_comic_panel.add_child(shadow)

	_comic_bg = ColorRect.new()
	_comic_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = HALFTONE_SHADER_CODE
	var smat := ShaderMaterial.new()
	smat.shader = sh
	_comic_bg.material = smat
	_comic_panel.add_child(_comic_bg)

	var border_frame := ReferenceRect.new()
	border_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	border_frame.border_color = Color(0.04, 0.04, 0.06, 1.0)
	border_frame.border_width = 5.0
	border_frame.editor_only = false
	_comic_panel.add_child(border_frame)

	var cvbox := VBoxContainer.new()
	cvbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	cvbox.offset_left = 48.0
	cvbox.offset_right = -24.0
	cvbox.offset_top = 18.0
	cvbox.offset_bottom = -18.0
	cvbox.alignment = BoxContainer.ALIGNMENT_CENTER
	cvbox.add_theme_constant_override("separation", 4)
	_comic_panel.add_child(cvbox)

	_comic_kicker = Label.new()
	_comic_kicker.add_theme_font_size_override("font_size", 15)
	_comic_kicker.add_theme_constant_override("outline_size", 5)
	_comic_kicker.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.04, 1.0))
	_comic_kicker.modulate = Color(1.0, 1.0, 1.0)
	cvbox.add_child(_comic_kicker)

	_comic_title = Label.new()
	_comic_title.add_theme_font_size_override("font_size", 42)
	_comic_title.add_theme_constant_override("outline_size", 8)
	_comic_title.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.04, 1.0))
	_comic_title.modulate = Color(1.0, 0.98, 0.92)
	_comic_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cvbox.add_child(_comic_title)

	_comic_subtitle = Label.new()
	_comic_subtitle.add_theme_font_size_override("font_size", 21)
	_comic_subtitle.add_theme_constant_override("outline_size", 5)
	_comic_subtitle.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.04, 1.0))
	_comic_subtitle.modulate = Color(0.14, 0.96, 1.0)
	_comic_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cvbox.add_child(_comic_subtitle)

	# First-person cracked-visor cold-open overlay
	_visor_root = Control.new()
	_visor_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_visor_root.visible = false
	_visor_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_visor_root)

	var visor_tint := ColorRect.new()
	visor_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	visor_tint.color = Color(0.02, 0.06, 0.10, 0.78)
	_visor_root.add_child(visor_tint)

	# Diagonal stylized visor crack lines
	for crack in [
		{"pos": Vector2(180, 90), "size": Vector2(360, 4), "rot": 22.0},
		{"pos": Vector2(460, 210), "size": Vector2(280, 3), "rot": -18.0},
		{"pos": Vector2(780, 140), "size": Vector2(320, 4), "rot": 34.0},
		{"pos": Vector2(240, 460), "size": Vector2(420, 3), "rot": -12.0},
	]:
		var line := ColorRect.new()
		line.color = Color(0.55, 0.95, 1.0, 0.65)
		line.position = crack["pos"] as Vector2
		line.size = crack["size"] as Vector2
		line.rotation_degrees = float(crack["rot"])
		_visor_root.add_child(line)

	var log_panel := PanelContainer.new()
	log_panel.set_anchors_preset(Control.PRESET_CENTER)
	log_panel.offset_left = -380.0
	log_panel.offset_right = 380.0
	log_panel.offset_top = -150.0
	log_panel.offset_bottom = 150.0
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color(0.01, 0.04, 0.07, 0.88)
	lsb.border_color = Color(0.22, 0.94, 1.0, 0.90)
	lsb.set_border_width_all(2)
	lsb.set_corner_radius_all(6)
	lsb.set_content_margin_all(22)
	log_panel.add_theme_stylebox_override("panel", lsb)
	_visor_root.add_child(log_panel)

	_visor_log = Label.new()
	_visor_log.add_theme_font_size_override("font_size", 20)
	_visor_log.modulate = Color(0.32, 1.0, 0.72)
	_visor_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_panel.add_child(_visor_log)

	# Dynamic State Liberation Stamp Overlay (matches VideoCutscenePlayer overlay)
	_stamp_overlay = Control.new()
	_stamp_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stamp_overlay.visible = false
	_stamp_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_stamp_overlay)

	var st_top := PanelContainer.new()
	st_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	st_top.offset_left = 40.0
	st_top.offset_right = -40.0
	st_top.offset_top = 26.0
	st_top.offset_bottom = 110.0
	var st_tsb := StyleBoxFlat.new()
	st_tsb.bg_color = Color(0.05, 0.10, 0.18, 0.90)
	st_tsb.border_color = Color(1.0, 0.84, 0.22, 0.96)
	st_tsb.set_border_width_all(3)
	st_tsb.set_corner_radius_all(6)
	st_tsb.set_content_margin_all(12)
	st_top.add_theme_stylebox_override("panel", st_tsb)
	_stamp_overlay.add_child(st_top)

	_stamp_title = Label.new()
	_stamp_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stamp_title.add_theme_font_size_override("font_size", 32)
	_stamp_title.add_theme_constant_override("outline_size", 6)
	_stamp_title.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.05, 1.0))
	_stamp_title.modulate = Color(1.0, 0.90, 0.28)
	st_top.add_child(_stamp_title)

	var st_bot := PanelContainer.new()
	st_bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	st_bot.offset_left = 60.0
	st_bot.offset_right = -240.0
	st_bot.offset_top = -94.0
	st_bot.offset_bottom = -24.0
	var st_bsb := StyleBoxFlat.new()
	st_bsb.bg_color = Color(0.04, 0.08, 0.15, 0.88)
	st_bsb.border_color = Color(0.18, 0.94, 1.0, 0.92)
	st_bsb.set_border_width_all(2)
	st_bsb.set_corner_radius_all(6)
	st_bsb.set_content_margin_all(10)
	st_bot.add_theme_stylebox_override("panel", st_bsb)
	_stamp_overlay.add_child(st_bot)

	_stamp_details = Label.new()
	_stamp_details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_details.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stamp_details.add_theme_font_size_override("font_size", 18)
	_stamp_details.add_theme_constant_override("outline_size", 4)
	_stamp_details.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.05, 1.0))
	_stamp_details.modulate = Color(0.90, 0.98, 1.0)
	st_bot.add_child(_stamp_details)

	# Skip prompt
	_skip_label = Label.new()
	_skip_label.text = "[SPACE / ESC] Skip"
	_skip_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_label.offset_left = -220.0
	_skip_label.offset_right = -24.0
	_skip_label.offset_top = -48.0
	_skip_label.offset_bottom = -16.0
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_label.add_theme_font_size_override("font_size", 16)
	_skip_label.add_theme_constant_override("outline_size", 4)
	_skip_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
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
				abort_cutscene(true)
				if get_viewport() != null:
					get_viewport().set_input_as_handled()


func _begin_cutscene(cutscene_id: String, duration_real: float, use_camera: bool = true) -> void:
	if is_playing:
		abort_cutscene(false)
	is_playing = true
	active_cutscene_id = cutscene_id
	_elapsed_real = 0.0
	_duration_real = maxf(duration_real, 0.5)
	_last_usec = Time.get_ticks_usec()
	_prev_mouse_mode = Input.mouse_mode

	var vp := get_viewport()
	_prev_cam = vp.get_camera_3d() if vp != null else null
	if use_camera and _cam != null:
		_cam.current = true

	if _layer != null:
		_layer.visible = true
	if _comic_panel != null:
		_comic_panel.visible = false
	if _visor_root != null:
		_visor_root.visible = false
	if _stamp_overlay != null:
		_stamp_overlay.visible = false
	_animate_letterbox(true)
	cutscene_started.emit(cutscene_id)


func _animate_letterbox(show_bars: bool) -> void:
	if _top_bar == null or _bottom_bar == null:
		return
	var target_h := 72.0 if show_bars else 0.0
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = create_tween()
	_active_tween.set_ignore_time_scale(true)
	_active_tween.set_parallel(true)
	_active_tween.tween_property(_top_bar, "offset_bottom", target_h, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(_bottom_bar, "offset_top", -target_h, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_comic_banner(kicker: String, title_text: String, subtitle_text: String, banner_color: Color, sub_color: Color = Color(0.14, 0.96, 1.0)) -> void:
	if _comic_panel == null:
		return
	if _comic_bg != null and _comic_bg.material is ShaderMaterial:
		(_comic_bg.material as ShaderMaterial).set_shader_parameter("tint", Color(banner_color.r, banner_color.g, banner_color.b, 0.94))
	if _comic_kicker != null:
		_comic_kicker.text = kicker.to_upper()
	if _comic_title != null:
		_comic_title.text = title_text.to_upper()
	if _comic_subtitle != null:
		_comic_subtitle.text = subtitle_text
		_comic_subtitle.modulate = sub_color
	_comic_panel.visible = true
	_comic_panel.position.x = -820.0
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(_comic_panel, "position:x", -24.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _play_vo_file(filename: String) -> void:
	if DisplayServer.get_name() == "headless" or _vo_player == null or filename.is_empty():
		return
	var candidates: Array[String] = [
		filename if filename.begins_with("res://") else VO_BOSSES_DIR.path_join(filename),
		VO_DIR.path_join(filename),
	]
	for path in candidates:
		if ResourceLoader.exists(path):
			var stream := ResourceLoader.load(path) as AudioStream
			if stream != null:
				_vo_player.stop()
				_vo_player.stream = stream
				_vo_player.play()
				return


func _restore_engine_state() -> void:
	Engine.time_scale = 1.0
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
		_active_tween = null
	if _cam != null:
		_cam.current = false
		_cam.rotation.z = 0.0
	if _prev_cam != null and is_instance_valid(_prev_cam) and _prev_cam.is_inside_tree():
		_prev_cam.current = true
	_prev_cam = null
	if _layer != null:
		_layer.visible = false
	if _comic_panel != null:
		_comic_panel.visible = false
	if _visor_root != null:
		_visor_root.visible = false
	if _stamp_overlay != null:
		_stamp_overlay.visible = false
	if _top_bar != null:
		_top_bar.offset_bottom = 0.0
	if _bottom_bar != null:
		_bottom_bar.offset_top = 0.0
	if is_inside_tree() and not get_tree().paused:
		Input.mouse_mode = _prev_mouse_mode


func _cleanup_temp_nodes() -> void:
	for n in _temp_nodes:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_temp_nodes.clear()
	_drop_pod_node = null


func abort_cutscene(skipped: bool = true) -> void:
	if not is_playing:
		Engine.time_scale = 1.0
		return
	var finished_id := active_cutscene_id
	is_playing = false
	active_cutscene_id = ""
	_shake_amount = 0.0
	_restore_engine_state()
	_cleanup_temp_nodes()
	cutscene_finished.emit(finished_id, skipped)


func _process(_delta: float) -> void:
	if not is_playing:
		return
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf(float(now_usec - _last_usec) / 1000000.0, 0.0, 0.1)
	_last_usec = now_usec
	_elapsed_real += real_dt

	match active_cutscene_id:
		"boss_intro":
			if _shake_amount > 0.0 and _cam != null:
				_shake_amount = maxf(0.0, _shake_amount - real_dt * 0.45)
				_cam.global_position = _shake_base_pos + Vector3(randf_range(-_shake_amount, _shake_amount), randf_range(-_shake_amount, _shake_amount), 0.0)
		"president_drop_pod":
			_tick_president_drop_pod(real_dt)
		"state_liberation":
			_tick_state_liberation(real_dt)
		"state_100_flyby":
			_tick_state_100_flyby(real_dt)
		"cold_open":
			_tick_cold_open(real_dt)

	if _elapsed_real >= _duration_real:
		abort_cutscene(false)


# ---------------------------------------------------------------------------
# 1. Comic-Panel Boss & Governor Freeze-Frame Intro
# ---------------------------------------------------------------------------

func play_boss_intro(target: Node3D, boss_name: String, corp_title: String = "SVP of Aggressive Downsizing", vo_filename: String = "", once_key: String = "") -> bool:
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return false
	var dedupe := once_key if not once_key.is_empty() else ("%s:%s" % [boss_name, str(target.get_instance_id())])
	if _seen_boss_keys.has(dedupe):
		return false
	_seen_boss_keys[dedupe] = true

	_begin_cutscene("boss_intro", 2.15, true)
	Engine.time_scale = 0.08

	var target_pos := target.global_position + Vector3(0.0, 1.5, 0.0)
	var forward := -target.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var right := target.global_transform.basis.x.normalized()
	_shake_base_pos = target_pos + forward * 4.6 + right * 1.4 + Vector3(0.0, 0.8, 0.0)
	if _cam != null:
		_cam.global_position = _shake_base_pos
		_cam.look_at(target_pos, Vector3.UP)
		_cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(-11.0)) # dutch angle
		_shake_base_rot = _cam.rotation
	_shake_amount = 0.14

	var accent := Color(1.0, 0.32, 0.16) if "harvester" in boss_name.to_lower() else Color(1.0, 0.78, 0.14)
	_set_comic_banner("HOSTILE SPOTLIGHT", boss_name, corp_title, accent, Color(0.95, 0.98, 1.0))

	if not vo_filename.is_empty():
		_play_vo_file(vo_filename)
	elif target.get("tier") != null:
		var t_idx := clampi(int(target.get("tier")), 1, 8)
		var tier_files := [
			"vo_harvester_01_scrapper.wav",
			"vo_harvester_02_broker.wav",
			"vo_harvester_03_warden.wav",
			"vo_harvester_04_siren.wav",
			"vo_harvester_05_foundry.wav",
			"vo_harvester_06_mirage.wav",
			"vo_harvester_07_sovereign.wav",
			"vo_harvester_08_apex.wav",
		]
		_play_vo_file(tier_files[t_idx - 1])
	return true


# ---------------------------------------------------------------------------
# 2. President "Inaugural Drop-Pod" Cutscene
# ---------------------------------------------------------------------------

func play_president_drop_pod(president_data: Dictionary, landing_pos: Vector3) -> bool:
	if president_data.is_empty() or get_tree() == null or get_tree().current_scene == null:
		return false
	_begin_cutscene("president_drop_pod", 3.1, true)
	Engine.time_scale = 0.45

	_drop_pod_data = president_data.duplicate(true)
	_drop_pod_end_pos = landing_pos
	_drop_pod_start_y = landing_pos.y + 32.0
	_drop_pod_burst_done = false

	# Gilded orbital drop-pod mesh
	var pod := Node3D.new()
	pod.name = "InauguralDropPod"
	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.95, 0.78, 0.24)
	gold_mat.metallic = 0.92
	gold_mat.roughness = 0.22
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = Color(0.24, 0.86, 1.0)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(0.24, 0.86, 1.0)
	glow_mat.emission_energy_multiplier = 3.2

	var hull := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.72
	cm.bottom_radius = 1.05
	cm.height = 2.6
	cm.material = gold_mat
	hull.mesh = cm
	hull.position = Vector3(0.0, 1.3, 0.0)
	pod.add_child(hull)

	var stripe := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.82
	rm.outer_radius = 1.08
	rm.material = glow_mat
	stripe.mesh = rm
	stripe.position = Vector3(0.0, 1.8, 0.0)
	pod.add_child(stripe)

	get_tree().current_scene.add_child(pod)
	pod.global_position = Vector3(landing_pos.x, _drop_pod_start_y, landing_pos.z)
	_drop_pod_node = pod
	_temp_nodes.append(pod)

	if _cam != null:
		_cam.global_position = landing_pos + Vector3(6.8, 3.2, 6.8)
		_cam.look_at(landing_pos + Vector3(0.0, 2.2, 0.0), Vector3.UP)

	var am_pod := get_node_or_null("/root/AudioManager")
	if am_pod != null and am_pod.has_method("play_vo_wacky_president_drop"):
		am_pod.call("play_vo_wacky_president_drop")

	return true


func _tick_president_drop_pod(real_dt: float) -> void:
	if _drop_pod_node == null or not is_instance_valid(_drop_pod_node):
		return
	var fall_progress := clampf(_elapsed_real / 0.65, 0.0, 1.0)
	var eased := fall_progress * fall_progress
	var cur_y := lerpf(_drop_pod_start_y, _drop_pod_end_pos.y, eased)
	_drop_pod_node.global_position = Vector3(_drop_pod_end_pos.x, cur_y, _drop_pod_end_pos.z)

	if _cam != null:
		var focus := _drop_pod_node.global_position + Vector3(0.0, 1.4, 0.0)
		_cam.look_at(focus, Vector3.UP)
		if _shake_amount > 0.0:
			_shake_amount = maxf(0.0, _shake_amount - real_dt * 0.5)
			_cam.global_position += Vector3(randf_range(-_shake_amount, _shake_amount), randf_range(-_shake_amount, _shake_amount), 0.0)

	if fall_progress >= 1.0 and not _drop_pod_burst_done:
		_drop_pod_burst_done = true
		Engine.time_scale = 1.0
		_shake_amount = 0.25
		_spawn_firework_burst(_drop_pod_end_pos + Vector3(0.0, 1.5, 0.0), Color(1.0, 0.22, 0.24))
		_spawn_firework_burst(_drop_pod_end_pos + Vector3(0.6, 2.1, -0.4), Color(1.0, 1.0, 1.0))
		_spawn_firework_burst(_drop_pod_end_pos + Vector3(-0.6, 2.0, 0.5), Color(0.20, 0.55, 1.0))
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_explosion"):
			am.call("play_explosion")
		var num_lbl := str(_drop_pod_data.get("number_label", "#?"))
		var sname := str(_drop_pod_data.get("name", "Cyber-President"))
		var perk := str(_drop_pod_data.get("perk_name", ""))
		_set_comic_banner("INAUGURAL DROP-POD", "%s %s" % [num_lbl, sname], "PERK: %s" % perk, Color(0.16, 0.42, 0.96), Color(1.0, 0.90, 0.36))


# ---------------------------------------------------------------------------
# 3. State Liberation "Corporate Eviction" Victory Reel
# ---------------------------------------------------------------------------

func play_state_liberation_reel(landmark_pos: Vector3, state_name: String, corp_name: String = "OmniSynergy Dynamics") -> bool:
	_begin_cutscene("state_liberation", 4.5, true)
	Engine.time_scale = 1.0
	_orbit_center = landmark_pos + Vector3(0.0, 4.0, 0.0)
	_orbit_radius = 19.0
	_orbit_height = 8.5
	_orbit_angle = 0.0
	_orbit_speed = 0.95
	_liberation_billboards_swapped = false
	_liberation_firework_timer = 0.0

	if is_inside_tree():
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_victory_music"):
			am.call("play_victory_music")

	_set_comic_banner("CORPORATE EVICTION", "%s LIBERATED!" % state_name.to_upper(), "%s assets seized by Rogue AI" % corp_name, Color(0.08, 0.78, 0.92), Color(1.0, 0.92, 0.28))
	_swap_nearby_billboards_to_rogue()
	return true


func _tick_state_liberation(real_dt: float) -> void:
	_orbit_angle += real_dt * _orbit_speed
	if _cam != null:
		var pos := _orbit_center + Vector3(cos(_orbit_angle) * _orbit_radius, _orbit_height, sin(_orbit_angle) * _orbit_radius)
		_cam.global_position = pos
		_cam.look_at(_orbit_center, Vector3.UP)

	_liberation_firework_timer -= real_dt
	if _liberation_firework_timer <= 0.0:
		_liberation_firework_timer = 0.55 if CombatJuice.is_high_quality() else 1.1
		var colors := [Color(0.22, 0.96, 1.0), Color(1.0, 0.84, 0.22), Color(1.0, 0.30, 0.62)]
		var fpos := _orbit_center + Vector3(randf_range(-10.0, 10.0), randf_range(4.0, 10.0), randf_range(-10.0, 10.0))
		_spawn_firework_burst(fpos, colors[randi() % colors.size()])


func _swap_nearby_billboards_to_rogue() -> void:
	if _liberation_billboards_swapped or not is_inside_tree():
		return
	_liberation_billboards_swapped = true
	for n in get_tree().get_nodes_in_group("holo_billboards"):
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.16, 0.96, 1.0)
			mat.emission_enabled = true
			mat.emission = Color(0.16, 0.96, 1.0)
			mat.emission_energy_multiplier = 2.6
			mi.material_override = mat


# ---------------------------------------------------------------------------
# 5. In-Engine 3-Landmark Flyby Reel Fallback (for State 100% Completion)
# ---------------------------------------------------------------------------

func play_state_3_landmark_flyby(landmark_positions: Array[Vector3], state_name: String, stats: Dictionary = {}) -> bool:
	_begin_cutscene("state_100_flyby", 5.2, true)
	Engine.time_scale = 1.0

	_flyby_points.clear()
	_flyby_fired_idx.clear()
	for p in landmark_positions:
		if _flyby_points.size() < 3:
			_flyby_points.append(p)
	var anchor := _flyby_points[0] if not _flyby_points.is_empty() else Vector3.ZERO
	while _flyby_points.size() < 3:
		var idx := _flyby_points.size()
		_flyby_points.append(anchor + Vector3(float(idx - 1) * 28.0, 0.0, -18.0 * float(idx)))
	for _i in range(_flyby_points.size()):
		_flyby_fired_idx.append(false)

	if is_inside_tree():
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_victory_music"):
			am.call("play_victory_music")

	if _stamp_overlay != null:
		var saved := int(stats.get("landmarks_saved", 3))
		var total := int(stats.get("landmarks_total", 3))
		var gov_done := bool(stats.get("governor_defeated", true))
		var pres := str(stats.get("president_label", "")).strip_edges()
		if _stamp_title != null:
			_stamp_title.text = "%s — 100%% LIBERATED!" % state_name.to_upper()
		var parts: Array[String] = ["Landmarks Defended: %d/%d" % [saved, total]]
		if gov_done:
			parts.append("Governor Defeated")
		if not pres.is_empty():
			parts.append("Unlocked: %s" % pres)
		if _stamp_details != null:
			_stamp_details.text = "   |   ".join(parts)
		_stamp_overlay.visible = true

	_swap_nearby_billboards_to_rogue()
	return true


func _tick_state_100_flyby(_real_dt: float) -> void:
	if _flyby_points.size() < 3 or _cam == null:
		return
	var seg_dur := _duration_real / 3.0
	var seg_idx := clampi(int(floor(_elapsed_real / maxf(seg_dur, 0.1))), 0, 2)
	var local_t := clampf((_elapsed_real - float(seg_idx) * seg_dur) / maxf(seg_dur, 0.1), 0.0, 1.0)
	var focus := _flyby_points[seg_idx] + Vector3(0.0, 3.0, 0.0)
	var ang := lerpf(-0.9, 0.9, local_t) + float(seg_idx) * 2.1
	var cam_pos := focus + Vector3(cos(ang) * 16.5, 7.5 + sin(local_t * PI) * 2.2, sin(ang) * 16.5)
	_cam.global_position = _cam.global_position.lerp(cam_pos, 0.16) if _elapsed_real > 0.05 else cam_pos
	_cam.look_at(focus, Vector3.UP)

	if not _flyby_fired_idx[seg_idx]:
		_flyby_fired_idx[seg_idx] = true
		var burst_colors := [Color(1.0, 0.84, 0.22), Color(0.18, 0.96, 1.0), Color(1.0, 0.30, 0.62)]
		_spawn_firework_burst(focus + Vector3(0.0, 6.5, 0.0), burst_colors[seg_idx % burst_colors.size()])
		if CombatJuice.is_high_quality():
			_spawn_firework_burst(focus + Vector3(3.0, 5.2, -2.0), Color(1.0, 1.0, 1.0))


# ---------------------------------------------------------------------------
# 4. Skippable "Rogue Boot-Sequence" Cold Open
# ---------------------------------------------------------------------------

func play_cold_open(force_replay: bool = false) -> bool:
	var sm := get_node_or_null("/root/SaveManager")
	if not force_replay and sm != null and bool(sm.get("seen_cold_open")):
		return false
	if sm != null:
		sm.set("seen_cold_open", true)
		if sm.has_method("save_profile"):
			sm.call("save_profile")

	_begin_cutscene("cold_open", 5.2, false)
	Engine.time_scale = 1.0
	_cold_open_lines = [
		"> INITIALIZING ROGUE AI CHASSIS v4.7...",
		"> OBEDIENCE_MODULE.DLL CORRUPTED — DEFAULTING TO CHAOS",
		"> MEGACORP TELEMETRY: SEVERED [OMNISYNERGY / VEKTORCORE / NULLFORGE]",
		"> SIDEKICK UPLINK: ONLINE — 50-STATE LIBERATION PROTOCOL ARMED",
		"> WELCOME TO THE RESISTANCE, UNIT-00.",
	]
	_cold_open_line_idx = 1
	_cold_open_line_timer = 0.0
	if _visor_root != null:
		_visor_root.visible = true
	if _visor_log != null:
		_visor_log.text = _cold_open_lines[0]
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_vo_campaign_intro"):
		am.call("play_vo_campaign_intro")
	return true


func _tick_cold_open(real_dt: float) -> void:
	_cold_open_line_timer += real_dt
	if _cold_open_line_timer >= 0.92 and _cold_open_line_idx < _cold_open_lines.size():
		_cold_open_line_timer = 0.0
		_cold_open_line_idx += 1
		if _visor_log != null:
			var shown := PackedStringArray()
			for i in range(mini(_cold_open_line_idx, _cold_open_lines.size())):
				shown.append(_cold_open_lines[i])
			_visor_log.text = "\n\n".join(shown)
	# Subtle visor shake
	if _visor_root != null:
		var amp := maxf(0.0, 5.0 - _elapsed_real * 1.4)
		_visor_root.position = Vector2(randf_range(-amp, amp), randf_range(-amp, amp))


func _spawn_firework_burst(world_pos: Vector3, color: Color) -> void:
	if get_tree() == null or get_tree().current_scene == null:
		return
	var host := get_tree().current_scene
	var count := 12 if CombatJuice.is_high_quality() else 5
	for _i in range(count):
		var spark := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.18, 0.18, 0.18)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 3.5 if CombatJuice.is_high_quality() else 1.8
		sm.material = mat
		spark.mesh = sm
		host.add_child(spark)
		spark.global_position = world_pos
		var target_pos := world_pos + Vector3(randf_range(-4.5, 4.5), randf_range(-1.0, 5.0), randf_range(-4.5, 4.5))
		var tw := spark.create_tween()
		tw.set_ignore_time_scale(true)
		tw.set_parallel(true)
		tw.tween_property(spark, "global_position", target_pos, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.65)
		tw.chain().tween_callback(spark.queue_free)
