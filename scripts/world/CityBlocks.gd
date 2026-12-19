class_name CityBlocks
extends RefCounted
## Geometría de poblaciones por chunk. El plano (calles radiales curvas, anillos, manzanas
## trapezoidales) y los edificios los da ProceduralArchitectAI; aquí se pavimenta, se parcela y se
## ambienta lo que cae dentro del chunk. El coste depende solo de los chunks cargados.

static var _mats := {}


static func _flat_mat(c: Color, rough: float = 0.9) -> StandardMaterial3D:
	return CityDetail.flat(c, rough)


var dir: SettlementDirector
var parking: ParkingDirector
var interiors: BuildingInteriorSystem
var arch := ProceduralArchitectAI.new()
var life := CityLifeDecorator.new()
var _body: StaticBody3D
var _root: Node3D
var _flats := {}         # material -> SurfaceTool: todo el pavimento del chunk en pocas mallas
var _kit: StreetKit
var _routes: Array = []  # recorridos de acera para los peatones
var _part := 0
var _parts := 1
var _home_mode := false
var deferred: Array = []  # edificios con interior (~50 ms cada uno): se crean uno por fotograma


func _init(d: SettlementDirector, i: BuildingInteriorSystem) -> void:
	dir = d
	ProceduralArchitectAI.director = d
	interiors = i


func _h_ground(x: float, z: float) -> float:
	if _home_mode or dir == null or dir.gen == null:
		return 0.0
	return dir.gen.height(x, z)


func _h_surface(x: float, z: float) -> float:
	if _home_mode or dir == null or dir.gen == null:
		return 0.0
	return dir.gen.surface_height(x, z)


## Centro de la ciudad inicial: mismas manzanas que en los pueblos, entre la glorieta y el anillo.
func build_home(parent: Node3D, plan: Dictionary, d: Dictionary) -> void:
	_home_mode = true
	_part = 0
	_parts = 1
	_flats.clear()
	_routes = []
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_root = parent
	_kit = StreetKit.new()
	var seed_v: int = dir.gen.seed_ if dir != null and dir.gen != null else 20260515
	life.gen = null
	life.roads = null
	arch.begin(seed_v)
	life.begin(seed_v ^ 515)
	for block: Dictionary in plan.blocks:
		_block(d, plan, block, 0.0)
	_finish(parent)


func _finish(parent: Node3D) -> void:
	_kit.commit(parent)
	arch.commit(parent, _body)
	life.commit(parent)
	_commit_flats(parent)
	if _body.get_child_count() > 0:
		parent.add_child(_body)
	else:
		_body.free()
	if not _routes.is_empty() or not life.spots.is_empty():
		parent.add_to_group("city_chunk")
		parent.set_meta("routes", parent.get_meta("routes", []) + _routes)
		parent.set_meta("spots", parent.get_meta("spots", []) + life.spots.duplicate())


## Con `parts` > 1 el chunk se construye en varias tandas (una por fotograma).
func build_chunk(parent: Node3D, origin: Vector2, size: float, part: int = 0, parts: int = 1) -> void:
	_home_mode = false
	_part = part
	_parts = parts
	var area := Rect2(origin, Vector2.ONE * size)
	var centre := area.get_center()
	var here := SettlementDirector.cell_of(centre.x, centre.y)
	_flats.clear()
	_routes = []
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_root = parent
	_kit = StreetKit.new()
	var gseed: int = dir.gen.seed_ if dir != null and dir.gen != null else 20260515
	life.gen = dir.gen
	life.roads = dir.gen.roads
	arch.begin(hash(Vector2i(origin)) + gseed)
	life.begin(hash(Vector2i(origin)) * 3 + gseed)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var d: Dictionary = dir.info(here + Vector2i(dx, dz))
			var p: Vector3 = d.pos
			if d.radius > 0.0:
				if Vector2(centre.x - p.x, centre.y - p.z).length() < float(d.radius) + size:
					_city(d, area)
			elif part == 0 and d.type == "isolated" and area.has_point(Vector2(p.x + 34.0, p.z + 34.0)):
				_isolated(d)
			var pier_z: float = p.z + maxf(d.radius, 70.0) + 115.0
			if part == 0 and d.remote and area.has_point(Vector2(p.x, pier_z)):
				_ferry_pier(Vector3(p.x, WorldGenerator.SEA_LEVEL + 1.0, pier_z))
	_finish(parent)


func _commit_flats(parent: Node3D) -> void:
	for mat in _flats:
		var st: SurfaceTool = _flats[mat]
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _mats[mat]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


func _tool(mat: String) -> SurfaceTool:
	if not _mats.has(mat):
		match mat:
			"asphalt":
				_mats[mat] = CityDetail.asphalt()
			"walk":
				_mats[mat] = SidewalkBuilder.material(SidewalkBuilder.Kind.CONCRETE)
			"cobble":
				_mats[mat] = SidewalkBuilder.material(SidewalkBuilder.Kind.COBBLE)
			"tiles":
				_mats[mat] = SidewalkBuilder.material(SidewalkBuilder.Kind.HYDRAULIC)
			"plaza":
				_mats[mat] = SidewalkBuilder.material(SidewalkBuilder.Kind.GRANITE)
			"kerb":
				_mats[mat] = SidewalkBuilder.material(SidewalkBuilder.Kind.KERB)
			"grass":
				_mats[mat] = CityDetail.grass()
			"paint":
				_mats[mat] = CityDetail.flat(Color("#e8e8e2"), 0.7)
	if not _flats.has(mat):
		var tool_ := SurfaceTool.new()
		tool_.begin(Mesh.PRIMITIVE_TRIANGLES)
		_flats[mat] = tool_
	return _flats[mat]


## Polígono adaptado al relieve (en ciudad inicial plano a cota y; en ciudades generadas subdividido cada 8 m).
func _poly_terrain(points: PackedVector2Array, dy: float, mat: String, use_surface: bool = false) -> void:
	if _home_mode or points.size() < 3:
		_poly(points, dy, mat)
		return
	var rect := Rect2(points[0], Vector2.ZERO)
	for p in points:
		rect = rect.expand(p)
	const STEP := 2.6
	if rect.size.x <= STEP + 1.0 and rect.size.y <= STEP + 1.0:
		_poly_tri(points, dy, mat, use_surface)
		return
	var x0 := floorf(rect.position.x / STEP) * STEP
	var y0 := floorf(rect.position.y / STEP) * STEP
	var x := x0
	while x < rect.end.x - 0.01:
		var z := y0
		while z < rect.end.y - 0.01:
			var cell := PackedVector2Array([Vector2(x, z), Vector2(x + STEP, z), Vector2(x + STEP, z + STEP), Vector2(x, z + STEP)])
			for piece in Geometry2D.intersect_polygons(points, cell):
				_poly_tri(piece, dy, mat, use_surface)
			z += STEP
		x += STEP


func _poly_tri(points: PackedVector2Array, dy: float, mat: String, use_surface: bool = false) -> void:
	var idx := Geometry2D.triangulate_polygon(points)
	if idx.is_empty():
		return
	var st := _tool(mat)
	for i in range(0, idx.size(), 3):
		var a := points[idx[i]]
		var b := points[idx[i + 1]]
		var c := points[idx[i + 2]]
		var cr := (b - a).cross(c - a)
		if absf(cr) < 1e-5:
			continue
		if parking != null and parking.hole(Vector3(a.x, _h_ground(a.x, a.y), a.y), Vector3(b.x, _h_ground(b.x, b.y), b.y), Vector3(c.x, _h_ground(c.x, c.y), c.y)):
			continue
		if cr < 0.0:  # cara hacia arriba
			var t := b
			b = c
			c = t
		for p: Vector2 in [a, b, c]:
			var py: float
			if use_surface:
				var gh := _h_ground(p.x, p.y)
				var sh := _h_surface(p.x, p.y)
				py = maxf(gh + dy, sh + 0.008)
			else:
				py = _h_ground(p.x, p.y) + dy
			st.set_normal(Vector3.UP)
			st.set_uv(p * 0.1)
			st.add_vertex(Vector3(p.x, py, p.y))


