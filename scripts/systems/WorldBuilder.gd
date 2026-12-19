class_name WorldBuilder
extends Node3D
## Mapa low-poly de pruebas: anillo de circunvalación con arcenes, glorieta central, cruces con semáforos,
## manzanas de edificios, comisaría/cuartel, árboles, cielo y luz.

const HALF := 110.0            # semilado de la línea central del anillo
const CORNER_R := 22.0
const ROAD_W := 16.0
const LANE_OFF := 4.0          # el carril de circulación (derecha) queda 4 m hacia el exterior
const ROUND_R := 12.5          # radio del carril de la glorieta
const ISLAND_R := 7.5

var ring_center: PackedVector3Array
var ring_path: PackedVector3Array
var round_path: PackedVector3Array
var cross_roads: Array = []
var station_pos := Vector3(-32, 0, 46)
var spawn_pos := Vector3(-13, 0.4, 50)
var lights: Array = []
var buildings: Array = []
var greens: Array = []          # plazuelas ajardinadas del centro (Rect2 en x, z)
var chunks: ChunkManager
var env: Environment
var sun: DirectionalLight3D
var kit := StreetKit.new()

var world_seed: int = 0

var _asphalt: ShaderMaterial
var _line: StandardMaterial3D


func _ready() -> void:
	add_to_group("world")
	if GameState.world_seed <= 0:
		GameState.generate_world_seed()
	world_seed = GameState.world_seed
	_asphalt = CityDetail.asphalt()
	_line = StandardMaterial3D.new()
	_line.albedo_color = Color("#e9e9e2")
	_line.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_center = rounded_square(HALF, CORNER_R, 6.0)
	ring_path = rounded_square(HALF + LANE_OFF, CORNER_R + LANE_OFF, 6.0)
	round_path = _circle(ROUND_R, 36)
	_build_environment()
	_build_ground()
	_build_roads()
	var sidewalks := SidewalkBuilder.new()
	add_child(sidewalks)
	sidewalks.build(self)
	_build_lights()
	_build_blocks()
	_build_station()
	WaterZone.build_test_pool(self, Vector3(-30, 0, 66))
	_build_trees()
	_build_greenery()
	kit.commit(self)


# ---------------------------------------------------------------- geometría de trayectos
static func rounded_square(h: float, r: float, step: float) -> PackedVector3Array:
	## Circuito en sentido antihorario visto desde arriba (tráfico por la derecha, como en España).
	var pts := PackedVector3Array()
	var c := h - r
	var corners := [
		[Vector2(c, -c), 0.0],        # NE
		[Vector2(-c, -c), -90.0],     # NW
		[Vector2(-c, c), -180.0],     # SW
		[Vector2(c, c), -270.0],      # SE
	]
	for k in 4:
		var ctr: Vector2 = corners[k][0]
		var a0: float = corners[k][1]
		for i in 13:
			var a := deg_to_rad(a0 - 90.0 * float(i) / 12.0)
			pts.append(Vector3(ctr.x + r * cos(a), 0.0, ctr.y + r * sin(a)))
		var nxt: Vector2 = corners[(k + 1) % 4][0]
		var a_end := deg_to_rad(a0 - 90.0)
		var p_from := Vector2(ctr.x + r * cos(a_end), ctr.y + r * sin(a_end))
		var a_next := deg_to_rad(corners[(k + 1) % 4][1])
		var p_to := Vector2(nxt.x + r * cos(a_next), nxt.y + r * sin(a_next))
		var n := int(p_from.distance_to(p_to) / step)
		for j in range(1, n):
			var q := p_from.lerp(p_to, float(j) / n)
			pts.append(Vector3(q.x, 0.0, q.y))
	return pts


