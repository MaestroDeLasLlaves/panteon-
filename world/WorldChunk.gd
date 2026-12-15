extends Node3D
## Chunk procedural 3D de 16x16 metros (1 tile = 1.0 unidad 3D) con relieve real, agua cel-shaded,
## casas 3D estilo Spirit Tracks, puentes, cascadas, ruinas, socavones, recursos y mobs.

const CHUNK_SIZE: int = 16
const GRID_DIM: int = 16
const WATER_LEVEL: float = -0.35
const RESOURCE_SCRIPT := preload("res://entities/ResourceNode.gd")
const TOON_3D := preload("res://world/ToonAssets3D.gd")
const QUAT := preload("res://world/QuaterniusCatalog.gd")
const SHADER_TERRAIN_3D := preload("res://world/terrain_toon_3d.gdshader")
const SHADER_WATER_3D := preload("res://world/water_toon_3d.gdshader")

static var _shared_terrain_mat: ShaderMaterial = null
static var _shared_water_mat: ShaderMaterial = null

var chunk_coord: Vector2i = Vector2i.ZERO
var biome: String = "Pradera"

var _props_root: Node3D
var _collision_body: StaticBody3D
var _tile_biomes: Dictionary = {}
var _water_tiles: Dictionary = {}
var _climb_tiles: Dictionary = {}
var _elev_map: Dictionary = {}
var _ravine_tiles: Dictionary = {}
var _stream_tiles: Dictionary = {}
var _bridge_tiles: Dictionary = {}
var _bridge_heights: Dictionary = {}
var _occupied_cells: Dictionary = {}
var _cliff_wall_cells: Dictionary = {}
var _height_grid: PackedFloat32Array = PackedFloat32Array()
var _noise_ref: FastNoiseLite = null


static func elevation_to_y(elev: int, is_ravine: bool = false) -> float:
	if is_ravine:
		return -1.15
	match elev:
		0:
			return -0.95
		1:
			return -0.52
		2:
			return 0.35
		3:
			return 1.65
		4:
			return 3.15
		_:
			return 4.85


static func _get_terrain_material() -> ShaderMaterial:
	if _shared_terrain_mat == null:
		_shared_terrain_mat = ShaderMaterial.new()
		_shared_terrain_mat.shader = SHADER_TERRAIN_3D
	return _shared_terrain_mat


static func _get_water_material() -> ShaderMaterial:
	if _shared_water_mat == null:
		_shared_water_mat = ShaderMaterial.new()
		_shared_water_mat.shader = SHADER_WATER_3D
	return _shared_water_mat


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.0001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _river_channel_factor(wx: float, wy: float, noise: FastNoiseLite) -> float:
	var warp_x := noise.get_noise_2d(wx * 0.35 + 140.0, wy * 0.35 - 60.0) * 14.0
	var warp_y := noise.get_noise_2d(wx * 0.35 - 80.0, wy * 0.35 + 190.0) * 14.0
	var r_field := absf(noise.get_noise_2d((wx + warp_x) * 0.38 + 1100.0, (wy + warp_y) * 0.38 - 900.0))
	return 1.0 - _smoothstep(0.016, 0.072, r_field)


static func _is_road_point(wx: float, wy: float, noise: FastNoiseLite) -> float:
	var dx := wx - 8.0
	var dz := wy - 8.0
	var dv := sqrt(dx * dx + dz * dz)
	if dv <= 2.7:
		return 1.0
	if dv > 46.0:
		return 0.0
	var h_bend := sin(wx * 0.22) * 1.45 + noise.get_noise_2d(wx * 1.1, 45.0) * 0.85
	var v_bend := sin(wy * 0.22) * 1.45 + noise.get_noise_2d(-45.0, wy * 1.1) * 0.85
	var dist_h := absf(dz - h_bend)
	var dist_v := absf(dx - v_bend)
	var d_road := minf(dist_h, dist_v)
	var fade := 1.0 - _smoothstep(24.0, 46.0, dv)
	return (1.0 - _smoothstep(0.85, 1.65, d_road)) * fade