## Polígono horizontal (x, z) a la cota y.
func _poly(points: PackedVector2Array, y: float, mat: String) -> void:
	var idx := Geometry2D.triangulate_polygon(points)
	if idx.is_empty():
		return
	var st := _tool(mat)
	for i in range(0, idx.size(), 3):
		var a := points[idx[i]]
		var b := points[idx[i + 1]]
		var c := points[idx[i + 2]]
		if (b - a).cross(c - a) < 0.0:  # cara hacia arriba
			var t := b
			b = c
			c = t
		for p: Vector2 in [a, b, c]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x, y, p.y))


## Bordillo de granito biselado adaptado al relieve alrededor de una plataforma.
func _kerb(points: PackedVector2Array, _y: float) -> void:
	var st := _tool("kerb")
	var centre := Vector2.ZERO
	for p in points:
		centre += p
	centre /= maxf(1.0, float(points.size()))
	for i in points.size():
		var p0 := points[i]
		var p1 := points[(i + 1) % points.size()]
		var out := (p1 - p0).orthogonal().normalized()
		if out.dot((p0 + p1) * 0.5 - centre) < 0.0:
			out = -out
		var segs := 1 if _home_mode else maxi(1, ceili(p0.distance_to(p1) / 2.6))
		for s in segs:
			var a := p0.lerp(p1, float(s) / segs)
			var b := p0.lerp(p1, float(s + 1) / segs)
			var ya := maxf(_h_ground(a.x, a.y), _h_surface(a.x, a.y))
			var yb := maxf(_h_ground(b.x, b.y), _h_surface(b.x, b.y))
			for band in [[0.07, 0.04, 0.07, 0.105], [0.02, 0.105, -0.03, 0.145], [-0.03, 0.145, -0.22, 0.145]]:
				var q := [Vector3(a.x + out.x * band[0], ya + band[1], a.y + out.y * band[0]), Vector3(b.x + out.x * band[0], yb + band[1], b.y + out.y * band[0]),
					Vector3(b.x + out.x * band[2], yb + band[3], b.y + out.y * band[2]), Vector3(a.x + out.x * band[2], ya + band[3], a.y + out.y * band[2])]
				var n := Vector3(out.x * (band[3] - band[1]), band[0] - band[2], out.y * (band[3] - band[1])).normalized()
				for k in [0, 1, 2, 0, 2, 3]:
					st.set_normal(n)
					st.add_vertex(q[k])


# ---------------------------------------------------------------- pueblos y ciudades
func _city(d: Dictionary, area: Rect2) -> void:
	var plan := ProceduralArchitectAI.layout(d)
	var y: float = d.pos.y
	var centre: Vector2 = plan.centre
	var cfg: Dictionary = plan.cfg
	var rect := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])
	# firme: plaza central y tramo urbano de las cuatro avenidas adaptado al relieve
	var disc := PackedVector2Array()
	for i in 48:
		var a := TAU * i / 48.0
		disc.append(centre + Vector2(cos(a), sin(a)) * (float(cfg.r0) + float(cfg.ring) + float(plan.wob[2]) * 0.4))
	for clip in Geometry2D.intersect_polygons(rect, disc) if _part == 0 else []:
		_poly_terrain(clip, 0.075, "asphalt", true)
	var ax_reach: Array = plan.get("axis_reach", [0.0, 0.0, 0.0, 0.0])
	var has_rb := [false, false, false, false]
	if dir != null and dir.gen != null and dir.gen.roads != null:
		for rb: Dictionary in dir.gen.roads.roundabouts:
			if String(rb.type) == "culdesac":
				continue
			var rel_rb := Vector2(rb.pos.x, rb.pos.z) - centre
			if rel_rb.length() < float(cfg.r0) or rel_rb.length() > float(d.radius) + 120.0:
				continue
			for k in 4:
				var ax_v := Vector2.from_angle(TAU * k / 4.0)
				if absf(rel_rb.normalized().dot(ax_v)) > 0.85 and rel_rb.dot(ax_v) > 0.0:
					has_rb[k] = true
	for k in (4 if _part == 0 else 0):
		var ax := Vector2.from_angle(TAU * k / 4.0)
		var side := ax.orthogonal() * float(cfg.axis)
		var far: float = float(ax_reach[k]) if k < ax_reach.size() else 0.0
		if far <= float(cfg.r0) + 2.0 and not bool(has_rb[k]):
			continue  # eje sin bloques ni salida: no dibujar tira cortada al vacío
		var tip_dist: float = minf(far + 3.0, float(d.radius) + 10.0)
		if bool(has_rb[k]):
			tip_dist = maxf(tip_dist, float(d.radius) + 6.0)
		var tip := centre + ax * maxf(tip_dist, float(cfg.r0) + 6.0)
		for clip in Geometry2D.intersect_polygons(rect, PackedVector2Array([centre - side, tip - side, tip + side, centre + side])):
			_poly_terrain(clip, 0.082, "asphalt", true)
		if not bool(has_rb[k]) and area.has_point(tip):
			# remate en fondo de saco (cul-de-sac) curvo con bordillo cuando la avenida no continúa en carretera
			var cap_r := float(cfg.axis) + 1.5
			var cap_poly := PackedVector2Array()
			for ci in 18:
				var ca := atan2(ax.y, ax.x) - PI * 0.5 + PI * float(ci) / 17.0
				cap_poly.append(tip + Vector2(cos(ca), sin(ca)) * cap_r)
			_poly_terrain(cap_poly, 0.082, "asphalt", true)
			_kerb(cap_poly, y)
	if _part == 0 and area.has_point(centre):
		_plaza(d, plan, y)
	var n := 0
	for block: Dictionary in plan.blocks:
		# cada manzana la construye el chunk que contiene su centro
		if area.has_point(block.mid):
			n += 1
			if n % _parts == _part:
				_street_around(plan, block, y)
				_block(d, plan, block, y)
	if _part == _parts - 1:
		for gap: Dictionary in plan.gaps:
			if area.has_point(gap.mid):
				_street_around(plan, gap, y)
		_vacant(d, plan, area, y)


static func _steps(block: Dictionary) -> int:
	return clampi(int(float(block.w) / 2.5) + 1, 8, 64)