static func _circle(r: float, n: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in n:
		var a := TAU * float(i) / n
		pts.append(Vector3(r * cos(a), 0.0, -r * sin(a)))
	return pts


# ---------------------------------------------------------------- malla de cinta (calzadas)
func _ribbon(pts: PackedVector3Array, width: float, closed: bool, y: float, mat: Material, dash: int = 0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var segs := n if closed else n - 1
	var half := width * 0.5
	var sides := PackedVector3Array()
	sides.resize(n)
	for i in n:
		var prev := pts[(i - 1 + n) % n] if (closed or i > 0) else pts[i]
		var nxt := pts[(i + 1) % n] if (closed or i < n - 1) else pts[i]
		var t := nxt - prev
		t.y = 0.0
		sides[i] = t.normalized().cross(Vector3.UP) if t.length_squared() > 1e-6 else Vector3.RIGHT
	for i in segs:
		if dash > 0 and (i / dash) % 2 == 1:
			continue
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % n]
		var j := (i + 1) % n
		var d := b - a
		d.y = 0.0
		if d.length_squared() < 0.0016:
			continue
		var a1 := a + sides[i] * half + Vector3(0, y, 0)
		var a2 := a - sides[i] * half + Vector3(0, y, 0)
		var b1 := b + sides[j] * half + Vector3(0, y, 0)
		var b2 := b - sides[j] * half + Vector3(0, y, 0)
		for tri in [[a1, a2, b1], [b1, a2, b2]]:
			for p: Vector3 in tri:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(p.x, p.z) * 0.1)
				st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)
	return mi


