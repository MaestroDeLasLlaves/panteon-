extends Node2D
## Chunk procedural pseudo-3D de 512x512 (16x16 tiles nativos de 32x32 px).
## Usa autotiling organico de 16 estados para playas, costas, mesetas redondeadas,
## acantilados estriados sin picos 1x1, cascadas reales y agua animada sincronizada.

const CHUNK_SIZE: int = 512
const GRID_DIM: int = 16
const RESOURCE_SCRIPT := preload("res://entities/ResourceNode.gd")
const PROP_OCCLUSION_SCRIPT := preload("res://world/PropOcclusionNode.gd")
const TEX_FLOOR := preload("res://assets/sprites/tilesets/tileset_floor.png")
const TEX_VILLAGE := preload("res://assets/sprites/tilesets/tileset_village_abandoned.png")
const TEX_HD_WORLD := preload("res://assets/sprites/tilesets/tileset_hd_world.png")
const TEX_PROPS_HD := preload("res://assets/sprites/tilesets/props_hd_world.png")
const TEX_SINKHOLE := preload("res://assets/sprites/tilesets/sinkhole_craggy.png")
const TEX_SINKHOLE_POOL := preload("res://assets/sprites/tilesets/sinkhole_pool.png")
const TEX_SINKHOLE_CRYSTAL := preload("res://assets/sprites/tilesets/sinkhole_crystal.png")
const TEX_HOUSE_HD := preload("res://assets/sprites/tilesets/village_house_hd.png")
const TEX_RUINS_V3 := preload("res://assets/sprites/tilesets/ruins_v3.png")
const TEX_BRIDGES_V3 := preload("res://assets/sprites/tilesets/bridges_v3.png")
const TEX_WILDFLOWERS := preload("res://assets/sprites/tilesets/wildflowers_cluster.png")
const TEX_BOULDERS := preload("res://assets/sprites/tilesets/boulder_cluster.png")
const SHADER_TERRAIN_DETAIL := preload("res://world/world_terrain_detail.gdshader")

static var _shared_hd_tileset: TileSet = null
static var _shared_village_tileset: TileSet = null
static var _shared_ground_mat: ShaderMaterial = null
static var _blob47_map: Dictionary = {}

var chunk_coord: Vector2i = Vector2i.ZERO
var biome: String = "Pradera"

var _ground_layer: TileMapLayer
var _cliff_layer: TileMapLayer
var _decor_layer: TileMapLayer
var _village_layer: TileMapLayer
var _flat_props: Node2D
var _ysort_props: Node2D
var _tile_biomes: Dictionary = {}
var _water_tiles: Dictionary = {}
var _climb_tiles: Dictionary = {}
var _elev_map: Dictionary = {}
var _bridge_tiles: Dictionary = {}
var _occupied_cells: Dictionary = {}
var _cliff_wall_cells: Dictionary = {}
var _collision_body: StaticBody2D


static func _get_hd_tileset() -> TileSet:
	if _shared_hd_tileset != null:
		return _shared_hd_tileset

	var ts := TileSet.new()
	ts.tile_size = Vector2i(64, 64)
	var src := TileSetAtlasSource.new()
	src.texture = TEX_HD_WORLD
	src.texture_region_size = Vector2i(64, 64)

	for x in range(16):
		for y in range(26):
			# Fila 1 cols 0..11 (agua/cascada) y Fila 3 cols 0..3 (pantano) son strips de 4 frames
			if y == 1 and x < 12 and (x % 4 != 0):
				continue
			if y == 3 and x < 4 and (x % 4 != 0):
				continue
			if y in [6, 9, 12, 15, 18, 21, 25] and x == 15:
				continue # slot 48 vacio en bloques 47-blob
			src.create_tile(Vector2i(x, y))

	for anim_x in [0, 4, 8]:
		var coord := Vector2i(anim_x, 1)
		src.set_tile_animation_columns(coord, 4)
		src.set_tile_animation_frames_count(coord, 4)
		src.set_tile_animation_speed(coord, 7.5 if anim_x == 8 else 3.2)

	var swamp_coord := Vector2i(0, 3)
	src.set_tile_animation_columns(swamp_coord, 4)
	src.set_tile_animation_frames_count(swamp_coord, 4)
	src.set_tile_animation_speed(swamp_coord, 2.2)

	ts.add_source(src, 0)
	_shared_hd_tileset = ts
	return _shared_hd_tileset


static func _blob47_coord(start_row: int, raw_mask8: int) -> Vector2i:
	if _blob47_map.is_empty():
		var list: Array[int] = []
		var seen: Dictionary = {}
		for m in range(256):
			var cm := m & 15
			if (m & 1) != 0 and (m & 2) != 0 and (m & 16) != 0: cm |= 16
			if (m & 4) != 0 and (m & 2) != 0 and (m & 32) != 0: cm |= 32
			if (m & 4) != 0 and (m & 8) != 0 and (m & 64) != 0: cm |= 64
			if (m & 1) != 0 and (m & 8) != 0 and (m & 128) != 0: cm |= 128
			if not seen.has(cm):
				seen[cm] = true
				list.append(cm)
		list.sort()
		for i in range(list.size()):
			_blob47_map[list[i]] = i
	var cm := raw_mask8 & 15
	if (raw_mask8 & 1) != 0 and (raw_mask8 & 2) != 0 and (raw_mask8 & 16) != 0: cm |= 16
	if (raw_mask8 & 4) != 0 and (raw_mask8 & 2) != 0 and (raw_mask8 & 32) != 0: cm |= 32
	if (raw_mask8 & 4) != 0 and (raw_mask8 & 8) != 0 and (raw_mask8 & 64) != 0: cm |= 64
	if (raw_mask8 & 1) != 0 and (raw_mask8 & 8) != 0 and (raw_mask8 & 128) != 0: cm |= 128
	var idx: int = int(_blob47_map.get(cm, 46))
	return Vector2i(idx % 16, start_row + int(idx / 16))


static func _get_ground_material() -> ShaderMaterial:
	if _shared_ground_mat == null:
		_shared_ground_mat = ShaderMaterial.new()
		_shared_ground_mat.shader = SHADER_TERRAIN_DETAIL
	return _shared_ground_mat


static func _get_village_tileset() -> TileSet:
	if _shared_village_tileset != null:
		return _shared_village_tileset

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

	_shared_village_tileset = ts
	return _shared_village_tileset


