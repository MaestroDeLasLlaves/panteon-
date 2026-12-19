class_name GraphicsKit
extends RefCounted
## Ambiente, cielo, sol y ajustes de calidad compartidos por el mundo y el editor de personaje.


static func sky() -> Sky:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/systems/sky.gdshader")
	var s := Sky.new()
	s.sky_material = mat
	s.radiance_size = Sky.RADIANCE_SIZE_128
	s.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	return s


static func quality() -> void:
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	RenderingServer.sub_surface_scattering_set_quality(RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH)
	RenderingServer.sub_surface_scattering_set_scale(0.012, 0.006)
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH, false, 0.6, 2, 50.0, 300.0)


static func world_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.15
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.4
	env.ssao_power = 1.6
	env.ssao_detail = 0.8
	env.ssil_enabled = true
	env.ssil_intensity = 0.9
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.4
	env.fog_enabled = true
	env.fog_light_color = Color("#b4c4da")
	env.fog_density = 0.0006
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.16
	return env


static func sun() -> DirectionalLight3D:
	var s := DirectionalLight3D.new()
	s.rotation_degrees = Vector3(-38, -46, 0)
	s.light_color = Color("#ffe4c0")
	s.light_energy = 1.9
	s.light_angular_distance = 0.6
	s.shadow_enabled = true
	s.shadow_bias = 0.03
	s.shadow_normal_bias = 1.2
	s.shadow_blur = 1.2
	s.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	s.directional_shadow_blend_splits = true
	s.directional_shadow_max_distance = 180.0
	return s


## Estudio fotográfico para la vista previa del editor.
static func studio(viewport: Viewport) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#2b3d55")
	env.sky = sky()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 0.18
	env.ssao_intensity = 2.0
	env.ssil_enabled = true
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 1.15
	var we := WorldEnvironment.new()
	we.environment = env
	viewport.add_child(we)
	for l in [[Vector3(-32, 34, 0), 1.7, Color("#ffeedd"), true], [Vector3(-8, -65, 0), 0.45, Color("#cfe0ff"), false], [Vector3(-28, 165, 0), 1.2, Color("#ffffff"), false]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = l[0]
		light.light_energy = l[1]
		light.light_color = l[2]
		light.shadow_enabled = l[3]
		light.shadow_blur = 1.5
		light.shadow_bias = 0.02
		light.directional_shadow_max_distance = 8.0
		viewport.add_child(light)
