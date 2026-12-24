class_name WorkbenchUI
extends CanvasLayer

## M5 Phase 5C: Interactive weapon part-swapping workbench UI (toggle with B).

@onready var _panel: Control = get_node_or_null("%Panel") as Control
@onready var _summary_label: Label = get_node_or_null("%SummaryLabel") as Label
@onready var _parts_label: Label = get_node_or_null("%PartsLabel") as Label

var workbench: WeaponWorkbench = null
var handle_hotkey_internally: bool = true


func _ready() -> void:
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not handle_hotkey_internally:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_B:
		visible = not visible
		refresh()


func bind_workbench(wb: WeaponWorkbench) -> void:
	workbench = wb
	refresh()


func refresh() -> void:
	if workbench == null:
		return
	if _summary_label:
		_summary_label.text = "WEAPON WORKBENCH  |  SALVAGED PARTS: %d" % workbench.get_total_part_count()
	if _parts_label:
		var lines: Array[String] = []
		for slot_id in WeaponWorkbench.PART_SLOTS:
			var count: int = (workbench.salvaged_parts.get(slot_id, []) as Array).size()
			lines.append("• %s: %d" % [slot_id.to_upper(), count])
		_parts_label.text = "\n".join(lines)