static func sample_height_at(wx: float, wy: float, noise: FastNoiseLite) -> float:
	if noise == null:
		return 0.35
	var warp_x := noise.get_noise_2d(wx * 0.35 + 140.0, wy * 0.35 - 60.0) * 14.0
	var warp_y := noise.get_noise_2d(wx * 0.35 - 80.0, wy * 0.35 + 190.0) * 14.0
	var sx := wx + warp_x
	var sy := wy + warp_y

	var macro := noise.get_noise_2d(sx * 0.58, sy * 0.58)
	var hills := noise.get_noise_2d(sx * 1.45 + 420.0, sy * 1.45 - 310.0)
	var ridge_raw := 1.0 - absf(noise.get_noise_2d(sx * 0.78 - 610.0, sy * 0.78 + 770.0))
	var ridge := pow(clampf((ridge_raw - 0.52) / 0.48, 0.0, 1.0), 1.65)
	var micro := noise.get_noise_2d(wx * 3.6, wy * 3.6) * 0.12

	var h := 0.65 + macro * 2.25 + hills * 0.58 + ridge * 3.65 * clampf(macro + 0.45, 0.0, 1.2) + micro

	# Terrazas suaves tipo Zelda en mesetas medias/altas (sin perder fluidez ni crear cubos)
	if h > 1.25 and h < 4.6:
		var step_h := 1.45
		var phase := fposmod(h - 1.25, step_h) / step_h
		var terrace_t := _smoothstep(0.28, 0.72, phase)
		var snapped := floorf((h - 1.25) / step_h) * step_h + 1.25 + terrace_t * step_h
		h = lerpf(h, snapped, 0.48)

	var dv := Vector2(wx - 8.0, wy - 8.0).length()
	var village_t := 1.0 - _smoothstep(6.8, 13.8, dv)

	# Cauces continuos de rios y arroyos en valles
	var river_t := _river_channel_factor(wx, wy, noise) * (1.0 - village_t)
	if river_t > 0.01 and h < 2.3:
		var valley_mask := 1.0 - _smoothstep(1.15, 2.3, h)
		var bed_y := lerpf(0.22, -1.15, river_t)
		h = lerpf(h, minf(h, bed_y), river_t * valley_mask)

	# Aplanar ligeramente carreteras rurales para caminos transitables
	var road_t := _is_road_point(wx, wy, noise)
	if road_t > 0.01 and h > WATER_LEVEL + 0.12:
		h = lerpf(h, clampf(h, 0.15, 1.65), road_t * 0.35)

	# Claro natural de la Aldea Central integrado al relieve sin bordes cuadrados
	h = lerpf(h, 0.35, village_t)
	return h


static func _is_ravine(wx: int, wy: int, noise: FastNoiseLite) -> bool:
	var h := sample_height_at(float(wx) + 0.5, float(wy) + 0.5, noise)
	return h < -0.95 and Vector2(wx - 8, wy - 8).length() > 14.0


static func _is_highland_stream(wx: int, wy: int, noise: FastNoiseLite) -> bool:
	if noise == null or Vector2(wx - 8, wy - 8).length() < 12.0:
		return false
	var h := sample_height_at(float(wx) + 0.5, float(wy) + 0.5, noise)
	if h < 1.35:
		return false
	return _river_channel_factor(float(wx) + 0.5, float(wy) + 0.5, noise) > 0.55


static func sample_elevation(wx: int, wy: int, noise: FastNoiseLite) -> int:
	var h := sample_height_at(float(wx) + 0.5, float(wy) + 0.5, noise)
	if h < -0.68:
		return 0
	if h < WATER_LEVEL + 0.10:
		return 1
	if h < 1.35:
		return 2
	if h < 2.65:
		return 3
	if h < 4.25:
		return 4
	return 5


static func _is_beach_tile(wx: int, wy: int, noise: FastNoiseLite) -> bool:
	var h := sample_height_at(float(wx) + 0.5, float(wy) + 0.5, noise)
	return h >= WATER_LEVEL - 0.08 and h <= WATER_LEVEL + 0.42 and Vector2(wx - 8, wy - 8).length() > 7.5


static func sample_tile_biome(wx: int, wy: int, noise: FastNoiseLite) -> String:
	if Vector2(wx - 8, wy - 8).length() < 8.5:
		return "Aldea Central"

	var h := sample_height_at(float(wx) + 0.5, float(wy) + 0.5, noise)
	if h < WATER_LEVEL - 0.08:
		return "Rio"
	if h < WATER_LEVEL + 0.22:
		return "Orilla"

	var moist := noise.get_noise_2d(wx * 0.65 + 500.0, wy * 0.65 + 500.0)
	var temp := noise.get_noise_2d(wx * 0.55 - 350.0, wy * 0.55 + 250.0)

	if h >= 3.25 or (h >= 2.45 and moist < -0.04):
		return "Montana Rocosa"
	if temp > 0.20 and moist < 0.06 and Vector2(wx - 8, wy - 8).length() > 20.0:
		return "Desierto Dorado"
	if moist > 0.28 and h < 1.25 and Vector2(wx - 8, wy - 8).length() > 22.0:
		return "Pantano Arcano"
	if moist > 0.04 or h >= 2.15:
		return "Bosque Denso"
	return "Pradera"