static func _is_ravine(wx: int, wy: int, noise: FastNoiseLite) -> bool:
	if Vector2(wx - 8, wy - 8).length() < 9.5:
		return false
	var rn := absf(noise.get_noise_2d(wx * 0.44 - 900.0, wy * 0.44 + 650.0))
	return rn < 0.015


static func _is_highland_stream(wx: int, wy: int, noise: FastNoiseLite) -> bool:
	if Vector2(wx - 8, wy - 8).length() < 8.0:
		return false
	var warp_x := noise.get_noise_2d(wx * 0.22 + 200.0, wy * 0.22) * 8.5
	var warp_y := noise.get_noise_2d(wx * 0.22, wy * 0.22 - 200.0) * 8.5
	var n := noise.get_noise_2d((wx + warp_x) * 0.48, (wy + warp_y) * 0.48)
	if n < 0.06:
		return false
	var river_n := absf(noise.get_noise_2d((wx + warp_x) * 0.36 + 1200.0, (wy + warp_y) * 0.36 - 800.0))
	return river_n < 0.042


static func _raw_elevation(wx: int, wy: int, noise: FastNoiseLite) -> int:
	if Vector2(wx - 8, wy - 8).length() < 5.0:
		return 2

	# Domain warping amplio para zonas grandes y organicas
	var warp_x := noise.get_noise_2d(wx * 0.22 + 200.0, wy * 0.22) * 8.5
	var warp_y := noise.get_noise_2d(wx * 0.22, wy * 0.22 - 200.0) * 8.5
	var n := noise.get_noise_2d((wx + warp_x) * 0.48, (wy + warp_y) * 0.48)

	# Rios en zonas bajas (en mesetas elev >= 3 fluyen arriba para caer en cascadas reales!)
	var river_n := absf(noise.get_noise_2d((wx + warp_x) * 0.36 + 1200.0, (wy + warp_y) * 0.36 - 800.0))
	if n < 0.06:
		if river_n < 0.024:
			return 0
		if river_n < 0.054:
			return 1

	if n < -0.36:
		return 0
	if n < -0.22:
		return 1
	if n < 0.06:
		return 2
	if n < 0.24:
		return 3
	if n < 0.42:
		return 4
	return 5


static func sample_elevation(wx: int, wy: int, noise: FastNoiseLite) -> int:
	# Suavizado determinista por vecinos cardinales para eliminar cualquier pico, tira o hueco 1x1
	var c := _raw_elevation(wx, wy, noise)
	var n := _raw_elevation(wx, wy - 1, noise)
	var s := _raw_elevation(wx, wy + 1, noise)
	var e := _raw_elevation(wx + 1, wy, noise)
	var w := _raw_elevation(wx - 1, wy, noise)

	var same_or_higher := (1 if n >= c else 0) + (1 if s >= c else 0) + (1 if e >= c else 0) + (1 if w >= c else 0)
	if c >= 3 and same_or_higher < 2:
		var arr := [n, s, e, w]
		arr.sort()
		return arr[1]
	var same := (1 if n == c else 0) + (1 if s == c else 0) + (1 if e == c else 0) + (1 if w == c else 0)
	if same == 0:
		var arr2 := [n, s, e, w]
		arr2.sort()
		return arr2[1]
	return c


static func _is_beach_tile(wx: int, wy: int, noise: FastNoiseLite) -> bool:
	if sample_elevation(wx, wy, noise) != 2:
		return false
	if Vector2(wx - 8, wy - 8).length() < 5.0:
		return false
	return (
		sample_elevation(wx, wy - 1, noise) <= 1 or
		sample_elevation(wx + 1, wy, noise) <= 1 or
		sample_elevation(wx, wy + 1, noise) <= 1 or
		sample_elevation(wx - 1, wy, noise) <= 1
	)


static func sample_tile_biome(wx: int, wy: int, noise: FastNoiseLite) -> String:
	if Vector2(wx - 8, wy - 8).length() < 5.0:
		return "Aldea Central"

	var elev := sample_elevation(wx, wy, noise)
	if elev == 0:
		return "Rio"
	if elev == 1:
		return "Orilla"

	var moist := noise.get_noise_2d(wx * 0.9 + 500.0, wy * 0.9 + 500.0)
	var temp := noise.get_noise_2d(wx * 0.75 - 350.0, wy * 0.75 + 250.0)

	if elev >= 5 or (elev == 4 and moist < 0.10):
		return "Montana Rocosa"
	if temp > 0.24 and moist < 0.08 and Vector2(wx - 8, wy - 8).length() > 18.0:
		return "Desierto Dorado"
	if moist > 0.32 and elev == 2 and Vector2(wx - 8, wy - 8).length() > 22.0:
		return "Pantano Arcano"
	if moist > 0.06 or elev >= 4:
		return "Bosque Denso"
	return "Pradera"