## Calzada alrededor de una manzana, adaptada al relieve en malla continua sin solape coplanar (Z-fighting).
func _street_around(plan: Dictionary, block: Dictionary, _y: float) -> void:
	var du0 := float(block.hw0) / float(block.w)
	var du1 := float(block.hw1) / float(block.w)
	var dv0 := float(block.ring) / float(block.h)
	var dv1 := 0.0 if bool(block.get("outer_edge", false)) else float(block.ring) / float(block.h)
	var nu := _steps(block)
	var nv := clampi(int(float(block.h) / 2.5) + 1, 6, 48)
	var st := _tool("asphalt")
	for iu in nu:
		var u0 := lerpf(-du0, 1.0 + du1, float(iu) / nu)
		var u1 := lerpf(-du0, 1.0 + du1, float(iu + 1) / nu)
		for iv in nv:
			var v0 := lerpf(-dv0, 1.0 + dv1, float(iv) / nv)
			var v1 := lerpf(-dv0, 1.0 + dv1, float(iv + 1) / nv)
			if u0 >= 0.01 and u1 <= 0.99 and v0 >= 0.01 and v1 <= 0.99:
				continue  # interior cubierto por acera/edificio: evita triángulos innecesarios bajo bloques
			var q := [
				ProceduralArchitectAI.point(plan, block, u0, v0),
				ProceduralArchitectAI.point(plan, block, u1, v0),
				ProceduralArchitectAI.point(plan, block, u1, v1),
				ProceduralArchitectAI.point(plan, block, u0, v1),
			]
			var pts3: Array[Vector3] = []
			for p2: Vector2 in q:
				pts3.append(Vector3(p2.x, maxf(_h_ground(p2.x, p2.y), _h_surface(p2.x, p2.y)) + 0.075, p2.y))
			var cr: float = (q[1] - q[0]).cross(q[2] - q[0])
			if absf(cr) < 1e-5:
				continue
			var tris := [0, 1, 2, 0, 2, 3] if cr >= 0.0 else [0, 2, 1, 0, 3, 2]
			for tri_i in tris:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(pts3[tri_i].x, pts3[tri_i].z) * 0.1)
				st.add_vertex(pts3[tri_i])


## Cada esquina de la manzana a su manera: viva, achaflanada (triangular) o redondeada.
func _corners(plate: PackedVector2Array, which: Array, rng: RandomNumberGenerator, sw: float = 2.2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := plate.size()
	var style := rng.randi() % 4   # la manzana suele repetir un tipo de esquina
	var max_cut := minf(3.8, sw * 1.75)
	for i in count:
		var p := plate[i]
		if not which.has(i):
			out.append(p)
			continue
		var kind := style if style < 3 else rng.randi() % 3
		var prev := plate[(i - 1 + count) % count]
		var next := plate[(i + 1) % count]
		if kind == 0:
			out.append(p)
			continue
		var d := rng.randf_range(2.0, minf(3.2, max_cut)) if kind == 1 else rng.randf_range(2.2, max_cut)
		var a := p + (prev - p).limit_length(minf(d, prev.distance_to(p) * 0.42))
		var b := p + (next - p).limit_length(minf(d, next.distance_to(p) * 0.42))
		if kind == 1:
			out.append(a)
			out.append(b)
		else:
			for k in 7:
				var t := k / 6.0
				out.append(a.lerp(p, t).lerp(p.lerp(b, t), t))
	return out


## Pavimenta de adoquín las calles peatonales que rodean la manzana sobre el relieve real,
## registra la zona peatonal en la máscara de CityLifeDecorator, y coloca árboles/bancos/bolardos.
func _pedestrian(plan: Dictionary, block: Dictionary, y: float, rng: RandomNumberGenerator) -> void:
	var cfg: Dictionary = plan.cfg
	var du0 := 0.0 if is_equal_approx(float(block.hw0), float(cfg.axis)) else float(block.hw0) / float(block.w)
	var du1 := float(block.hw1) / float(block.w)
	var dv := float(block.ring) / float(block.h)
	var dv0 := 0.0 if int(block.k) == 0 else dv
	var n := _steps(block)
	var pts := PackedVector2Array()
	for i in n + 1:
		pts.append(ProceduralArchitectAI.point(plan, block, lerpf(-du0, 1.0 + du1, float(i) / n), -dv0))
	for i in n + 1:
		pts.append(ProceduralArchitectAI.point(plan, block, lerpf(1.0 + du1, -du0, float(i) / n), 1.0 + dv))
	_poly_terrain(pts, 0.085, "cobble", true)
	life.add_walkable(pts, true)
	var along := int(float(block.w) / 11.0)
	for i in range(1, along):
		var at := ProceduralArchitectAI.point(plan, block, float(i) / along, 1.0 + dv * 0.72)
		var ay := _h_ground(at.x, at.y) + 0.06
		if rng.randf() < 0.6:
			_kit.add("tree%d" % (i % 3), Vector3(at.x, ay, at.y), Vector3.FORWARD.rotated(Vector3.UP, i * 1.7), rng.randf_range(0.55, 0.75))
		else:
			_kit.add("bench", Vector3(at.x, ay, at.y), Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU))
			life.spot(Vector3(at.x, ay, at.y), rng.randf() * TAU, "sit")
	for u in [0.0, 1.0]:
		for k in 3:
			var at := ProceduralArchitectAI.point(plan, block, u, 1.0 + dv * (0.25 + k * 0.3))
			_kit.add("bollard", Vector3(at.x, _h_ground(at.x, at.y) + 0.06, at.y))


## Pasos de peatones limpios sobre la calzada entre manzanas (sin invadir aceras).
func _block_crosswalk(plan: Dictionary, block: Dictionary) -> void:
	if _home_mode or float(block.hw0) > float(plan.cfg.axis) - 0.5:
		return
	var u_mid := -float(block.hw0) / float(block.w)
	var half_w := maxf(1.2, float(block.hw0) - 0.55)
	var c2 := ProceduralArchitectAI.point(plan, block, u_mid, 0.08)
	if dir != null and dir.gen != null and dir.gen.roads != null and dir.gen.roads.near_road(c2.x, c2.y, 0.2):
		return
	var u_dir := (ProceduralArchitectAI.point(plan, block, 0.0, 0.08) - ProceduralArchitectAI.point(plan, block, -2.0 * float(block.hw0) / float(block.w), 0.08)).normalized()
	var v_dir := (ProceduralArchitectAI.point(plan, block, u_mid, 0.2) - c2).normalized()
	var st := _tool("paint")
	var stripe_w := 0.48
	var step := 1.05
	var t := -half_w + 0.4
	while t < half_w - 0.4:
		var q := c2 + u_dir * t
		var corners := [q - v_dir * 1.15, q + u_dir * stripe_w - v_dir * 1.15, q + u_dir * stripe_w + v_dir * 1.15, q + v_dir * 1.15]
		var pts3: Array[Vector3] = []
		for pt in corners:
			pts3.append(Vector3(pt.x, maxf(_h_ground(pt.x, pt.y), _h_surface(pt.x, pt.y)) + 0.092, pt.y))
		var tris := [0, 1, 2, 0, 2, 3] if (corners[1] - corners[0]).cross(corners[2] - corners[0]) >= 0.0 else [0, 2, 1, 0, 3, 2]
		for k in tris:
			st.set_normal(Vector3.UP)
			st.add_vertex(pts3[k])
		t += step


func _native_tree(x: float, z: float, rng: RandomNumberGenerator) -> String:
	var b := dir.gen.biome(x, z) if dir != null and dir.gen != null else "llanura"
	match b:
		"montana":
			return "pine" if rng.randf() < 0.75 else "oak"
		"costa":
			return "palm" if rng.randf() < 0.45 else ("pine" if rng.randf() < 0.7 else "olive")
		"desierto":
			return "olive" if rng.randf() < 0.6 else "almond"
		_:
			return ["oak", "olive", "poplar", "almond", "cypress"][rng.randi() % 5]