func _biome_top_color(tb: String, h: float, wx: float, wy: float, is_beach: bool, is_stream: bool, road_t: float) -> Color:
	var base_col := Color(0.26, 0.56, 0.24)
	if is_stream:
		base_col = Color("#245973")
	elif h < WATER_LEVEL - 0.28:
		base_col = Color("#1d4459")
	elif is_beach or h < WATER_LEVEL + 0.14:
		base_col = Color("#cfa968")
	else:
		var patch := sin(wx * 0.34 + cos(wy * 0.29)) * 0.025
		match tb:
			"Aldea Central":
				base_col = Color(0.29 + patch, 0.58 + patch * 0.5, 0.25)
			"Desierto Dorado":
				base_col = Color(0.78 - patch, 0.63 - patch, 0.35)
			"Pantano Arcano":
				base_col = Color(0.19, 0.34 + patch, 0.26)
			"Montana Rocosa":
				if h >= 4.45:
					base_col = Color(0.84, 0.89, 0.94)
				elif h >= 3.45:
					base_col = Color(0.49 + patch, 0.52 + patch, 0.56)
				else:
					base_col = Color(0.35 + patch, 0.43 + patch, 0.33)
			"Bosque Denso":
				base_col = Color(0.17 + patch, 0.44 + patch * 0.6, 0.20)
			_:
				base_col = Color(0.25 + patch, 0.55 + patch * 0.5, 0.22)

	if road_t > 0.02 and h > WATER_LEVEL + 0.10:
		var road_col := Color("#a8865c")
		base_col = base_col.lerp(road_col, clampf(road_t * 0.92, 0.0, 0.92))
	return base_col


func _cliff_wall_color(tb: String, elev: int) -> Color:
	if tb == "Desierto Dorado":
		return Color("#b57e45")
	if tb == "Pantano Arcano":
		return Color("#495547")
	if elev >= 4 or tb == "Montana Rocosa":
		return Color("#69717a")
	return Color("#7c6248")


func _add_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, nrm: Vector3, col: Color) -> void:
	st.set_color(col)
	st.set_normal(nrm)
	st.add_vertex(v0)
	st.add_vertex(v1)
	st.add_vertex(v2)

	st.add_vertex(v0)
	st.add_vertex(v2)
	st.add_vertex(v3)


func _add_smooth_quad(
	st: SurfaceTool,
	v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3,
	n0: Vector3, n1: Vector3, n2: Vector3, n3: Vector3,
	c0: Color, c1: Color, c2: Color, c3: Color,
	flip_diag: bool
) -> void:
	if not flip_diag:
		st.set_color(c0)
		st.set_normal(n0)
		st.add_vertex(v0)
		st.set_color(c1)
		st.set_normal(n1)
		st.add_vertex(v1)
		st.set_color(c2)
		st.set_normal(n2)
		st.add_vertex(v2)

		st.set_color(c0)
		st.set_normal(n0)
		st.add_vertex(v0)
		st.set_color(c2)
		st.set_normal(n2)
		st.add_vertex(v2)
		st.set_color(c3)
		st.set_normal(n3)
		st.add_vertex(v3)
	else:
		st.set_color(c1)
		st.set_normal(n1)
		st.add_vertex(v1)
		st.set_color(c2)
		st.set_normal(n2)
		st.add_vertex(v2)
		st.set_color(c3)
		st.set_normal(n3)
		st.add_vertex(v3)

		st.set_color(c1)
		st.set_normal(n1)
		st.add_vertex(v1)
		st.set_color(c3)
		st.set_normal(n3)
		st.add_vertex(v3)
		st.set_color(c0)
		st.set_normal(n0)
		st.add_vertex(v0)


func _sample_vertex_color(wx: float, wy: float, h: float, noise: FastNoiseLite) -> Color:
	var tb := sample_tile_biome(int(floor(wx)), int(floor(wy)), noise)
	var is_beach := h >= WATER_LEVEL - 0.08 and h <= WATER_LEVEL + 0.42 and Vector2(wx - 8.0, wy - 8.0).length() > 7.5
	var is_stream := h >= 1.35 and _river_channel_factor(wx, wy, noise) > 0.55 and Vector2(wx - 8.0, wy - 8.0).length() >= 12.0
	var road_t := _is_road_point(wx, wy, noise)
	return _biome_top_color(tb, h, wx, wy, is_beach, is_stream, road_t)


