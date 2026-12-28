class_name BiomeFogManager
extends Node3D

## Localized Forward Plus FogVolume biome emitters controlled by graphics preset.
## Enabled on High/Ultra (RX 7800 XT default), automatically disabled on Laptop Low.

var fog_volumes: Array[FogVolume] = []
var laptop_low_mode: bool = false


func spawn_biome_fog(biome: String, world_pos: Vector3, extents: Vector3 = Vector3(40.0, 14.0, 40.0)) -> FogVolume:
	var fv := FogVolume.new()
	fv.size = extents
	fv.position = world_pos
	var fmat := FogMaterial.new()
	match biome.to_lower():
		"desert", "southwest":
			fmat.albedo = Color(0.88, 0.70, 0.48)
			fmat.density = 0.018
		"coastal", "east_coast":
			fmat.albedo = Color(0.76, 0.86, 0.94)
			fmat.density = 0.016
		"harvester", "plasma":
			fmat.albedo = Color(0.28, 0.88, 1.0)
			fmat.emission = Color(0.18, 0.78, 1.0)
			fmat.density = 0.032
		_:
			fmat.albedo = Color(0.80, 0.84, 0.88)
			fmat.density = 0.014
	fv.material = fmat
	fv.visible = not laptop_low_mode
	add_child(fv)
	fog_volumes.append(fv)
	return fv


func set_laptop_low_mode(enabled: bool) -> void:
	laptop_low_mode = enabled
	for fv in fog_volumes:
		if is_instance_valid(fv):
			fv.visible = not enabled