func _resample(pts: PackedVector3Array, step: float, closed: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := pts.size()
	var segs := n if closed else n - 1
	for i in segs:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var cnt := maxi(1, int(a.distance_to(b) / step))
		for j in cnt:
			out.append(a.lerp(b, float(j) / cnt))
	if not closed:
		out.append(pts[n - 1])
	return out


# ---------------------------------------------------------------- entorno
func _build_environment() -> void:
	GraphicsKit.quality()
	var we := WorldEnvironment.new()
	env = GraphicsKit.world_environment()
	we.environment = env
	add_child(we)
	sun = GraphicsKit.sun()
	add_child(sun)


func _build_ground() -> void:
	# terreno, biomas, carreteras y recintos: por chunks (precarga síncrona antes de que haya física)
	print("WORLD seed=%d" % world_seed)
	chunks = ChunkManager.new()
	add_child(chunks)
	chunks.setup(world_seed, spawn_pos)


func _build_roads() -> void:
	_ribbon(ring_center, ROAD_W, true, 0.03, _asphalt)
	var edge_in := _offset_path(ring_center, -(ROAD_W * 0.5 - 0.6))
	var edge_out := _offset_path(ring_center, ROAD_W * 0.5 - 0.6)
	_ribbon(edge_in, 0.18, true, 0.05, _line)
	_ribbon(edge_out, 0.18, true, 0.05, _line)
	_ribbon(_resample(ring_center, 3.0, true), 0.2, true, 0.05, _line, 2)
	# cruces N-S y E-O hasta la glorieta
	for dir in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
		var a: Vector3 = -dir * HALF
		var b: Vector3 = dir * HALF
		var pts := PackedVector3Array([a, Vector3(0, 0, 0), b])
		for sgn in [-1.0, 1.0]:   # cada brazo muere en el borde de la glorieta
			var arm := PackedVector3Array([dir * sgn * (ROUND_R + 4.6), dir * sgn * HALF])
			_ribbon(_resample(arm, 6.0, false), 12.0, false, 0.038, _asphalt)
			_ribbon(_resample(PackedVector3Array([dir * sgn * (ROUND_R + 7.0), dir * sgn * (HALF - 9.0)]), 3.0, false), 0.2, false, 0.055, _line, 2)
		cross_roads.append(pts)
	# glorieta: calzada anular + isla
	_ribbon(_circle(ROUND_R, 48), 10.0, true, 0.045, _asphalt)
	_ribbon(_resample(_circle(ROUND_R + 4.8, 48), 1.0, true), 0.18, true, 0.06, _line)
	var isl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = ISLAND_R
	cm.bottom_radius = ISLAND_R
	cm.height = 0.3
	isl.mesh = cm
	isl.position.y = 0.15
	isl.material_override = CityDetail.grass()
	add_child(isl)
	var isl_body := StaticBody3D.new()
	var ics := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = ISLAND_R
	cyl.height = 1.2
	ics.shape = cyl
	ics.position.y = 0.6
	isl_body.add_child(ics)
	add_child(isl_body)
	tree_at(Vector3(0, 0.3, 0), 1.0)


func _offset_path(pts: PackedVector3Array, off: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var d := (b - a)
		d.y = 0.0
		d = d.normalized()
		out.append(a + d.cross(Vector3.UP) * off)
	return out


func _build_lights() -> void:
	var defs := [
		[Vector3(HALF + 9.6, 0, 14), Vector3(0, 0, -1), Vector3(HALF + LANE_OFF, 0, 14), 0.0],
		[Vector3(14, 0, -(HALF + 9.6)), Vector3(-1, 0, 0), Vector3(14, 0, -(HALF + LANE_OFF)), 12.0],
		[Vector3(-(HALF + 9.6), 0, -14), Vector3(0, 0, 1), Vector3(-(HALF + LANE_OFF), 0, -14), 0.0],
		[Vector3(-14, 0, HALF + 9.6), Vector3(1, 0, 0), Vector3(-14, 0, HALF + LANE_OFF), 12.0],
	]
	for d in defs:
		var tl := TrafficLight.new()
		tl.flow_dir = d[1]
		tl.stop_pos = d[2]
		tl.offset = d[3]
		tl.position = d[0]
		add_child(tl)
		lights.append(tl)


# ---------------------------------------------------------------- edificios
func _building(pos: Vector3, size: Vector3, color: Color) -> void:
	# misma arquitecta que en el resto del mundo: huella en L o con chaflán y huecos con margen
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	var idx := buildings.size()
	var brick := idx % 3 == 1
	var wall := Color("#a5563b") if brick and idx % 2 == 1 else color.darkened(0.08)
	var floors := maxi(2, roundi(size.y / ProceduralArchitectAI.FH))
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var fp := PackedVector2Array([Vector2(-hx, hz), Vector2(hx, hz), Vector2(hx, -hz), Vector2(-hx, -hz)])
	var cut := 2.6
	if idx % 4 == 2:  # planta en L
		fp = PackedVector2Array([Vector2(-hx, hz), Vector2(hx, hz), Vector2(hx, -hz * 0.1), Vector2(hx * 0.1, -hz * 0.1), Vector2(hx * 0.1, -hz), Vector2(-hx, -hz)])
	elif idx % 4 != 0:  # chaflán en la esquina que mira al centro
		var sx := -signf(pos.x) if pos.x != 0.0 else 1.0
		var sz := -signf(pos.z) if pos.z != 0.0 else 1.0
		var chamfered := PackedVector2Array()
		for i in 4:
			var p := fp[i]
			if signf(p.x) == sx and signf(p.y) == sz:
				chamfered.append(p + (fp[(i + 3) % 4] - p).limit_length(cut))
				chamfered.append(p + (fp[(i + 1) % 4] - p).limit_length(cut))
			else:
				chamfered.append(p)
		fp = chamfered
	var arch := ProceduralArchitectAI.new()
	arch.begin(1000 + idx)
	var front := Vector2(-signf(pos.x), 0) if absf(pos.x) > absf(pos.z) else Vector2(0, -signf(pos.z) if pos.z != 0.0 else 1.0)
	if maxf(absf(pos.x), absf(pos.z)) < HALF:   # dentro de la ciudad: la puerta da a la calle más cercana
		var near := [[absf(pos.x) - size.x * 0.5 - 9.0, Vector2(-signf(pos.x), 0)], [absf(pos.z) - size.z * 0.5 - 9.0, Vector2(0, -signf(pos.z))],
			[99.4 - absf(pos.x) - size.x * 0.5, Vector2(signf(pos.x), 0)], [99.4 - absf(pos.z) - size.z * 0.5, Vector2(0, signf(pos.z))]]
		near.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
		front = near[0][1]
	if pos == station_pos:
		front = Vector2(-signf(pos.x), 0)
	if pos == station_pos:
		brick = false
		wall = color.darkened(0.08)
	var style := 5 if brick else (6 if absf(pos.x) < 100.0 and absf(pos.z) < 100.0 else 0)
	arch.building(fp, 0.0, floors, wall, style, {"front": front, "balconies": idx % 2 == 0, "pipes": true,
		"zone": ["centro", "residencial", "obrero", "centro"][(2 if pos.x < 0.0 else 0) + (1 if pos.z < 0.0 else 0)]})
	arch.commit(body, body)
	add_child(body)
	buildings.append(body)


func _build_blocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var pastel := [Color("#c9b48c"), Color("#d4cfc4"), Color("#c48f72"), Color("#a9a58e"), Color("#cbbfa8"), Color("#b8a08a")]
	_build_centre()
	_pave_blocks()
	# periferia: hileras de casas y bloques bajos dando a la acera exterior del anillo (nada suelto en el campo)
	var edge := HALF + ROAD_W * 0.5 + 3.4    # fin de la acera exterior
	for side: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var along := Vector3(absf(side.z), 0, absf(side.x))
		for half: float in [-1.0, 1.0]:
			var t := 17.0   # hueco de la salida de la ciudad
			while t < HALF - 30.0:
				var width := rng.randf_range(9.0, 19.0)
				var depth := rng.randf_range(9.0, 13.0)
				if rng.randf() < 0.14:   # jardín entre casas
					for k in 3:
						var g := side * (edge + rng.randf_range(2.0, 10.0)) + along * half * (t + rng.randf_range(2.0, width - 2.0))
						tree_at(g, rng.randf_range(0.8, 1.2))
				else:
					var at := side * (edge + 1.2 + depth * 0.5) + along * half * (t + width * 0.5)
					var size := Vector3(width - 0.3, rng.randf_range(6.0, 14.0), depth)
					if absf(side.x) > 0.5:
						size = Vector3(depth, size.y, width - 0.3)
					_building(at, size, pastel[rng.randi() % pastel.size()])
				t += width + rng.randf_range(0.0, 1.6)

# Manzanas del centro: calles estrechas y edificios pegados a la acera, cada barrio a su manera.
func _build_centre() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed ^ 0x51A3
	var plan := {"cfg": {"walk": 1.2, "axis": 9.0, "ring": 3.0, "r0": 21.0}, "centre": Vector2.ZERO, "warp": [0.0, 0.0, 0.0, 0.0, 0.0],
		"blocks": [], "keys": ["centro", "residencial", "obrero", "historico"], "home": true, "round": true, "cell": Vector2i.ZERO}
	var lot := Rect2(-56, 24, 50, 60)   # comisaría, plaza y piscina de pruebas
	var home_pk_rects: Array = chunks.parking.home_rects() if chunks != null and chunks.parking != null else []
	var picked_parking := {}
	var parking_blocks: Array = []
	for q in 4:
		var rects: Array = []   # [a0, a1, b0, b1, m0, m1, sesgo0, sesgo1]
		var swap := rng.randf() < 0.5
		if q == 1:   # el barrio de la comisaría rodea su solar
			swap = false
			rects = [[24.0, 45.0, 9.0, 21.0, 0.0, 0.0, 0.0, 3.0],   # entre 9 y 24 queda el vado de la comisaría [51.0, 99.0, 9.0, 21.0, 0.0, 0.0, 3.0, 0.0],
				[60.0, 99.0, 27.0, 55.0, 0.0, 0.03, -3.0, 0.0], [60.0, 99.0, 61.0, 99.0, 0.03, 0.0, 3.0, 0.0],
				[9.0, 54.0, 86.0, 99.0, 0.0, 0.0, 0.0, -3.0]]
		else:
			var b := 9.0
			var m := 0.0
			while b < 98.0:
				var depth := rng.randf_range(23.0, 38.0)
				var m1 := rng.randf_range(-0.05, 0.05)
				if 99.0 - (b + depth) < 25.0:
					depth = 99.0 - b
					m1 = 0.0
				var a := 9.0
				var skew := 0.0
				while a < 98.0:
					var length := rng.randf_range(24.0, 52.0)
					var skew1 := rng.randf_range(-4.0, 4.0)
					if 99.0 - (a + length) < 24.0:
						length = 99.0 - a
						skew1 = 0.0
					rects.append([a, a + length, b, b + depth, m, m1, skew, skew1])
					skew = skew1
					a += length + 6.0
				b += depth + 6.0
				m = m1
		for i in rects.size():
			var r: Array = rects[i]
			var block := {"k": 0, "q": q, "swap": swap, "s0": r[0] - r[6], "t0": r[0] + r[6], "s1": r[1] - r[7], "t1": r[1] + r[7],
				"b0": r[2], "b1": r[3], "m0": r[4], "m1": r[5], "hole": 21.0, "hw0": 3.0, "hw1": 3.0, "ring": 3.0, "id": Vector3i(q, 0, i)}
			var box := Rect2(ProceduralArchitectAI.point(plan, block, 0, 0), Vector2.ZERO)
			for c in [Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				box = box.expand(ProceduralArchitectAI.point(plan, block, c.x, c.y))
			if q == 1 and box.intersects(lot):
				continue
			var skip_pk := false
			for pk_r: Rect2 in home_pk_rects:
				if box.intersects(pk_r):
					skip_pk = true
					break
			if skip_pk:
				continue
			block.mid = ProceduralArchitectAI.point(plan, block, 0.5, 0.5)
			block.w = ProceduralArchitectAI.point(plan, block, 0.0, 0.5).distance_to(ProceduralArchitectAI.point(plan, block, 1.0, 0.5))
			block.h = ProceduralArchitectAI.point(plan, block, 0.5, 0.0).distance_to(ProceduralArchitectAI.point(plan, block, 0.5, 1.0))
			if block.w > 15.0 and block.h > 11.0:
				if (q == 0 or q == 2) and not picked_parking.has(q) and block.w >= 22.0 and block.h >= 18.0:
					picked_parking[q] = true
					block["parking_block"] = true
					block["front_mid"] = ProceduralArchitectAI.point(plan, block, 0.5, 0.0)
					parking_blocks.append(block)
				plan.blocks.append(block)
	var d: Dictionary = chunks.settlements.info(Vector2i.ZERO).duplicate()
	d.type = "town"
	var root := Node3D.new()
	root.name = "Centro"
	add_child(root)
	CityBlocks.new(chunks.settlements, chunks.interiors).build_home(root, plan, d)
	if chunks != null and chunks.parking != null and not parking_blocks.is_empty():
		chunks.parking.build_home_extras(root, parking_blocks)


# Los cuatro barrios del centro van pavimentados de acera a acera (con jardines donde hay plazuela):
# así todos los portales quedan unidos a la calle y no hay descampados entre edificios.
func _pave_blocks() -> void:
	var pool_rect := PackedVector2Array([Vector2(-46, 55), Vector2(-21, 55), Vector2(-21, 78), Vector2(-46, 78)])
	var paving := SidewalkBuilder.material(SidewalkBuilder.Kind.CONCRETE)
	for qx: float in [-1.0, 1.0]:
		for qz: float in [-1.0, 1.0]:
			# contorno: recto junto a las calles, curvo hacia la glorieta y hacia la esquina del anillo
			var pts := PackedVector2Array()
			for i in 7:
				var a := lerpf(0.45, PI * 0.5 - 0.45, i / 6.0)
				pts.append(Vector2(cos(a), sin(a)) * 20.0)
			pts.append(Vector2(8.85, 27.0))
			pts.append(Vector2(8.85, 99.4))
			for i in 7:
				var a := PI * 0.5 * (1.0 - i / 6.0)
				pts.append(Vector2(85.0, 85.0) + Vector2(cos(a), sin(a)) * 14.4)
			pts.append(Vector2(99.4, 8.85))
			pts.append(Vector2(27.0, 8.85))
			for i in pts.size():
				pts[i] *= Vector2(qx, qz)
			var parts: Array = [pts]
			if qx < 0.0 and qz > 0.0:   # hueco de la piscina de pruebas
				parts = []
				for half in [Rect2(-110, 0, 76.5, 110), Rect2(-33.5, 0, 34, 110)]:
					var box := PackedVector2Array([half.position, Vector2(half.end.x, half.position.y), half.end, Vector2(half.position.x, half.end.y)])
					for piece in Geometry2D.intersect_polygons(pts, box):
						parts.append_array(Geometry2D.clip_polygons(piece, pool_rect))
			elif chunks != null and chunks.parking != null:
				for h_poly: PackedVector2Array in chunks.parking.home_hole_polys():
					var clipped: Array = []
					for piece: PackedVector2Array in parts:
						clipped.append_array(Geometry2D.clip_polygons(piece, h_poly))
					parts = clipped
			for piece: PackedVector2Array in parts:
				_flat_poly(piece, 0.016, paving if qx * qz > 0.0 else SidewalkBuilder.material(SidewalkBuilder.Kind.COBBLE))


func _flat_poly(points: PackedVector2Array, y: float, mat: Material) -> void:
	var idx := Geometry2D.triangulate_polygon(points)
	if idx.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, idx.size(), 3):
		var a := points[idx[i]]
		var b := points[idx[i + 1]]
		var c := points[idx[i + 2]]
		if (b - a).cross(c - a) < 0.0:
			var t := b
			b = c
			c = t
		for p: Vector2 in [a, b, c]:
			st.set_normal(Vector3.UP)
			st.set_uv(p * 0.2)
			st.add_vertex(Vector3(p.x, y, p.y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ---------------------------------------------------------------- comisaría
func _build_station() -> void:
	var is_gc := GameState.corp == GameState.Corp.GC
	var col := Color("#2f6b45") if is_gc else Color("#2b4a86")
	_building(station_pos, Vector3(22, 9, 14), col.lightened(0.15))
	var plaza_body := StaticBody3D.new()
	plaza_body.collision_layer = 1
	plaza_body.position = Vector3(-14.4, SidewalkBuilder.H * 0.5, 46)
	var plaza := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(11.2, SidewalkBuilder.H, 24)
	plaza.mesh = pm
	plaza.material_override = SidewalkBuilder.material(SidewalkBuilder.Kind.GRANITE)
	plaza_body.add_child(plaza)
	var pcs := CollisionShape3D.new()
	var pbs := BoxShape3D.new()
	pbs.size = pm.size
	pcs.shape = pbs
	plaza_body.add_child(pcs)
	add_child(plaza_body)
	var sign_l := Label3D.new()
	sign_l.text = "CUARTEL GUARDIA CIVIL" if is_gc else "COMISARÍA POLICÍA NACIONAL"
	sign_l.font_size = 120
	sign_l.pixel_size = 0.0055
	sign_l.position = station_pos + Vector3(11.2, 7.6, 0)
	sign_l.rotation_degrees = Vector3(0, 90, 0)
	sign_l.modulate = Color.WHITE
	sign_l.outline_size = 24
	add_child(sign_l)
	PropFactory.board(sign_l, col)
	var flag := Label3D.new()
	flag.text = "091" if not is_gc else "062"
	flag.font_size = 200
	flag.pixel_size = 0.0045
	flag.position = station_pos + Vector3(11.2, 6.0, 0)
	flag.rotation_degrees = Vector3(0, 90, 0)
	flag.modulate = Color("#ffffff")
	add_child(flag)
	PropFactory.board(flag, Color("#0d5fae"))


func tree_at(pos: Vector3, scale: float) -> void:
	var variant := absi(hash(pos)) % 3
	kit.add("tree%d" % variant, pos, Vector3.FORWARD.rotated(Vector3.UP, float(absi(hash(pos)) % 628) / 100.0), scale)


func _build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed ^ 77
	for k in 150:
		var p := Vector3(rng.randf_range(-258, 258), 0, rng.randf_range(-258, 258))
		if absf(absf(p.x) - HALF) < 14.0 and absf(p.z) < HALF + 14.0:
			continue
		if absf(absf(p.z) - HALF) < 14.0 and absf(p.x) < HALF + 14.0:
			continue
		if absf(p.x) < 112.0 and absf(p.z) < 112.0:
			continue
		if _blocked(p, 3.0):
			continue
		if maxf(absf(p.x), absf(p.z)) > 142.0:
			p.y = chunks.gen.height(p.x, p.z)
		if p.y < chunks.gen.water_level(p.x, p.z) + 0.5:
			continue
		tree_at(p, rng.randf_range(0.85, 1.25))


## true si ahí hay una calzada, un edificio, la piscina de pruebas o el punto de salida.
func _blocked(p: Vector3, margin: float) -> bool:
	if chunks.roads.near_road(p.x, p.z, margin):
		return true
	if Vector2(p.x + 30.0, p.z - 66.0).length() < 16.0 + margin or Vector2(p.x - spawn_pos.x, p.z - spawn_pos.z).length() < 8.0:
		return true
	for b: Node3D in buildings:
		var size := (b.get_child(0) as MeshInstance3D).mesh.get_aabb().size
		if absf(p.x - b.position.x) < size.x * 0.5 + margin and absf(p.z - b.position.z) < size.z * 0.5 + margin:
			return true
	return false


## Parques, arbustos, césped alto, flores y bancos en la ciudad y su entorno; accesos de la periferia.
func _build_greenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed ^ 991
	var out := {"grass": [], "bush": [], "flowers": [], "oak": [], "olive": []}
	for i in 5200:
		var p := Vector3(rng.randf_range(-260, 260), 0, rng.randf_range(-260, 260))
		var inner := maxf(absf(p.x), absf(p.z)) < HALF
		if inner and (absf(p.x) < 15.0 or absf(p.z) < 15.0 or p.length() < 24.0 or absf(p.x) > HALF - 15.0 or absf(p.z) > HALF - 15.0):
			continue
		if not inner and absf(maxf(absf(p.x), absf(p.z)) - HALF) < 15.0:
			continue
		if inner and not greens.any(func(g: Rect2): return g.has_point(Vector2(p.x, p.z))):
			continue   # sobre el pavimento no crece hierba
		var park := chunks.gen.park_noise(p.x * 2.0, p.z * 2.0)
		var kind := "grass"
		if park > 0.12:
			kind = ["grass", "grass", "bush", "flowers", "oak", "olive"][rng.randi() % 6]
			if inner and (kind == "oak" or kind == "olive"):
				kind = "bush"
		elif rng.randf() > 0.35:
			continue
		if _blocked(p, 2.5 if kind == "oak" or kind == "olive" else 1.2):
			continue
		if not inner and maxf(absf(p.x), absf(p.z)) > 142.0:
			p.y = chunks.gen.height(p.x, p.z)
		if p.y < chunks.gen.water_level(p.x, p.z) + 0.4:
			continue
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.2))
		out[kind].append(Transform3D(b, p - Vector3(0, 0.03, 0)))
		if park > 0.3 and i % 31 == 0 and not inner:
			var bp := p + Vector3(2.0, 0, 0)
			if not _blocked(bp, 1.5):
				var by := chunks.gen.height(bp.x, bp.z) if maxf(absf(bp.x), absf(bp.z)) > 142.0 else 0.0
				kit.add("bench", Vector3(bp.x, by, bp.z), Vector3.LEFT)
				kit.add("bin", Vector3(bp.x, chunks.gen.height(bp.x, bp.z + 1.4) if maxf(absf(bp.x), absf(bp.z + 1.4)) > 142.0 else 0.0, bp.z + 1.4))
				kit.add("lamp", Vector3(bp.x, chunks.gen.height(bp.x, bp.z - 2.0) if maxf(absf(bp.x), absf(bp.z - 2.0)) > 142.0 else 0.0, bp.z - 2.0), Vector3.LEFT)
	for kind in out:
		if not out[kind].is_empty():
			FloraLibrary.scatter(self, kind, out[kind])
	# acera desde los edificios periféricos (y la comisaría) hasta la calle más cercana
	for b: Node3D in buildings:
		var pos := b.position
		if maxf(absf(pos.x), absf(pos.z)) < HALF:
			continue
		var size := (b.get_child(0) as MeshInstance3D).mesh.get_aabb().size
		var axis := Vector3.RIGHT * signf(pos.x) if absf(pos.x) > absf(pos.z) else Vector3.BACK * signf(pos.z)
		var from := Vector3(pos.x, 0.06, pos.z) - axis * (size.x if absf(axis.x) > 0.5 else size.z) * 0.5
		var to := from
		if absf(axis.x) > 0.5:
			to.x = signf(pos.x) * (HALF + ROAD_W * 0.5 + 3.4)
		else:
			to.z = signf(pos.z) * (HALF + ROAD_W * 0.5 + 3.4)
		if (to - from).dot(-axis) > 1.0:
			LotConnector.ribbon(self, PackedVector3Array([from, to]), 2.4, LotConnector.material("paving"))
