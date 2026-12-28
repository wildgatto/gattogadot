class_name ProceduralSupplyCrate
extends InteractableObject

## T05: Supply crate that pops 2-3 procedural loot drops when looted.
## Extends the generic InteractableObject so the player's interact ray,
## prompts and highlight behaviour are inherited unchanged.

@export var min_drops: int = 2
@export var max_drops: int = 3
@export var drop_scene: PackedScene = preload("res://core/combat/loot_pickup.tscn")

var _spawn_rng := RandomNumberGenerator.new()


func _ready() -> void:
	super._ready()
	_spawn_rng.randomize()


func interact(actor: Node) -> String:
	var msg := super.interact(actor)
	_pop_drops()
	queue_free()
	return msg


func _grant_drops_salvage() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("add_salvage_parts"):
		sm.call("add_salvage_parts", _spawn_rng.randi_range(10, 20))


func _pop_drops() -> void:
	_grant_drops_salvage()
	var lo := maxi(mini(min_drops, max_drops), 0)
	var hi := maxi(min_drops, max_drops)
	if hi <= 0:
		return
	var count := _spawn_rng.randi_range(lo, hi) if hi > lo else lo
	var parent := get_parent() as Node
	if parent == null and get_tree():
		parent = get_tree().current_scene
	if parent == null:
		return
	for i in count:
		var pickup := drop_scene.instantiate() as CoreLootPickup
		if pickup == null:
			continue
		pickup.weapon = ProceduralWeaponGenerator.generate()
		pickup.global_position = global_position + Vector3(
			_spawn_rng.randf_range(-0.9, 0.9),
			0.05,
			_spawn_rng.randf_range(-0.9, 0.9)
		)
		parent.call_deferred("add_child", pickup)