extends Node3D
## Chunk procedural 3D de 16x16 metros (1 tile = 1.0 unidad 3D) con relieve real, agua cel-shaded,
## casas 3D estilo Spirit Tracks, puentes, cascadas, ruinas, socavones, recursos y mobs.

const CHUNK_SIZE: int = 16
const GRID_DIM: int = 16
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
var _occupied_cells: Dictionary = {}
var _cliff_wall_cells: Dictionary = {}
var _height_grid: PackedFloat32Array = PackedFloat32Array()


static func elevation_to_y(elev: int, is_ravine: bool = false) -> float:
	if is_ravine:
		return -1.15
	match elev:
		0:
			return -0.72
		1:
			return -0.34
		2:
			return 0.0
		3:
			return 0.72
		4:
			return 1.44
		_:
			return 2.16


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

	var warp_x := noise.get_noise_2d(wx * 0.22 + 200.0, wy * 0.22) * 8.5
	var warp_y := noise.get_noise_2d(wx * 0.22, wy * 0.22 - 200.0) * 8.5
	var n := noise.get_noise_2d((wx + warp_x) * 0.48, (wy + warp_y) * 0.48)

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


func _biome_top_color(tb: String, elev: int, wx: int, wy: int, is_rav: bool, is_beach: bool, is_stream: bool, is_road: bool) -> Color:
	if is_rav:
		return Color("#222630")
	if is_road:
		return Color("#a8865c")
	if is_stream or elev == 0:
		return Color("#1d3f54")
	if elev == 1:
		return Color("#8b7250")
	if is_beach:
		return Color("#cda766")

	var patch := sin(float(wx) * 0.42 + cos(float(wy) * 0.37)) * 0.025
	match tb:
		"Aldea Central":
			return Color(0.28 + patch, 0.56 + patch * 0.6, 0.24)
		"Desierto Dorado":
			return Color(0.76 - patch, 0.61 - patch, 0.34)
		"Pantano Arcano":
			return Color(0.18, 0.32 + patch, 0.26)
		"Montana Rocosa":
			if elev >= 5:
				return Color(0.76, 0.83, 0.89) # Nieve sin quemarse
			return Color(0.38 + patch, 0.41 + patch, 0.45)
		"Bosque Denso":
			return Color(0.16 + patch, 0.42 + patch * 0.6, 0.19)
		_:
			return Color(0.25 + patch, 0.54 + patch * 0.5, 0.22)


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


func _is_village_road_world(wx: int, wy: int) -> bool:
	if wx < 1 or wx > 14 or wy < 1 or wy > 14:
		return false
	var dx := float(wx) + 0.5 - 8.0
	var dz := float(wy) + 0.5 - 8.0
	if sqrt(dx * dx + dz * dz) <= 2.35:
		return true
	var h_bend := sin(float(wx) * 0.45) * 0.35
	var v_bend := sin(float(wy) * 0.45) * 0.35
	var on_h := absf(dz - h_bend) <= 1.05 and wx >= 3 and wx <= 13
	var on_v := absf(dx - v_bend) <= 1.05 and wy >= 3 and wy <= 13
	return on_h or on_v


func _is_valid_ravine(wx: int, wy: int, elev: int, noise: FastNoiseLite) -> bool:
	if elev < 2 or (wx >= 0 and wx < GRID_DIM and wy >= 0 and wy < GRID_DIM):
		return false
	if elev >= 3 and _is_highland_stream(wx, wy, noise):
		return false
	if not _is_ravine(wx, wy, noise):
		return false
	return (
		sample_elevation(wx, wy - 1, noise) >= 2 and
		sample_elevation(wx, wy + 1, noise) >= 2 and
		sample_elevation(wx + 1, wy, noise) >= 2 and
		sample_elevation(wx - 1, wy, noise) >= 2
	)


