class_name DeployedGraphicsConfig
extends Node

enum QualityPreset { BALANCED_ANDROID, HIGH_TACTICAL, ULTRA_PREVIEW }

var preset: QualityPreset = QualityPreset.HIGH_TACTICAL
var shadow_atlas_size: int = 4096
var volumetric_fog: bool = true
var ssao_enabled: bool = true
var sdfgi_enabled: bool = false
var resolution_scale: float = 1.0

func apply_to_viewport(viewport: Viewport, world_env: WorldEnvironment = null, sun: DirectionalLight3D = null) -> void:
	if viewport:
		viewport.scaling_3d_scale = resolution_scale
		viewport.positional_shadow_atlas_size = shadow_atlas_size
	if sun:
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 180.0
	if world_env and world_env.environment:
		var env := world_env.environment
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.ssao_enabled = ssao_enabled
		env.sdfgi_enabled = sdfgi_enabled
		env.volumetric_fog_enabled = volumetric_fog
		env.volumetric_fog_density = 0.012
		env.glow_enabled = true
		env.glow_intensity = 0.35

func set_preset(new_preset: QualityPreset) -> void:
	preset = new_preset
	match preset:
		QualityPreset.BALANCED_ANDROID:
			shadow_atlas_size = 2048
			volumetric_fog = false
			ssao_enabled = false
			sdfgi_enabled = false
			resolution_scale = 0.85
		QualityPreset.HIGH_TACTICAL:
			shadow_atlas_size = 4096
			volumetric_fog = true
			ssao_enabled = true
			sdfgi_enabled = false
			resolution_scale = 1.0
		QualityPreset.ULTRA_PREVIEW:
			shadow_atlas_size = 8192
			volumetric_fog = true
			ssao_enabled = true
			sdfgi_enabled = true
			resolution_scale = 1.15
