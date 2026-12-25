class_name NpcInteractionBar
extends CanvasLayer

## Sleek bottom-center 3-button interaction card for Ambient & Regional NPCs.
## Displays .jpg portrait, name, profession, IQ Tier badge, dialogue line
## (optionally enhanced by local Ollama banter), and 3 quick buttons:
##   [1] Ask Rumor / Chat
##   [2] Persona Favor / Trade
##   [3] Dismiss [Esc]

signal opened(npc: Node)
signal closed()

const NpcCatalogScript = preload("res://core/npcs/npc_catalog.gd")
const GamepadInputManagerScript = preload("res://core/input/gamepad_input_manager.gd")
const MAX_INTERACT_DISTANCE: float = 8.5

var is_open: bool = false
var _active_npc: Node3D = null
var _archetype: Dictionary = {}

var _panel: PanelContainer = null
var _portrait_rect: TextureRect = null
var _portrait_fallback: Label = null
var _portrait_frame: PanelContainer = null
var _name_lbl: Label = null
var _role_lbl: Label = null
var _iq_badge: Label = null
var _iq_badge_panel: PanelContainer = null
var _dialogue_lbl: Label = null
var _btn_rumor: Button = null
var _btn_favor: Button = null
var _btn_dismiss: Button = null
var _rumor_index: int = 0
var _open_token: int = 0


func _ready() -> void:
	layer = 24
	add_to_group("npc_interaction_bar")
	visible = false
	_build_ui()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.name = "NpcCardPanel"
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -360.0
	_panel.offset_right = 360.0
	_panel.offset_top = -212.0
	_panel.offset_bottom = -28.0

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.14, 0.94)
	sb.border_color = Color(0.22, 0.86, 1.0, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	_panel.add_child(hbox)

	# Portrait frame
	_portrait_frame = PanelContainer.new()
	_portrait_frame.custom_minimum_size = Vector2(116.0, 148.0)
	var pfb := StyleBoxFlat.new()
	pfb.bg_color = Color(0.10, 0.14, 0.22, 1.0)
	pfb.border_color = Color(0.22, 0.86, 1.0, 0.7)
	pfb.set_border_width_all(2)
	pfb.set_corner_radius_all(6)
	pfb.set_content_margin_all(2)
	_portrait_frame.add_theme_stylebox_override("panel", pfb)
	hbox.add_child(_portrait_frame)

	_portrait_rect = TextureRect.new()
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait_rect.custom_minimum_size = Vector2(112.0, 144.0)
	_portrait_frame.add_child(_portrait_rect)

	_portrait_fallback = Label.new()
	_portrait_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_portrait_fallback.add_theme_font_size_override("font_size", 32)
	_portrait_fallback.visible = false
	_portrait_frame.add_child(_portrait_fallback)

	# Right column
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	hbox.add_child(vbox)

	# Header row
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vbox.add_child(hdr)

	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.add_theme_constant_override("separation", 1)
	hdr.add_child(name_col)

	_name_lbl = Label.new()
	_name_lbl.add_theme_font_size_override("font_size", 20)
	_name_lbl.modulate = Color(0.96, 0.98, 1.0)
	name_col.add_child(_name_lbl)

	_role_lbl = Label.new()
	_role_lbl.add_theme_font_size_override("font_size", 13)
	_role_lbl.modulate = Color(0.68, 0.84, 0.96)
	name_col.add_child(_role_lbl)

	_iq_badge_panel = PanelContainer.new()
	var ib := StyleBoxFlat.new()
	ib.bg_color = Color(0.10, 0.20, 0.30, 0.95)
	ib.border_color = Color(0.24, 0.86, 1.0)
	ib.set_border_width_all(1)
	ib.set_corner_radius_all(6)
	ib.set_content_margin_all(6)
	_iq_badge_panel.add_theme_stylebox_override("panel", ib)
	_iq_badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(_iq_badge_panel)

	_iq_badge = Label.new()
	_iq_badge.add_theme_font_size_override("font_size", 13)
	_iq_badge_panel.add_child(_iq_badge)

	# Dialogue text
	_dialogue_lbl = Label.new()
	_dialogue_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dialogue_lbl.add_theme_font_size_override("font_size", 15)
	_dialogue_lbl.modulate = Color(0.92, 0.95, 0.99)
	vbox.add_child(_dialogue_lbl)

	# 3 quick buttons
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_row)

	_btn_rumor = Button.new()
	_btn_rumor.text = "[1] Ask Rumor / Chat"
	_btn_rumor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_rumor.custom_minimum_size = Vector2(0.0, 34.0)
	_btn_rumor.pressed.connect(_on_rumor_pressed)
	btn_row.add_child(_btn_rumor)

	_btn_favor = Button.new()
	_btn_favor.text = "[2] Favor"
	_btn_favor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_favor.custom_minimum_size = Vector2(0.0, 34.0)
	_btn_favor.pressed.connect(_on_favor_pressed)
	btn_row.add_child(_btn_favor)

	_btn_dismiss = Button.new()
	_btn_dismiss.text = "[3] Dismiss [Esc]"
	_btn_dismiss.custom_minimum_size = Vector2(138.0, 34.0)
	_btn_dismiss.pressed.connect(close_bar)
	btn_row.add_child(_btn_dismiss)