func generate(coord: Vector2i, noise: FastNoiseLite, mobs_container: Node2D, mob_script: Script) -> void:
	chunk_coord = coord
	position = Vector2(coord.x * CHUNK_SIZE, coord.y * CHUNK_SIZE)
	y_sort_enabled = true

	for child in get_children():
		child.queue_free()
	_tile_biomes.clear()
	_water_tiles.clear()
	_climb_tiles.clear()
	_elev_map.clear()
	_bridge_tiles.clear()
	_occupied_cells.clear()
	_cliff_wall_cells.clear()

	_collision_body = StaticBody2D.new()
	_collision_body.name = "ChunkColliders"
	_collision_body.collision_layer = 1
	_collision_body.collision_mask = 0
	add_child(_collision_body)

	var hd_ts := _get_hd_tileset()
	_ground_layer = TileMapLayer.new()
	_ground_layer.tile_set = hd_ts
	_ground_layer.scale = Vector2(0.5, 0.5)
	_ground_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_ground_layer.material = _get_ground_material()
	_ground_layer.z_index = -10
	add_child(_ground_layer)

	_cliff_layer = TileMapLayer.new()
	_cliff_layer.tile_set = hd_ts
	_cliff_layer.scale = Vector2(0.5, 0.5)
	_cliff_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_cliff_layer.z_index = -8
	add_child(_cliff_layer)

	_decor_layer = TileMapLayer.new()
	_decor_layer.tile_set = hd_ts
	_decor_layer.scale = Vector2(0.5, 0.5)
	_decor_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_decor_layer.z_index = -6
	add_child(_decor_layer)

	_flat_props = Node2D.new()
	_flat_props.name = "FlatProps"
	_flat_props.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_flat_props.z_index = -5
	add_child(_flat_props)

	_ysort_props = Node2D.new()
	_ysort_props.name = "YSortProps"
	_ysort_props.y_sort_enabled = true
	_ysort_props.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_ysort_props.z_index = 0
	add_child(_ysort_props)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(coord.x * 73856093, coord.y * 19349663))
	biome = sample_tile_biome(coord.x * GRID_DIM + 8, coord.y * GRID_DIM + 8, noise)

	var placed_sinkhole := false

	for lx in range(GRID_DIM):
		for ly in range(GRID_DIM):
			var wx := coord.x * GRID_DIM + lx
			var wy := coord.y * GRID_DIM + ly
			var elev := sample_elevation(wx, wy, noise)
			var e_n := sample_elevation(wx, wy - 1, noise)
			var e_e := sample_elevation(wx + 1, wy, noise)
			var e_s := sample_elevation(wx, wy + 1, noise)
			var e_w := sample_elevation(wx - 1, wy, noise)
			var e_ne := sample_elevation(wx + 1, wy - 1, noise)
			var e_se := sample_elevation(wx + 1, wy + 1, noise)
			var e_sw := sample_elevation(wx - 1, wy + 1, noise)
			var e_nw := sample_elevation(wx - 1, wy - 1, noise)

			var tb := sample_tile_biome(wx, wy, noise)
			var cell := Vector2i(lx, ly)
			_tile_biomes[cell] = tb
			_elev_map[cell] = elev

			if elev == 0:
				_water_tiles[cell] = 3
				var d_m8 := (1 if e_n == 0 else 0) | (2 if e_e == 0 else 0) | (4 if e_s == 0 else 0) | (8 if e_w == 0 else 0) | (16 if e_ne == 0 else 0) | (32 if e_se == 0 else 0) | (64 if e_sw == 0 else 0) | (128 if e_nw == 0 else 0)
				_ground_layer.set_cell(cell, 0, _blob47_coord(10, d_m8) if d_m8 < 255 else Vector2i(4, 1))
			elif elev == 1:
				var w_m8 := (1 if e_n <= 1 else 0) | (2 if e_e <= 1 else 0) | (4 if e_s <= 1 else 0) | (8 if e_w <= 1 else 0) | (16 if e_ne <= 1 else 0) | (32 if e_se <= 1 else 0) | (64 if e_sw <= 1 else 0) | (128 if e_nw <= 1 else 0)
				_water_tiles[cell] = 1 if (w_m8 & 15) < 15 else 2
				if (w_m8 & 15) < 15 or w_m8 != 255:
					_ground_layer.set_cell(cell, 0, _blob47_coord(7, w_m8))
				else:
					_ground_layer.set_cell(cell, 0, Vector2i(0, 1))
					var r_prop := rng.randf()
					if r_prop < 0.035:
						_decor_layer.set_cell(cell, 0, Vector2i(13, 1))
					elif r_prop < 0.06:
						_decor_layer.set_cell(cell, 0, Vector2i(14, 1))
					elif r_prop < 0.085:
						_decor_layer.set_cell(cell, 0, Vector2i(15, 1))
			elif elev >= 2 and _is_ravine(wx, wy, noise) and coord != Vector2i.ZERO and e_n >= 2 and e_s >= 2 and e_e >= 2 and e_w >= 2 and not _is_highland_stream(wx, wy, noise):
				# Barranco profundo entre mesetas con posibilidad de puente de madera
				_ground_layer.set_cell(cell, 0, Vector2i(13, 2))
				_occupied_cells[cell] = true
				var rav_n := _is_ravine(wx, wy - 1, noise)
				if not rav_n:
					_cliff_layer.set_cell(cell, 0, Vector2i(8, 2))
				if _can_place_h_bridge(wx, wy, lx, ly, e_n, e_s, e_e, e_w, noise) and absi((wx * 13 + wy * 7) % 5) < 2:
					_spawn_textured_prop(TEX_BRIDGES_V3, Rect2(0, 0, 96, 96), Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), false, Vector2(0.76, 0.74), 0)
					_bridge_tiles[cell] = true
					_occupied_cells[Vector2i(lx - 1, ly)] = true
					_occupied_cells[Vector2i(lx + 1, ly)] = true
				elif not rav_n and _can_place_v_bridge(wx, wy, lx, ly, e_n, e_s, e_e, e_w, noise) and absi((wx * 19 + wy * 11) % 5) < 2:
					_spawn_textured_prop(TEX_BRIDGES_V3, Rect2(96, 0, 96, 96), Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), false, Vector2(0.74, 0.76), 0)
					_bridge_tiles[cell] = true
					_occupied_cells[Vector2i(lx, ly - 1)] = true
					_occupied_cells[Vector2i(lx, ly + 1)] = true
				else:
					_add_box_collider(Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), Vector2(30.0, 28.0))
			elif elev == 2:
				if tb == "Desierto Dorado":
					var dn := sample_tile_biome(wx, wy - 1, noise) == "Desierto Dorado" or e_n <= 1
					var de := sample_tile_biome(wx + 1, wy, noise) == "Desierto Dorado" or e_e <= 1
					var ds := sample_tile_biome(wx, wy + 1, noise) == "Desierto Dorado" or e_s <= 1
					var dw := sample_tile_biome(wx - 1, wy, noise) == "Desierto Dorado" or e_w <= 1
					var dne := sample_tile_biome(wx + 1, wy - 1, noise) == "Desierto Dorado" or e_ne <= 1
					var dse := sample_tile_biome(wx + 1, wy + 1, noise) == "Desierto Dorado" or e_se <= 1
					var dsw := sample_tile_biome(wx - 1, wy + 1, noise) == "Desierto Dorado" or e_sw <= 1
					var dnw := sample_tile_biome(wx - 1, wy - 1, noise) == "Desierto Dorado" or e_nw <= 1
					var des_m8 := (1 if dn else 0) | (2 if de else 0) | (4 if ds else 0) | (8 if dw else 0) | (16 if dne else 0) | (32 if dse else 0) | (64 if dsw else 0) | (128 if dnw else 0)
					if des_m8 != 255:
						_ground_layer.set_cell(cell, 0, _blob47_coord(16, des_m8))
					else:
						var is_cracked := noise.get_noise_2d(wx * 1.4, wy * 1.4) > 0.15
						_ground_layer.set_cell(cell, 0, Vector2i(11 if is_cracked else 10, 0))
				elif tb == "Pantano Arcano":
					var is_bog := noise.get_noise_2d(wx * 1.6 + 100.0, wy * 1.6) > 0.12
					_ground_layer.set_cell(cell, 0, Vector2i(0 if is_bog else 9, 3 if is_bog else 0))
				elif _is_beach_tile(wx, wy, noise):
					_ground_layer.set_cell(cell, 0, Vector2i(4, 0))
				else:
					var bn := not _is_beach_tile(wx, wy - 1, noise) and e_n >= 2
					var be := not _is_beach_tile(wx + 1, wy, noise) and e_e >= 2
					var bs := not _is_beach_tile(wx, wy + 1, noise) and e_s >= 2
					var bw := not _is_beach_tile(wx - 1, wy, noise) and e_w >= 2
					var bne := not _is_beach_tile(wx + 1, wy - 1, noise) and e_ne >= 2
					var bse := not _is_beach_tile(wx + 1, wy + 1, noise) and e_se >= 2
					var bsw := not _is_beach_tile(wx - 1, wy + 1, noise) and e_sw >= 2
					var bnw := not _is_beach_tile(wx - 1, wy - 1, noise) and e_nw >= 2
					var b_m8 := (1 if bn else 0) | (2 if be else 0) | (4 if bs else 0) | (8 if bw else 0) | (16 if bne else 0) | (32 if bse else 0) | (64 if bsw else 0) | (128 if bnw else 0)
					if b_m8 != 255 and tb != "Aldea Central":
						_ground_layer.set_cell(cell, 0, _blob47_coord(4, b_m8))
					elif tb == "Bosque Denso":
						_ground_layer.set_cell(cell, 0, Vector2i(6, 0))
						if coord != Vector2i.ZERO and rng.randf() < 0.055:
							_spawn_prop_sprite(Rect2(320, 0, 64, 64), Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), true, Vector2(0.85, 0.85))
					else:
						var grass_var := absi(wx * 7 + wy * 13) % 4
						if coord != Vector2i.ZERO and tb != "Aldea Central" and absi(wx * 11 + wy * 19) % 13 == 0:
							grass_var = 13
						_ground_layer.set_cell(cell, 0, Vector2i(grass_var, 0))
						if coord != Vector2i.ZERO and rng.randf() < 0.045:
							_spawn_textured_prop(TEX_WILDFLOWERS, Rect2(0, 0, 64, 64), Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), false, Vector2(0.58, 0.58))
			else:
				# Mesetas, cordilleras y rios de altura con orillas curvas y cascadas reales
				var is_hi_stream := _is_highland_stream(wx, wy, noise)
				if is_hi_stream:
					var hwn := _is_highland_stream(wx, wy - 1, noise) or e_n <= 1
					var hwe := _is_highland_stream(wx + 1, wy, noise) or e_e <= 1
					var hws := _is_highland_stream(wx, wy + 1, noise) or e_s <= 1
					var hww := _is_highland_stream(wx - 1, wy, noise) or e_w <= 1
					var hwne := _is_highland_stream(wx + 1, wy - 1, noise) or e_ne <= 1
					var hwse := _is_highland_stream(wx + 1, wy + 1, noise) or e_se <= 1
					var hwsw := _is_highland_stream(wx - 1, wy + 1, noise) or e_sw <= 1
					var hwnw := _is_highland_stream(wx - 1, wy - 1, noise) or e_nw <= 1
					var hw_m8 := (1 if hwn else 0) | (2 if hwe else 0) | (4 if hws else 0) | (8 if hww else 0) | (16 if hwne else 0) | (32 if hwse else 0) | (64 if hwsw else 0) | (128 if hwnw else 0)
					_ground_layer.set_cell(cell, 0, Vector2i(0, 1) if hw_m8 == 255 else _blob47_coord(7, hw_m8))
					_water_tiles[cell] = 2
				elif tb == "Montana Rocosa":
					if elev >= 5:
						var sn_m8 := (1 if e_n >= 5 else 0) | (2 if e_e >= 5 else 0) | (4 if e_s >= 5 else 0) | (8 if e_w >= 5 else 0) | (16 if e_ne >= 5 else 0) | (32 if e_se >= 5 else 0) | (64 if e_sw >= 5 else 0) | (128 if e_nw >= 5 else 0)
						_ground_layer.set_cell(cell, 0, _blob47_coord(23, sn_m8) if sn_m8 != 255 else Vector2i(8, 0))
					else:
						var rn := sample_tile_biome(wx, wy - 1, noise) == "Montana Rocosa" and e_n >= elev
						var re := sample_tile_biome(wx + 1, wy, noise) == "Montana Rocosa" and e_e >= elev
						var rs := sample_tile_biome(wx, wy + 1, noise) == "Montana Rocosa" and e_s >= elev
						var rw := sample_tile_biome(wx - 1, wy, noise) == "Montana Rocosa" and e_w >= elev
						var rne := sample_tile_biome(wx + 1, wy - 1, noise) == "Montana Rocosa" and e_ne >= elev
						var rse := sample_tile_biome(wx + 1, wy + 1, noise) == "Montana Rocosa" and e_se >= elev
						var rsw := sample_tile_biome(wx - 1, wy + 1, noise) == "Montana Rocosa" and e_sw >= elev
						var rnw := sample_tile_biome(wx - 1, wy - 1, noise) == "Montana Rocosa" and e_nw >= elev
						var r_m8 := (1 if rn else 0) | (2 if re else 0) | (4 if rs else 0) | (8 if rw else 0) | (16 if rne else 0) | (32 if rse else 0) | (64 if rsw else 0) | (128 if rnw else 0)
						_ground_layer.set_cell(cell, 0, _blob47_coord(19, r_m8) if r_m8 != 255 else Vector2i(7, 0))
				elif tb == "Desierto Dorado":
					var dpn := sample_tile_biome(wx, wy - 1, noise) == "Desierto Dorado" or e_n < elev
					var dpe := sample_tile_biome(wx + 1, wy, noise) == "Desierto Dorado" or e_e < elev
					var dps := sample_tile_biome(wx, wy + 1, noise) == "Desierto Dorado" or e_s < elev
					var dpw := sample_tile_biome(wx - 1, wy, noise) == "Desierto Dorado" or e_w < elev
					var dpne := sample_tile_biome(wx + 1, wy - 1, noise) == "Desierto Dorado" or e_ne < elev
					var dpse := sample_tile_biome(wx + 1, wy + 1, noise) == "Desierto Dorado" or e_se < elev
					var dpsw := sample_tile_biome(wx - 1, wy + 1, noise) == "Desierto Dorado" or e_sw < elev
					var dpnw := sample_tile_biome(wx - 1, wy - 1, noise) == "Desierto Dorado" or e_nw < elev
					var des_pm8 := (1 if dpn else 0) | (2 if dpe else 0) | (4 if dps else 0) | (8 if dpw else 0) | (16 if dpne else 0) | (32 if dpse else 0) | (64 if dpsw else 0) | (128 if dpnw else 0)
					_ground_layer.set_cell(cell, 0, _blob47_coord(16, des_pm8) if des_pm8 != 255 else Vector2i(10, 0))
				elif tb == "Bosque Denso":
					_ground_layer.set_cell(cell, 0, Vector2i(6, 0))
				else:
					var grass_hi := absi(wx * 7 + wy * 13) % 4
					if coord != Vector2i.ZERO and absi(wx * 11 + wy * 19) % 14 == 0:
						grass_hi = 13
					_ground_layer.set_cell(cell, 0, Vector2i(grass_hi, 0))

				var p_m8 := (1 if e_n >= elev else 0) | (2 if e_e >= elev else 0) | (4 if e_s >= elev else 0) | (8 if e_w >= elev else 0) | (16 if e_ne >= elev else 0) | (32 if e_se >= elev else 0) | (64 if e_sw >= elev else 0) | (128 if e_nw >= elev else 0)
				if p_m8 != 255 and not _cliff_wall_cells.has(cell) and not is_hi_stream:
					if tb == "Desierto Dorado":
						_cliff_layer.set_cell(cell, 0, Vector2i(p_m8 & 15, 22))
					else:
						_cliff_layer.set_cell(cell, 0, _blob47_coord(13, p_m8))

				# Muro vertical de acantilado estriado + cascada real animada si hay agua arriba + escaleras/enredaderas
				if elev > e_s and ly < GRID_DIM - 1:
					_place_cliff_wall(wx, wy, lx, ly + 1, elev, e_n, e_s, e_e, e_w, tb, rng, is_hi_stream, noise)
					_occupied_cells[cell] = true

			# Continuar acantilado que baja desde el chunk norte hacia la fila ly == 0
			if ly == 0 and e_n >= 3 and e_n > elev:
				var e_nn := sample_elevation(wx, wy - 2, noise)
				var e_ne2 := sample_elevation(wx + 1, wy - 1, noise)
				var e_nw2 := sample_elevation(wx - 1, wy - 1, noise)
				var tb_n := sample_tile_biome(wx, wy - 1, noise)
				_place_cliff_wall(wx, wy - 1, lx, 0, e_n, e_nn, elev, e_ne2, e_nw2, tb_n, rng, _is_highland_stream(wx, wy - 1, noise), noise)

			# Puentes y piedras de vadeo sobre agua estrecha bien alineada entre orillas
			if coord != Vector2i.ZERO and elev <= 1 and _can_place_h_bridge(wx, wy, lx, ly, e_n, e_s, e_e, e_w, noise):
				if rng.randf() < 0.36:
					_spawn_textured_prop(TEX_BRIDGES_V3, Rect2(0, 0, 96, 96), Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), false, Vector2(0.76, 0.74), 0)
					_bridge_tiles[cell] = true
					_occupied_cells[cell] = true
					_occupied_cells[Vector2i(lx - 1, ly)] = true
					_occupied_cells[Vector2i(lx + 1, ly)] = true
				elif rng.randf() < 0.65:
					_decor_layer.set_cell(cell, 0, Vector2i(13, 1)) # piedras de vadeo
					_bridge_tiles[cell] = true
			elif coord != Vector2i.ZERO and elev <= 1 and _can_place_v_bridge(wx, wy, lx, ly, e_n, e_s, e_e, e_w, noise) and rng.randf() < 0.36:
				_spawn_textured_prop(TEX_BRIDGES_V3, Rect2(96, 0, 96, 96), Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), false, Vector2(0.74, 0.76), 0)
				_bridge_tiles[cell] = true
				_occupied_cells[cell] = true
				_occupied_cells[Vector2i(lx, ly - 1)] = true
				_occupied_cells[Vector2i(lx, ly + 1)] = true

			# Socavones con interior detallado/animado (solo mesetas seguras 5x5) y ruinas con oclusion Y-sorted
			if coord != Vector2i.ZERO and not placed_sinkhole and _can_place_sinkhole(wx, wy, lx, ly, elev, noise):
				if rng.randf() < 0.09:
					placed_sinkhole = true
					var hole_pos := Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0)
					var hole_node := Node2D.new()
					hole_node.set_script(PROP_OCCLUSION_SCRIPT)
					var hole_tex: Texture2D = TEX_SINKHOLE_CRYSTAL if rng.randf() < 0.45 else TEX_SINKHOLE_POOL
					hole_node.setup_sinkhole(hole_tex, Rect2(0, 0, 160, 128), Vector2(0.85, 0.85))
					hole_node.position = hole_pos
					_flat_props.add_child(hole_node)
					_add_circle_collider(hole_pos, 38.0)
					_mark_occupied_area(lx, ly, 2)
			elif coord != Vector2i.ZERO and _can_place_ruin(wx, wy, lx, ly, elev, noise):
				if rng.randf() < 0.035:
					var ruin_base := Vector2(lx * 32.0 + 16.0, ly * 32.0 + 44.0)
					var ruin_reg := Rect2(128, 0, 128, 128) if rng.randf() < 0.5 else Rect2(0, 0, 128, 128)
					var ruin_node := Node2D.new()
					ruin_node.set_script(PROP_OCCLUSION_SCRIPT)
					ruin_node.setup_prop(TEX_RUINS_V3, ruin_reg, Vector2(0.9, 0.9), Vector2(0.0, -54.0), 54.0, 102.0, true)
					ruin_node.position = ruin_base
					ruin_node.z_index = 0
					_ysort_props.add_child(ruin_node)
					_add_box_collider(ruin_base + Vector2(0.0, -18.0), Vector2(88.0, 32.0))
					_mark_occupied_area(lx, ly, 2)

	if coord == Vector2i.ZERO:
		_paint_central_village()
	else:
		_spawn_resources(rng)
		_spawn_mobs(rng, mobs_container, mob_script)


