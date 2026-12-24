extends CanvasLayer

## T14: In-Game Mod Manager & Pack Validator UI (toggled with M).

var _header_label: Label = null
var _list_box: VBoxContainer = null


func _ready() -> void:
	layer = 21
	visible = false
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mod_manager"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED
	if visible:
		_refresh()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.04, 0.06, 0.1, 0.86)
	add_child(backdrop)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(780, 440)
	panel.position = Vector2(-390, -220)
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	_header_label = Label.new()
	_header_label.text = "MOD MANAGER & PACK VALIDATOR  |  [M] Close"
	_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_header_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 8)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list_box)

	var footer := Label.new()
	footer.text = "Drop community .pck/.zip packs into user://mods/ and restart to load."
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(footer)


func _refresh() -> void:
	if _list_box == null:
		return
	for child in _list_box.get_children():
		child.queue_free()

	var packs: Array = []
	if ModLoader != null and ModLoader.has_method("get_discovered_packs"):
		packs = ModLoader.get_discovered_packs()
	elif ContentRegistry != null and ContentRegistry.get("packs") is Dictionary:
		for pid in (ContentRegistry.packs as Dictionary).keys():
			var m: Dictionary = ContentRegistry.packs[pid]
			packs.append({
				"id": str(pid),
				"name": str(m.get("name", pid)),
				"version": str(m.get("version", "0.0.0")),
				"author": str(m.get("author", "Unknown")),
				"maps": (m.get("maps", []) as Array).size(),
				"biomes": (m.get("biomes", []) as Array).size(),
				"campaigns": (m.get("campaigns", []) as Array).size(),
				"loot_tables": (m.get("loot_tables", []) as Array).size(),
				"status": "VALID" if m.has("id") and m.has("version") else "WARN",
				"enabled": true,
				"locked": str(pid) == "base_campaign",
			})

	for p in packs:
		var info: Dictionary = p
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_list_box.add_child(row)

		var badge := Label.new()
		var status := str(info.get("status", "WARN"))
		badge.text = "[%s]" % status
		badge.modulate = Color(0.45, 1.0, 0.6) if status == "VALID" else Color(1.0, 0.78, 0.25)
		badge.custom_minimum_size = Vector2(72, 0)
		row.add_child(badge)

		var desc := Label.new()
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc.text = "%s (%s) v%s by %s  |  Maps:%d Biomes:%d Campaigns:%d Loot:%d" % [
			str(info.get("name", info.get("id", "?"))),
			str(info.get("id", "?")),
			str(info.get("version", "0.0.0")),
			str(info.get("author", "Unknown")),
			int(info.get("maps", 0)),
			int(info.get("biomes", 0)),
			int(info.get("campaigns", 0)),
			int(info.get("loot_tables", 0)),
		]
		row.add_child(desc)

		var toggle_btn := CheckButton.new()
		var pid := str(info.get("id", ""))
		var locked := bool(info.get("locked", false))
		toggle_btn.button_pressed = bool(info.get("enabled", true))
		toggle_btn.disabled = locked
		toggle_btn.text = "Core" if locked else ("On" if toggle_btn.button_pressed else "Off")
		toggle_btn.toggled.connect(func(pressed: bool) -> void:
			if ModLoader != null and ModLoader.has_method("set_pack_enabled"):
				ModLoader.set_pack_enabled(pid, pressed)
			toggle_btn.text = "On" if pressed else "Off"
		)
		row.add_child(toggle_btn)