func _scatter_park_flora(poly: PackedVector2Array, plan: Dictionary, blk: Dictionary, rng: RandomNumberGenerator, tree_count: int, grass_count: int) -> void:
	if _home_mode:
		return
	var flora := {}
	for i in tree_count + grass_count:
		var p2 := ProceduralArchitectAI.point(plan, blk, rng.randf_range(0.08, 0.92), rng.randf_range(0.08, 0.92))
		if not Geometry2D.is_point_in_polygon(p2, poly):
			continue
		var hy := _h_ground(p2.x, p2.y) + 0.06
		var is_tree := i < tree_count
		var kind: String = _native_tree(p2.x, p2.y, rng) if is_tree else String(["grass", "grass", "bush", "flowers"][rng.randi() % 4])
		var sc := rng.randf_range(0.8, 1.2) if is_tree else rng.randf_range(0.75, 1.25)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(p2.x, hy - 0.02, p2.y))
		if not flora.has(kind):
			flora[kind] = []
		flora[kind].append(xf)
	for kind in flora:
		FloraLibrary.scatter(_root, String(kind), flora[kind])


## Solares, parques, miradores y arboledas autóctonas en huecos y borde del municipio.
func _vacant(d: Dictionary, plan: Dictionary, area: Rect2, y: float) -> void:
	var centre: Vector2 = plan.centre
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(d.cell) * 53 + (dir.gen.seed_ if dir != null and dir.gen != null else 9)
	var limit := float(d.radius) + 16.0
	# huecos donde no cabe una manzana: parques urbanos o miradores si hay elevación
	for gap: Dictionary in plan.gaps:
		if not area.has_point(gap.mid):
			continue
		if gap.has("parking"):
			var pk_lot: Dictionary = gap.parking
			var gap_p := ProceduralArchitectAI.quad(plan, gap, 0.015, 0.985, 0.015, 0.985)
			var h_poly: PackedVector2Array = pk_lot.get("hole_poly", PackedVector2Array())
			if h_poly.is_empty():
				_poly_terrain(gap_p, 0.145, "walk")
			else:
				for piece in Geometry2D.clip_polygons(gap_p, h_poly):
					_poly_terrain(piece, 0.145, "plaza")
			_kerb(gap_p, _h_ground(gap.mid.x, gap.mid.y))
			continue
		var mid_h := _h_ground(gap.mid.x, gap.mid.y)
		var is_viewpoint: bool = not _home_mode and (d.type in ["town", "metro"]) and mid_h > float(d.pos.y) + 6.5
		var gap_plate := ProceduralArchitectAI.quad(plan, gap, 0.015, 0.985, 0.015, 0.985)
		_poly_terrain(gap_plate, 0.145, "plaza" if is_viewpoint else "grass")
		_kerb(gap_plate, mid_h)
		if is_viewpoint:
			# mirador urbano con barandilla y bancos mirando hacia la vista
			var downhill := Vector2(gap.mid - centre).normalized()
			var side := downhill.orthogonal()
			for k in 5:
				var bp2: Vector2 = gap.mid + side * (float(k) * 3.2 - 6.4) + downhill * 3.0
				if Geometry2D.is_point_in_polygon(bp2, gap_plate):
					_kit.add("bollard", Vector3(bp2.x, _h_ground(bp2.x, bp2.y) + 0.07, bp2.y))
			for k in 3:
				var sp2: Vector2 = gap.mid + side * (float(k) * 4.0 - 4.0)
				if Geometry2D.is_point_in_polygon(sp2, gap_plate):
					var sy := _h_ground(sp2.x, sp2.y) + 0.07
					_kit.add("bench", Vector3(sp2.x, sy, sp2.y), Vector3(downhill.x, 0, downhill.y))
					life.spot(Vector3(sp2.x, sy, sp2.y), atan2(-downhill.x, -downhill.y), "sit")
			_kit.add("lamp", Vector3(gap.mid.x - side.x * 5.0, _h_ground(gap.mid.x - side.x * 5.0, gap.mid.y - side.y * 5.0) + 0.07, gap.mid.y - side.y * 5.0), Vector3(downhill.x, 0, downhill.y))
			_scatter_park_flora(gap_plate, plan, gap, rng, 6, 36)
		else:
			_scatter_park_flora(gap_plate, plan, gap, rng, 12, 85)
			for k in 3:
				var sp2 := ProceduralArchitectAI.point(plan, gap, 0.3 + k * 0.2, 0.5)
				var sy := _h_ground(sp2.x, sp2.y) + 0.07
				var out := (ProceduralArchitectAI.point(plan, gap, 0.3 + k * 0.2, 1.0) - sp2).normalized()
				_kit.add("bench", Vector3(sp2.x, sy, sp2.y), Vector3(out.x, 0, out.y))
				life.spot(Vector3(sp2.x, sy, sp2.y), atan2(-out.x, -out.y), "sit")
	for s: Dictionary in plan.sectors:
		var from := float(s.outer) + float(plan.wob[2]) + 8.0
		if limit - from < 8.0:
			continue
		var n := int(float(s.span) * (from + limit) * 0.5 * (limit - from) / 55.0)
		var out_flora := {}
		for i in n:
			var a := float(s.a) + float(s.span) * rng.randf_range(0.04, 0.96)
			var at := centre + Vector2.from_angle(a) * rng.randf_range(from, limit)
			var size := rng.randf_range(0.65, 1.2)
			if area.has_point(at) and absf(at.x - centre.x) > float(plan.cfg.axis) + 3.0 and absf(at.y - centre.y) > float(plan.cfg.axis) + 3.0:
				var kind := _native_tree(at.x, at.y, rng)
				var gy := _h_ground(at.x, at.y)
				if dir != null and dir.gen != null and gy < dir.gen.water_level(at.x, at.y) + 0.5:
					continue
				if dir != null and dir.gen != null and dir.gen.roads != null and dir.gen.roads.near_road(at.x, at.y, 2.5):
					continue
				if parking != null and parking.blocked(at.x, at.y):
					continue
				var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(at.x, gy - 0.03, at.y))
				if not out_flora.has(kind):
					out_flora[kind] = []
				out_flora[kind].append(xf)
		for kind in out_flora:
			FloraLibrary.scatter(_root, String(kind), out_flora[kind])