func _add_box_collider(pos: Vector2, box_size: Vector2) -> void:
	if _collision_body == null:
		return
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = box_size
	cs.shape = rect
	cs.position = pos
	_collision_body.add_child(cs)


func _add_circle_collider(pos: Vector2, rad: float) -> void:
	if _collision_body == null:
		return
	var cs := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = rad
	cs.shape = circ
	cs.position = pos
	_collision_body.add_child(cs)


func _place_cliff_wall(wx: int, wy: int, lx: int, wall_ly: int, elev: int, e_n: int, e_s: int, e_e: int, e_w: int, tb: String, _rng: RandomNumberGenerator, has_stream: bool = false, noise: FastNoiseLite = null) -> void:
	var wall_cell := Vector2i(lx, wall_ly)
	_cliff_wall_cells[wall_cell] = true
	_occupied_cells[wall_cell] = true
	var cliff_col := 1
	if elev > e_w and elev > e_e:
		cliff_col = 3 # pilar izquierdo+derecho alineado al borde curvo de la meseta
	elif elev > e_w and elev <= e_e:
		cliff_col = 0
	elif elev > e_e and elev <= e_w:
		cliff_col = 2

	if has_stream:
		# Cascada animada real (frames 8..11 fila 1) + espuma y particulas de agua en la base, evitando taparla con tiles opacos
		var w_ok := e_w >= elev or (noise != null and _is_highland_stream(wx - 1, wy, noise))
		var e_ok := e_e >= elev or (noise != null and _is_highland_stream(wx + 1, wy, noise))
		var has_ridge := true
		if noise != null:
			var lw_drop := sample_elevation(wx - 1, wy, noise) > sample_elevation(wx - 1, wy + 1, noise)
			var rw_drop := sample_elevation(wx + 1, wy, noise) > sample_elevation(wx + 1, wy + 1, noise)
			has_ridge = lw_drop or rw_drop or (e_s <= 1)
		if elev >= 3 and w_ok and e_ok and has_ridge:
			_cliff_layer.set_cell(wall_cell, 0, Vector2i(8, 1))
			if wall_ly + 1 < GRID_DIM:
				_occupied_cells[Vector2i(lx, wall_ly + 1)] = true
			var wf_node := Node2D.new()
			wf_node.set_script(PROP_OCCLUSION_SCRIPT)
			wf_node.position = Vector2(lx * 32.0 + 16.0, wall_ly * 32.0 + 16.0)
			wf_node.setup_waterfall()
			_flat_props.add_child(wf_node)
		return

	var wall_tile := Vector2i(9 + (absi(wx) % 2), 2) if tb == "Desierto Dorado" else Vector2i(cliff_col, 2)
	_cliff_layer.set_cell(wall_cell, 0, wall_tile)
	if wall_ly < GRID_DIM - 1 and e_s == 2:
		var foot_cell := Vector2i(lx, wall_ly + 1)
		if not _cliff_wall_cells.has(foot_cell) and not _water_tiles.has(foot_cell):
			_cliff_layer.set_cell(foot_cell, 0, Vector2i(12, 2))
			if absi((wx * 23 + wy * 17) % 9) == 0 and not _occupied_cells.has(foot_cell):
				_spawn_textured_prop(TEX_BOULDERS, Rect2(0, 0, 64, 64), Vector2(lx * 32.0 + 16.0, (wall_ly + 1) * 32.0 + 18.0), true, Vector2(0.62, 0.62), 0)

	# Escaleras de piedra, rampas y enredaderas solo sobre suelo firme transitables (sin caer en agua, grieta o doble salto)
	var landing_safe := (e_s >= 2) and (e_s >= elev - 1)
	if landing_safe and noise != null:
		if _is_highland_stream(wx, wy + 1, noise) or _is_ravine(wx, wy + 1, noise):
			landing_safe = false
		elif sample_elevation(wx, wy + 2, noise) != e_s:
			landing_safe = false
		elif sample_elevation(wx, wy - 1, noise) != elev:
			landing_safe = false

	var access_hash := absi((wx * 17 + wy * 31) % 11)
	if landing_safe and not _has_climb_near(lx, wall_ly, 2):
		if cliff_col == 1 and access_hash == 0:
			_decor_layer.set_cell(wall_cell, 0, Vector2i(4, 2)) # Escalera de piedra tallada
			_climb_tiles[wall_cell] = true
			if wall_ly > 0:
				_climb_tiles[Vector2i(lx, wall_ly - 1)] = true
			return
		elif cliff_col == 1 and access_hash == 1:
			_decor_layer.set_cell(wall_cell, 0, Vector2i(5, 2)) # Rampa terrosa centrada
			_climb_tiles[wall_cell] = true
			if wall_ly > 0:
				_climb_tiles[Vector2i(lx, wall_ly - 1)] = true
			return
		elif cliff_col in [0, 1, 2] and access_hash in [2, 3]:
			_decor_layer.set_cell(wall_cell, 0, Vector2i(7 if tb == "Montana Rocosa" else 6, 2)) # Escalera madera o enredaderas
			_climb_tiles[wall_cell] = true
			if wall_ly > 0:
				_climb_tiles[Vector2i(lx, wall_ly - 1)] = true
			return

	_add_box_collider(Vector2(lx * 32.0 + 16.0, wall_ly * 32.0 + 16.0), Vector2(30.0, 28.0))


