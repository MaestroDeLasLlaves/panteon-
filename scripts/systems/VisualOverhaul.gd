class_name VisualOverhaul
extends Node3D
## Iluminación y reflejos por preset: ACES con corrección cálida, SDFGI en Alto/Ultra, sonda de
## reflejos que sigue al jugador (única luz de rebote del modo portátil), SSR, brillo y reflejo del agua.

## sdfgi, ssil, pasos SSR, pasos del reflejo del agua, tamaño de la sonda (m)
const LEVELS := [
	{"sdfgi": false, "ssil": false, "ssr_steps": 0, "water": 0, "probe": 90.0},
	{"sdfgi": false, "ssil": false, "ssr_steps": 32, "water": 14, "probe": 120.0},
	{"sdfgi": true, "ssil": false, "ssr_steps": 48, "water": 24, "probe": 140.0},
	{"sdfgi": true, "ssil": true, "ssr_steps": 64, "water": 36, "probe": 180.0},
]

var world: WorldBuilder
var player: PlayerOfficer
var probe: ReflectionProbe
var _t := 0.0


func setup(w: WorldBuilder, p: PlayerOfficer) -> void:
	world = w
	player = p
	add_to_group("visual")
	var env := world.env
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.92
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	# etalonaje cálido: sombras algo frías, luces doradas
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.65, 1.0])
	ramp.colors = PackedColorArray([Color(0.0, 0.004, 0.012), Color(0.248, 0.248, 0.256), Color(0.668, 0.650, 0.628), Color(1.0, 0.988, 0.962)])
	var lut := GradientTexture1D.new()
	lut.gradient = ramp
	env.adjustment_color_correction = lut
	env.glow_intensity = 0.4
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.4
	env.sdfgi_use_occlusion = true
	env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	probe = ReflectionProbe.new()
	probe.update_mode = ReflectionProbe.UPDATE_ONCE  # una cara por fotograma, solo al moverse
	probe.enable_shadows = false
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.intensity = 1.0
	probe.blend_distance = 8.0
	add_child(probe)
	RenderingServer.global_shader_parameter_set("wind", 0.2)
	apply_gfx()


func apply_gfx() -> void:
	if world == null:
		return
	var l: Dictionary = LEVELS[GraphicsScaler.level]
	var env := world.env
	env.sdfgi_enabled = l.sdfgi
	env.ssil_enabled = l.ssil
	env.ssr_max_steps = maxi(1, l.ssr_steps)
	WaterZone.material().set_shader_parameter("ssr_steps", l.water)
	probe.size = Vector3(l.probe, 60.0, l.probe)
	probe.max_distance = l.probe
	_move_probe(true)


func _move_probe(force: bool = false) -> void:
	var at := player.global_position + Vector3(0, 3.0, 0)
	if force or probe.global_position.distance_to(at) > probe.size.x * 0.22:
		probe.global_position = at


func _process(delta: float) -> void:
	_t += delta
	if _t < 0.5 or player == null:
		return
	_t = 0.0
	_move_probe()
