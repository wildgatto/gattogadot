extends Node3D

## Speed of the cat walking along the path in meters per second.
@export var walk_speed: float = 0.85
## Frequency of the walking gait cycle.
@export var stride_frequency: float = 5.5

@onready var _body: Node3D = $Body
@onready var _head: Node3D = $Body/Head
@onready var _tail_base: Node3D = $Body/TailBase
@onready var _tail_tip: Node3D = $Body/TailBase/TailTip
@onready var _leg_fl: Node3D = $Body/LegFL
@onready var _leg_fr: Node3D = $Body/LegFR
@onready var _leg_bl: Node3D = $Body/LegBL
@onready var _leg_br: Node3D = $Body/LegBR

var _time: float = 0.0


func _process(delta: float) -> void:
	_time += delta * stride_frequency

	# 4-beat feline walking gait (diagonal/lateral phase offsets)
	_leg_fl.rotation.x = sin(_time) * 0.42
	_leg_br.rotation.x = sin(_time + 0.6) * 0.42
	_leg_fr.rotation.x = sin(_time + PI) * 0.42
	_leg_bl.rotation.x = sin(_time + PI + 0.6) * 0.42

	# Subtle body bob and roll
	_body.position.y = 0.24 + abs(sin(_time)) * 0.015
	_body.rotation.z = sin(_time) * 0.03

	# Head stabilization with slight nod
	_head.rotation.x = sin(_time * 2.0) * 0.04
	_head.rotation.y = sin(_time * 0.5) * 0.05

	# Gentle tail sway
	_tail_base.rotation.y = sin(_time * 0.7) * 0.28
	_tail_tip.rotation.y = sin(_time * 0.7 - 0.8) * 0.35
