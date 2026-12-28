extends Resource
class_name BiomeProfile

@export var biome_id: String = ""
@export var display_name: String = "Corporate Wasteland"
@export var ground_color: Color = Color(0.36, 0.31, 0.24, 1.0)
@export var prop_color: Color = Color(0.45, 0.38, 0.30, 1.0)
@export var accent_color: Color = Color(0.2, 0.85, 0.35, 1.0)
@export var sky_top_color: Color = Color(0.48, 0.42, 0.31, 1.0)
@export var sky_horizon_color: Color = Color(0.76, 0.65, 0.48, 1.0)
@export var fog_color: Color = Color(0.72, 0.62, 0.46, 1.0)
@export var fog_density: float = 0.012
@export var volumetric_fog_density: float = 0.008
@export var terrain_amplitude: float = 4.5
@export var noise_frequency: float = 0.025
@export var prop_count: int = 90
@export var grapple_tower_count: int = 6
@export var supply_crate_count: int = 4
@export var enemy_count: int = 6

@export_group("Visual Overhaul Assets")
@export var hdri_path: String = ""
@export var terrain_albedo_path: String = ""
@export var terrain_normal_path: String = ""
@export var terrain_rough_path: String = ""
@export var terrain_uv_scale: float = 0.14
