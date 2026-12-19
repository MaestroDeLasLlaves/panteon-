class_name AudioBank
extends RefCounted
## Sonidos del juego. Si existe la grabación en res://assets/audio se usa; si no, se sintetiza.
## Nombres esperados: footstep_concrete_000.ogg…, footstep_grass_000.ogg…, engine.ogg,
## siren_hilo.ogg, siren_wail.ogg, siren_yelp.ogg.

const DIR := "res://assets/audio/"
const RATE := 22050

static var _cache := {}


## Grabación con ese nombre (.ogg o .wav), o null.
static func file(name_: String) -> AudioStream:
	if not _cache.has(name_):
		var found: AudioStream = null
		for ext in [".ogg", ".wav"]:
			if ResourceLoader.exists(DIR + name_ + ext):
				found = load(DIR + name_ + ext)
				break
		if found is AudioStreamOggVorbis and (name_ == "engine" or name_.begins_with("siren")):
			found.loop = true
		_cache[name_] = found
	return _cache[name_]


## Una pisada al azar para el tipo de suelo ("concrete" o "grass").
static func step(surface: String) -> AudioStream:
	var i := randi() % 5
	var real := file("footstep_%s_00%d" % [surface, i])
	if real != null:
		return real
	var key := "synth_step_%s_%d" % [surface, i]
	if not _cache.has(key):
		_cache[key] = _synth_step(surface == "grass", i)
	return _cache[key]


static func engine() -> AudioStream:
	var real := file("engine")
	if real != null:
		return real
	if not _cache.has("synth_engine"):
		_cache["synth_engine"] = _synth_engine()
	return _cache["synth_engine"]


static func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples.size()
	return wav


## Golpe de tacón (grave y seco) y, medio instante después, el roce de la suela.
static func _synth_step(soft: bool, variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 71 + (13 if soft else 5)
	var out := PackedFloat32Array()
	out.resize(int(RATE * 0.16))
	var low := 0.0
	var k := 0.35 if soft else 0.6
	for i in out.size():
		var t := float(i) / RATE
		low += (rng.randf_range(-1.0, 1.0) - low) * k
		var heel := sin(TAU * (85.0 + variant * 6.0) * t) * exp(-t * 55.0)
		var scuff := low * (exp(-t * 60.0) + 0.55 * exp(-absf(t - 0.055) * 70.0))
		out[i] = heel * (0.25 if soft else 0.5) + scuff * (0.55 if soft else 0.4)
	return _wav(out, false)


## Cuatro cilindros al ralentí: explosiones a 28 Hz con armónicos y algo de admisión.
static func _synth_engine() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var out := PackedFloat32Array()
	out.resize(RATE)  # un segundo exacto: todos los armónicos son enteros y el bucle no salta
	var low := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var fire := pow(maxf(0.0, sin(TAU * 28.0 * t)), 3.0)
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.12
		out[i] = 0.34 * sin(TAU * 56.0 * t) + 0.2 * sin(TAU * 84.0 * t + 1.1) + 0.12 * sin(TAU * 112.0 * t) \
			+ 0.3 * fire + low * (0.25 + 0.6 * fire)
		out[i] *= 0.7 + 0.08 * sin(TAU * 7.0 * t)
	return _wav(out, true)


## Suelo que se pisa en un punto: asfalto/acera dentro de poblaciones y vías; hierba fuera.
static func surface_at(tree: SceneTree, p: Vector3) -> String:
	if absf(p.x) < WorldBuilder.HALF + 12.0 and absf(p.z) < WorldBuilder.HALF + 12.0:
		return "concrete"
	var chunks := tree.get_first_node_in_group("chunk_manager") as ChunkManager
	if chunks == null or chunks.roads.near_road(p.x, p.z, 2.5):
		return "concrete"
	var d: Dictionary = chunks.settlements.info(SettlementDirector.cell_of(p.x, p.z))
	var at: Vector3 = d.pos
	return "concrete" if Vector2(p.x - at.x, p.z - at.z).length() < float(d.radius) else "grass"


## Pisada en el sitio del personaje, con un altavoz propio que se crea la primera vez.
static func footstep(who: Node3D, volume_db: float = -8.0) -> void:
	var player := who.get_node_or_null("Steps") as AudioStreamPlayer3D
	if player == null:
		player = AudioStreamPlayer3D.new()
		player.name = "Steps"
		player.unit_size = 4.0
		player.max_distance = 22.0
		who.add_child(player)
	player.stream = step(surface_at(who.get_tree(), who.global_position))
	player.volume_db = volume_db
	player.pitch_scale = randf_range(0.92, 1.08)
	player.play()
