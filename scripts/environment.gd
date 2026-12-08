extends Node3D
class_name SceneLighting

@export var sun_pitch_deg: float = -56.0
@export var sun_yaw_deg: float = 38.0
@export var sun_color := Color(1.0, 0.96, 0.88)
@export var sun_energy: float = 1.35

@export_range(0.0, 1.0) var shadow_opacity: float = 0.56
@export_range(0.0, 5.0) var shadow_blur: float = 2.2
@export var shadow_max_distance: float = 260.0

var _sun: DirectionalLight3D
var _world_env: WorldEnvironment


func _ready() -> void:
	_setup_sun()
	_setup_environment()


func _setup_sun() -> void:
	_sun = get_node_or_null("SunLight") as DirectionalLight3D
	if not _sun:
		_sun = DirectionalLight3D.new()
		_sun.name = "SunLight"
		add_child(_sun)

	_sun.rotation_degrees = Vector3(sun_pitch_deg, sun_yaw_deg, 0.0)
	_sun.light_color = sun_color
	_sun.light_energy = sun_energy

	# Soften shadow darkness and penumbra so zoomed-in shadows aren't harsh
	_sun.shadow_enabled = true
	_sun.shadow_opacity = shadow_opacity
	_sun.shadow_blur = shadow_blur
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 1.2

	# Tighten first shadow cascade for crisp detail when zoomed in
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_max_distance = shadow_max_distance
	_sun.directional_shadow_split_1 = 0.06
	_sun.directional_shadow_split_2 = 0.18
	_sun.directional_shadow_split_3 = 0.45
	_sun.directional_shadow_blend_splits = true


func _setup_environment() -> void:
	_world_env = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if not _world_env:
		_world_env = WorldEnvironment.new()
		_world_env.name = "WorldEnvironment"
		add_child(_world_env)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.42, 0.68, 0.92)
	sky_mat.sky_horizon_color = Color(0.80, 0.88, 0.93)
	sky_mat.ground_bottom_color = Color(0.44, 0.50, 0.36)
	sky_mat.ground_horizon_color = Color(0.74, 0.80, 0.74)
	sky_mat.sun_angle_max = 25.0

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	# Bright sky bounce light so shaded walls and grass stay warm and legible
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = 0.75

	# AgX tone mapping keeps greens, terracotta roofs, and yellows natural without washing out
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05

	# Subtle contact shadows where buildings, curbs, and trees meet the ground
	env.ssao_enabled = true
	env.ssao_radius = 1.35
	env.ssao_intensity = 1.1
	env.ssao_power = 1.5

	# Gentle warmth and saturation boost
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.03
	env.adjustment_contrast = 1.03
	env.adjustment_saturation = 1.12

	_world_env.environment = env
