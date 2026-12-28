class_name EnemyHealthBar3D
extends Node3D

## Reusable 3D overhead HP & Shield gauge for hostile NPCs.
## Renders a crisp dark-glass panel via SubViewport + Sprite3D with:
## - Enemy Name
## - Cyan Shield bar (shown when max_shield > 0)
## - Red/Amber Health bar with white "damage lag" trailing bar
## - Numeric HP readout (e.g. "145 / 200")
## Readable up to 45m, billboarded, and depth-tested against world geometry.

const VIEWPORT_W: int = 280
const VIEWPORT_H: int = 76
const MAX_VISIBILITY_DIST: float = 45.0
const LAG_LERP_SPEED: float = 3.2
const LAG_DELAY_SEC: float = 0.22

var _viewport: SubViewport = null
var _sprite: Sprite3D = null
var _name_label: Label = null
var _hp_text: Label = null
var _shield_bg: ColorRect = null
var _shield_fill: ColorRect = null
var _hp_bg: ColorRect = null
var _hp_lag: ColorRect = null
var _hp_fill: ColorRect = null

var _enemy_name: String = "HOSTILE"
var _accent_color: Color = Color(1.0, 0.32, 0.24)
var _current_hp: float = 100.0
var _max_hp: float = 100.0
var _lag_hp: float = 100.0
var _lag_wait: float = 0.0
var _current_shield: float = 0.0
var _max_shield: float = 0.0
var _built: bool = false
var _last_rendered_name: String = ""
var _last_rendered_hp: float = -1.0
var _last_rendered_max_hp: float = -1.0
var _last_rendered_lag_hp: float = -1.0
var _last_rendered_shield: float = -1.0
var _last_rendered_max_shield: float = -1.0
var _last_rendered_accent: Color = Color(0.0, 0.0, 0.0, 0.0)


func _ready() -> void:
	if not _built:
		_build_ui()
	_refresh_visuals()
	set_process(_lag_hp != _current_hp or _lag_wait > 0.0)


func _build_ui() -> void:
	_built = true
	_viewport = SubViewport.new()
	_viewport.name = "GaugeViewport"
	_viewport.size = Vector2i(VIEWPORT_W, VIEWPORT_H)
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)

	var root := PanelContainer.new()
	root.size = Vector2(VIEWPORT_W, VIEWPORT_H)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.07, 0.12, 0.86)
	bg.border_color = Color(0.85, 0.92, 1.0, 0.45)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(6)
	bg.content_margin_left = 10
	bg.content_margin_right = 10
	bg.content_margin_top = 6
	bg.content_margin_bottom = 6
	root.add_theme_stylebox_override("panel", bg)
	_viewport.add_child(root)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	root.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	_name_label = Label.new()
	_name_label.text = _enemy_name
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.add_theme_font_size_override("font_size", 15)
	_name_label.modulate = Color(0.95, 0.97, 1.0, 1.0)
	_name_label.clip_text = true
	header.add_child(_name_label)

	_hp_text = Label.new()
	_hp_text.text = "100 / 100"
	_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp_text.add_theme_font_size_override("font_size", 14)
	_hp_text.modulate = Color(1.0, 0.92, 0.78, 0.98)
	header.add_child(_hp_text)

	# Shield bar (cyan)
	_shield_bg = ColorRect.new()
	_shield_bg.color = Color(0.05, 0.14, 0.22, 0.92)
	_shield_bg.custom_minimum_size = Vector2(0, 9)
	vbox.add_child(_shield_bg)

	_shield_fill = ColorRect.new()
	_shield_fill.color = Color(0.14, 0.90, 1.0, 0.98)
	_shield_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_shield_fill.anchor_right = 1.0
	_shield_bg.add_child(_shield_fill)

	# Health bar (red/amber) with white damage-lag trailing bar
	_hp_bg = ColorRect.new()
	_hp_bg.color = Color(0.16, 0.05, 0.06, 0.92)
	_hp_bg.custom_minimum_size = Vector2(0, 13)
	vbox.add_child(_hp_bg)

	_hp_lag = ColorRect.new()
	_hp_lag.color = Color(1.0, 1.0, 1.0, 0.92)
	_hp_lag.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_hp_lag.anchor_right = 1.0
	_hp_bg.add_child(_hp_lag)

	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.95, 0.24, 0.20, 0.98)
	_hp_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_hp_fill.anchor_right = 1.0
	_hp_bg.add_child(_hp_fill)

	_sprite = Sprite3D.new()
	_sprite.name = "GaugeSprite"
	_sprite.texture = _viewport.get_texture()
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.no_depth_test = false
	_sprite.pixel_size = 0.0062
	_sprite.visibility_range_end = MAX_VISIBILITY_DIST
	_sprite.visibility_range_end_margin = 5.0
	_sprite.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sprite)


