class_name GraphicsScaler
extends Node
## Presets de rendimiento. F3 cambia de preset (se guarda en user://graphics.cfg).
## Sin ajuste guardado se elige según la gráfica: integrada = Portátil.

const PATH := "user://graphics.cfg"
const NAMES := ["Portátil / Bajo", "Medio", "Alto", "Ultra"]
const PRESETS := [
	{"peds": 10, "decor": 0.5, "scale": 0.72, "fxaa": true, "shadow_size": 2048, "splits": 2, "shadow_dist": 55.0,
		"ssao": false, "ssil": false, "ssr": false, "glow": false, "volumetric": false, "view": 260.0, "load_r": 2,
		"grass_range": 110.0, "density": 0.45, "rain": 600, "traffic_ring": 5, "traffic_round": 2, "npc_dist": 60.0, "lights_dist": 30.0},
	{"peds": 16, "decor": 0.75, "scale": 0.9, "fxaa": true, "shadow_size": 2048, "splits": 2, "shadow_dist": 100.0,
		"ssao": true, "ssil": false, "ssr": false, "glow": true, "volumetric": false, "view": 380.0, "load_r": 3,
		"grass_range": 100.0, "density": 0.75, "rain": 1400, "traffic_ring": 7, "traffic_round": 3, "npc_dist": 100.0, "lights_dist": 45.0},
	{"peds": 24, "decor": 1.0, "scale": 1.0, "fxaa": false, "shadow_size": 4096, "splits": 4, "shadow_dist": 180.0,
		"ssao": true, "ssil": true, "ssr": true, "glow": true, "volumetric": false, "view": 520.0, "load_r": 4,
		"grass_range": 190.0, "density": 1.0, "rain": 2800, "traffic_ring": 9, "traffic_round": 4, "npc_dist": 140.0, "lights_dist": 60.0},
	{"peds": 32, "decor": 1.0, "scale": 1.0, "fxaa": false, "shadow_size": 4096, "splits": 4, "shadow_dist": 250.0,
		"ssao": true, "ssil": true, "ssr": true, "glow": true, "volumetric": true, "view": 650.0, "load_r": 5,
		"grass_range": 240.0, "density": 1.0, "rain": 4500, "traffic_ring": 12, "traffic_round": 4, "npc_dist": 180.0, "lights_dist": 80.0},
]

static var level := -1


static func value(key: String):
	if level < 0:
		_detect()
	return PRESETS[level][key]


static func _detect() -> void:
	level = 2
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		level = 0
	elif OS.get_processor_count() <= 4:
		level = 1
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		level = clampi(int(cfg.get_value("graphics", "level", level)), 0, 3)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("gfx="):
			level = clampi(int(a.substr(4)), 0, 3)


func _ready() -> void:
	add_to_group("gfx")
	apply()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_F3:
		set_level((level + 1) % PRESETS.size())
		GameState.say("Gráficos: %s (F3 para cambiar)" % NAMES[level], UIKit.OK)


func set_level(l: int, save: bool = true) -> void:
	level = l
	if save:
		var cfg := ConfigFile.new()
		cfg.set_value("graphics", "level", level)
		cfg.save(PATH)
	apply()


func apply() -> void:
	var vp := get_viewport()
	vp.scaling_3d_scale = value("scale")
	# sin MSAA: en gráficas AMD raya el agua y todo lo que lee la pantalla
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if value("fxaa") else Viewport.SCREEN_SPACE_AA_SMAA
	RenderingServer.directional_shadow_atlas_set_size(value("shadow_size"), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_LOW if level < 2 else RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	var world := get_tree().get_first_node_in_group("world") as WorldBuilder
	if world == null:
		return
	var env := world.env
	env.ssao_enabled = value("ssao")
	env.ssr_enabled = value("ssr")
	env.glow_enabled = value("glow")
	env.volumetric_fog_enabled = false  # la enciende AtmosphereSystem con niebla si el preset la admite
	world.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if value("splits") == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	world.sun.directional_shadow_max_distance = value("shadow_dist")
	var chunks := world.chunks
	chunks.load_r = value("load_r")
	chunks.streaming.view_distance = value("view")
	chunks.streaming.npc_distance = value("npc_dist")
	get_tree().call_group("flora_mm", "apply_gfx")
	get_tree().call_group("weather", "apply_gfx")
	get_tree().call_group("visual", "apply_gfx")
	var traffic := get_tree().get_first_node_in_group("traffic") as TrafficAI
	if traffic != null:
		traffic.set_density(value("traffic_ring"), value("traffic_round"))
