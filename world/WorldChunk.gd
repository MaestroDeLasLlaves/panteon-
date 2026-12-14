extends Node2D
## Chunk procedural infinito de 512x512 usando TileMapLayer y tilesets oficiales de Ninja Adventure.

const CHUNK_SIZE: int = 512
const GRID_DIM: int = 16 # 16 tiles * 16px * scale 2 = 512px
const RESOURCE_SCRIPT := preload("res://entities/ResourceNode.gd")
const TEX_FLOOR := preload("res://assets/sprites/tilesets/tileset_floor.png")
const TEX_VILLAGE := preload("res://assets/sprites/tilesets/tileset_village_abandoned.png")

static var _shared_tileset: TileSet = null

var chunk_coord: Vector2i = Vector2i.ZERO
var biome: String = "Pradera"

var _ground_layer: TileMapLayer
var _decor_layer: TileMapLayer
var _has_river: bool = false
var _river_row: int = 7


static func _get_tileset() -> TileSet:
	if _shared_tileset != null:
		return _shared_tileset

	var ts := TileSet.new()
	ts.tile_size = Vector2i(16, 16)

	var floor_src := TileSetAtlasSource.new()
	floor_src.texture = TEX_FLOOR
	floor_src.texture_region_size = Vector2i(16, 16)
	for x in range(22):
		for y in range(26):
			floor_src.create_tile(Vector2i(x, y))
	ts.add_source(floor_src, 0)

	var village_src := TileSetAtlasSource.new()
	village_src.texture = TEX_VILLAGE
	village_src.texture_region_size = Vector2i(16, 16)
	for x in range(20):
		for y in range(12):
			village_src.create_tile(Vector2i(x, y))
	ts.add_source(village_src, 1)

	_shared_tileset = ts
	return _shared_tileset


func generate(coord: Vector2i, noise: FastNoiseLite, mobs_container: Node2D, mob_script: Script) -> void:
	chunk_coord = coord
	position = Vector2(coord.x * CHUNK_SIZE, coord.y * CHUNK_SIZE)

	var ts := _get_tileset()
	_ground_layer = TileMapLayer.new()
	_ground_layer.tile_set = ts
	_ground_layer.scale = Vector2(2.0, 2.0)
	_ground_layer.z_index = -3
	add_child(_ground_layer)

	_decor_layer = TileMapLayer.new()
	_decor_layer.tile_set = ts
	_decor_layer.scale = Vector2(2.0, 2.0)
	_decor_layer.z_index = -2
	add_child(_decor_layer)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(coord.x * 73856093, coord.y * 19349663))

	if coord == Vector2i.ZERO:
		biome = "Aldea Central"
		_paint_ground(rng, [Vector2i(0, 12), Vector2i(1, 12), Vector2i(2, 12), Vector2i(3, 12), Vector2i(4, 12)])
		_paint_central_village()
		return

	var n_val := noise.get_noise_2d(coord.x * 18.0, coord.y * 18.0)
	var m_val := noise.get_noise_2d(coord.x * 18.0 + 400.0, coord.y * 18.0 + 400.0)

	var tiles: Array[Vector2i] = [Vector2i(0, 12), Vector2i(1, 12), Vector2i(2, 12), Vector2i(3, 12)]
	if n_val < -0.25:
		biome = "Bosque Denso"
		tiles = [Vector2i(11, 12), Vector2i(12, 12), Vector2i(13, 12), Vector2i(14, 12)]
	elif n_val > 0.30:
		biome = "Montana Rocosa"
		tiles = [Vector2i(11, 19), Vector2i(12, 19), Vector2i(13, 19), Vector2i(14, 19)]
	elif m_val < -0.22:
		biome = "Desierto Dorado"
		tiles = [Vector2i(0, 5), Vector2i(1, 5), Vector2i(2, 5), Vector2i(3, 5)]
	elif m_val > 0.32:
		biome = "Pantano Arcano"
		tiles = [Vector2i(11, 8), Vector2i(12, 8), Vector2i(13, 8), Vector2i(14, 8)]
	else:
		biome = "Pradera"

	_paint_ground(rng, tiles)

	if abs(noise.get_noise_2d(coord.x * 7.0, coord.y * 2.0)) < 0.06:
		_has_river = true
		_river_row = rng.randi_range(4, 11)
		_paint_river()

	_spawn_resources(rng)
	_spawn_mobs(rng, mobs_container, mob_script)


func _paint_ground(rng: RandomNumberGenerator, variants: Array[Vector2i]) -> void:
	for x in range(GRID_DIM):
		for y in range(GRID_DIM):
			var pick: Vector2i = variants[rng.randi() % variants.size()]
			_ground_layer.set_cell(Vector2i(x, y), 0, pick)


func _paint_river() -> void:
	for x in range(GRID_DIM):
		_ground_layer.set_cell(Vector2i(x, _river_row - 1), 0, Vector2i(1, 8))
		_ground_layer.set_cell(Vector2i(x, _river_row), 0, Vector2i(4, 22))
		_ground_layer.set_cell(Vector2i(x, _river_row + 1), 0, Vector2i(5, 22))


func _paint_central_village() -> void:
	# Caminos en cruz de la plaza
	for i in range(GRID_DIM):
		_ground_layer.set_cell(Vector2i(i, 7), 0, Vector2i(1, 8))
		_ground_layer.set_cell(Vector2i(i, 8), 0, Vector2i(2, 8))
		_ground_layer.set_cell(Vector2i(7, i), 0, Vector2i(1, 8))
		_ground_layer.set_cell(Vector2i(8, i), 0, Vector2i(2, 8))

	# Dos casas pixel-art reales del tileset (4x5 tiles cada una)
	_stamp_village_house(Vector2i(2, 1))
	_stamp_village_house(Vector2i(10, 1))


func _stamp_village_house(top_left: Vector2i) -> void:
	for dx in range(4):
		for dy in range(5):
			_decor_layer.set_cell(top_left + Vector2i(dx, dy), 1, Vector2i(12 + dx, 6 + dy))


func _spawn_resources(rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(4, 9)
	for i in range(count):
		var gx := rng.randi_range(1, GRID_DIM - 2)
		var gy := rng.randi_range(1, GRID_DIM - 2)
		if _has_river and abs(gy - _river_row) <= 1:
			continue
		var pos := Vector2(gx * 32.0 + 16.0, gy * 32.0 + 16.0)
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
	if chunk_coord == Vector2i.ZERO:
		draw_string(ThemeDB.fallback_font, Vector2(180, 224), "ALDEA CENTRAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffd166"))
		# Velo de Hierro en esquina del chunk inicial
		draw_rect(Rect2(20, 360, 130, 130), Color(0.08, 0.05, 0.14, 0.85))
		draw_rect(Rect2(20, 360, 130, 130), Color("#9d4edd"), false, 3.0)
		draw_string(ThemeDB.fallback_font, Vector2(28, 382), "VELO DE HIERRO", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#e0aaff"))