func _sample_cell_y_and_color(wx: int, wy: int, noise: FastNoiseLite, out_data: Dictionary) -> void:
	var in_village := (wx >= 0 and wx < GRID_DIM and wy >= 0 and wy < GRID_DIM)
	var elev := sample_elevation(wx, wy, noise)
	var is_hi_stream := elev >= 3 and _is_highland_stream(wx, wy, noise)
	var is_rav := _is_valid_ravine(wx, wy, elev, noise)
	var tb := sample_tile_biome(wx, wy, noise)
	var is_beach := (elev == 2) and _is_beach_tile(wx, wy, noise)
	var is_road := _is_village_road_world(wx, wy)
	var base_y := elevation_to_y(elev, is_rav)
	var final_y := base_y
	if not in_village and elev >= 2 and not is_rav and not is_hi_stream:
		var wave := sin(float(wx) * 0.27 + 0.4) * cos(float(wy) * 0.23 - 0.3) * 0.09
		var detail := noise.get_noise_2d(float(wx) * 2.1, float(wy) * 2.1) * 0.14
		final_y = base_y + wave + detail
	out_data["elev"] = elev
	out_data["is_rav"] = is_rav
	out_data["is_hi_stream"] = is_hi_stream
	out_data["tb"] = tb
	out_data["y"] = final_y
	out_data["col"] = _biome_top_color(tb, elev, wx, wy, is_rav, is_beach, is_hi_stream, is_road)


