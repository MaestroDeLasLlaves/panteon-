class_name AtmosphereSystem
extends Node3D
## Clima con transiciones suaves: despejado, neblina, niebla, nublado, lluvia, tormenta y calima.
## Trabaja a 10 Hz; la lluvia solo existe alrededor de la cámara. F4 cambia de estado.

enum State { CLEAR, MIST, FOG, CLOUDY, RAIN, STORM, CALIMA }

const NAMES := ["Despejado", "Neblina en valles y ríos", "Niebla densa", "Nublado", "Lluvia", "Tormenta eléctrica", "Calima"]
const KEYS := ["clear", "mist", "fog", "cloudy", "rain", "storm", "calima"]
const TICK := 0.1
const TRANSITION := 14.0   # segundos aproximados

# niebla, color de niebla, niebla baja, sol, color del sol, ambiente, nubes, cielo cubierto, lluvia, viento, polvo
const PROFILES := [
	{"fog": 0.0006, "color": Color("#b4c4da"), "low": 0.0, "sun": 1.9, "sun_color": Color("#ffe4c0"), "ambient": 1.15, "coverage": 0.45, "overcast": 0.0, "rain": 0.0, "wind": 0.15, "dust": 0.0},
	{"fog": 0.0016, "color": Color("#cdd6de"), "low": 0.11, "sun": 1.35, "sun_color": Color("#ffd9ae"), "ambient": 1.1, "coverage": 0.4, "overcast": 0.15, "rain": 0.0, "wind": 0.05, "dust": 0.0},
	{"fog": 0.028, "color": Color("#c3c9ce"), "low": 0.05, "sun": 0.6, "sun_color": Color("#e8e6e0"), "ambient": 1.0, "coverage": 0.7, "overcast": 0.8, "rain": 0.0, "wind": 0.05, "dust": 0.0},
	{"fog": 0.001, "color": Color("#aab4c0"), "low": 0.0, "sun": 0.8, "sun_color": Color("#e9eaf0"), "ambient": 1.1, "coverage": 0.85, "overcast": 0.65, "rain": 0.0, "wind": 0.35, "dust": 0.0},
	{"fog": 0.0038, "color": Color("#8d99a8"), "low": 0.0, "sun": 0.45, "sun_color": Color("#c9d2de"), "ambient": 0.95, "coverage": 0.95, "overcast": 0.85, "rain": 0.6, "wind": 0.45, "dust": 0.0},
	{"fog": 0.0055, "color": Color("#5d6776"), "low": 0.0, "sun": 0.2, "sun_color": Color("#aab6c8"), "ambient": 0.75, "coverage": 1.0, "overcast": 1.0, "rain": 1.0, "wind": 1.0, "dust": 0.0},
	{"fog": 0.009, "color": Color("#d3a066"), "low": 0.0, "sun": 1.1, "sun_color": Color("#ffb066"), "ambient": 0.95, "coverage": 0.3, "overcast": 0.2, "rain": 0.0, "wind": 0.6, "dust": 1.0},
]

var state: int = State.CLEAR
var rain := 0.0                 # intensidad actual 0..1
var wetness := 0.0              # asfalto mojado (tarda en secarse)
var _cur: Dictionary
var _world: WorldBuilder
var _player: PlayerOfficer
var _patrol: PatrolVehicle
var _sky: ShaderMaterial
var puddle := 0.0                 # agua acumulada en charcos 0..1
var _drops: GPUParticles3D
var _rain_audio: AudioStreamPlayer
var _thunder: AudioStreamPlayer
var _bolt: DirectionalLight3D
var _t := 0.0
var _next_change := 200.0
var _next_bolt := 8.0
var _flash := 0.0
var _rng := RandomNumberGenerator.new()


func setup(world: WorldBuilder, player: PlayerOfficer, patrol: PatrolVehicle) -> void:
	_world = world
	_player = player
	_patrol = patrol
	add_to_group("weather")
	_rng.seed = Time.get_ticks_usec()
	_cur = (PROFILES[0] as Dictionary).duplicate()
	_sky = world.env.sky.sky_material as ShaderMaterial
	_build_rain()
	_build_audio()
	_bolt = DirectionalLight3D.new()
	_bolt.rotation_degrees = Vector3(-60, 30, 0)
	_bolt.light_color = Color("#dfe8ff")
	_bolt.light_energy = 0.0
	_bolt.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_bolt)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("weather="):
			set_state(maxi(0, KEYS.find(a.substr(8))), true)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_F4:
		set_state((state + 1) % PROFILES.size())
		_next_change = 600.0


