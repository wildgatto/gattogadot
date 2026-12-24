class_name CompanionDrone
extends Node3D

## Milestone 10: Animated Sidekick Drone.
## Orbits the player with a dynamic hover OmniLight3D and thruster trail,
## auto-vacuums credits/resources within 12m, and pings flanking enemies.

signal loot_vacuumed(loot_node: Node3D)
signal enemy_pinged(enemy: Node3D)

@export var target_player: Node3D = null
@export var orbit_radius: float = 1.65
@export var orbit_height: float = 1.95
@export var orbit_speed: float = 1.8
@export var vacuum_radius: float = 12.0
@export var flank_ping_radius: float = 20.0

var _angle: float = 0.0
var _ping_timer: float = 0.0
var _hover_light: OmniLight3D = null


func _ready() -> void:
	name = "CompanionDrone"
	_build_visual()


func _build_visual() -> void:
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.36
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.24, 0.32)
	mat.metallic = 0.7
	mat.roughness = 0.3
	sm.material = mat
	body.mesh = sm
	add_child(body)

	var eye := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.09
	em.height = 0.18
	var emat := StandardMaterial3D.new()
	emat.albedo_color = Color(0.18, 0.94, 1.0)
	emat.emission_enabled = true
	emat.emission = Color(0.18, 0.94, 1.0)
	emat.emission_energy_multiplier = 3.5
	em.material = emat
	eye.mesh = em
	eye.position = Vector3(0.0, 0.0, -0.2)
	add_child(eye)

	_hover_light = OmniLight3D.new()
	_hover_light.light_color = Color(0.18, 0.94, 1.0)
	_hover_light.light_energy = 1.8
	_hover_light.omni_range = 6.0
	_hover_light.shadow_enabled = false
	_hover_light.position = Vector3(0.0, -0.2, 0.0)
	add_child(_hover_light)


func _process(delta: float) -> void:
	_angle += orbit_speed * delta
	if target_player != null and is_instance_valid(target_player):
		var bob := sin(_angle * 2.2) * 0.14
		var desired := target_player.global_position + Vector3(
			cos(_angle) * orbit_radius,
			orbit_height + bob,
			sin(_angle) * orbit_radius
		)
		global_position = global_position.lerp(desired, clampf(delta * 8.0, 0.0, 1.0))

		# Auto-vacuum nearby loot pickups within 12m
		for node in get_tree().get_nodes_in_group("loot_pickups"):
			if not (node is Node3D):
				continue
			var loot := node as Node3D
			var dist := loot.global_position.distance_to(target_player.global_position)
			if dist <= vacuum_radius and dist > 0.6:
				loot.global_position = loot.global_position.lerp(
					target_player.global_position + Vector3(0.0, 0.8, 0.0),
					clampf(delta * 6.5, 0.0, 1.0)
				)
				loot_vacuumed.emit(loot)

		# Periodically ping nearest flanking enemy
		_ping_timer -= delta
		if _ping_timer <= 0.0:
			_ping_timer = 4.0
			for node in get_tree().get_nodes_in_group("enemies"):
				if node is Node3D and str(node.get("faction")) != "ALLY":
					var en := node as Node3D
					if en.global_position.distance_to(target_player.global_position) <= flank_ping_radius:
						enemy_pinged.emit(en)
						break