func generate(coord: Vector2i, noise: FastNoiseLite, mobs_container: Node3D, mob_script: Script) -> void:
	chunk_coord = coord
	_noise_ref = noise
	position = Vector3(float(coord.x * CHUNK_SIZE), 0.0, float(coord.y * CHUNK_SIZE))

	for child in get_children():
		child.queue_free()
	_tile_biomes.clear()
	_water_tiles.clear()
	_climb_tiles.clear()
	_elev_map.clear()
	_ravine_tiles.clear()
	_stream_tiles.clear()
	_bridge_tiles.clear()
	_bridge_heights.clear()
	_occupied_cells.clear()
	_cliff_wall_cells.clear()

	_collision_body = StaticBody3D.new()
	_collision_body.name = "ChunkColliders"
	_collision_body.collision_layer = 1
	_collision_body.collision_mask = 0
	add_child(_collision_body)

	_props_root = Node3D.new()
	_props_root.name = "Props3D"
	add_child(_props_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(coord.x * 73856093, coord.y * 19349663))
	biome = sample_tile_biome(coord.x * GRID_DIM + 8, coord.y * GRID_DIM + 8, noise)

	# 1) Malla continua de alturas y colores en vertices [-1..17] (19x19) para normales compartidas entre chunks
	var c_ext: int = 19
	var ext_h: PackedFloat32Array = PackedFloat32Array()
	ext_h.resize(c_ext * c_ext)
	var ext_c: Array[Color] = []
	ext_c.resize(c_ext * c_ext)

	for cy in range(c_ext):
		var wy_c: float = float(coord.y * GRID_DIM + (cy - 1))
		for cx in range(c_ext):
			var wx_c: float = float(coord.x * GRID_DIM + (cx - 1))
			var hv: float = sample_height_at(wx_c, wy_c, noise)
			var idx_c: int = cy * c_ext + cx
			ext_h[idx_c] = hv
			ext_c[idx_c] = _sample_vertex_color(wx_c, wy_c, hv, noise)

	# 2) Rejilla 17x17 exacta [0..16] para triangulacion y get_ground_y_at()
	var g_dim: int = GRID_DIM + 1
	_height_grid.resize(g_dim * g_dim)
	var corner_normals: Array[Vector3] = []
	corner_normals.resize(g_dim * g_dim)
	var corner_colors: Array[Color] = []
	corner_colors.resize(g_dim * g_dim)

	for gy in range(g_dim):
		var ey: int = gy + 1
		for gx in range(g_dim):
			var ex: int = gx + 1
			var gi: int = gy * g_dim + gx
			var ei: int = ey * c_ext + ex
			_height_grid[gi] = ext_h[ei]
			corner_colors[gi] = ext_c[ei]
			var h_l: float = ext_h[ey * c_ext + (ex - 1)]
			var h_r: float = ext_h[ey * c_ext + (ex + 1)]
			var h_u: float = ext_h[(ey - 1) * c_ext + ex]
			var h_d: float = ext_h[(ey + 1) * c_ext + ex]
			corner_normals[gi] = Vector3(h_l - h_r, 2.0, h_u - h_d).normalized()

	var st_terrain := SurfaceTool.new()
	st_terrain.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_water := SurfaceTool.new()
	st_water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_water_quads := false

	var placed_sinkhole := false

	for lx in range(GRID_DIM):
		for ly in range(GRID_DIM):
			var wx := coord.x * GRID_DIM + lx
			var wy := coord.y * GRID_DIM + ly
			var fx := float(wx) + 0.5
			var fy := float(wy) + 0.5

			var g00: int = ly * g_dim + lx
			var g10: int = ly * g_dim + (lx + 1)
			var g11: int = (ly + 1) * g_dim + (lx + 1)
			var g01: int = (ly + 1) * g_dim + lx

			var y00: float = _height_grid[g00]
			var y10: float = _height_grid[g10]
			var y11: float = _height_grid[g11]
			var y01: float = _height_grid[g01]
			var y_c: float = (y00 + y10 + y11 + y01) * 0.25

			var ey_s: int = mini(ly + 1, GRID_DIM)
			var ey_n: int = maxi(ly - 1, 0)
			var y_s: float = (_height_grid[ey_s * g_dim + lx] + _height_grid[ey_s * g_dim + (lx + 1)]) * 0.5
			var y_n: float = (_height_grid[ey_n * g_dim + lx] + _height_grid[ey_n * g_dim + (lx + 1)]) * 0.5

			var tb: String = sample_tile_biome(wx, wy, noise)
			var elev: int = sample_elevation(wx, wy, noise)
			var cell := Vector2i(lx, ly)
			_tile_biomes[cell] = tb
			_elev_map[cell] = elev

			var is_hi_stream: bool = _is_highland_stream(wx, wy, noise)
			var is_rav: bool = _is_ravine(wx, wy, noise)
			if is_rav:
				_ravine_tiles[cell] = true
			if is_hi_stream:
				_stream_tiles[cell] = true
				_water_tiles[cell] = 2

			var is_beach := _is_beach_tile(wx, wy, noise)
			var road_t := _is_road_point(fx, fy, noise)
			if road_t > 0.30:
				_occupied_cells[cell] = true

			var x0 := float(lx)
			var x1 := float(lx + 1)
			var z0 := float(ly)
			var z1 := float(ly + 1)

			# Terreno low-poly continuo sin escalones ni cortes entre chunks
			_add_smooth_quad(
				st_terrain,
				Vector3(x0, y00, z0),
				Vector3(x1, y10, z0),
				Vector3(x1, y11, z1),
				Vector3(x0, y01, z1),
				corner_normals[g00],
				corner_normals[g10],
				corner_normals[g11],
				corner_normals[g01],
				corner_colors[g00],
				corner_colors[g10],
				corner_colors[g11],
				corner_colors[g01],
				((lx + ly) % 2) == 1
			)

			# Agua 3D continua en cauces y lagos al nivel real WATER_LEVEL (-0.35)
			var min_corner_y := minf(minf(y00, y10), minf(y11, y01))
			if min_corner_y < WATER_LEVEL + 0.02:
				var w_depth := WATER_LEVEL - y_c
				if w_depth >= 0.52:
					_water_tiles[cell] = 3
				elif w_depth >= 0.24:
					_water_tiles[cell] = 2
				elif w_depth > 0.04:
					_water_tiles[cell] = 1
				var depth_f := clampf((WATER_LEVEL - min_corner_y) / 0.85, 0.14, 1.0)
				_add_quad(
					st_water,
					Vector3(x0, WATER_LEVEL, z0),
					Vector3(x1, WATER_LEVEL, z0),
					Vector3(x1, WATER_LEVEL, z1),
					Vector3(x0, WATER_LEVEL, z1),
					Vector3.UP,
					Color(depth_f, 0.0, 0.0, 1.0)
				)
				has_water_quads = true
			elif is_hi_stream:
				_add_quad(
					st_water,
					Vector3(x0, y00 + 0.05, z0),
					Vector3(x1, y10 + 0.05, z0),
					Vector3(x1, y11 + 0.05, z1),
					Vector3(x0, y01 + 0.05, z1),
					Vector3.UP,
					Color(0.35, 0.0, 0.0, 1.0)
				)
				has_water_quads = true

			# Puentes transitables sobre agua profunda con barandillas reales laterales
			if coord != Vector2i.ZERO and y_c < WATER_LEVEL - 0.14 and lx >= 2 and lx <= GRID_DIM - 3 and ly >= 2 and ly <= GRID_DIM - 3 and not _has_bridge_near(lx, ly, 2):
				var hy_w := sample_height_at(fx - 1.4, fy, noise)
				var hy_e := sample_height_at(fx + 1.4, fy, noise)
				var hy_n := sample_height_at(fx, fy - 1.4, noise)
				var hy_s := sample_height_at(fx, fy + 1.4, noise)
				if hy_w > WATER_LEVEL + 0.04 and hy_e > WATER_LEVEL + 0.04 and hy_n < WATER_LEVEL - 0.02 and hy_s < WATER_LEVEL - 0.02 and absi((wx * 13 + wy * 7) % 5) < 2:
					var hb_y := clampf(minf(hy_w, hy_e) - 0.08, WATER_LEVEL + 0.14, 0.42)
					var hb := TOON_3D.build_bridge(true)
					hb.position = Vector3(x0 + 0.5, hb_y, z0 + 0.5)
					_props_root.add_child(hb)
					_bridge_tiles[cell] = true
					_bridge_heights[cell] = hb_y + 0.22
					_occupied_cells[cell] = true
					_occupied_cells[Vector2i(lx - 1, ly)] = true
					_occupied_cells[Vector2i(lx + 1, ly)] = true
					_add_box_collider(Vector3(x0 + 0.5, hb_y + 0.45, z0 + 0.5 - 0.54), Vector3(2.2, 0.7, 0.14))
					_add_box_collider(Vector3(x0 + 0.5, hb_y + 0.45, z0 + 0.5 + 0.54), Vector3(2.2, 0.7, 0.14))
				elif hy_n > WATER_LEVEL + 0.04 and hy_s > WATER_LEVEL + 0.04 and hy_w < WATER_LEVEL - 0.02 and hy_e < WATER_LEVEL - 0.02 and absi((wx * 19 + wy * 11) % 5) < 2:
					var vb_y := clampf(minf(hy_n, hy_s) - 0.08, WATER_LEVEL + 0.14, 0.42)
					var vb := TOON_3D.build_bridge(false)
					vb.position = Vector3(x0 + 0.5, vb_y, z0 + 0.5)
					_props_root.add_child(vb)
					_bridge_tiles[cell] = true
					_bridge_heights[cell] = vb_y + 0.22
					_occupied_cells[cell] = true
					_occupied_cells[Vector2i(lx, ly - 1)] = true
					_occupied_cells[Vector2i(lx, ly + 1)] = true
					_add_box_collider(Vector3(x0 + 0.5 - 0.54, vb_y + 0.45, z0 + 0.5), Vector3(0.14, 0.7, 2.2))
					_add_box_collider(Vector3(x0 + 0.5 + 0.54, vb_y + 0.45, z0 + 0.5), Vector3(0.14, 0.7, 2.2))

			# Flores 3D sobre pradera fuera de caminos y orillas
			if coord != Vector2i.ZERO and y_c > WATER_LEVEL + 0.22 and y_c < 2.2 and road_t < 0.15 and tb in ["Pradera", "Bosque Denso"] and not is_beach:
				if rng.randf() < 0.06:
					var flw := TOON_3D.build_wildflowers(wx * 31 + wy * 17)
					flw.position = Vector3(x0 + 0.5, y_c, z0 + 0.5)
					_props_root.add_child(flw)

			# Cascadas, escaleras visibles y rocas de acantilado reales en taludes fuertes
			var drop_s := y_c - y_s
			if y_c >= 1.15 and drop_s >= 0.58 and ly < GRID_DIM - 1:
				_place_cliff_features(wx, wy, lx, ly + 1, elev, sample_elevation(wx, wy + 1, noise), y_s, maxf(0.45, drop_s), tb, is_hi_stream, noise)
				_occupied_cells[cell] = true
			if ly == 0 and y_n >= 1.15 and (y_n - y_c) >= 0.58:
				_place_cliff_features(wx, wy - 1, lx, 0, sample_elevation(wx, wy - 1, noise), elev, y_c, maxf(0.45, y_n - y_c), sample_tile_biome(wx, wy - 1, noise), _is_highland_stream(wx, wy - 1, noise), noise)

			# Socavones y ruinas 3D fuera de caminos
			if coord != Vector2i.ZERO and road_t < 0.15 and not placed_sinkhole and _can_place_sinkhole(wx, wy, lx, ly, elev, noise):
				if rng.randf() < 0.085:
					placed_sinkhole = true
					var sk := TOON_3D.build_sinkhole(rng.randf() < 0.45)
					sk.position = Vector3(x0 + 0.5, y_c, z0 + 0.5)
					_props_root.add_child(sk)
					_add_cylinder_collider(Vector3(x0 + 0.5, y_c + 0.5, z0 + 0.5), 1.10)
					_mark_occupied_area(lx, ly, 2)
			elif coord != Vector2i.ZERO and road_t < 0.15 and _can_place_ruin(wx, wy, lx, ly, elev, noise):
				if rng.randf() < 0.04:
					var ruin := QUAT.spawn_village("Temple")
					ruin.position = Vector3(x0 + 0.5, y_c, z0 + 0.5)
					ruin.rotation.y = float((wx + wy) % 4) * (PI * 0.5)
					_props_root.add_child(ruin)
					_add_box_collider(Vector3(x0 + 0.5, y_c + 0.8, z0 + 0.5), Vector3(2.3, 2.0, 2.3))
					_mark_occupied_area(lx, ly, 2)

	var terrain_mesh := MeshInstance3D.new()
	terrain_mesh.name = "TerrainMesh"
	terrain_mesh.mesh = st_terrain.commit()
	terrain_mesh.material_override = _get_terrain_material()
	terrain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(terrain_mesh)

	if has_water_quads:
		var water_mesh := MeshInstance3D.new()
		water_mesh.name = "WaterMesh"
		water_mesh.mesh = st_water.commit()
		water_mesh.material_override = _get_water_material()
		water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(water_mesh)

	if coord == Vector2i.ZERO:
		_paint_central_village()
	else:
		_spawn_resources(rng)
		_spawn_mobs(rng, mobs_container, mob_script)