func _block(d: Dictionary, plan: Dictionary, block: Dictionary, y: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(block.id) + hash(d.cell) * 31 + dir.gen.seed_
	var mid: Vector2 = block.mid
	var local: Vector2 = mid - plan.centre
	var key: String = plan.keys[block.q] if plan.has("keys") else dir.district_key(d, local.x, local.y)
	var village: bool = d.type == "village"
	var sw: float = plan.cfg.walk
	var w: float = block.w
	var h: float = block.h
	# plataforma de acera con la curvatura de las calles y el relieve real
	var plate := PackedVector2Array()
	var n := _steps(block)
	for i in n + 1:
		plate.append(ProceduralArchitectAI.point(plan, block, float(i) / n, 0.0))
	for i in n + 1:
		plate.append(ProceduralArchitectAI.point(plan, block, 1.0 - float(i) / n, 1.0))
	var park: bool = bool(block.get("park", false)) or (key == "residencial" and rng.randf() < 0.1 and _home_mode)
	var ground := "cobble" if key == "historico" else ("tiles" if key == "centro" or key == "" else "walk")
	plate = _corners(plate, [0, n, n + 1, n * 2 + 1], rng, sw)
	_poly_terrain(plate, 0.145, "grass" if park else ground)
	_kerb(plate, y)
	life.add_walkable(plate, park)
	# casco antiguo (y parte del centro): calles peatonales
	var walking: bool = key == "historico" or (key == "centro" and rng.randf() < 0.3)
	if walking and not plan.has("home"):
		_pedestrian(plan, block, y, rng)
	elif not _home_mode:
		_block_crosswalk(plan, block)
	# recorrido de los peatones por la acera adaptado al relieve
	var uo := maxf(sw * 0.45, 2.4) / w
	var vo := sw * 0.45 / h
	var loop := PackedVector3Array()
	for i in n + 1:
		var q := ProceduralArchitectAI.point(plan, block, lerpf(uo, 1.0 - uo, float(i) / n), vo)
		loop.append(Vector3(q.x, _h_ground(q.x, q.y) + 0.1, q.y))
	for i in n + 1:
		var q := ProceduralArchitectAI.point(plan, block, lerpf(1.0 - uo, uo, float(i) / n), 1.0 - vo)
		loop.append(Vector3(q.x, _h_ground(q.x, q.y) + 0.1, q.y))
	loop.append(loop[0])
	_routes.append(loop)
	# farolas en las esquinas (sobre la acera, siguiendo el relieve)
	for corner in [Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(0.0, 0.0)]:
		if village and corner.y < 0.5:
			continue
		var at := ProceduralArchitectAI.point(plan, block, corner.x + (4.8 / w) * (1.0 - 2.0 * corner.x), corner.y + (0.6 / h) * (1.0 - 2.0 * corner.y))
		var toward := (ProceduralArchitectAI.point(plan, block, corner.x, corner.y) - ProceduralArchitectAI.point(plan, block, 0.5, 0.5)).normalized()
		_kit.add("lamp", Vector3(at.x, _h_ground(at.x, at.y) + 0.1, at.y), Vector3(toward.x, 0, toward.y))
	var slots := 0 if walking or plan.has("home") else int((w - 12.0) / 6.5)
	for i in slots:
		if rng.randf() < 0.35:
			var u := (6.0 + i * 6.5) / w
			var a := ProceduralArchitectAI.point(plan, block, u, 1.0)
			var out := (a - ProceduralArchitectAI.point(plan, block, u, 0.5)).normalized()
			var at := a + out * 1.25
			_kit.add("car%d" % rng.randi_range(0, 3), Vector3(at.x, maxf(_h_ground(at.x, at.y), _h_surface(at.x, at.y)) + 0.075, at.y), Vector3(-out.y, 0, out.x))
	if park:
		_scatter_park_flora(plate, plan, block, rng, 22, 160)
		for k in 5:
			var at := ProceduralArchitectAI.point(plan, block, 0.25 + k * 0.125, 0.5)
			var by := _h_ground(at.x, at.y) + 0.1
			var out := (ProceduralArchitectAI.point(plan, block, 0.25 + k * 0.125, 1.0) - at).normalized()
			_kit.add("bench", Vector3(at.x, by, at.y), Vector3(out.x, 0, out.y))
			life.spot(Vector3(at.x, by, at.y), atan2(-out.x, -out.y), "sit")
		return
	if bool(block.get("parking_block", false)):
		return
	match key:
		"financiero":
			_towers(plan, block, y, rng)
		"puerto":
			_port(plan, block, y, rng)
		"poligono":
			_industry(d, plan, block, y, rng)
		_:
			_perimeter(d, plan, block, key, y, rng)
	life.block(plan, block, key, y, walking)


## Edificios entre medianeras alrededor de la manzana, con patio dentro.
func _perimeter(d: Dictionary, plan: Dictionary, block: Dictionary, key: String, y: float, rng: RandomNumberGenerator) -> void:
	var sw: float = plan.cfg.walk
	var w: float = block.w
	var h: float = block.h
	var inner := h - sw * 2.0
	var depth := clampf((inner - 5.0) * 0.5, 7.5, 12.0)
	var single := inner < 18.0
	if single:
		depth = clampf(inner, 6.0, 12.0)
	var u_in := sw / w
	var v_out := 1.0 - sw / h
	var strips: Array = [{"along": "u", "from": u_in, "to": 1.0 - u_in, "near": v_out - depth / h, "far": v_out}]
	if not single:
		strips.append({"along": "u", "from": u_in, "to": 1.0 - u_in, "near": sw / h + depth / h, "far": sw / h})
		var v0 := (sw + depth + 2.0) / h
		var v1 := 1.0 - v0
		if (v1 - v0) * h > 9.0:
			strips.append({"along": "v", "from": v0, "to": v1, "near": u_in + depth / w, "far": u_in})
			strips.append({"along": "v", "from": v0, "to": v1, "near": 1.0 - u_in - depth / w, "far": 1.0 - u_in})
		# patio interior ajardinado con árboles sobre el relieve
		var yard := ProceduralArchitectAI.quad(plan, block, u_in + depth / w, 1.0 - u_in - depth / w, sw / h + depth / h, v_out - depth / h)
		if key != "historico" and (1.0 - 2.0 * (sw + depth) / h) * h > 4.0:
			_poly_terrain(yard, 0.105, "grass")
			for k in rng.randi_range(2, 6):
				var at := yard[0].lerp(yard[1], rng.randf()).lerp(yard[3].lerp(yard[2], rng.randf()), rng.randf_range(0.2, 0.8))
				_kit.add("tree%d" % (k % 3), Vector3(at.x, _h_ground(at.x, at.y) + 0.105, at.y), Vector3.FORWARD, rng.randf_range(0.6, 0.9))
	var village: bool = d.type == "village"
	var width := 8.0 if key == "historico" else (10.5 if village else (15.0 if key == "centro" else 17.0))
	var enterable: bool = rng.randf() < (0.5 if village else 0.22)
	for si in strips.size():
		var s: Dictionary = strips[si]
		var metres := (float(s.to) - float(s.from)) * (w if s.along == "u" else h)
		var n := maxi(1, roundi(metres / width))
		for i in n:
			var t0 := lerpf(s.from, s.to, float(i) / n)
			var t1 := lerpf(s.from, s.to, float(i + 1) / n)
			var q: PackedVector2Array
			if s.along == "u":  # 0-1 trasera, 2-3 fachada a la calle
				q = PackedVector2Array([ProceduralArchitectAI.point(plan, block, t0, s.near), ProceduralArchitectAI.point(plan, block, t1, s.near),
					ProceduralArchitectAI.point(plan, block, t1, s.far), ProceduralArchitectAI.point(plan, block, t0, s.far)])
			else:
				q = PackedVector2Array([ProceduralArchitectAI.point(plan, block, s.near, t0), ProceduralArchitectAI.point(plan, block, s.near, t1),
					ProceduralArchitectAI.point(plan, block, s.far, t1), ProceduralArchitectAI.point(plan, block, s.far, t0)])
			var front := ((q[2] + q[3]) * 0.5 - (q[0] + q[1]) * 0.5).normalized()
			if enterable and si == 0 and i == n / 2 and q[2].distance_to(q[3]) > 8.5:
				_enterable(d, block, q, front, key, y, rng)
				continue
			_house(plan, q, front, key, village, y, rng, si <= 1 and (i == 0 or i == n - 1))


func _fp_heights(fp: PackedVector2Array, front_mid: Vector2) -> Array:
	if _home_mode:
		return [0.0, 0.0, 0.0]
	var fy := _h_ground(front_mid.x, front_mid.y)
	var min_y := fy
	var max_y := fy
	var c := Vector2.ZERO
	for p in fp:
		c += p
		var hy := _h_ground(p.x, p.y)
		min_y = minf(min_y, hy)
		max_y = maxf(max_y, hy)
	c /= maxf(1.0, float(fp.size()))
	var cy := _h_ground(c.x, c.y)
	min_y = minf(min_y, cy)
	max_y = maxf(max_y, cy)
	return [fy, min_y, max_y]


func _house(_plan: Dictionary, q: PackedVector2Array, front: Vector2, key: String, village: bool, _y: float, rng: RandomNumberGenerator, corner: bool) -> void:
	var opts := {"front": front, "pipes": rng.randf() < 0.6, "zone": key}
	var style := 0
	var floors := 3
	var colors: Array = [Color("#d9c9a4"), Color("#e4dccb"), Color("#cf9a7c"), Color("#b9b49c"), Color("#d6c3a6"), Color("#c4ab92")]
	var shop := 0.0
	match key:
		"historico":
			style = 3
			floors = rng.randi_range(2, 4)
			colors = [Color("#ecdcb8"), Color("#dfae7e"), Color("#f2e9d6"), Color("#cd8564"), Color("#d6c3a0"), Color("#a9b9a4")]
			shop = 0.3
			if rng.randf() < 0.8:
				opts.roof = "hip"
				opts.roof_color = Color("#a8502f")
		"centro":
			floors = rng.randi_range(4, 7)
			shop = 0.85
		"residencial":
			floors = rng.randi_range(3, 8)
			shop = 0.25
			opts.balconies = rng.randf() < 0.6
		"obrero":
			style = 5
			floors = rng.randi_range(4, 6)
			colors = [Color("#a5563b"), Color("#8f4f3a"), Color("#b0795a"), Color("#8c857a")]
			opts.balconies = rng.randf() < 0.3
		_:  # pueblo
			style = 3 if rng.randf() < 0.6 else 0
			floors = 1 if rng.randf() < 0.45 else 2
			colors = [Color("#f4efe2"), Color("#efe3c6"), Color("#e2bd93"), Color("#f6f3ec"), Color("#d8d0c0")]
			shop = 0.12
			opts.roof = "hip"
			opts.roof_color = [Color("#a8502f"), Color("#99462c"), Color("#b25c38")][rng.randi() % 3]
	if rng.randf() < shop:
		style = 6
	var fp := q.duplicate()
	if village and rng.randf() < 0.12:
		return  # solar o huerto
	if corner and not village and opts.get("roof", "flat") == "flat":  # chaflán o esquina redondeada
		var cut := rng.randf_range(2.2, 3.6)
		var a := q[2] + (q[1] - q[2]).limit_length(cut)
		var b := q[2] + (q[3] - q[2]).limit_length(cut)
		fp = PackedVector2Array([q[0], q[1], a, b, q[3]])
		if rng.randf() < 0.45:
			fp = PackedVector2Array([q[0], q[1]])
			for k in 6:
				var t := k / 5.0
				fp.append(a.lerp(q[2], t).lerp(q[2].lerp(b, t), t))
			fp.append(q[3])
	elif opts.get("roof", "flat") == "flat" and rng.randf() < 0.2:  # planta en L con terraza trasera
		var m := q[0].lerp(q[1], 0.55)
		var n := q[3].lerp(q[2], 0.55)
		fp = PackedVector2Array([q[0], m, m.lerp(n, 0.45), q[1].lerp(q[2], 0.45), q[2], q[3]])
	var color: Color = colors[rng.randi() % colors.size()]
	life.add_obstacle(fp)
	var hs := _fp_heights(fp, (q[2] + q[3]) * 0.5)
	var base_y: float = float(hs[0]) + 0.065
	opts["min_y"] = float(hs[1])
	var height := arch.building(fp, base_y, floors, color, style, opts)
	if opts.get("roof", "flat") == "flat" and floors >= 4 and rng.randf() < 0.3:  # ático retranqueado
		var c := (q[0] + q[1] + q[2] + q[3]) * 0.25
		var pent := PackedVector2Array()
		for p in q:
			pent.append(c.lerp(p, 0.62))
		arch.building(pent, base_y + height, 1, color.lightened(0.1), 0, {"front": front, "solid": false})


## Bloque de viviendas con portal practicable, escalera y varias plantas.
func _enterable(d: Dictionary, block: Dictionary, q: PackedVector2Array, front: Vector2, key: String, _y: float, rng: RandomNumberGenerator) -> void:
	var width := minf(q[0].distance_to(q[1]), q[2].distance_to(q[3])) - 0.3
	var depth := minf((q[0] - q[3]).length(), (q[1] - q[2]).length()) - 0.3
	var c := (q[0] + q[1] + q[2] + q[3]) * 0.25
	var hs := _fp_heights(q, (q[2] + q[3]) * 0.5)
	var door_y: float = float(hs[0])
	var min_y: float = float(hs[1])
	var house: bool = key == "" or key == "historico"
	var floors := 1 if house else rng.randi_range(3, 4)
	var color: Color = [Color("#d8c3a0"), Color("#c9d0c4"), Color("#dcb094"), Color("#e7e0d0")][rng.randi() % 4]
	var id := "%s%d_%d_%d_%d_%d" % ["v" if house else "p", d.cell.x, d.cell.y, block.id.x, block.id.y, block.id.z]
	life.add_obstacle(q)
	_later({"k": "house" if house else "block", "p": Vector3(c.x, door_y + 0.12, c.y),
		"s": Vector3(minf(width, 12.0), 3.2 if house else floors * 3.1, minf(depth, 10.5)), "c": color,
		"r": atan2(front.x, front.y), "id": id, "roof": Color("#a8502f"), "base_depth": maxf(1.8, door_y - min_y + 1.5),
		"text": "" if house else "PORTAL %d" % (1 + absi(block.id.z) % 9)})


## Crea un recinto o edificio ahora o lo deja en la cola si el chunk se está montando por partes.
func _later(prop: Dictionary) -> void:
	var parent := _root
	var job := func():
		if prop.k == "house" or prop.k == "block" or prop.k == "nave":
			interiors.create_building(parent, prop)
		else:
			PropFactory.build(parent, prop, interiors)
	if _parts > 1:
		deferred.append([parent, job])
	else:
		job.call()


func _towers(plan: Dictionary, block: Dictionary, _y: float, rng: RandomNumberGenerator) -> void:
	# la cuerda del lado interior de una manzana curva se saldría a la calle: se retranquea esa flecha
	var chord := (ProceduralArchitectAI.point(plan, block, 0.08, 0.1) + ProceduralArchitectAI.point(plan, block, 0.92, 0.1)) * 0.5
	var sag := chord.distance_to(ProceduralArchitectAI.point(plan, block, 0.5, 0.1))
	var podium := ProceduralArchitectAI.quad(plan, block, 0.08, 0.92, minf(0.1 + sag / float(block.h), 0.4), 0.9)
	var c := (podium[0] + podium[1] + podium[2] + podium[3]) * 0.25
	var front := (c - (plan.centre as Vector2)).normalized()
	life.add_obstacle(podium)
	var hs := _fp_heights(podium, c)
	var base_y: float = float(hs[0]) + 0.065
	var base := arch.building(podium, base_y, 2, Color("#c9c6bd"), 6, {"front": front, "zone": "financiero", "min_y": float(hs[1])})
	var half := clampf(minf(block.w, block.h) * 0.27, 6.0, 15.0)
	var ax := Vector2(front.x, front.y)
	var ay := ax.orthogonal()
	var cut := half * rng.randf_range(0.2, 0.55)
	var fp := PackedVector2Array()
	for p in [Vector2(half - cut, half), Vector2(half, half - cut), Vector2(half, -half + cut), Vector2(half - cut, -half),
			Vector2(-half + cut, -half), Vector2(-half, -half + cut), Vector2(-half, half - cut), Vector2(-half + cut, half)]:
		fp.append(c + ax * p.x + ay * p.y * 0.85)
	var tint: Color = [Color("#8fa6bd"), Color("#6f8f9e"), Color("#a9b4bd"), Color("#5f7690"), Color("#8b8f7a")][rng.randi() % 5]
	var floors := rng.randi_range(10, 30)
	var height := arch.building(fp, base_y + base, floors, tint, 1, {"parapet": true})
	var crown := PackedVector2Array()
	for p in fp:
		crown.append(c.lerp(p, 0.62))
	arch.building(crown, base_y + base + height, rng.randi_range(2, 5), tint.darkened(0.2), 1, {"solid": false})


func _port(plan: Dictionary, block: Dictionary, _y: float, rng: RandomNumberGenerator) -> void:
	var cols := [Color("#a8332b"), Color("#1f5f8b"), Color("#2f7a4a"), Color("#c9841f"), Color("#6b7078")]
	var w: float = block.w
	var h: float = block.h
	for gx in int((w - 8.0) / 14.0):
		for gz in int((h - 8.0) / 5.5):
			var u := (6.0 + gx * 14.0) / w
			var v := (5.0 + gz * 5.5) / h
			var q := ProceduralArchitectAI.quad(plan, block, u, u + 12.2 / w, v, v + 2.45 / h)
			life.add_obstacle(q)
			var hs := _fp_heights(q, (q[0] + q[2]) * 0.5)
			var by: float = float(hs[0]) + 0.065
			for k in rng.randi_range(0, 3):
				arch.building(q, by + k * 2.6, 1, cols[rng.randi() % cols.size()], 2, {"roof": "flat", "parapet": false, "solid": k == 0, "min_y": float(hs[1]) if k == 0 else by})
	if rng.randf() < 0.3:
		var cy := _h_ground(block.mid.x, block.mid.y)
		PropFactory.build(_root, {"k": "crane", "p": Vector3(block.mid.x, cy, block.mid.y), "s": Vector3(14, 26, 10),
			"c": Color("#d97a1f"), "r": rng.randf() * TAU}, interiors)


func _industry(d: Dictionary, plan: Dictionary, block: Dictionary, _y: float, rng: RandomNumberGenerator) -> void:
	var front: Vector2 = ((block.mid as Vector2) - (plan.centre as Vector2)).normalized()
	if (block.id.x + block.id.y + block.id.z) % 5 == 0 and block.w > 28.0 and block.h > 30.0:  # nave visitable
		var nq := ProceduralArchitectAI.quad(plan, block, 0.12, 0.88, 0.12, 0.88)
		life.add_obstacle(nq)
		var nhs := _fp_heights(nq, block.mid)
		_later({"k": "nave", "p": Vector3(block.mid.x, float(nhs[0]) + 0.12, block.mid.y), "s": Vector3(20, 7, 22), "c": Color("#8fa0ac"),
			"r": atan2(front.x, front.y), "id": "n%d_%d_%d_%d_%d" % [d.cell.x, d.cell.y, block.id.x, block.id.y, block.id.z],
			"base_depth": maxf(1.8, float(nhs[0]) - float(nhs[1]) + 1.5), "text": "NAVE %d" % absi(block.id.x * 7 + block.id.z)})
		return
	var n := 2 if block.w > 36.0 else 1
	for k in n:
		var q := ProceduralArchitectAI.quad(plan, block, 0.08 + k * 0.86 / n, 0.08 + (k + 1) * 0.86 / n - 0.06, 0.14, 0.82)
		life.add_obstacle(q)
		var hs := _fp_heights(q, (q[2] + q[3]) * 0.5)
		arch.building(q, float(hs[0]) + 0.065, rng.randi_range(2, 3), [Color("#8fa0ac"), Color("#b9a27c"), Color("#9aa892"), Color("#a9685a")][rng.randi() % 4], 2,
			{"front": front, "roof": "hip", "roof_color": Color("#777d84"), "min_y": float(hs[1])})


## Plaza central irregular: iglesia, ayuntamiento, cuartelillo, fuente y terrazas.
func _plaza(d: Dictionary, plan: Dictionary, y: float) -> void:
	var centre: Vector2 = plan.centre
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(d.cell) * 7 + 3
	var corridor: float = plan.cfg.axis
	var village: bool = d.type == "village"
	for q in 4:
		# cuadrante de plaza entre dos avenidas, con borde irregular
		var a0 := TAU * q / 4.0
		var ax := Vector2(cos(a0), sin(a0))
		var ay := ax.orthogonal()
		if ay.dot(Vector2(cos(a0 + PI / 2.0), sin(a0 + PI / 2.0))) < 0.0:
			ay = -ay
		var r: float = plan.cfg.r0 - plan.cfg.ring - 1.0
		var pts := PackedVector2Array([centre + (ax + ay) * corridor, centre + ax * sqrt(r * r - corridor * corridor) + ay * corridor])
		for i in 5:
			var a := a0 + lerpf(0.34, PI / 2.0 - 0.34, i / 4.0)
			pts.append(centre + Vector2(cos(a), sin(a)) * r * rng.randf_range(0.9, 1.0))
		pts.append(centre + ax * corridor + ay * sqrt(r * r - corridor * corridor))
		_poly_terrain(pts, 0.145, "plaza")
		_kerb(pts, y)
		life.add_walkable(pts, true)
		if d.type == "metro":
			for k in 7:
				var at := centre + (ax + ay).normalized() * rng.randf_range(corridor * 1.6, r - 6.0) + ax.rotated(rng.randf() * TAU) * 5.0
				_kit.add("tree%d" % (k % 3), Vector3(at.x, _h_ground(at.x, at.y) + 0.1, at.y), Vector3.FORWARD, rng.randf_range(0.9, 1.3))
	var off := 19.0 if village else 29.0
	var at := func(sx: float, sz: float) -> Vector3:
		var px := centre.x + sx * off
		var pz := centre.y + sz * off
		return Vector3(px, _h_ground(px, pz) + 0.1, pz)
	if d.type != "metro":
		var cp: Vector3 = at.call(-1, -1)
		life.add_obstacle(PackedVector2Array([Vector2(cp.x - 6, cp.z - 8.5), Vector2(cp.x + 6, cp.z - 8.5), Vector2(cp.x + 6, cp.z + 8.5), Vector2(cp.x - 6, cp.z + 8.5)]))
		_later({"k": "church", "p": cp, "s": Vector3(10, 9, 15), "c": Color("#d8c7a0"), "r": 0.0})
		var hall: Vector3 = at.call(1, -1)
		var fp := PackedVector2Array([Vector2(hall.x - 9, hall.z - 5), Vector2(hall.x - 9, hall.z + 5), Vector2(hall.x + 9, hall.z + 5), Vector2(hall.x + 9, hall.z - 5)])
		life.add_obstacle(fp)
		var hhs := _fp_heights(fp, Vector2(hall.x, hall.z + 5))
		arch.building(fp, float(hhs[0]) + 0.07, 3, Color("#e8dcc0"), 3, {"front": Vector2(0, 1), "roof": "hip", "roof_color": Color("#8d3f2a"), "min_y": float(hhs[1])})
		PropFactory.label(_root, "AYUNTAMIENTO DE " + String(d.name).to_upper(), Vector3(hall.x, float(hhs[0]) + 8.6, hall.z + 5.1), 0.0, 0.006)
		var gp: Vector3 = at.call(-1, 1) + Vector3(0, 0.05, 0)
		life.add_obstacle(PackedVector2Array([Vector2(gp.x - 5.5, gp.z - 6.5), Vector2(gp.x + 5.5, gp.z - 6.5), Vector2(gp.x + 5.5, gp.z + 6.5), Vector2(gp.x - 5.5, gp.z + 6.5)]))
		_later({"k": "house", "p": gp, "s": Vector3(11, 3.4, 9), "c": Color("#3f6b4c"), "r": PI * 0.5,
			"roof": Color("#8d3f2a"), "id": "g%d_%d" % [d.cell.x, d.cell.y], "text": "GUARDIA CIVIL"})
	# glorieta peatonal en el cruce de las avenidas: césped, árboles y monolito
	var hub := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		hub.append(centre + Vector2(cos(a), sin(a)) * (11.0 if village else 15.0))
	_poly_terrain(hub, 0.145, "plaza")
	_kerb(hub, y)
	var lawn := PackedVector2Array()
	for p in hub:
		lawn.append(centre + (p - centre) * 0.6)
	_poly_terrain(lawn, 0.155, "grass")
	var cy := _h_ground(centre.x, centre.y)
	PropFactory.cylinder(_root, 1.6, 0.7, Vector3(centre.x, cy + 0.4, centre.y), _flat_mat(Color("#b9b4a6")), true)
	PropFactory.cylinder(_root, 0.45, 5.0, Vector3(centre.x, cy + 3.0, centre.y), _flat_mat(Color("#d8d2c4")), false)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var tx := centre.x + cos(a) * (5.0 if village else 7.0)
		var tz := centre.y + sin(a) * (5.0 if village else 7.0)
		_kit.add("tree%d" % (k % 3), Vector3(tx, _h_ground(tx, tz) + 0.11, tz))
	# fuente con agua
	var f: Vector3 = at.call(1, 1)
	life.add_obstacle(PackedVector2Array([Vector2(f.x - 4.2, f.z - 4.2), Vector2(f.x + 4.2, f.z - 4.2), Vector2(f.x + 4.2, f.z + 4.2), Vector2(f.x - 4.2, f.z + 4.2)]))
	var stone := _flat_mat(Color("#b9b4a6"))
	for i in 16:
		var a := TAU * i / 16.0
		var rim := Node3D.new()
		rim.position = f + Vector3(cos(a) * 3.05, 0.3, sin(a) * 3.05)
		rim.rotation.y = -a + PI * 0.5
		_root.add_child(rim)
		PropFactory.solid(rim, Vector3(1.25, 0.6, 0.35), Vector3.ZERO, stone)
	var water := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 2.95
	disc.bottom_radius = 2.95
	disc.height = 0.06
	water.mesh = disc
	water.material_override = WaterZone.material()
	water.position = f + Vector3(0, 0.4, 0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(water)
	PropFactory.cylinder(_root, 0.35, 2.2, f + Vector3(0, 1.1, 0), stone, false)
	PropFactory.cylinder(_root, 1.0, 0.18, f + Vector3(0, 2.2, 0), stone, false)
	for k in 6:
		var a := TAU * k / 6.0
		var seat := f + Vector3(cos(a) * 5.6, 0.0, sin(a) * 5.6)
		seat.y = _h_ground(seat.x, seat.z) + 0.07
		_kit.add("bench", seat, Vector3(-cos(a), 0, -sin(a)))
		life.spot(seat, atan2(cos(a), sin(a)), "sit")
		var tp := f + Vector3(cos(a + 0.5) * 8.4, 0, sin(a + 0.5) * 8.4)
		tp.y = _h_ground(tp.x, tp.z) + 0.07
		_kit.add("tree%d" % (k % 3), tp)
	life.plaza(centre, off, y + 0.07, corridor)

# ---------------------------------------------------------------- puntos aislados y ferry
func _isolated(d: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(d.cell) + 5
	var p: Vector3 = (d.pos as Vector3) + Vector3(34, 0, 34)
	var y: float = d.pos.y
	var at := func(x: float, z: float) -> Vector3:
		return Vector3(p.x + x, y, p.z + z)
	var id := "i%d_%d" % [d.cell.x, d.cell.y]
	var kind := rng.randi() % 4
	if dir.gen.raw_height(p.x + 200.0, p.z) < WorldGenerator.SEA_LEVEL or dir.gen.raw_height(p.x, p.z + 200.0) < WorldGenerator.SEA_LEVEL:
		kind = 3
	var put := func(k: String, pos: Vector3, s: Vector3, c: Color, r: float, extra: Dictionary):
		var prop := {"k": k, "p": pos, "s": s, "c": c, "r": r}
		prop.merge(extra)
		PropFactory.build(_root, prop, interiors)
	match kind:
		0:  # gasolinera
			put.call("canopy", at.call(0, 0), Vector3(12, 4.6, 16), Color("#d33a2c"), 0.0, {"text": "REPSOIL"})
			for i in 3:
				put.call("pump", at.call(0, -5.0 + i * 5.0), Vector3(0.7, 1.7, 0.45), Color("#e8e8e8"), 0.0, {})
			put.call("house", at.call(17, -3), Vector3(10, 3.6, 9), Color("#eeeae0"), -PI * 0.5, {"roof": Color("#d33a2c"), "id": id, "text": "TIENDA"})
		1:  # venta de carretera
			put.call("house", at.call(0, 0), Vector3(15, 3.8, 10), Color("#f0e2c4"), 0.0, {"roof": Color("#a8502f"), "id": id, "text": "VENTA " + String(d.name).to_upper()})
			for i in 4:
				_kit.add("car%d" % (i % 4), at.call(-9.0 + i * 5.0, 11.0), Vector3.FORWARD)
		2:  # cortijo
			put.call("house", at.call(-10, 0), Vector3(12, 5.8, 9), Color("#f4f1ea"), 0.0, {"roof": Color("#a8502f"), "id": id})
			put.call("nave", at.call(14, -4), Vector3(12, 5, 18), Color("#a9452f"), 0.0, {"id": id + "n", "text": "CUADRAS"})
			put.call("silo", at.call(-24, -8), Vector3(5, 10, 5), Color("#cfd3d6"), 0.0, {})
		_:  # faro
			PropFactory.cylinder(_root, 3.0, 22.0, at.call(0, 0) + Vector3(0, 11.0, 0), _flat_mat(Color("#f4f4f0")), true)
			PropFactory.cylinder(_root, 3.1, 3.0, at.call(0, 0) + Vector3(0, 8.0, 0), _flat_mat(Color("#c4302a")), false)
			PropFactory.cylinder(_root, 2.0, 2.4, at.call(0, 0) + Vector3(0, 23.2, 0), PropFactory._glow(Color("#ffe9a8")), false)
			put.call("house", at.call(9, 2), Vector3(8, 3.2, 6), Color("#f4f1ea"), 0.0, {"roof": Color("#2c5f8a"), "id": id, "text": "FARO"})


func _ferry_pier(at: Vector3) -> void:
	PropFactory.build(_root, {"k": "pier", "p": at, "s": Vector3(7, 0.8, 70), "c": Color("#8f8d86"), "r": 0.0}, interiors)
	PropFactory.build(_root, {"k": "boat", "p": at + Vector3(8, -3.0, 12), "s": Vector3(6, 3, 18), "c": Color("#2b5f9e"), "r": 0.0}, interiors)
	PropFactory.label(_root, "FERRY  [E]", at + Vector3(0, 3.0, -10), 0.0, 0.012)


func _cached(name_: String, at: Vector3, radius: float) -> Array:
	var out: Array = []
	var tree := Engine.get_main_loop() as SceneTree
	for n: Node3D in tree.get_nodes_in_group("city_chunk"):
		for item in n.get_meta(name_):
			var p: Vector3 = item[0] if item is PackedVector3Array else item.pos
			if Vector2(p.x - at.x, p.z - at.z).length() < radius + (60.0 if item is PackedVector3Array else 0.0):
				out.append(item)
	return out


func routes_near(at: Vector3, radius: float) -> Array:
	return _cached("routes", at, radius)


func spots_near(at: Vector3, radius: float) -> Array:
	return _cached("spots", at, radius)