extends Node3D

@onready var player: CharacterBody3D = $Player
@onready var weapon_controller: WeaponController = $Player/Head/Camera3D/WeaponController
@onready var prompt_label: Label = $ArenaHUD/PromptLabel
@onready var vitals_label: Label = $ArenaHUD/VitalsLabel
@onready var weapon_label: Label = $ArenaHUD/WeaponLabel
@onready var toast_label: Label = $ArenaHUD/ToastLabel
@onready var crosshair: Label = $ArenaHUD/Crosshair

var _current_weapon: WeaponData = null
var _ammo: int = 0
var _max_ammo: int = 0
var _reloading: bool = false
var _hitmarker_timer: float = 0.0


func _ready() -> void:
	if player:
		player.interaction_prompt_changed.connect(_on_prompt_changed)
		player.interaction_triggered.connect(_on_interaction_triggered)
		player.player_stats_changed.connect(_on_vitals_changed)
	if weapon_controller:
		weapon_controller.weapon_changed.connect(_on_weapon_changed)
		weapon_controller.ammo_changed.connect(_on_ammo_changed)
		weapon_controller.hit_confirmed.connect(_on_hit_confirmed)
		var w := weapon_controller.get_active_weapon()
		if w:
			_on_weapon_changed(w, weapon_controller.active_slot, w.magazine_size, w.magazine_size)


func _process(delta: float) -> void:
	if _hitmarker_timer > 0.0:
		_hitmarker_timer -= delta
		if _hitmarker_timer <= 0.0 and crosshair:
			crosshair.text = "+"
			crosshair.modulate = Color.WHITE


func _on_prompt_changed(text: String) -> void:
	prompt_label.text = text


func _on_interaction_triggered(_target: Node, message: String) -> void:
	toast_label.text = message


func _on_vitals_changed(hp: float, max_hp: float, shield: float, max_shield: float) -> void:
	vitals_label.text = "SHIELD: %d / %d\nHP: %d / %d" % [
		int(ceil(shield)), int(ceil(max_shield)), int(ceil(hp)), int(ceil(max_hp))
	]


func _on_weapon_changed(weapon: WeaponData, _slot: int, ammo: int, max_ammo: int) -> void:
	_current_weapon = weapon
	_ammo = ammo
	_max_ammo = max_ammo
	_reloading = false
	_refresh_weapon_label()


func _on_ammo_changed(ammo: int, max_ammo: int, reloading: bool) -> void:
	_ammo = ammo
	_max_ammo = max_ammo
	_reloading = reloading
	_refresh_weapon_label()


func _on_hit_confirmed(is_crit: bool, is_kill: bool) -> void:
	_hitmarker_timer = 0.14
	if crosshair:
		crosshair.text = "X"
		if is_kill:
			crosshair.modulate = Color(1.0, 0.25, 0.2)
		elif is_crit:
			crosshair.modulate = Color(1.0, 0.9, 0.15)
		else:
			crosshair.modulate = Color(1.0, 1.0, 1.0)


func _refresh_weapon_label() -> void:
	if _current_weapon == null:
		weapon_label.text = "No Weapon"
		return
	var r := WeaponData.get_rarity_name(_current_weapon.rarity)
	var elem := WeaponData.get_element_name(_current_weapon.element)
	var ammo_str := "RELOADING..." if _reloading else "%d / %d" % [_ammo, _max_ammo]
	weapon_label.text = "[%s] %s (%s)\n%s  |  AMMO: %s" % [
		r, _current_weapon.display_name, elem, _current_weapon.manufacturer, ammo_str
	]
	weapon_label.modulate = WeaponData.get_rarity_color(_current_weapon.rarity)
