class_name BountyDropship
extends Node3D

## Corporate Hit-Squad Dropship (Milestone 12).
## Warps overhead when a megacorp's Retaliation Meter hits 100%,
## featuring spotlight cones, engine thruster particles, and warp-in audio,
## deploying an elite Bounty Hunter squad that drops high-tier loot and
## resets the corp's Retaliation Meter when defeated.

signal dropship_warped_in(ticker: String, position: Vector3)
signal squad_deployed(ticker: String, squad_count: int)
signal squad_defeated(ticker: String)

const MegacorpMarketScript = preload("res://core/economy/megacorp_market.gd")

@export var corp_ticker: String = "OMNI"
@export var hover_height: float = 16.0
@export var squad_size: int = 3
@export var warp_duration: float = 1.2

var is_active: bool = false
var alive_hunters: int = 0
var _market: Node = null
var _hull_mesh: MeshInstance3D = null
var _spotlight: SpotLight3D = null
var _cone_mesh: MeshInstance3D = null
var _thrusters: GPUParticles3D = null
var _warp_audio: AudioStreamPlayer3D = null


func _ready() -> void:
	_build_visuals()


func bind_market(market: Node) -> void:
	_market = market
	if _market != null and not _market.retaliation_triggered.is_connected(_on_retaliation_triggered):
		_market.retaliation_triggered.connect(_on_retaliation_triggered)


func _build_visuals() -> void:
	# Dropship hull
	_hull_mesh = MeshInstance3D.new()
	_hull_mesh.name = "DropshipHull"
	var hull_box := BoxMesh.new()
	hull_box.size = Vector3(8.0, 2.4, 12.0)
	_hull_mesh.mesh = hull_box
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.10, 0.12, 0.16)
	hull_mat.metallic = 0.72
	hull_mat.roughness = 0.28
	_hull_mesh.material_override = hull_mat
	add_child(_hull_mesh)

	# Spotlight cone
	_spotlight = SpotLight3D.new()
	_spotlight.name = "DropshipSpotlight"
	_spotlight.light_color = Color(1.0, 0.24, 0.18)
	_spotlight.light_energy = 6.0
	_spotlight.spot_range = 32.0
	_spotlight.spot_angle = 28.0
	_spotlight.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_spotlight.position = Vector3(0.0, -1.2, 0.0)
	add_child(_spotlight)

	_cone_mesh = MeshInstance3D.new()
	_cone_mesh.name = "SpotlightCone"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.8
	cyl.bottom_radius = 6.5
	cyl.height = hover_height
	_cone_mesh.mesh = cyl
	var cone_mat := StandardMaterial3D.new()
	cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cone_mat.albedo_color = Color(1.0, 0.2, 0.15, 0.18)
	cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cone_mesh.material_override = cone_mat
	_cone_mesh.position = Vector3(0.0, -hover_height * 0.5, 0.0)
	add_child(_cone_mesh)

	# Engine thruster particles
	_thrusters = GPUParticles3D.new()
	_thrusters.name = "EngineThrusters"
	_thrusters.amount = 32
	_thrusters.lifetime = 0.45
	var pmat := ParticleProcessMaterial.new()
	pmat.direction = Vector3(0.0, -1.0, 0.0)
	pmat.initial_velocity_min = 4.0
	pmat.initial_velocity_max = 9.0
	pmat.color = Color(0.2, 0.85, 1.0, 0.9)
	_thrusters.process_material = pmat
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.35, 0.35, 0.35)
	_thrusters.draw_pass_1 = pmesh
	_thrusters.position = Vector3(0.0, -1.3, 4.5)
	add_child(_thrusters)

	# Warp-in audio player
	_warp_audio = AudioStreamPlayer3D.new()
	_warp_audio.name = "WarpInAudio"
	_warp_audio.unit_size = 18.0
	add_child(_warp_audio)


func warp_in(ticker: String, target_pos: Vector3) -> void:
	corp_ticker = ticker
	is_active = true
	visible = true
	position = target_pos + Vector3(0.0, hover_height, 0.0)
	if _thrusters != null:
		_thrusters.emitting = true
	if _warp_audio != null and _warp_audio.stream != null and is_inside_tree():
		_warp_audio.play()
	dropship_warped_in.emit(corp_ticker, position)
	deploy_squad()


func deploy_squad() -> int:
	alive_hunters = maxi(1, squad_size)
	squad_deployed.emit(corp_ticker, alive_hunters)
	return alive_hunters


func notify_hunter_defeated() -> void:
	if alive_hunters <= 0:
		return
	alive_hunters -= 1
	if alive_hunters == 0:
		is_active = false
		if _market != null:
			_market.reset_retaliation(corp_ticker)
		squad_defeated.emit(corp_ticker)


func _on_retaliation_triggered(ticker: String) -> void:
	if not is_active:
		warp_in(ticker, position if is_inside_tree() else Vector3.ZERO)
