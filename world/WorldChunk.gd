extends Node2D
## Chunk procedural infinito de 512x512 con biomas, detalles organicos, recursos y criaturas.

const CHUNK_SIZE: int = 512
const RESOURCE_SCRIPT := preload("res://entities/ResourceNode.gd")

var chunk_coord: Vector2i = Vector2i.ZERO
var biome: String = "Pradera"
var _ground_color: Color = Color("#2d4a2d")
var _tufts: Array[Vector2] = []
var _has_river: bool = false
var _river_y: float = 220.0


func generate(coord: Vector2i, noise: FastNoiseLite, mobs_container: Node2D, mob_script: Script) -> void:
	chunk_coord = coord
	position = Vector2(coord.x * CHUNK_SIZE, coord.y * CHUNK_SIZE)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(coord.x * 73856093, coord.y * 19349663))

	# El chunk (0,0) siempre es la Aldea Inicial segura
	if coord == Vector2i.ZERO:
		biome = "Aldea Central"
		_ground_color = Color("#345232")
		_populate_tufts(rng, 18)
		return

	var n_val := noise.get_noise_2d(coord.x * 18.0, coord.y * 18.0)
	var m_val := noise.get_noise_2d(coord.x * 18.0 + 400.0, coord.y * 18.0 + 400.0)

	if n_val < -0.25:
		biome = "Bosque Denso"
		_ground_color = Color("#1e3b22")
	elif n_val > 0.30:
		biome = "Montana Rocosa"
		_ground_color = Color("#46494c")
	elif m_val < -0.22:
		biome = "Desierto Dorado"
		_ground_color = Color("#9c824c")
	elif m_val > 0.32:
		biome = "Pantano Arcano"
		_ground_color = Color("#2b3a3a")
	else:
		biome = "Pradera"
		_ground_color = Color("#2d4a2d")

	# Rios ocasionales
	if abs(noise.get_noise_2d(coord.x * 7.0, coord.y * 2.0)) < 0.06:
		_has_river = true
		_river_y = rng.randf_range(120.0, 360.0)

	_populate_tufts(rng, 14)
	_spawn_resources(rng)
	_spawn_mobs(rng, mobs_container, mob_script)


func _populate_tufts(rng: RandomNumberGenerator, count: int) -> void:
	for i in range(count):
		_tufts.append(Vector2(rng.randf_range(16, CHUNK_SIZE - 16), rng.randf_range(16, CHUNK_SIZE - 16)))


func _spawn_resources(rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(4, 9)
	for i in range(count):
		var pos := Vector2(rng.randf_range(40, CHUNK_SIZE - 40), rng.randf_range(40, CHUNK_SIZE - 40))
		if _has_river and abs(pos.y - _river_y) < 50.0:
			continue
		var kind := "arbol"
		match biome:
			"Bosque Denso":
				kind = "arbol" if rng.randf() < 0.72 else "bayas"
			"Montana Rocosa":
				kind = "oro" if rng.randf() < 0.32 else "roca"
			"Desierto Dorado":
				kind = "oro" if rng.randf() < 0.25 else "roca"
			"Pantano Arcano":
				kind = "altar" if rng.randf() < 0.16 else ("bayas" if rng.randf() < 0.5 else "arbol")
			_:
				var roll := rng.randf()
				if roll < 0.48:
					kind = "arbol"
				elif roll < 0.72:
					kind = "bayas"
				elif roll < 0.92:
					kind = "roca"
				else:
					kind = "altar"

		var res := Node2D.new()
		res.set_script(RESOURCE_SCRIPT)
		res.setup(kind)
		res.position = pos
		add_child(res)


func _spawn_mobs(rng: RandomNumberGenerator, mobs_container: Node2D, mob_script: Script) -> void:
	if chunk_coord.length() < 1.2:
		return
	var mob_count := rng.randi_range(1, 3)
	for i in range(mob_count):
		var kind := "Lobo"
		match biome:
			"Pantano Arcano":
				kind = "Slime"
			"Montana Rocosa":
				kind = "Golem" if rng.randf() < 0.3 else "Esqueleto"
			"Desierto Dorado":
				kind = "Esqueleto"
			_:
				kind = "Lobo" if rng.randf() < 0.6 else "Slime"
		var mob := Node2D.new()
		mob.set_script(mob_script)
		mob.setup(kind)
		mob.position = position + Vector2(rng.randf_range(60, CHUNK_SIZE - 60), rng.randf_range(60, CHUNK_SIZE - 60))
		mobs_container.add_child(mob)


func _draw() -> void:
	draw_rect(Rect2(0, 0, CHUNK_SIZE, CHUNK_SIZE), _ground_color)
	draw_rect(Rect2(0, 0, CHUNK_SIZE, CHUNK_SIZE), Color(1, 1, 1, 0.03), false, 1.0)

	if _has_river:
		draw_rect(Rect2(0, _river_y - 38, CHUNK_SIZE, 76), Color("#8a795d"))
		draw_rect(Rect2(0, _river_y - 28, CHUNK_SIZE, 56), Color("#236696"))

	for t in _tufts:
		draw_line(t, t + Vector2(-3, -6), Color(1, 1, 1, 0.14), 1.5)
		draw_line(t, t + Vector2(3, -7), Color(0, 0, 0, 0.14), 1.5)

	if chunk_coord == Vector2i.ZERO:
		# Plaza central en el chunk inicial
		draw_rect(Rect2(90, 90, 332, 332), Color("#6e6253"))
		draw_rect(Rect2(90, 90, 332, 332), Color("#9c8c78"), false, 3.0)
		draw_circle(Vector2(256, 256), 28.0, Color("#2c82c9"))
		draw_circle(Vector2(256, 256), 34.0, Color("#adb5bd"), false, 4.0)
		draw_string(ThemeDB.fallback_font, Vector2(165, 114), "ALDEA CENTRAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffd166"))
		# Velo de Hierro en esquina del chunk inicial
		draw_rect(Rect2(20, 360, 130, 130), Color("#181424"))
		draw_rect(Rect2(20, 360, 130, 130), Color("#9d4edd"), false, 3.0)
		draw_string(ThemeDB.fallback_font, Vector2(28, 382), "VELO DE HIERRO", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#e0aaff"))
