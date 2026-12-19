class_name PuddleSystem
extends Node3D
## Charcos por material: crea los materiales del suelo y, en el juego, salpicaduras de ruedas y
## pasos, ondas concéntricas y barro en los bajos de la patrulla.

enum Surface { ASPHALT, PAVING, COBBLE, MUD }

static var depth := 0.0            # copia de puddle_depth para la lógica
static var raining := 0.0
static var _cache := {}
static var _shader: Shader

var player: PlayerOfficer
var patrol: PatrolVehicle
var world: WorldBuilder
var mud := 0.0                     # barro acumulado en la carrocería
var splashes := 0
var _ripples := [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _next := 0
var _jets: Array = []
var _decals: Array = []
var _t := 0.0
var _step := 0.0
var _last := Vector3.ZERO


## Convierte un material de textura procedural en suelo que se moja.
static func wet(std: StandardMaterial3D, surface: int, key: String, uv_scale: float = -1.0) -> ShaderMaterial:
	if _cache.has(key):
		return _cache[key]
	if _shader == null:
		_shader = load("res://scripts/systems/PuddleSystem.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("albedo_tex", std.albedo_texture)
	if std.normal_texture != null:
		m.set_shader_parameter("normal_tex", std.normal_texture)
	m.set_shader_parameter("tint", std.albedo_color)
	m.set_shader_parameter("uv_scale", std.uv1_scale.x if uv_scale < 0.0 else uv_scale)
	m.set_shader_parameter("base_rough", std.roughness)
	m.set_shader_parameter("surface", surface)
	_cache[key] = m
	return m


# ---------------------------------------------------------------- máscara (réplica del shader)
static func _hash(x: int, y: int) -> float:
	var h := (((x & 0xFFFFFFFF) * 1597334677) & 0xFFFFFFFF) ^ (((y & 0xFFFFFFFF) * 3812015801) & 0xFFFFFFFF)
	h = ((h ^ (h >> 16)) * 2246822519) & 0xFFFFFFFF
	return float(h >> 8) / 16777216.0


static func _vnoise(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var x := int(i.x)
	var y := int(i.y)
	return lerpf(lerpf(_hash(x, y), _hash(x + 1, y), f.x), lerpf(_hash(x, y + 1), _hash(x + 1, y + 1), f.x), f.y)


static func noise(x: float, z: float) -> float:
	var p := Vector2(x, z)
	return _vnoise(p * 0.21) * 0.65 + _vnoise(p * 0.57 + Vector2(17, 5)) * 0.27 + _vnoise(p * 1.9) * 0.08


static func in_puddle(x: float, z: float, surface: int) -> bool:
	return depth > 0.05 and noise(x, z) > 0.82 - depth * (0.42 if surface == Surface.MUD else 0.32)


static func set_globals(wet_: float, depth_: float, rain: float) -> void:
	depth = depth_
	raining = rain
	RenderingServer.global_shader_parameter_set("wetness", wet_)
	RenderingServer.global_shader_parameter_set("puddle_depth", depth_)
	RenderingServer.global_shader_parameter_set("rain_amount", rain)


# ---------------------------------------------------------------- efectos en el juego
func setup(w: WorldBuilder, p: PlayerOfficer, v: PatrolVehicle) -> void:
	world = w
	player = p
	patrol = v
	add_to_group("puddles")
	var drop := SphereMesh.new()
	drop.radius = 0.02
	drop.height = 0.04
	drop.radial_segments = 4
	drop.rings = 2
	var dm := StandardMaterial3D.new()
	dm.vertex_color_use_as_albedo = false
	dm.albedo_color = Color.WHITE
	dm.roughness = 0.1
	drop.material = dm
	for i in 5:  # 4 ruedas y el agente
		var j := CPUParticles3D.new()
		j.amount = 26
		j.lifetime = 0.5
		j.emitting = false
		j.local_coords = false
		j.direction = Vector3.UP
		j.spread = 40.0
		j.initial_velocity_min = 1.0
		j.initial_velocity_max = 3.2
		j.mesh = drop.duplicate()
		(j.mesh as SphereMesh).material = dm.duplicate()
		add_child(j)
		_jets.append(j)
	call_deferred("_build_decals")


func _build_decals() -> void:
	var img := Image.create(256, 64, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.frequency = 0.05
	n.seed = 31
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for y in 64:
		for x in 256:
			var low := float(y) / 64.0
			var a := clampf(n.get_noise_2d(x, y * 2.0) * 1.6 + low * 1.5 - 0.7, 0.0, 1.0)
			if rng.randf() < 0.05 * low:
				a = 1.0
			img.set_pixel(x, y, Color(0.20, 0.13, 0.07, a))
	var tex := ImageTexture.create_from_image(img)
	for side in [-1.0, 1.0]:
		var d := Decal.new()
		d.texture_albedo = tex
		# se proyecta de lado (el eje Y del decal mira al costado)
		d.size = Vector3(4.4, 0.7, 0.55)
		d.position = Vector3(side * 0.95, 0.6, 0.0)
		d.upper_fade = 0.01
		d.lower_fade = 0.01
		d.albedo_mix = 0.0
		d.distance_fade_enabled = true
		d.distance_fade_begin = 30.0
		d.basis = Basis(Vector3(0, 0, -side), Vector3(side, 0, 0), Vector3(0, -1, 0))
		patrol.add_child(d)
		_decals.append(d)


func surface_at(pos: Vector3) -> int:
	if absf(pos.x) < 262.0 and absf(pos.z) < 262.0:
		return Surface.ASPHALT
	return Surface.ASPHALT if world.chunks.roads.near_road(pos.x, pos.z, 0.5) else Surface.MUD


func ripple(at: Vector3, strength: float) -> void:
	_ripples[_next] = Vector4(at.x, at.z, 0.0, strength)
	_next = (_next + 1) % _ripples.size()
	splashes += 1


func _jet(i: int, at: Vector3, surface: int, speed: float) -> void:
	var j: CPUParticles3D = _jets[i]
	j.global_position = at
	var muddy := surface == Surface.MUD
	((j.mesh as SphereMesh).material as StandardMaterial3D).albedo_color = Color(0.24, 0.16, 0.08) if muddy else Color(0.72, 0.78, 0.84)
	j.initial_velocity_max = clampf(speed * 0.14, 1.2, 4.5)
	j.emitting = true


func _process(delta: float) -> void:
	if player == null:
		return
	for i in _ripples.size():
		var r: Vector4 = _ripples[i]
		if r.w > 0.0:
			r.z += delta
			if r.z > 1.2:
				r.w = 0.0
			_ripples[i] = r
		RenderingServer.global_shader_parameter_set("splash%d" % i, r)
	_t += delta
	if _t < 0.12:
		return
	var dt := _t
	_t = 0.0
	var speed: float = patrol.speed_kmh()
	var wheels := patrol.find_children("*", "VehicleWheel3D", false, false)
	for i in mini(4, wheels.size()):
		var at := (wheels[i] as Node3D).global_position - Vector3(0, patrol.wheel_radius * 0.9, 0)
		var s := surface_at(at)
		var on := speed > 8.0 and in_puddle(at.x, at.z, s)
		(_jets[i] as CPUParticles3D).emitting = on
		if on:
			_jet(i, at, s, speed)
			if i >= wheels.size() - 2:
				ripple(at, clampf(speed / 60.0, 0.3, 1.0))
			if s == Surface.MUD:
				mud = minf(1.0, mud + dt * speed * 0.004)
	mud = maxf(0.0, mud - dt * (0.05 if raining > 0.3 else 0.0015))
	for d: Decal in _decals:
		d.albedo_mix = mud
		d.visible = mud > 0.02
	# pasos del agente
	(_jets[4] as CPUParticles3D).emitting = false
	_step += Vector2(player.global_position.x - _last.x, player.global_position.z - _last.z).length()
	_last = player.global_position
	if player.water != null and _step > 0.6:  # estela al vadear o nadar
		_step = 0.0
		ripple(player.global_position, 1.0)
	elif player.vehicle == null and _step > 0.75 and player.is_on_floor():
		_step = 0.0
		var feet := player.global_position
		var s := surface_at(feet)
		if in_puddle(feet.x, feet.z, s):
			ripple(feet, 0.55)
			_jet(4, feet + Vector3(0, 0.03, 0), s, 9.0)
