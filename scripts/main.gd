extends Node3D

@onready var player: CharacterBody3D = $Player
@onready var hud: CanvasLayer = $HUD


func _ready() -> void:
	player.interaction_prompt_changed.connect(hud.set_prompt)
	player.interaction_triggered.connect(_on_interaction_triggered)


func _on_interaction_triggered(_target: Node, message: String) -> void:
	hud.show_log(message)
