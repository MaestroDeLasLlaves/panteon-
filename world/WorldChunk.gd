extends Node2D
## Chunk procedural infinito de 512x512 con biomas suaves por tile y rios continuos sin cortes.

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
var _tile_biomes: Dictionary = {} # Vector2i local -> String
var _water_tiles: Dictionary = {} # Vector2i local -> bool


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


static func sample_tile_biome(wx: int, wy: int, noise: FastNoiseLite) -> String:
	# Aldea central suave alrededor del origen
	var dist_origin := Vector2(wx - 8, wy - 8).length()
	if dist_origin < 9.0:
		return "Aldea Central"

	# Rios continuos con ridged noise global (cruzan chunks sin cortarse)
	var warp_x := noise.get_noise_2d(wx * 0.4 + 200.0, wy * 0.4) * 5.0
	var warp_y := noise.get_noise_2d(wx * 0.4, wy * 0.4 - 200.0) * 5.0
	var river_n := absf(noise.get_noise_2d((wx + warp_x) * 0.65 + 1200.0, (wy + warp_y) * 0.65 - 800.0))
	if river_n < 0.048:
		return "Rio"
	if river_n < 0.072:
		return "Orilla"

	var elev := noise.get_noise_2d(wx * 1.35, wy * 1.35)
	var moist := noise.get_noise_2d(wx * 1.1 + 500.0, wy * 1.1 + 500.0)
	var temp := noise.get_noise_2d(wx * 0.9 - 350.0, wy * 0.9 + 250.0)

	if elev > 0.34:
		return "Montana Rocosa"
	if temp > 0.24 and moist < 0.08:
		return "Desierto Dorado"
	if moist > 0.26 and elev < 0.12:
		return "Pantano Arcano"
	if moist > 0.06 or elev < -0.18:
		return "Bosque Denso"
	return "Pradera"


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

	# Bioma predominante del centro del chunk para referencia
	biome = sample_tile_biome(coord.x * GRID_DIM + 8, coord.y * GRID_DIM + 8, noise)

	for lx in range(GRID_DIM):
		for ly in range(GRID_DIM):
			var wx := coord.x * GRID_DIM + lx
			var wy := coord.y * GRID_DIM + ly
			var tb := sample_tile_biome(wx, wy, noise)
			var cell := Vector2i(lx, ly)
			_tile_biomes[cell] = tb
			if tb == "Rio":
				_water_tiles[cell] = true
			_ground_layer.set_cell(cell, 0, _pick_tile_for_biome(tb, rng))

	if coord == Vector2i.ZERO:
		_paint_central_village()
	else:
		_spawn_resources(rng)
		_spawn_mobs(rng, mobs_container, mob_script)


func _pick_tile_for_biome(tb: String, rng: RandomNumberGenerator) -> Vector2i:
	var pool: Array[Vector2i]
	match tb:
		"Rio":
			pool = [Vector2i(4, 22), Vector2i(5, 22), Vector2i(6, 22)]
		"Orilla":
			pool = [Vector2i(1, 8), Vector2i(2, 8), Vector2i(0, 5)]
		"Bosque Denso":
			pool = [Vector2i(11, 12), Vector2i(12, 12), Vector2i(13, 12), Vector2i(14, 12)]
		"Montana Rocosa":
			pool = [Vector2i(11, 19), Vector2i(12, 19), Vector2i(13, 19), Vector2i(14, 19)]
		"Desierto Dorado":
			pool = [Vector2i(0, 5), Vector2i(1, 5), Vector2i(2, 5), Vector2i(3, 5)]
		"Pantano Arcano":
			pool = [Vector2i(11, 8), Vector2i(12, 8), Vector2i(13, 8), Vector2i(14, 8)]
		_:
			pool = [Vector2i(0, 12), Vector2i(1, 12), Vector2i(2, 12), Vector2i(3, 12), Vector2i(4, 12)]
	return pool[rng.randi() % pool.size()]


func _paint_central_village() -> void:
	for i in range(GRID_DIM):
		_ground_layer.set_cell(Vector2i(i, 7), 0, Vector2i(1, 8))
		_ground_layer.set_cell(Vector2i(i, 8), 0, Vector2i(2, 8))
		_ground_layer.set_cell(Vector2i(7, i), 0, Vector2i(1, 8))
		_ground_layer.set_cell(Vector2i(8, i), 0, Vector2i(2, 8))
	_stamp_village_house(Vector2i(2, 1))
	_stamp_village_house(Vector2i(10, 1))


func _stamp_village_house(top_left: Vector2i) -> void:
	for dx in range(4):
		for dy in range(5):
			_decor_layer.set_cell(top_left + Vector2i(dx, dy), 1, Vector2i(12 + dx, 6 + dy))


func get_local_biome(local_pos: Vector2) -> String:
	var lx := clampi(int(floor(local_pos.x / 32.0)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.y / 32.0)), 0, GRID_DIM - 1)
	return str(_tile_biomes.get(Vector2i(lx, ly), biome))


func is_near_water(local_pos: Vector2) -> bool:
	var lx := int(floor(local_pos.x / 32.0))
	var ly := int(floor(local_pos.y / 32.0))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if _water_tiles.has(Vector2i(lx + dx, ly + dy)):
				return true
	return false


func _spawn_resources(rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(5, 10)
	for i in range(count):
		var gx := rng.randi_range(1, GRID_DIM - 2)
		var gy := rng.randi_range(1, GRID_DIM - 2)
		var tb := str(_tile_biomes.get(Vector2i(gx, gy), "Pradera"))
		if tb == "Rio" or tb == "Aldea Central":
			continue
		var pos := Vector2(gx * 32.0 + 16.0, gy * 32.0 + 16.0)
		var kind := "arbol"
		match tb:
			"Bosque Denso":
				kind = "arbol" if rng.randf() < 0.72 else "bayas"
			"Montana Rocosa":
				kind = "oro" if rng.randf() < 0.34 else "roca"
			"Desierto Dorado":
				kind = "oro" if rng.randf() < 0.24 else "roca"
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
		var gx := rng.randi_range(2, GRID_DIM - 3)
		var gy := rng.randi_range(2, GRID_DIM - 3)
		var tb := str(_tile_biomes.get(Vector2i(gx, gy), "Pradera"))
		if tb == "Rio":
			continue
		var kind := "Lobo"
		match tb:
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
		mob.position = position + Vector2(gx * 32.0 + 16.0, gy * 32.0 + 16.0)
		mobs_container.add_child(mob)


func _draw() -> void:
	if chunk_coord == Vector2i.ZERO:
		draw_string(ThemeDB.fallback_font, Vector2(180, 224), "ALDEA CENTRAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffd166"))
		draw_rect(Rect2(20, 360, 130, 130), Color(0.08, 0.05, 0.14, 0.85))
		draw_rect(Rect2(20, 360, 130, 130), Color("#9d4edd"), false, 3.0)
		draw_string(ThemeDB.fallback_font, Vector2(28, 382), "VELO DE HIERRO", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#e0aaff"))