func set_state(s: int, instant: bool = false) -> void:
	state = s
	_next_change = _rng.randf_range(150.0, 320.0)
	if instant:
		_cur = (PROFILES[s] as Dictionary).duplicate()
		rain = _cur.rain
		wetness = rain
		puddle = clampf(rain * 1.4, 0.0, 1.0)
		_apply()
	else:
		GameState.say("Tiempo: " + NAMES[s], UIKit.MUTED)


func apply_gfx() -> void:
	_drops.amount = GraphicsScaler.value("rain")
	_apply()


## El siguiente estado depende del actual y del terreno donde está el jugador.
func _pick_next() -> int:
	var p := _player.global_position
	var arid := _world.chunks.gen.desert_amount(p.x, p.z)
	var table := {
		State.CLEAR: [State.CLEAR, State.CLOUDY, State.CLOUDY, State.MIST, State.CALIMA],
		State.MIST: [State.CLEAR, State.CLEAR, State.FOG],
		State.FOG: [State.MIST, State.CLOUDY],
		State.CLOUDY: [State.CLEAR, State.CLEAR, State.RAIN, State.MIST],
		State.RAIN: [State.CLOUDY, State.CLOUDY, State.STORM],
		State.STORM: [State.RAIN, State.CLOUDY],
		State.CALIMA: [State.CLEAR],
	}
	var options: Array = table[state]
	var s: int = options[_rng.randi() % options.size()]
	if s == State.CALIMA and arid < 0.3:
		s = State.CLOUDY
	return s


func _process(delta: float) -> void:
	_follow_camera()
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 3.5)
		_bolt.light_energy = _flash * (1.0 if int(_flash * 14.0) % 3 != 0 else 0.3) * 3.0
		_sky.set_shader_parameter("flash", _flash)
	_t += delta
	if _t < TICK:
		return
	var dt := _t
	_t = 0.0
	_next_change -= dt
	if _next_change <= 0.0:
		set_state(_pick_next())
	var k := 1.0 - exp(-dt * 3.0 / TRANSITION)
	var target: Dictionary = PROFILES[state]
	for key in target:
		_cur[key] = lerp(_cur[key], target[key], k)
	rain = _cur.rain
	wetness = move_toward(wetness, clampf(rain * 1.4, 0.0, 1.0), dt / (12.0 if rain > wetness else 80.0))
	# los charcos tardan en llenarse y aún más en evaporarse (antes con sol)
	var fill := clampf(rain * 1.4, 0.0, 1.0)
	puddle = move_toward(puddle, fill, dt / (45.0 if fill > puddle else lerpf(420.0, 160.0, clampf(float(_cur.sun) - 0.5, 0.0, 1.0))))
	if state == State.STORM and rain > 0.6:
		_next_bolt -= dt
		if _next_bolt <= 0.0:
			_next_bolt = _rng.randf_range(5.0, 15.0)
			strike(_rng.randf_range(150.0, 2400.0))
	_apply()


## Relámpago inmediato y trueno con el retardo que corresponde a la distancia.
func strike(meters: float) -> void:
	_flash = clampf(1.2 - meters / 3000.0, 0.35, 1.0)
	get_tree().create_timer(meters / 343.0).timeout.connect(func():
		_thunder.volume_db = lerpf(2.0, -18.0, clampf(meters / 2400.0, 0.0, 1.0))
		_thunder.pitch_scale = _rng.randf_range(0.8, 1.15)
		_thunder.play())