func _place_cliff_features(wx: int, wy: int, lx: int, wall_ly: int, elev: int, e_s: int, base_y: float, drop_h: float, tb: String, has_stream: bool, noise: FastNoiseLite) -> void:
	var wall_cell := Vector2i(lx, wall_ly)
	_cliff_wall_cells[wall_cell] = true
	_occupied_cells[wall_cell] = true

	if has_stream:
		var wf := TOON_3D.build_waterfall(drop_h)
		wf.position = Vector3(float(lx) + 0.5, base_y, float(wall_ly) + 0.05)
		_props_root.add_child(wf)
		return

	var landing_safe := (e_s >= 2) and (e_s >= elev - 1)
	if landing_safe and noise != null:
		if _is_highland_stream(wx, wy + 1, noise) or _is_ravine(wx, wy + 1, noise):
			landing_safe = false

	var access_hash := absi((wx * 17 + wy * 31) % 11)
	if landing_safe and not _has_climb_near(lx, wall_ly, 2):
		if access_hash <= 3:
			var kind := "stone_stairs" if access_hash == 0 else ("ladder" if tb == "Montana Rocosa" else "vines")
			var cl := TOON_3D.build_climb_access(kind)
			cl.position = Vector3(float(lx) + 0.5, base_y, float(wall_ly) + 0.5)
			cl.scale.y = clampf(drop_h / 0.78, 0.85, 2.2)
			_props_root.add_child(cl)
			_climb_tiles[wall_cell] = true
			if wall_ly > 0:
				_climb_tiles[Vector2i(lx, wall_ly - 1)] = true
			return

	# Barrera visible real de rocas de acantilado en escarpes fuertes (en lugar de muros invisibles)
	if drop_h >= 0.76 and access_hash >= 8 and Vector2(wx - 8, wy - 8).length() > 14.0:
		var rock_id := "Rock_2" if access_hash == 8 else "Rock_1"
		var cliff_rock := QUAT.spawn_nature(rock_id)
		cliff_rock.position = Vector3(float(lx) + 0.5, base_y + drop_h * 0.28, float(wall_ly) + 0.35)
		cliff_rock.rotation.y = float(wx * 23 + wy * 13) * 0.5
		_props_root.add_child(cliff_rock)
		_add_cylinder_collider(cliff_rock.position + Vector3(0.0, 0.45, 0.0), 0.55)