func _has_occupied_near(lx: int, ly: int, rad: int) -> bool:
	for dx in range(-rad, rad + 1):
		for dy in range(-rad, rad + 1):
			var c := Vector2i(lx + dx, ly + dy)
			if _occupied_cells.has(c) or _cliff_wall_cells.has(c):
				return true
	return false


func _mark_occupied_area(lx: int, ly: int, rad: int) -> void:
	for dx in range(-rad, rad + 1):
		for dy in range(-rad, rad + 1):
			_occupied_cells[Vector2i(lx + dx, ly + dy)] = true


func _spawn_prop_sprite(region: Rect2, pos: Vector2, y_sorted: bool, sprite_scale: Vector2 = Vector2.ONE, prop_z: int = 0) -> void:
	_spawn_textured_prop(TEX_PROPS_HD, region, pos, y_sorted, sprite_scale, prop_z)


func _spawn_textured_prop(tex: Texture2D, region: Rect2, pos: Vector2, y_sorted: bool, sprite_scale: Vector2 = Vector2.ONE, prop_z: int = 0) -> void:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.region_enabled = true
	sp.region_rect = region
	sp.position = pos
	sp.scale = sprite_scale
	sp.z_index = prop_z
	if y_sorted:
		_ysort_props.add_child(sp)
	else:
		_flat_props.add_child(sp)