func open_for_npc(npc: Node3D) -> void:
	if npc == null or not is_instance_valid(npc):
		return
	var arch_v: Variant = npc.get("archetype")
	if not (arch_v is Dictionary) or (arch_v as Dictionary).is_empty():
		return

	if _active_npc != null and is_instance_valid(_active_npc) and _active_npc.has_method("set_talking"):
		_active_npc.call("set_talking", false)

	_open_token += 1
	_active_npc = npc
	_archetype = (arch_v as Dictionary).duplicate(true)
	_rumor_index = 0
	if _active_npc.has_method("set_talking"):
		_active_npc.call("set_talking", true)

	var npc_id := str(_archetype.get("id", ""))
	var iq_tier := int(_archetype.get("iq_tier", 5))
	var iq_col := NpcCatalogScript.get_iq_badge_color(iq_tier)
	var accent: Color = _archetype.get("accent", Color(0.22, 0.86, 1.0)) as Color

	if _panel != null:
		var psb := _panel.get_theme_stylebox("panel") as StyleBoxFlat
		if psb != null:
			psb.border_color = accent

	if _portrait_frame != null:
		var pfb := _portrait_frame.get_theme_stylebox("panel") as StyleBoxFlat
		if pfb != null:
			pfb.border_color = accent

	var tex := NpcCatalogScript.load_portrait_texture(npc_id)
	if tex != null:
		_portrait_rect.texture = tex
		_portrait_rect.visible = true
		_portrait_fallback.visible = false
	else:
		_portrait_rect.texture = null
		_portrait_rect.visible = false
		_portrait_fallback.visible = true
		_portrait_fallback.text = str(_archetype.get("name", "?")).left(2).to_upper()
		_portrait_fallback.modulate = accent

	_name_lbl.text = str(_archetype.get("name", "Citizen"))
	var role_txt := str(_archetype.get("role", "Local"))
	var cat := str(_archetype.get("category", "profession"))
	if cat == "state":
		var st_arr: Array = _archetype.get("states", [])
		if not st_arr.is_empty():
			role_txt += "  •  %s Local" % "/".join(PackedStringArray(st_arr))
	elif cat == "biome":
		role_txt += "  •  Regional Local"
	_role_lbl.text = role_txt

	_iq_badge.text = "IQ %d/12" % iq_tier
	_iq_badge.modulate = iq_col
	var ib := _iq_badge_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if ib != null:
		ib.border_color = iq_col

	_dialogue_lbl.text = "\"%s\"" % str(_archetype.get("greeting", "Hey there."))
	_btn_favor.text = "[2] %s" % str(_archetype.get("favor_label", "Ask Favor"))

	is_open = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if GamepadInputManagerScript.is_gamepad_active() and _btn_rumor != null:
		_btn_rumor.grab_focus()
	opened.emit(_active_npc)


func close_bar() -> void:
	if not is_open:
		return
	_open_token += 1
	is_open = false
	visible = false
	if _active_npc != null and is_instance_valid(_active_npc) and _active_npc.has_method("set_talking"):
		_active_npc.call("set_talking", false)
	_active_npc = null
	var scene := get_tree().current_scene if get_tree() != null else null
	var other_open := false
	if scene != null and scene.has_method("is_overlay_open"):
		other_open = bool(scene.call("is_overlay_open"))
	if not other_open and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		var code := ke.keycode if ke.keycode != 0 else ke.physical_keycode
		if code == KEY_ESCAPE or code == KEY_3:
			close_bar()
			if get_viewport():
				get_viewport().set_input_as_handled()
		elif code == KEY_1:
			_on_rumor_pressed()
			if get_viewport():
				get_viewport().set_input_as_handled()
		elif code == KEY_2:
			_on_favor_pressed()
			if get_viewport():
				get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not is_open:
		return
	if _active_npc == null or not is_instance_valid(_active_npc):
		close_bar()
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D if get_tree() != null else null
	if player != null and is_instance_valid(player) and player.is_inside_tree():
		if player.global_position.distance_to(_active_npc.global_position) > MAX_INTERACT_DISTANCE:
			close_bar()


func _on_rumor_pressed() -> void:
	if not is_open:
		return
	var rumors: Array = _archetype.get("rumors", [])
	var fallback := str(_archetype.get("greeting", "Stay safe out there."))
	if not rumors.is_empty():
		fallback = str(rumors[_rumor_index % rumors.size()])
		_rumor_index += 1
	_dialogue_lbl.text = "\"%s\"" % fallback

	# Optional live Ollama enhancement (silent fallback if disabled/offline)
	var token := _open_token
	var client := get_tree().get_first_node_in_group("ollama_banter_client") if get_tree() != null else null
	if client != null and client.has_method("is_available") and bool(client.call("is_available")):
		var p_name := str(_archetype.get("name", "Citizen"))
		var p_role := "%s, IQ %d/12" % [str(_archetype.get("role", "Local")), int(_archetype.get("iq_tier", 5))]
		var ctx := "Share a funny local rumor or survival tip about the city's rival megacorps."
		client.call("request_banter", p_name, p_role, ctx, fallback, func(line: String) -> void:
			if is_open and token == _open_token and _dialogue_lbl != null:
				_dialogue_lbl.text = "\"%s\"" % line
		)


func _on_favor_pressed() -> void:
	if not is_open or _active_npc == null or not is_instance_valid(_active_npc):
		return
	var player := get_tree().get_first_node_in_group("player") if get_tree() != null else null
	var mm := get_tree().get_first_node_in_group("mission_manager") if get_tree() != null else null
	var hm := get_tree().get_first_node_in_group("corporate_heat_manager") if get_tree() != null else null
	var result := "Thanks for stopping by!"
	if _active_npc.has_method("perform_favor"):
		result = str(_active_npc.call("perform_favor", player, mm, hm))
	_dialogue_lbl.text = result
	if get_tree() != null:
		var hud := get_tree().get_first_node_in_group("combat_hud")
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "%s: %s" % [str(_archetype.get("name", "NPC")).to_upper(), result], 3.5)