func _paint_central_village() -> void:
	_stamp_village_building("House_1", Vector2i(3, 2))
	_stamp_village_building("House_2", Vector2i(10, 2))
	_stamp_village_building("Market", Vector2i(2, 10))
	_stamp_village_building("Windmill", Vector2i(11, 10))

	# Barriles y cajas decorativas junto al mercado a altura exacta del terreno
	for bpos in [Vector3(5.6, 0.0, 4.6), Vector3(10.2, 0.0, 4.6)]:
		var gy := get_ground_y_at(bpos)
		var barrel := QUAT.spawn_village("Barrel")
		barrel.position = Vector3(bpos.x, gy, bpos.z)
		_props_root.add_child(barrel)
		var crate := QUAT.spawn_village("Crate")
		crate.position = Vector3(bpos.x + 0.65, get_ground_y_at(bpos + Vector3(0.65, 0.0, 0.1)), bpos.z + 0.1)
		_props_root.add_child(crate)

	# Muralla perimetral y torres de vigilancia reales rodeando la aldea con 4 puertas N/S/E/O
	_build_village_perimeter()


func _build_village_perimeter() -> void:
	var seg_count := 20
	var radius := 7.6
	for i in range(seg_count):
		var ang := (float(i) / float(seg_count)) * TAU
		# Dejar aberturas anchas en los 4 caminos cardinales (N, S, E, O)
		var mod_ang := fposmod(ang, PI * 0.5)
		if mod_ang < 0.26 or mod_ang > (PI * 0.5 - 0.26):
			continue
		var wx_p := 8.0 + cos(ang) * radius
		var wz_p := 8.0 + sin(ang) * radius
		var gy := get_ground_y_at(Vector3(wx_p, 0.0, wz_p))
		if gy < WATER_LEVEL + 0.05:
			continue
		var wall := QUAT.spawn_village("Wall")
		wall.position = Vector3(wx_p, gy, wz_p)
		wall.rotation.y = -ang + PI * 0.5
		_props_root.add_child(wall)
		var col_shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.85, 1.8, 0.55)
		col_shape.shape = box
		col_shape.position = Vector3(wx_p, gy + 0.9, wz_p)
		col_shape.rotation.y = wall.rotation.y
		_collision_body.add_child(col_shape)

	# Torres en las esquinas de la empalizada de la aldea
	for corner in [Vector2(2.6, 2.6), Vector2(13.4, 2.6), Vector2(2.6, 13.4), Vector2(13.4, 13.4)]:
		var gy_t := get_ground_y_at(Vector3(corner.x, 0.0, corner.y))
		var tower := QUAT.spawn_village("WatchTower")
		tower.position = Vector3(corner.x, gy_t, corner.y)
		_props_root.add_child(tower)
		_add_cylinder_collider(Vector3(corner.x, gy_t + 1.0, corner.y), 0.72)