func _has_climb_near(lx: int, ly: int, rad: int) -> bool:
	for dx in range(-rad, rad + 1):
		if _climb_tiles.has(Vector2i(lx + dx, ly)):
			return true
	return false


func _has_bridge_near(lx: int, ly: int, rad: int) -> bool:
	for dx in range(-rad, rad + 1):
		for dy in range(-rad, rad + 1):
			if _bridge_tiles.has(Vector2i(lx + dx, ly + dy)):
				return true
	return false


func _can_place_h_bridge(wx: int, wy: int, lx: int, ly: int, e_n: int, e_s: int, e_e: int, e_w: int, noise: FastNoiseLite) -> bool:
	if lx < 2 or lx > GRID_DIM - 3 or ly < 2 or ly > GRID_DIM - 3 or _has_bridge_near(lx, ly, 2):
		return false
	if e_w < 2 or e_e < 2 or e_w != e_e:
		return false
	if _is_ravine(wx - 1, wy, noise) or _is_ravine(wx + 1, wy, noise) or _is_highland_stream(wx - 1, wy, noise) or _is_highland_stream(wx + 1, wy, noise):
		return false
	var n_gap := (e_n <= 1) or _is_ravine(wx, wy - 1, noise) or _is_highland_stream(wx, wy - 1, noise)
	var s_gap := (e_s <= 1) or _is_ravine(wx, wy + 1, noise) or _is_highland_stream(wx, wy + 1, noise)
	return n_gap and s_gap