func _apply() -> void:
	if _world == null:
		return
	var env := _world.env
	var p := _player.global_position
	var fog: float = _cur.fog
	var dust: float = _cur.dust
	if dust > 0.01:  # la calima pesa de verdad solo en las zonas áridas
		fog = lerpf(0.001, fog, clampf(0.3 + _world.chunks.gen.desert_amount(p.x, p.z), 0.0, 1.0))
	env.fog_density = fog
	env.fog_light_color = _cur.color
	env.fog_sky_affect = clampf((fog - 0.004) * 45.0, 0.0, 0.92)
	env.fog_height_density = _cur.low
	if _cur.low > 0.001:
		var gen := _world.chunks.gen
		var low := gen.height(p.x, p.z)
		for off in [Vector2(90, 0), Vector2(-90, 0), Vector2(0, 90), Vector2(0, -90)]:
			low = minf(low, gen.height(p.x + off.x, p.z + off.y))
		env.fog_height = maxf(low, WorldGenerator.SEA_LEVEL) + 4.0
	var thick: bool = GraphicsScaler.value("volumetric") and (fog > 0.006 or float(_cur.low) > 0.03)
	env.volumetric_fog_enabled = thick
	if thick:
		env.volumetric_fog_density = fog * 1.2 + float(_cur.low) * 0.08
		env.volumetric_fog_albedo = _cur.color
		env.volumetric_fog_length = 96.0
	env.ambient_light_energy = _cur.ambient
	_world.sun.light_energy = _cur.sun
	_world.sun.light_color = _cur.sun_color
	_sky.set_shader_parameter("coverage", _cur.coverage)
	_sky.set_shader_parameter("overcast", _cur.overcast)
	_sky.set_shader_parameter("dust", dust)
	RenderingServer.global_shader_parameter_set("wind", float(_cur.wind))
	# suelo y terreno mojados (parámetros globales de shader)
	PuddleSystem.set_globals(wetness, puddle, rain)
	# agarre reducido con lluvia
	for w in _patrol.find_children("*", "VehicleWheel3D", false, false):
		(w as VehicleWheel3D).wheel_friction_slip = _patrol.wheel_friction_slip * (1.0 - 0.32 * wetness)
	_drops.emitting = rain > 0.03 and not _sheltered()
	_drops.amount_ratio = clampf(rain, 0.05, 1.0)
	var pm := _drops.process_material as ParticleProcessMaterial
	var wind: float = _cur.wind
	var gust := 1.0 + 0.5 * sin(Time.get_ticks_msec() / 900.0) * sin(Time.get_ticks_msec() / 2300.0)
	pm.gravity = Vector3(wind * 14.0 * gust, -9.8, wind * 6.0)
	_rain_audio.volume_db = linear_to_db(clampf(rain * (0.25 if _sheltered() or _player.vehicle != null else 0.6), 0.0001, 1.0))
	if rain > 0.03 and not _rain_audio.playing:
		_rain_audio.play()
	elif rain <= 0.03 and _rain_audio.playing:
		_rain_audio.stop()


func _sheltered() -> bool:
	for b: Building in _world.chunks.interiors.buildings.values():
		if b.interior != null and b.contains(_player.global_position):
			return true
	return false


func _follow_camera() -> void:
	if not _drops.emitting:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var ahead := Vector3.ZERO
	if _player.vehicle != null:
		ahead = (_player.vehicle as PatrolVehicle).linear_velocity * 0.45
	_drops.global_position = cam.global_position + Vector3(0, 9.0, 0) + ahead


func _build_rain() -> void:
	_drops = GPUParticles3D.new()
	_drops.amount = GraphicsScaler.value("rain")
	_drops.lifetime = 0.75
	_drops.emitting = false
	_drops.local_coords = false
	_drops.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 30, 60))
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 19.0
	pm.emission_ring_inner_radius = 1.9  # no llueve dentro del habitáculo
	pm.emission_ring_height = 3.0
	pm.direction = Vector3.DOWN
	pm.spread = 2.0
	pm.initial_velocity_min = 14.0
	pm.initial_velocity_max = 18.0
	_drops.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.012, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.72, 0.8, 0.9, 0.42)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	quad.material = m
	_drops.draw_pass_1 = quad
	add_child(_drops)


func _build_audio() -> void:
	_rain_audio = AudioStreamPlayer.new()
	_rain_audio.stream = _noise_stream(2.0, 0.45, false)
	add_child(_rain_audio)
	_thunder = AudioStreamPlayer.new()
	_thunder.stream = _noise_stream(3.5, 0.025, true)
	add_child(_thunder)


## Ruido filtrado: lluvia (bucle) o trueno (con envolvente que retumba).
func _noise_stream(seconds: float, smooth: float, thunder: bool) -> AudioStreamWAV:
	var rate := 22050
	var n := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var y := 0.0
	for i in n:
		y += (rng.randf_range(-1.0, 1.0) - y) * smooth
		var v := y
		if thunder:
			var t := float(i) / rate
			v = y * 6.0 * minf(1.0, t * 14.0) * exp(-t * 1.1) * (0.75 + 0.25 * sin(t * 17.0) * sin(t * 5.3))
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	if not thunder:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	return w