func _stamp_village_building(kind: String, top_left: Vector2i) -> void:
	var bx := float(top_left.x) + 1.5
	var bz := float(top_left.y) + 2.0
	var by := get_ground_y_at(Vector3(bx, 0.0, bz))
	var b_pos := Vector3(bx, by, bz)
	var bldg := QUAT.spawn_village(kind)
	bldg.position = b_pos
	_props_root.add_child(bldg)
	_add_box_collider(b_pos + Vector3(0.0, 1.0, 0.0), Vector3(2.8, 2.0, 2.4))
	for dx in range(-1, 3):
		for dy in range(-1, 3):
			_occupied_cells[Vector2i(top_left.x + 1 + dx, top_left.y + 1 + dy)] = true


func _add_box_collider(pos: Vector3, box_size: Vector3) -> void:
	if _collision_body == null:
		return
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	cs.shape = box
	cs.position = pos
	_collision_body.add_child(cs)


func _add_cylinder_collider(pos: Vector3, rad: float) -> void:
	if _collision_body == null:
		return
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = rad
	cyl.height = 1.6
	cs.shape = cyl
	cs.position = pos
	_collision_body.add_child(cs)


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


func get_local_biome(local_pos: Vector3) -> String:
	var lx := clampi(int(floor(local_pos.x)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.z)), 0, GRID_DIM - 1)
	return str(_tile_biomes.get(Vector2i(lx, ly), biome))


func get_water_depth_at(local_pos: Vector3) -> int:
	var lx := clampi(int(floor(local_pos.x)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.z)), 0, GRID_DIM - 1)
	var cell := Vector2i(lx, ly)
	if _bridge_tiles.has(cell):
		return 0
	var gy := get_ground_y_at(local_pos)
	var depth_m := WATER_LEVEL - gy
	if depth_m >= 0.52:
		return 3
	if depth_m >= 0.24:
		return 2
	if depth_m > 0.05:
		return 1
	return 0


func is_water_at(local_pos: Vector3) -> bool:
	return get_water_depth_at(local_pos) > 0


func is_climbable_at(local_pos: Vector3) -> bool:
	var lx := clampi(int(floor(local_pos.x)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.z)), 0, GRID_DIM - 1)
	return _climb_tiles.has(Vector2i(lx, ly))


func is_bridge_at(local_pos: Vector3) -> bool:
	var lx := clampi(int(floor(local_pos.x)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.z)), 0, GRID_DIM - 1)
	return _bridge_tiles.has(Vector2i(lx, ly))


func get_elevation_at(local_pos: Vector3) -> int:
	var lx := clampi(int(floor(local_pos.x)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.z)), 0, GRID_DIM - 1)
	return int(_elev_map.get(Vector2i(lx, ly), 2))


