class_name EncoreTerminal
extends InteractableObject

## T09: Replayable Boss Arena ("Simulation Encore" Kiosk).
## Respawns corp_juggernaut_boss.tscn on demand with escalating threat level
## and boosted Legendary/Epic loot drop odds—no scene reload required.

const BOSS_SCENE: PackedScene = preload("res://packs/base_campaign/enemies/corp_juggernaut_boss.tscn")

@export var spawn_offset: Vector3 = Vector3(0.0, 0.2, -10.0)
var encore_tier: int = 0
var _active_boss: Node3D = null


func _ready() -> void:
	object_id = "encore_terminal"
	tags = PackedStringArray(["terminal", "encore", "boss"])
	display_name = "Simulation Encore Kiosk"
	action_verb = "Reboot Boss"
	inspect_message = "Overwrites corporate mortality logs and re-instantiates the Juggernaut."
	super._ready()


func get_interaction_prompt() -> String:
	var next_tier := encore_tier + 1
	return "[E] Simulation Encore (Tier %d Boss)" % next_tier


func interact(actor: Node) -> String:
	encore_tier += 1
	if _active_boss != null and is_instance_valid(_active_boss):
		_active_boss.queue_free()
		_active_boss = null

	var boss := BOSS_SCENE.instantiate() as Node3D
	if boss != null:
		var parent := get_parent()
		if parent != null:
			parent.add_child(boss)
			boss.global_position = global_position + spawn_offset
		_scale_boss_for_tier(boss, encore_tier)
		_active_boss = boss

	var msg := "ENCORE TIER %d: Fine, let's resurrect the corporate toaster with %d%% more angst and shinier loot." % [encore_tier, encore_tier * 35]
	SignalBus.ai_log_posted.emit(msg, Color(1.0, 0.42, 0.28))
	SignalBus.objective_event.emit("interact", object_id, tags, actor)
	return msg


func _scale_boss_for_tier(boss: Node3D, tier: int) -> void:
	var hp_mult := 1.0 + float(tier - 1) * 0.35
	var dmg_mult := 1.0 + float(tier - 1) * 0.25
	var health := boss.get_node_or_null("HealthComponent")
	if health != null:
		if "max_bio" in health:
			health.max_bio *= hp_mult
			health.current_bio = health.max_bio
		if "max_shield" in health:
			health.max_shield *= hp_mult
			health.current_shield = health.max_shield
	if "damage" in boss:
		boss.damage *= dmg_mult
	if "loot_drop_chance" in boss:
		boss.loot_drop_chance = 1.0
	boss.set_meta("encore_tier", tier)
	boss.set_meta("bonus_legendary_odds", minf(0.15 * float(tier), 0.75))
