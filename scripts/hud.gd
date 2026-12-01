extends CanvasLayer

@onready var prompt_label: Label = $PromptLabel
@onready var log_label: Label = $LogLabel
@onready var clear_timer: Timer = $ClearTimer


func _ready() -> void:
	prompt_label.text = ""
	log_label.text = "WASD: Move | Shift: Sprint | E: Interact | Esc: Toggle Mouse"
	clear_timer.timeout.connect(_on_clear_timer_timeout)


func set_prompt(text: String) -> void:
	prompt_label.text = text


func show_log(message: String) -> void:
	log_label.text = message
	clear_timer.start(4.0)


func _on_clear_timer_timeout() -> void:
	log_label.text = ""
