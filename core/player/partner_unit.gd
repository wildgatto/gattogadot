class_name PartnerUnit
extends CharacterBody3D

## AI-controlled squadmate supporting 3 archetypes:
## - aegis_bruiser: frontline shield tank with auto-revive
## - patchwork_medic: hovering support bot clearing debuffs & restoring shield
## - ghost_spotter: flanker applying +50% crit-marker damage tags

signal command_changed(command: String)
signal ability_triggered(archetype: String, detail: String)

enum Command { FOLLOW, FOCUS_TARGET, HOLD_POSITION }

const ARCHETYPE_COLORS: Dictionary = {
	"aegis_bruiser": Color(0.24, 0.68, 1.0),
	"patchwork_medic": Color(0.22, 0.95, 0.65),
	"ghost_spotter": Color(0.95, 0.42, 1.0),
}

@export var archetype: String = "aegis_bruiser"
@export var max_shield: float = 180.0
var shield: float = 180.0
var current_command: int = Command.FOLLOW
var hold_position: Vector3 = Vector3.ZERO
var focus_target: Node3D = null
var owner_node: Node3D = null
var _ability_timer: float = 2.0


func _ready() -> void:
	add_to_group("partner_units")
	add_to_group("player_allied")
	shield = max_shield
	_build_silhouette()


func _build_silhouette() -> void:
	var model_path := "res://packs/base_campaign/assets/models/partners/%s.glb" % archetype
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed != null:
			add_child(packed.instantiate())
			return

	var col: Color = ARCHETYPE_COLORS.get(archetype, Color(0.3, 0.8, 1.0))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.4

	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.45 if archetype == "aegis_bruiser" else 0.30
	cap.height = 1.6 if archetype == "aegis_bruiser" else 1.15
	body.mesh = cap
	body.material_override = mat
	body.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(body)


func set_command(cmd: int, target: Node3D = null, pos: Vector3 = Vector3.ZERO) -> void:
	current_command = cmd
	match cmd:
		Command.FOLLOW:
			focus_target = null
			command_changed.emit("FOLLOW ME")
		Command.FOCUS_TARGET:
			focus_target = target
			command_changed.emit("FOCUS TARGET")
		Command.HOLD_POSITION:
			hold_position = pos if pos != Vector3.ZERO else global_position
			command_changed.emit("HOLD POSITION")


func restore_shield(amount: float) -> void:
	shield = minf(max_shield, shield + amount)


func _physics_process(delta: float) -> void:
	match current_command:
		Command.FOLLOW:
			if owner_node != null and is_instance_valid(owner_node):
				var goal := owner_node.global_position + Vector3(-2.6, 0.0, 2.2)
				global_position = global_position.lerp(goal, clampf(delta * 5.0, 0.0, 1.0))
		Command.FOCUS_TARGET:
			if focus_target != null and is_instance_valid(focus_target):
				var goal := focus_target.global_position + Vector3(0.0, 0.0, 3.5)
				global_position = global_position.lerp(goal, clampf(delta * 5.5, 0.0, 1.0))
		Command.HOLD_POSITION:
			global_position = global_position.lerp(hold_position, clampf(delta * 4.0, 0.0, 1.0))

	_ability_timer -= delta
	if _ability_timer <= 0.0:
		_ability_timer = 5.0
		_run_archetype_ability()


func _run_archetype_ability() -> void:
	match archetype:
		"aegis_bruiser":
			ability_triggered.emit(archetype, "Aggro Taunt Pulse")
		"patchwork_medic":
			if owner_node != null and is_instance_valid(owner_node) and owner_node.has_method("restore_shield_and_health"):
				owner_node.call("restore_shield_and_health", 25.0, 10.0)
			ability_triggered.emit(archetype, "Shield-Boost Beam")
		"ghost_spotter":
			if focus_target != null and is_instance_valid(focus_target):
				focus_target.set_meta("crit_marked_mult", 1.5)
				ability_triggered.emit(archetype, "Crit Marker (+50% dmg)")
