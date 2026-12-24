class_name ClimbableLadder
extends Area3D

## Reusable climbable ladder trigger volume for terrain/structure GLBs.
## Attach to an Area3D with a CollisionShape3D spanning the climbable face.

@export var climb_speed_up: float = 5.8
@export var climb_speed_down: float = 4.5
@export var kick_off_speed: float = 7.2
@export var kick_off_up_velocity: float = 5.2


func _ready() -> void:
	add_to_group("climbable_ladders")
	if collision_mask == 0:
		collision_mask = 1
	monitoring = true