func _can_place_v_bridge(wx: int, wy: int, lx: int, ly: int, e_n: int, e_s: int, e_e: int, e_w: int, noise: FastNoiseLite) -> bool:
	if lx < 2 or lx > GRID_DIM - 3 or ly < 2 or ly > GRID_DIM - 3 or _has_bridge_near(lx, ly, 2):
		return false
	if e_n < 2 or e_s < 2 or e_n != e_s:
		return false
	if _is_ravine(wx, wy - 1, noise) or _is_ravine(wx, wy + 1, noise) or _is_highland_stream(wx, wy - 1, noise) or _is_highland_stream(wx, wy + 1, noise):
		return false
	var w_gap := (e_w <= 1) or _is_ravine(wx - 1, wy, noise) or _is_highland_stream(wx - 1, wy, noise)
	var e_gap := (e_e <= 1) or _is_ravine(wx + 1, wy, noise) or _is_highland_stream(wx + 1, wy, noise)
	return w_gap and e_gap


func _can_place_sinkhole(wx: int, wy: int, lx: int, ly: int, elev: int, noise: FastNoiseLite) -> bool:
	if lx < 3 or lx > GRID_DIM - 4 or ly < 3 or ly > GRID_DIM - 4:
		return false
	if elev < 2 or elev > 3 or _has_occupied_near(lx, ly, 2):
		return false
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			if sample_elevation(wx + dx, wy + dy, noise) != elev:
				return false
			if _is_ravine(wx + dx, wy + dy, noise) or _is_highland_stream(wx + dx, wy + dy, noise) or _is_beach_tile(wx + dx, wy + dy, noise):
				return false
			var sb := sample_tile_biome(wx + dx, wy + dy, noise)
			if not (sb in ["Pradera", "Bosque Denso", "Bosque"]):
				return false
	return true


func _can_place_ruin(wx: int, wy: int, lx: int, ly: int, elev: int, noise: FastNoiseLite) -> bool:
	if lx < 3 or lx > GRID_DIM - 4 or ly < 3 or ly > GRID_DIM - 4:
		return false
	if elev < 2 or _has_occupied_near(lx, ly, 2):
		return false
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			if sample_elevation(wx + dx, wy + dy, noise) != elev:
				return false
			if _is_ravine(wx + dx, wy + dy, noise) or _is_highland_stream(wx + dx, wy + dy, noise) or _is_beach_tile(wx + dx, wy + dy, noise):
				return false
			var sb := sample_tile_biome(wx + dx, wy + dy, noise)
			if sb in ["Rio", "Orilla", "Montana Rocosa"]:
				return false
	return true


func _paint_central_village() -> void:
	# Camino de tierra limpio sin circulos (col 5 fila 0)
	for i in range(4, 13):
		_ground_layer.set_cell(Vector2i(i, 7), 0, Vector2i(5, 0))
		_ground_layer.set_cell(Vector2i(i, 8), 0, Vector2i(5, 0))
		_ground_layer.set_cell(Vector2i(7, i), 0, Vector2i(5, 0))
		_ground_layer.set_cell(Vector2i(8, i), 0, Vector2i(5, 0))
	_stamp_village_house(Vector2i(3, 2))
	_stamp_village_house(Vector2i(10, 2))


func _stamp_village_house(top_left: Vector2i) -> void:
	var house_base := Vector2((top_left.x + 2.0) * 32.0, (top_left.y + 4.75) * 32.0)
	var house_node := Node2D.new()
	house_node.set_script(PROP_OCCLUSION_SCRIPT)
	house_node.setup_prop(TEX_HOUSE_HD, Rect2(0, 0, 256, 288), Vector2(0.5, 0.5), Vector2(0.0, -140.0), 64.0, 136.0, true)
	house_node.position = house_base
	house_node.z_index = 0
	_ysort_props.add_child(house_node)
	# Colision solo en los cimientos sur para que el jugador pueda rodear y pasar POR DETRAS del tejado
	_add_box_collider(house_base + Vector2(0.0, -24.0), Vector2(114.0, 52.0))


func get_local_biome(local_pos: Vector2) -> String:
	var lx := clampi(int(floor(local_pos.x / 32.0)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.y / 32.0)), 0, GRID_DIM - 1)
	return str(_tile_biomes.get(Vector2i(lx, ly), biome))


func get_water_depth_at(local_pos: Vector2) -> int:
	var lx := clampi(int(floor(local_pos.x / 32.0)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.y / 32.0)), 0, GRID_DIM - 1)
	return int(_water_tiles.get(Vector2i(lx, ly), 0))


