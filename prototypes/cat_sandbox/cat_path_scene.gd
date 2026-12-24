extends Node3D

@onready var _photo_camera: Camera3D = $PhotoCamera
@onready var _cat: CharacterBody3D = $Cat

var _using_follow_cam: bool = true


func _ready() -> void:
	_update_cameras()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB or event.keycode == KEY_C:
			_using_follow_cam = not _using_follow_cam
			_update_cameras()


func _update_cameras() -> void:
	if _using_follow_cam and _cat.has_node("CameraPivot/SpringArm3D/Camera3D"):
		_cat.follow_camera.current = true
	else:
		_photo_camera.current = true