func generate(coord: Vector2i, noise: FastNoiseLite, mobs_container: Node3D, mob_script: Script) -> void:
	chunk_coord = coord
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

	# 1) Muestreo extendido [-2..18] para alturas e ilumincacion sin costuras entre chunks
	var cell_stride: int = 21 # cubre -2..18 (GRID_DIM + 5)
	var raw_y: PackedFloat32Array = PackedFloat32Array()
	raw_y.resize(cell_stride * cell_stride)
	var raw_col: Array[Color] = []
	raw_col.resize(cell_stride * cell_stride)
	var raw_elev: PackedInt32Array = PackedInt32Array()
	raw_elev.resize(cell_stride * cell_stride)
	var raw_rav: PackedByteArray = PackedByteArray()
	raw_rav.resize(cell_stride * cell_stride)
	var raw_stream: PackedByteArray = PackedByteArray()
	raw_stream.resize(cell_stride * cell_stride)
	var raw_tb: Array[String] = []
	raw_tb.resize(cell_stride * cell_stride)

	var cell_tmp: Dictionary = {}
	for oy in range(cell_stride):
		var wy_s: int = coord.y * GRID_DIM + (oy - 2)
		for ox in range(cell_stride):
			var wx_s: int = coord.x * GRID_DIM + (ox - 2)
			_sample_cell_y_and_color(wx_s, wy_s, noise, cell_tmp)
			var idx_r: int = oy * cell_stride + ox
			raw_y[idx_r] = float(cell_tmp["y"])
			raw_col[idx_r] = cell_tmp["col"] as Color
			raw_elev[idx_r] = int(cell_tmp["elev"])
			raw_rav[idx_r] = 1 if bool(cell_tmp["is_rav"]) else 0
			raw_stream[idx_r] = 1 if bool(cell_tmp["is_hi_stream"]) else 0
			raw_tb[idx_r] = str(cell_tmp["tb"])

	# 2) Esquinas suavizadas [-1..17] (19x19) para poder sacar normales en [0..16]
	var c_ext: int = 19
	var ext_h: PackedFloat32Array = PackedFloat32Array()
	ext_h.resize(c_ext * c_ext)
	var ext_c: Array[Color] = []
	ext_c.resize(c_ext * c_ext)

	for cy in range(c_ext):
		var ly_base: int = cy + 1 # corner -1 usa raw (-2, -1) -> ox = cx + 1 y cx + 2
		for cx in range(c_ext):
			var lx_base: int = cx + 1
			var i00: int = ly_base * cell_stride + lx_base
			var i10: int = ly_base * cell_stride + (lx_base + 1)
			var i01: int = (ly_base + 1) * cell_stride + lx_base
			var i11: int = (ly_base + 1) * cell_stride + (lx_base + 1)
			var h_avg: float = (raw_y[i00] + raw_y[i10] + raw_y[i01] + raw_y[i11]) * 0.25
			var c_avg: Color = (raw_col[i00] + raw_col[i10] + raw_col[i01] + raw_col[i11]) * 0.25
			var idx_c: int = cy * c_ext + cx
			ext_h[idx_c] = h_avg
			ext_c[idx_c] = c_avg

	# Guardar rejilla 17x17 exacta del chunk para get_ground_y_at()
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
			var r_idx: int = (ly + 2) * cell_stride + (lx + 2)
			var elev: int = raw_elev[r_idx]
			var e_n: int = raw_elev[(ly + 1) * cell_stride + (lx + 2)]
			var e_e: int = raw_elev[(ly + 2) * cell_stride + (lx + 3)]
			var e_s: int = raw_elev[(ly + 3) * cell_stride + (lx + 2)]
			var e_w: int = raw_elev[(ly + 2) * cell_stride + (lx + 1)]

			var tb: String = raw_tb[r_idx]
			var cell := Vector2i(lx, ly)
			_tile_biomes[cell] = tb
			_elev_map[cell] = elev

			var is_hi_stream: bool = raw_stream[r_idx] == 1
			var is_rav: bool = raw_rav[r_idx] == 1
			if is_rav:
				_ravine_tiles[cell] = true
			if is_hi_stream:
				_stream_tiles[cell] = true
				_water_tiles[cell] = 2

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

			var is_beach := (elev == 2) and _is_beach_tile(wx, wy, noise)

			var x0 := float(lx)
			var x1 := float(lx + 1)
			var z0 := float(ly)
			var z1 := float(ly + 1)

			# Terreno low-poly continuo sin escalones cuadrados y con normales compartidas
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

			# Agua 3D continua bajo rios, orillas inclinadas y arroyos en altura
			var wy_surf := -0.18
			var min_corner_y := minf(minf(y00, y10), minf(y11, y01))
			if elev <= 1 or (not is_rav and min_corner_y < wy_surf - 0.01):
				if elev <= 1 or y_c < wy_surf:
					_water_tiles[cell] = 3 if elev == 0 else 1
				var depth_f := 1.0 if elev == 0 else (0.38 if elev == 1 else 0.14)
				_add_quad(
					st_water,
					Vector3(x0, wy_surf, z0),
					Vector3(x1, wy_surf, z0),
					Vector3(x1, wy_surf, z1),
					Vector3(x0, wy_surf, z1),
					Vector3.UP,
					Color(depth_f, 0.0, 0.0, 1.0)
				)
				has_water_quads = true
			elif is_hi_stream:
				_add_quad(
					st_water,
					Vector3(x0, y00 + 0.04, z0),
					Vector3(x1, y10 + 0.04, z0),
					Vector3(x1, y11 + 0.04, z1),
					Vector3(x0, y01 + 0.04, z1),
					Vector3.UP,
					Color(0.35, 0.0, 0.0, 1.0)
				)
				has_water_quads = true

			# Puentes sobre agua o barrancos
			if is_rav:
				_occupied_cells[cell] = true
				if _can_place_h_bridge(wx, wy, lx, ly, e_n, e_s, e_e, e_w, noise) and absi((wx * 13 + wy * 7) % 5) < 2:
					var hb := TOON_3D.build_bridge(true)
					hb.position = Vector3(x0 + 0.5, 0.0, z0 + 0.5)
					_props_root.add_child(hb)
					_bridge_tiles[cell] = true
					_occupied_cells[Vector2i(lx - 1, ly)] = true
					_occupied_cells[Vector2i(lx + 1, ly)] = true
				elif not _is_ravine(wx, wy - 1, noise) and _can_place_v_bridge(wx, wy, lx, ly, e_n, e_s, e_e, e_w, noise) and absi((wx * 19 + wy * 11) % 5) < 2:
					var vb := TOON_3D.build_bridge(false)
					vb.position = Vector3(x0 + 0.5, 0.0, z0 + 0.5)
					_props_root.add_child(vb)
					_bridge_tiles[cell] = true
					_occupied_cells[Vector2i(lx, ly - 1)] = true
					_occupied_cells[Vector2i(lx, ly + 1)] = true
				else:
					_add_box_collider(Vector3(x0 + 0.5, 0.0, z0 + 0.5), Vector3(0.92, 2.0, 0.92))
			elif coord != Vector2i.ZERO and elev <= 1:
				if _can_place_h_bridge(wx, wy, lx, ly, e_n, e_s, e_e, e_w, noise) and rng.randf() < 0.36:
					var hb2 := TOON_3D.build_bridge(true)
					hb2.position = Vector3(x0 + 0.5, -0.05, z0 + 0.5)
					_props_root.add_child(hb2)
					_bridge_tiles[cell] = true
					_occupied_cells[cell] = true
					_occupied_cells[Vector2i(lx - 1, ly)] = true
					_occupied_cells[Vector2i(lx + 1, ly)] = true
				elif _can_place_v_bridge(wx, wy, lx, ly, e_n, e_s, e_e, e_w, noise) and rng.randf() < 0.36:
					var vb2 := TOON_3D.build_bridge(false)
					vb2.position = Vector3(x0 + 0.5, -0.05, z0 + 0.5)
					_props_root.add_child(vb2)
					_bridge_tiles[cell] = true
					_occupied_cells[cell] = true
					_occupied_cells[Vector2i(lx, ly - 1)] = true
					_occupied_cells[Vector2i(lx, ly + 1)] = true

			# Flores 3D sobre pradera
			if coord != Vector2i.ZERO and elev == 2 and not is_rav and tb in ["Pradera", "Bosque Denso"] and not is_beach:
				if rng.randf() < 0.055:
					var flw := TOON_3D.build_wildflowers(wx * 31 + wy * 17)
					flw.position = Vector3(x0 + 0.5, y_c, z0 + 0.5)
					_props_root.add_child(flw)

			# Cascadas y accesos escalables en taludes sur de mesetas
			if elev >= 3 and elev > e_s and ly < GRID_DIM - 1:
				_place_cliff_features(wx, wy, lx, ly + 1, elev, e_s, y_s, maxf(0.45, y_c - y_s), tb, is_hi_stream, noise)
				_occupied_cells[cell] = true
			if ly == 0 and e_n >= 3 and e_n > elev:
				_place_cliff_features(wx, wy - 1, lx, 0, e_n, elev, y_c, maxf(0.45, y_n - y_c), sample_tile_biome(wx, wy - 1, noise), _is_highland_stream(wx, wy - 1, noise), noise)

			# Socavones y ruinas 3D
			if coord != Vector2i.ZERO and not placed_sinkhole and _can_place_sinkhole(wx, wy, lx, ly, elev, noise):
				if rng.randf() < 0.09:
					placed_sinkhole = true
					var sk := TOON_3D.build_sinkhole(rng.randf() < 0.45)
					sk.position = Vector3(x0 + 0.5, y_c, z0 + 0.5)
					_props_root.add_child(sk)
					_add_cylinder_collider(Vector3(x0 + 0.5, y_c + 0.5, z0 + 0.5), 1.15)
					_mark_occupied_area(lx, ly, 2)
			elif coord != Vector2i.ZERO and _can_place_ruin(wx, wy, lx, ly, elev, noise):
				if rng.randf() < 0.038:
					var ruin := QUAT.spawn_village("Temple")
					ruin.position = Vector3(x0 + 0.5, y_c, z0 + 0.5)
					ruin.rotation.y = float((wx + wy) % 4) * (PI * 0.5)
					_props_root.add_child(ruin)
					_add_box_collider(Vector3(x0 + 0.5, y_c + 0.8, z0 + 0.5), Vector3(2.4, 2.0, 2.4))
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
		elif sample_elevation(wx, wy + 2, noise) != e_s:
			landing_safe = false
		elif sample_elevation(wx, wy - 1, noise) != elev:
			landing_safe = false

	var access_hash := absi((wx * 17 + wy * 31) % 11)
	if landing_safe and not _has_climb_near(lx, wall_ly, 2):
		if access_hash <= 3:
			var kind := "stone_stairs" if access_hash == 0 else ("ladder" if tb == "Montana Rocosa" else "vines")
			var cl := TOON_3D.build_climb_access(kind)
			cl.position = Vector3(float(lx) + 0.5, base_y, float(wall_ly) + 0.5)
			_props_root.add_child(cl)
			_climb_tiles[wall_cell] = true
			if wall_ly > 0:
				_climb_tiles[Vector2i(lx, wall_ly - 1)] = true
			return

	_add_box_collider(Vector3(float(lx) + 0.5, base_y + drop_h * 0.5, float(wall_ly) + 0.5), Vector3(0.95, drop_h + 0.4, 0.92))


func _paint_central_village() -> void:
	_stamp_village_building("House_1", Vector2i(3, 2))
	_stamp_village_building("House_2", Vector2i(10, 2))
	_stamp_village_building("Market", Vector2i(2, 10))
	_stamp_village_building("Windmill", Vector2i(11, 10))

	# Barriles y cajas decorativas junto al mercado
	for bpos in [Vector3(5.6, 0.0, 4.6), Vector3(10.2, 0.0, 4.6)]:
		var barrel := QUAT.spawn_village("Barrel")
		barrel.position = bpos
		_props_root.add_child(barrel)
		var crate := QUAT.spawn_village("Crate")
		crate.position = bpos + Vector3(0.65, 0.0, 0.1)
		_props_root.add_child(crate)


func _stamp_village_building(kind: String, top_left: Vector2i) -> void:
	var b_pos := Vector3(float(top_left.x) + 1.5, 0.0, float(top_left.y) + 2.0)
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
	return int(_water_tiles.get(cell, 0))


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
		return 0.14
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