func get_ground_y_at(local_pos: Vector3) -> float:
	var lx := clampi(int(floor(local_pos.x)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.z)), 0, GRID_DIM - 1)
	var cell := Vector2i(lx, ly)
	if _bridge_tiles.has(cell):
		return float(_bridge_heights.get(cell, 0.14))
	var g_dim: int = GRID_DIM + 1
	if _height_grid.size() == g_dim * g_dim:
		var tx: float = clampf(local_pos.x - float(lx), 0.0, 1.0)
		var tz: float = clampf(local_pos.z - float(ly), 0.0, 1.0)
		var y00: float = _height_grid[ly * g_dim + lx]
		var y10: float = _height_grid[ly * g_dim + (lx + 1)]
		var y01: float = _height_grid[(ly + 1) * g_dim + lx]
		var y11: float = _height_grid[(ly + 1) * g_dim + (lx + 1)]
		var top_y: float = lerpf(y00, y10, tx)
		var bot_y: float = lerpf(y01, y11, tx)
		return lerpf(top_y, bot_y, tz)
	if _noise_ref != null:
		return sample_height_at(position.x + local_pos.x, position.z + local_pos.z, _noise_ref)
	var elev := int(_elev_map.get(cell, 2))
	var is_rav := _ravine_tiles.has(cell)
	return elevation_to_y(elev, is_rav)


func is_near_water(local_pos: Vector3) -> bool:
	var lx := clampi(int(floor(local_pos.x)), 0, GRID_DIM - 1)
	var ly := clampi(int(floor(local_pos.z)), 0, GRID_DIM - 1)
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
		if _cliff_wall_cells.has(Vector2i(lx, ly + 1)) or _cliff_wall_cells.has(Vector2i(lx, ly - 1)):
			continue
		if _has_occupied_near(lx, ly, 1):
			continue

		var elev := int(_elev_map.get(cell, 2))
		var y_base := get_ground_y_at(Vector3(float(lx) + 0.5, 0.0, float(ly) + 0.5))
		var y_dx := absf(get_ground_y_at(Vector3(float(lx) + 0.9, 0.0, float(ly) + 0.5)) - get_ground_y_at(Vector3(float(lx) + 0.1, 0.0, float(ly) + 0.5)))
		var y_dz := absf(get_ground_y_at(Vector3(float(lx) + 0.5, 0.0, float(ly) + 0.9)) - get_ground_y_at(Vector3(float(lx) + 0.5, 0.0, float(ly) + 0.1)))
		if y_base < WATER_LEVEL + 0.04 or maxf(y_dx, y_dz) > 0.48:
			continue
		var tb: String = str(_tile_biomes.get(cell, biome))
		var pos3 := Vector3(float(lx) + 0.5, y_base, float(ly) + 0.5)
		var res_kind := "arbol"
		if tb == "Montana Rocosa":
			if elev >= 5 and rng.randf() < 0.30:
				var b := QUAT.spawn_nature("Rock_Group")
				b.position = pos3
				b.rotation.y = rng.randf_range(0.0, TAU)
				_props_root.add_child(b)
				_add_cylinder_collider(pos3 + Vector3(0, 0.5, 0), 0.65)
				_occupied_cells[cell] = true
				spawned += 1
				continue
			res_kind = "pino_nevado" if elev >= 5 or rng.randf() < 0.45 else ("pino" if rng.randf() < 0.7 else ("roca" if rng.randf() < 0.88 else "oro"))
		elif tb == "Bosque Denso":
			if rng.randf() < 0.16:
				var log_node := TOON_3D.build_fallen_log(rng.randf() < 0.45)
				log_node.position = pos3
				_props_root.add_child(log_node)
				_add_cylinder_collider(pos3 + Vector3(0, 0.4, 0), 0.38)
				_occupied_cells[cell] = true
				spawned += 1
				continue
			res_kind = "pino" if rng.randf() < 0.45 else ("arbol" if rng.randf() < 0.85 else "bayas")
		elif tb == "Desierto Dorado":
			if rng.randf() < 0.25:
				var sb := QUAT.spawn_nature("Rock_2", Color("#d8a66c"))
				sb.position = pos3
				sb.rotation.y = rng.randf_range(0.0, TAU)
				_props_root.add_child(sb)
				_add_cylinder_collider(pos3 + Vector3(0, 0.4, 0), 0.52)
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

		var node: Node3D = RESOURCE_SCRIPT.new()
		node.setup(res_kind)
		node.position = pos3
		_props_root.add_child(node)
		_occupied_cells[cell] = true
		spawned += 1


func _spawn_mobs(rng: RandomNumberGenerator, mobs_container: Node3D, mob_script: Script) -> void:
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
		var mob: Node3D = mob_script.new()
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
		var mob_y := get_ground_y_at(Vector3(float(lx) + 0.5, 0.0, float(ly) + 0.5))
		mob.position = position + Vector3(float(lx) + 0.5, mob_y, float(ly) + 0.5)
		mobs_container.add_child(mob)
		spawned += 1