func is_water_at(local_pos: Vector2) -> bool:
	return get_water_depth_at(local_pos) > 0


func is_climbable_at(local_pos: Vector2) -> bool:
	var lx := clampi(int(floor(local_pos.x / 32.0)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.y / 32.0)), 0, GRID_DIM - 1)
	return _climb_tiles.has(Vector2i(lx, ly))


func is_bridge_at(local_pos: Vector2) -> bool:
	var lx := clampi(int(floor(local_pos.x / 32.0)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.y / 32.0)), 0, GRID_DIM - 1)
	return _bridge_tiles.has(Vector2i(lx, ly))


func get_elevation_at(local_pos: Vector2) -> int:
	var lx := clampi(int(floor(local_pos.x / 32.0)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.y / 32.0)), 0, GRID_DIM - 1)
	return int(_elev_map.get(Vector2i(lx, ly), 2))


func is_near_water(local_pos: Vector2) -> bool:
	var lx := clampi(int(floor(local_pos.x / 32.0)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.y / 32.0)), 0, GRID_DIM - 1)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if _water_tiles.has(Vector2i(lx + dx, ly + dy)):
				return true
	return false


func _spawn_resources(rng: RandomNumberGenerator) -> void:
	var target_count := rng.randi_range(6, 10)
	var spawned := 0
	var attempts := 0
	while spawned < target_count and attempts < 45:
		attempts += 1
		var lx := rng.randi_range(1, GRID_DIM - 2)
		var ly := rng.randi_range(1, GRID_DIM - 2)
		var cell := Vector2i(lx, ly)
		if _water_tiles.has(cell) or _cliff_wall_cells.has(cell) or _occupied_cells.has(cell):
			continue
		# Evitar que dos arboles/rocas queden apilados o pegados a un muro sur
		if _cliff_wall_cells.has(Vector2i(lx, ly + 1)) or _cliff_wall_cells.has(Vector2i(lx, ly - 1)):
			continue
		if _has_occupied_near(lx, ly, 1):
			continue

		var elev := int(_elev_map.get(cell, 2))
		var tb: String = str(_tile_biomes.get(cell, biome))
		var res_kind := "arbol"
		if tb == "Montana Rocosa":
			if elev >= 5 and rng.randf() < 0.30:
				_spawn_prop_sprite(Rect2(192, 64, 64, 64), Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), true, Vector2(1.1, 1.1), maxi(0, elev - 2))
				_add_circle_collider(Vector2(lx * 32.0 + 16.0, ly * 32.0 + 12.0), 18.0)
				_occupied_cells[cell] = true
				spawned += 1
				continue
			res_kind = "pino_nevado" if elev >= 5 or rng.randf() < 0.45 else ("pino" if rng.randf() < 0.7 else ("roca" if rng.randf() < 0.88 else "oro"))
		elif tb == "Bosque Denso":
			if rng.randf() < 0.16:
				var deco_reg := Rect2(384, 0, 64, 64) if rng.randf() < 0.55 else Rect2(448, 0, 64, 64) # Tronco caido con musgo o tocon
				_spawn_prop_sprite(deco_reg, Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), true, Vector2(0.85, 0.85), maxi(0, elev - 2))
				_add_circle_collider(Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), 12.0)
				_occupied_cells[cell] = true
				spawned += 1
				continue
			res_kind = "pino" if rng.randf() < 0.45 else ("arbol" if rng.randf() < 0.85 else "bayas")
		elif tb == "Desierto Dorado":
			if rng.randf() < 0.25:
				_spawn_prop_sprite(Rect2(384, 64, 64, 64), Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0), true, Vector2(0.95, 0.95), maxi(0, elev - 2)) # Roca arenisca
				_add_circle_collider(Vector2(lx * 32.0 + 16.0, ly * 32.0 + 12.0), 15.0)
				_occupied_cells[cell] = true
				spawned += 1
				continue
			res_kind = "arbol_seco" if rng.randf() < 0.45 else ("roca" if rng.randf() < 0.8 else "oro")
		elif tb == "Pantano Arcano":
			res_kind = "manglar" if rng.randf() < 0.48 else ("cipres" if rng.randf() < 0.82 else "bayas")
		else:
			var r := rng.randf()
			if r < 0.45:
				res_kind = "arbol"
			elif r < 0.75:
				res_kind = "bayas"
			else:
				res_kind = "roca"

		var node: Node2D = RESOURCE_SCRIPT.new()
		node.setup(res_kind)
		node.position = Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0)
		node.z_index = maxi(0, elev - 2)
		_ysort_props.add_child(node)
		_occupied_cells[cell] = true
		spawned += 1


func _spawn_mobs(rng: RandomNumberGenerator, mobs_container: Node2D, mob_script: Script) -> void:
	if not is_instance_valid(mobs_container) or mob_script == null:
		return
	var dist := chunk_coord.length()
	var mob_count := 1 if dist < 1.2 else rng.randi_range(1, 3)
	var spawned := 0
	var attempts := 0
	while spawned < mob_count and attempts < 24:
		attempts += 1
		var lx := rng.randi_range(2, GRID_DIM - 3)
		var ly := rng.randi_range(2, GRID_DIM - 3)
		var cell := Vector2i(lx, ly)
		if _occupied_cells.has(cell) or _cliff_wall_cells.has(cell):
			continue
		if _water_tiles.has(cell) and rng.randf() < 0.7:
			continue
		var elev := int(_elev_map.get(cell, 2))
		var mob: Node2D = mob_script.new()
		var kind := "Cerdo" if rng.randf() < 0.55 else ("Ciervo" if rng.randf() < 0.8 else "Ave")
		if dist >= 1.2:
			var roll := rng.randf()
			if roll < 0.25:
				kind = "Cerdo"
			elif roll < 0.42:
				kind = "Ciervo"
			elif roll < 0.54:
				kind = "Ave"
			elif roll < 0.72:
				kind = "Lobo"
			elif roll < 0.84:
				kind = "Slime"
			elif roll < 0.94:
				kind = "Esqueleto"
			else:
				kind = "Golem"
		if mob.has_method("setup"):
			mob.setup(kind)
		mob.position = position + Vector2(lx * 32.0 + 16.0, ly * 32.0 + 16.0)
		mob.z_index = maxi(0, elev - 2)
		mobs_container.add_child(mob)
		spawned += 1
