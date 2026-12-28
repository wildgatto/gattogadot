class_name PartnerSquadManager
extends Node

## Manages the player's active partner squadmate and F1/F2/F3 tactical commands.

signal partner_swapped(archetype: String)
signal tactical_command_issued(label: String)

const AVAILABLE_PARTNERS: Array[String] = [
	"aegis_bruiser",
	"patchwork_medic",
	"ghost_spotter",
]

var active_partner: PartnerUnit = null
var active_archetype: String = "aegis_bruiser"
var owner_node: Node3D = null


func deploy_partner(archetype: String, owner: Node3D) -> PartnerUnit:
	if archetype not in AVAILABLE_PARTNERS:
		archetype = AVAILABLE_PARTNERS[0]
	owner_node = owner
	active_archetype = archetype
	if active_partner != null and is_instance_valid(active_partner):
		active_partner.queue_free()

	var unit := PartnerUnit.new()
	unit.archetype = archetype
	unit.owner_node = owner
	unit.command_changed.connect(func(label: String) -> void:
		tactical_command_issued.emit(label)
	)
	if owner != null and owner.get_parent() != null:
		owner.get_parent().add_child(unit)
		unit.global_position = owner.global_position + Vector3(-2.6, 0.0, 2.2)
	else:
		add_child(unit)
	active_partner = unit
	partner_swapped.emit(archetype)
	return unit


func issue_follow() -> void:
	if active_partner != null and is_instance_valid(active_partner):
		active_partner.set_command(PartnerUnit.Command.FOLLOW)


func issue_focus_target(target: Node3D) -> void:
	if active_partner != null and is_instance_valid(active_partner):
		active_partner.set_command(PartnerUnit.Command.FOCUS_TARGET, target)


func issue_hold_position() -> void:
	if active_partner != null and is_instance_valid(active_partner):
		active_partner.set_command(PartnerUnit.Command.HOLD_POSITION, null, active_partner.global_position)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := event as InputEventKey
	match key.keycode:
		KEY_F1:
			issue_follow()
		KEY_F2:
			issue_focus_target(null)
		KEY_F3:
			issue_hold_position()
