extends Node3D

@export var loop_walk: bool = true

@onready var _path_follow: PathFollow3D = $WalkPath/PathFollow3D
@onready var _cat: Node3D = $WalkPath/PathFollow3D/Cat


func _process(delta: float) -> void:
	var speed: float = _cat.get("walk_speed") if _cat.get("walk_speed") != null else 0.85
	_path_follow.progress += speed * delta
	if loop_walk and _path_follow.progress_ratio >= 1.0:
		_path_follow.progress_ratio = 0.0