func configure(enemy_name: String, accent: Color = Color(1.0, 0.32, 0.24)) -> void:
	_enemy_name = enemy_name.to_upper()
	_accent_color = accent
	if _name_label != null:
		_name_label.text = _enemy_name
	_refresh_visuals()


func update_vitals(hp: float, max_hp: float, shield: float = 0.0, max_shield: float = 0.0) -> void:
	var prev_hp := _current_hp
	_max_hp = maxf(1.0, max_hp)
	_current_hp = clampf(hp, 0.0, _max_hp)
	_max_shield = maxf(0.0, max_shield)
	_current_shield = clampf(shield, 0.0, _max_shield) if _max_shield > 0.0 else 0.0

	if _current_hp < prev_hp:
		_lag_wait = LAG_DELAY_SEC
	elif _current_hp > _lag_hp:
		_lag_hp = _current_hp

	_refresh_visuals()
	if _lag_hp != _current_hp or _lag_wait > 0.0:
		set_process(true)


func _process(delta: float) -> void:
	if not _built or _hp_lag == null:
		set_process(false)
		return
	if _lag_wait > 0.0:
		_lag_wait = maxf(0.0, _lag_wait - delta)
		return
	if absf(_lag_hp - _current_hp) > 0.25:
		_lag_hp = move_toward(_lag_hp, _current_hp, maxf(_max_hp * 0.65, 25.0) * delta * LAG_LERP_SPEED * 0.4)
		_hp_lag.anchor_right = clampf(_lag_hp / maxf(1.0, _max_hp), 0.0, 1.0)
		_last_rendered_lag_hp = _lag_hp
		if _viewport != null:
			_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif _lag_hp != _current_hp:
		_lag_hp = _current_hp
		_hp_lag.anchor_right = clampf(_current_hp / maxf(1.0, _max_hp), 0.0, 1.0)
		_last_rendered_lag_hp = _lag_hp
		if _viewport != null:
			_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		set_process(false)
	else:
		set_process(false)


func _refresh_visuals() -> void:
	if not _built:
		return
	var changed := (
		_enemy_name != _last_rendered_name
		or not is_equal_approx(_current_hp, _last_rendered_hp)
		or not is_equal_approx(_max_hp, _last_rendered_max_hp)
		or not is_equal_approx(_lag_hp, _last_rendered_lag_hp)
		or not is_equal_approx(_current_shield, _last_rendered_shield)
		or not is_equal_approx(_max_shield, _last_rendered_max_shield)
		or _accent_color != _last_rendered_accent
	)
	if not changed:
		return
	_last_rendered_name = _enemy_name
	_last_rendered_hp = _current_hp
	_last_rendered_max_hp = _max_hp
	_last_rendered_lag_hp = _lag_hp
	_last_rendered_shield = _current_shield
	_last_rendered_max_shield = _max_shield
	_last_rendered_accent = _accent_color

	var hp_ratio := clampf(_current_hp / maxf(1.0, _max_hp), 0.0, 1.0)
	if _name_label != null:
		_name_label.text = _enemy_name
	if _hp_text != null:
		_hp_text.text = "%d / %d" % [int(ceil(_current_hp)), int(ceil(_max_hp))]
	if _hp_fill != null:
		_hp_fill.anchor_right = hp_ratio
		# Red at low HP, Amber at medium, crisp accent/crimson-red at high
		if hp_ratio < 0.35:
			_hp_fill.color = Color(1.0, 0.16, 0.14, 0.98)
		elif hp_ratio < 0.7:
			_hp_fill.color = Color(1.0, 0.62, 0.14, 0.98)
		else:
			_hp_fill.color = _accent_color
	if _hp_lag != null:
		_hp_lag.anchor_right = clampf(_lag_hp / maxf(1.0, _max_hp), hp_ratio, 1.0)
	if _shield_bg != null and _shield_fill != null:
		var has_shield := _max_shield > 0.0
		_shield_bg.visible = has_shield
		if has_shield:
			_shield_fill.anchor_right = clampf(_current_shield / maxf(1.0, _max_shield), 0.0, 1.0)
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
