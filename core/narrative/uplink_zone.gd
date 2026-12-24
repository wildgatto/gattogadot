class_name UplinkZone
extends Area3D

## Mission Engine v2: Glowing cylindrical hold-zone broadcast ring.
## Standing inside fills upload progress (hold_seconds); leaving pauses it.
## Emits SignalBus.objective_event("hold_zone", zone_id, tags, self) on completion.

signal progress_changed(ratio: float)
signal completed(zone_id: String)

@export var zone_id: String = "uplink_alpha"
@export var hold_seconds: float = 20.0
@export var radius: float = 6.0
@export var ring_color: Color = Color(0.15, 0.9, 1.0)
@export var tags: PackedStringArray = PackedStringArray(["uplink"])

var _elapsed: float = 0.0
var _player_inside: bool = false
var _finished: bool = false
var _ring_mesh: MeshInstance3D = null


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_build_visual()


func _exit_tree() -> void:
	if body_entered.is_connected(_on_body_entered):
		body_entered.disconnect(_on_body_entered)
	if body_exited.is_connected(_on_body_exited):
		body_exited.disconnect(_on_body_exited)


func _build_visual() -> void:
	var shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape == null:
		shape = CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = radius
		cyl.height = 4.0
		shape.shape = cyl
		shape.position = Vector3(0.0, 2.0, 0.0)
		add_child(shape)

	_ring_mesh = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.25
	_ring_mesh.mesh = mesh
	_ring_mesh.position = Vector3(0.0, 0.125, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(ring_color.r, ring_color.g, ring_color.b, 0.35)
	mat.emission_enabled = true
	mat.emission = ring_color
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mesh.material_override = mat
	add_child(_ring_mesh)


func _physics_process(delta: float) -> void:
	if _finished or not _player_inside:
		return
	_elapsed = minf(hold_seconds, _elapsed + delta)
	var ratio := _elapsed / maxf(0.1, hold_seconds)
	progress_changed.emit(ratio)
	if _elapsed >= hold_seconds:
		_finished = true
		completed.emit(zone_id)
		if SignalBus != null:
			SignalBus.objective_event.emit("hold_zone", zone_id, tags, self)
		if _ring_mesh != null:
			var mat := _ring_mesh.material_override as StandardMaterial3D
			if mat != null:
				mat.emission = Color(0.2, 1.0, 0.4)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		_player_inside = true


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group("player"):
		_player_inside = false
