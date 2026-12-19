class_name ParkingDirector
extends RefCounted
## Planifica y construye aparcamientos reales conectados a la red viaria según el tipo de zona:
## - "open": explanada asfaltada en superficie (puertos deportivos, playas, pueblos, barrios).
## - "closed": recinto vallado con barrera, garita y marquesinas cubiertas (puertos comerciales, polígonos, astilleros).
## - "multistorey": edificio abierto de varias plantas con rampas transitables y cubierta (centros urbanos, hospitales, comerciales).
## - "underground": parking subterráneo con pórtico en superficie, rampa bajo rasante y hueco real en el terreno (centros densos / plazas).

const CELL := 64.0
const CAR_COLORS := [Color("#d8dde2"), Color("#7a1f1f"), Color("#23344f"), Color("#8b9096"), Color("#2d5a42"), Color("#c89b32")]

static var _mats := {}
static var _car_mesh_cache: Array = []

var gen: WorldGenerator
var dir: SettlementDirector
var roads: RoadNetworkGenerator

var lots: Array = []         # {id, kind, zone, pos, yaw, w, d, levels, gate, forward, road_link, ...}
var _by_chunk := {}          # Vector2i -> Array[int] (índices en lots)
var _hash := {}              # Vector2i (CELL) -> Array[Dictionary]
var _holes := {}             # Vector2i (CELL) -> Array[Dictionary]
var _planned_cells := {}     # Vector2i -> true
var _built_home_blocks := {} # String -> true


func _init(g: WorldGenerator, d: SettlementDirector, r: RoadNetworkGenerator) -> void:
	gen = g
	dir = d
	roads = r


## Planifica aparcamientos iniciales de San Lorenzo y todos los recintos especiales (puertos, hospital, etc.).
func plan(sites: Array) -> void:
	# 1. Centro inicial de San Lorenzo: subterráneo en cuadrante NE (q=3) con hueco limpio de rampa
	var sl_ug := _make_lot("home_underground", "underground", "San Lorenzo Centro", Vector3(32.0, 0.05, -36.0), 0.0, 32.0, 28.0, 1, Vector3(32.0, 0.05, -18.0), Vector3(32.0, 0.03, -6.0), true)
	_register(sl_ug)
	# San Lorenzo cubierta/cerrado en cuadrante NW (q=2) cuando haya solar, más abierto en puerto deportivo/borde urbano
	for s: Dictionary in sites:
		_plan_site_parking(s)


func _plan_site_parking(s: Dictionary) -> void:
	var stype := String(s.type)
	var p: Vector3 = s.pos
	var r: float = float(s.radius)
	var basis_ := Basis() if bool(s.coastal) or stype == "presa" else Basis(Vector3.UP, float(s.yaw))
	var gate_world := Vector3.ZERO
	var lot := {}
	match stype:
		"puerto_comercial":
			# Junto a la glorieta de acceso terrestre del puerto (puerta hacia Norte -Z mirando a la rotonda)
			var local := Vector3(34.0, 0.0, -r * 0.66)
			var wp := p + basis_ * local
			lot = _make_lot("pk_%s" % s.id, "closed", s.name, Vector3(wp.x, p.y, wp.z), PI, 34.0, 22.0, 1, Vector3(wp.x, p.y, wp.z - 12.0), Vector3(p.x, p.y, p.z - r * 0.86))
		"puerto_deportivo":
			var wp := p + basis_ * Vector3(26.0, 0.0, -28.0)
			lot = _make_lot("pk_%s" % s.id, "open", s.name, Vector3(wp.x, p.y, wp.z), PI, 30.0, 20.0, 1, Vector3(wp.x, p.y, wp.z - 11.0), Vector3(p.x, p.y, p.z - r * 0.86))
		"astillero":
			var wp := p + basis_ * Vector3(26.0, 0.0, -34.0)
			lot = _make_lot("pk_%s" % s.id, "closed", s.name, Vector3(wp.x, p.y, wp.z), PI, 26.0, 18.0, 1, Vector3(wp.x, p.y, wp.z - 10.0), Vector3(p.x, p.y, p.z - r * 0.86))
		"paseo":
			var wp := p + basis_ * Vector3(-24.0, 0.0, -34.0)
			lot = _make_lot("pk_%s" % s.id, "open", s.name, Vector3(wp.x, p.y, wp.z), PI, 26.0, 16.0, 1, Vector3(wp.x, p.y, wp.z - 9.0), Vector3(p.x, p.y, p.z - r * 0.86))
		"hospital":
			var off := basis_ * Vector3(-24.0, 0.0, 24.0)
			var wp := p + off
			var f_dir := (basis_ * Vector3(0, 0, 1)).normalized()
			var gp := Vector3(wp.x, p.y, wp.z) + f_dir * 13.0
			gate_world = _nearest_road_pt(gp, 75.0)
			lot = _make_lot("pk_%s" % s.id, "multistorey", s.name, Vector3(wp.x, p.y, wp.z), float(s.yaw), 28.0, 22.0, 3, gp, gate_world)
		"comercial":
			var off := basis_ * Vector3(26.0, 0.0, 14.0)
			var wp := p + off
			var f_dir := (basis_ * Vector3(0, 0, 1)).normalized()
			var gp := Vector3(wp.x, p.y, wp.z) + f_dir * 13.0
			gate_world = _nearest_road_pt(gp, 75.0)
			lot = _make_lot("pk_%s" % s.id, "multistorey", s.name, Vector3(wp.x, p.y, wp.z), float(s.yaw), 30.0, 24.0, 2, gp, gate_world)
		"poligono":
			var off := basis_ * Vector3(0.0, 0.0, r * 0.62)
			var wp := p + off
			var f_dir := (basis_ * Vector3(0, 0, 1)).normalized()
			var gp := Vector3(wp.x, p.y, wp.z) + f_dir * 11.0
			gate_world = _nearest_road_pt(gp, 75.0)
			lot = _make_lot("pk_%s" % s.id, "closed", s.name, Vector3(wp.x, p.y, wp.z), float(s.yaw), 28.0, 20.0, 1, gp, gate_world)
		"cuartel":
			var off := basis_ * Vector3(16.0, 0.0, 14.0)
			var wp := p + off
			var f_dir := (basis_ * Vector3(0, 0, 1)).normalized()
			var gp := Vector3(wp.x, p.y, wp.z) + f_dir * 10.0
			gate_world = _nearest_road_pt(gp, 70.0)
			lot = _make_lot("pk_%s" % s.id, "closed", s.name, Vector3(wp.x, p.y, wp.z), float(s.yaw), 22.0, 18.0, 1, gp, gate_world)
		"pueblo_montana", "pueblo_agricola":
			# Aparcamiento abierto pequeño junto a la calle de entrada del pueblo (fuera de casas y de la iglesia)
			var off := basis_ * Vector3(-24.0, 0.0, r * 0.56)
			var wp := p + off
			var f_dir := (basis_ * Vector3(1, 0, 0)).normalized()
			var gp := Vector3(wp.x, p.y, wp.z) + f_dir * 9.0
			gate_world = _nearest_road_pt(gp, 55.0)
			lot = _make_lot("pk_%s" % s.id, "open", s.name, Vector3(wp.x, p.y, wp.z), float(s.yaw) - PI * 0.5, 18.0, 14.0, 1, gp, gate_world)
	if not lot.is_empty():
		if lot.road_link == Vector3.ZERO:
			lot.road_link = _nearest_road_pt(lot.gate, 85.0)
		_register(lot)


## Planifica parkings urbanos dentro de las poblaciones de la celda `c` (llamado al unísono con roads.ensure).
func ensure(c: Vector2i) -> void:
	if _planned_cells.has(c) or dir == null:
		return
	_planned_cells[c] = true
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var cc := c + Vector2i(dx, dz)
			if _planned_cells.has(Vector2i(cc.x + 100000, cc.y + 100000)):
				continue
			_planned_cells[Vector2i(cc.x + 100000, cc.y + 100000)] = true
			var d: Dictionary = dir.info(cc)
			if d.type in ["village", "town", "metro"]:
				_plan_settlement_parkings(d)


func _plan_settlement_parkings(d: Dictionary) -> void:
	var plan_d := ProceduralArchitectAI.layout(d)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(d.cell) * 193 + (gen.seed_ if gen != null else 17)
	var max_lots := 1 if d.type == "village" else (4 if d.type == "town" else 9)
	var placed := 0
	var candidates: Array = []
	for blk: Dictionary in plan_d.gaps:
		candidates.append(blk)
	# Si un pueblo no tiene huecos amplios, coloca al menos un parking abierto en una manzana periférica apta o junto al eje
	for blk: Dictionary in candidates:
		if placed >= max_lots:
			break
		if blk.has("parking"):
			continue
		var bw := float(blk.w)
		var bh := float(blk.h)
		if bw < 20.0 or bh < 18.0:
			continue
		var p0 := ProceduralArchitectAI.point(plan_d, blk, 0.0, 0.0)
		var p1 := ProceduralArchitectAI.point(plan_d, blk, 1.0, 0.0)
		var p2 := ProceduralArchitectAI.point(plan_d, blk, 0.5, 1.0)
		var u_dir := (p1 - p0).normalized()
		var v_dir := (p2 - (p0 + p1) * 0.5).normalized()
		var mid: Vector2 = blk.mid
		var mid_y := gen.ground(mid.x, mid.y)
		if mid_y < WorldGenerator.SEA_LEVEL + 1.2 or _overlaps_road(mid, maxf(bw, bh) * 0.42):
			continue
		# Comprobar que la pendiente de la parcela sea asumible
		var y0 := gen.ground(p0.x, p0.y)
		var y1 := gen.ground(p2.x, p2.y)
		if absf(y0 - mid_y) > 2.8 or absf(y1 - mid_y) > 2.8:
			continue
		var dist_rel := mid - Vector2(d.pos.x, d.pos.z)
		var bkey := dir.district_key(d, dist_rel.x, dist_rel.y)
		var kind := _pick_urban_kind(String(d.type), bkey, bw, bh, placed, rng)
		var pw := minf(bw - 4.5, 34.0 if kind in ["multistorey", "underground"] else 28.0)
		var pd := minf(bh - 4.5, 26.0 if kind in ["multistorey", "underground"] else 22.0)
		if pw < 16.0 or pd < 14.0:
			continue
		# La entrada (+Z local del parking) apunta hacia v=0 (calle interior) o v=1 según ángulo
		var face_2d := -v_dir
		var yaw := atan2(face_2d.x, face_2d.y)
		var levels := 1
		if kind == "multistorey":
			levels = 3 if String(d.type) == "metro" and bw > 34.0 else 2
		var gp_2d := mid + face_2d * (pd * 0.5 + 1.0)
		var road_pt_2d := mid + face_2d * (pd * 0.5 + float(blk.ring) + 3.0)
		var gate_y := gen.ground(gp_2d.x, gp_2d.y)
		var link_y := gen.ground(road_pt_2d.x, road_pt_2d.y)
		var lot := _make_lot(
			"city_%d_%d_%d_%d" % [d.cell.x, d.cell.y, int(blk.id.y), int(blk.id.z)],
			kind, "%s · %s" % [String(d.name), String(bkey).capitalize()],
			Vector3(mid.x, mid_y, mid.y), yaw, pw, pd, levels,
			Vector3(gp_2d.x, gate_y, gp_2d.y),
			Vector3(road_pt_2d.x, link_y, road_pt_2d.y)
		)
		blk["parking"] = lot
		_register(lot)
		placed += 1


func _pick_urban_kind(city_type: String, district: String, bw: float, bh: float, idx: int, rng: RandomNumberGenerator) -> String:
	if city_type == "village":
		return "open"
	var big := bw >= 28.0 and bh >= 22.0
	if big and district in ["financiero", "centro"]:
		if idx % 2 == 0:
			return "underground"
		return "multistorey"
	if big and (city_type == "metro" or rng.randf() < 0.45):
		var roll := idx % 4
		if roll == 0:
			return "underground"
		if roll == 1:
			return "multistorey"
		if roll == 2:
			return "closed"
		return "open"
	if district in ["poligono", "puerto", "obrero"]:
		return "closed" if rng.randf() < 0.65 else "open"
	return "open" if rng.randf() < 0.6 else "closed"


func _make_lot(id: String, kind: String, zone: String, pos: Vector3, yaw: float, w: float, d: float, levels: int, gate: Vector3, road_link: Vector3, is_home: bool = false) -> Dictionary:
	var basis_ := Basis(Vector3.UP, yaw)
	var right := Vector2(basis_.x.x, basis_.x.z).normalized()
	var fwd := Vector2(basis_.z.x, basis_.z.z).normalized()
	var c := Vector2(pos.x, pos.z)
	var hw := w * 0.5
	var hd := d * 0.5
	var corners := PackedVector2Array([
		c - right * hw - fwd * hd,
		c + right * hw - fwd * hd,
		c + right * hw + fwd * hd,
		c - right * hw + fwd * hd,
	])
	# Hueco limpio para rampa subterránea (+Z local en el tercio central): desde z=0 hasta z=+hd+3.0
	var hole_poly := PackedVector2Array()
	var hole_meta := {}
	if kind == "underground":
		var r_hw := 3.8
		var r_z0 := -6.5
		var r_z1 := hd + 1.5
		hole_poly = PackedVector2Array([
			c - right * r_hw + fwd * r_z0,
			c + right * r_hw + fwd * r_z0,
			c + right * r_hw + fwd * r_z1,
			c - right * r_hw + fwd * r_z1,
		])
		hole_meta = {"c": c + fwd * ((r_z0 + r_z1) * 0.5), "right": right, "fwd": fwd, "hw": r_hw, "hl": (r_z1 - r_z0) * 0.5}
	return {
		"id": id, "kind": kind, "zone": zone, "pos": pos, "yaw": yaw,
		"w": w, "d": d, "levels": levels, "gate": gate, "road_link": road_link,
		"right": right, "fwd": fwd, "poly": corners, "hole_poly": hole_poly,
		"hole_meta": hole_meta, "home": is_home,
	}


func _register(lot: Dictionary) -> void:
	var idx := lots.size()
	lots.append(lot)
	var p: Vector3 = lot.pos
	var ck := ChunkManager.key_of(p)
	if not _by_chunk.has(ck):
		_by_chunk[ck] = []
	_by_chunk[ck].append(idx)
	var reach := maxf(float(lot.w), float(lot.d)) * 0.5 + 16.0
	for cx in range(floori((p.x - reach) / CELL), floori((p.x + reach) / CELL) + 1):
		for cz in range(floori((p.z - reach) / CELL), floori((p.z + reach) / CELL) + 1):
			var k := Vector2i(cx, cz)
			if not _hash.has(k):
				_hash[k] = []
			_hash[k].append(lot)
			if not (lot.hole_meta as Dictionary).is_empty():
				if not _holes.has(k):
					_holes[k] = []
				_holes[k].append(lot)


func _overlaps_road(mid: Vector2, rad: float) -> bool:
	if roads == null:
		return false
	for s in roads._hash.get(Vector2i(floori(mid.x / CELL), floori(mid.y / CELL)), []):
		var q := Geometry2D.get_closest_point_to_segment(mid, Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z))
		if q.distance_to(mid) < float(s[2]) + rad:
			return true
	return false


func _nearest_road_pt(from: Vector3, max_d: float) -> Vector3:
	if roads == null:
		return from + Vector3(0, 0, -10.0)
	var best := max_d
	var out := from
	var f2 := Vector2(from.x, from.z)
	for s in roads._hash.get(Vector2i(floori(from.x / CELL), floori(from.z / CELL)), []):
		if int(s[4]) == RailwayNetworkGenerator.LEVEL or bool(s[3]) or bool(s[5]):
			continue
		var a := Vector2(s[0].x, s[0].z)
		var b := Vector2(s[1].x, s[1].z)
		var q := Geometry2D.get_closest_point_to_segment(f2, a, b)
		var d := q.distance_to(f2)
		if d < best:
			best = d
			var t := clampf(q.distance_to(a) / maxf(0.01, a.distance_to(b)), 0.0, 1.0)
			out = Vector3(q.x, lerpf(float(s[0].y), float(s[1].y), t), q.y)
	return out


## Rectángulos reservados en San Lorenzo centro (para evitar edificios encima).
func home_rects() -> Array:
	var out: Array = []
	for lot: Dictionary in lots:
		if bool(lot.home):
			var p: Vector3 = lot.pos
			var hw := float(lot.w) * 0.5 + 3.0
			var hd := float(lot.d) * 0.5 + 3.0
			out.append(Rect2(p.x - hw, p.z - hd, hw * 2.0, hd * 2.0))
	return out


## Polígonos de hueco de rampa subterránea dentro de San Lorenzo centro.
func home_hole_polys() -> Array:
	var out: Array = []
	for lot: Dictionary in lots:
		if bool(lot.home) and not (lot.hole_poly as PackedVector2Array).is_empty():
			out.append(lot.hole_poly)
	return out


## Suaviza la cota de parcela del parking y reserva rampa en superficie.
func flatten(x: float, z: float, h: float) -> float:
	for lot: Dictionary in _hash.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		if bool(lot.home):
			continue
		var rel := Vector2(x - float(lot.pos.x), z - float(lot.pos.z))
		var rx := absf(rel.dot(lot.right as Vector2)) - float(lot.w) * 0.5
		var rz := absf(rel.dot(lot.fwd as Vector2)) - float(lot.d) * 0.5
		var d := maxf(rx, rz)
		if d < 7.0:
			var want := float(lot.pos.y)
			if String(lot.kind) == "underground" and hole_point(x, z):
				want = float(lot.pos.y) - 4.0  # deprimir vértices cercanos bajo rampa por si bordean
			h = lerpf(want, h, smoothstep(0.5, 7.0, d))
	return h


func hole_point(x: float, z: float) -> bool:
	for lot: Dictionary in _holes.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var hm: Dictionary = lot.hole_meta
		var rel := Vector2(x, z) - (hm.c as Vector2)
		if absf(rel.dot(hm.right as Vector2)) <= float(hm.hw) + 2.2 and absf(rel.dot(hm.fwd as Vector2)) <= float(hm.hl) + 2.2:
			return true
	return false


## True si el triángulo (a, b, c) del terreno tapa la boca/rampa de un parking subterráneo.
func hole(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var m := (a + b + c) / 3.0
	for lot: Dictionary in _holes.get(Vector2i(floori(m.x / CELL), floori(m.z / CELL)), []):
		var hm: Dictionary = lot.hole_meta
		var center: Vector2 = hm.c
		var r_v: Vector2 = hm.right
		var f_v: Vector2 = hm.fwd
		var hw := float(hm.hw) + 1.8
		var hl := float(hm.hl) + 1.8
		for p3: Vector3 in [a, b, c, m]:
			var rel := Vector2(p3.x, p3.z) - center
			if absf(rel.dot(r_v)) < hw and absf(rel.dot(f_v)) < hl:
				return true
	return false


func blocked(x: float, z: float) -> bool:
	for lot: Dictionary in _hash.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var rel := Vector2(x - float(lot.pos.x), z - float(lot.pos.z))
		if absf(rel.dot(lot.right as Vector2)) < float(lot.w) * 0.5 + 3.0 and absf(rel.dot(lot.fwd as Vector2)) < float(lot.d) * 0.5 + 3.0:
			return true
	return false


## Construye todos los parkings cuyo centro cae en el chunk actual.
func build_chunk(parent: Node3D, origin: Vector2, size: float) -> void:
	var ck := Vector2i(floori(origin.x / size + 0.5), floori(origin.y / size + 0.5))
	var idxs: Array = _by_chunk.get(ck, [])
	if idxs.is_empty():
		return
	var root := Node3D.new()
	root.name = "Parkings_%d_%d" % [ck.x, ck.y]
	parent.add_child(root)
	var car_instances: Dictionary = {}  # variant_i -> Array[Transform3D]
	for idx in idxs:
		var lot: Dictionary = lots[int(idx)]
		_build_lot(root, lot, car_instances)
	_commit_parked_cars(root, car_instances)


## Construye parkings adicionales dentro de San Lorenzo centro sobre manzanas elegidas por WorldBuilder.
func build_home_extras(parent: Node3D, blocks: Array) -> void:
	if blocks.is_empty():
		return
	var car_instances := {}
	var done := 0
	for blk: Dictionary in blocks:
		var q := int(blk.get("q", -1))
		if not (q in [0, 2]) or _built_home_blocks.has(str(blk.id)):
			continue
		var bw := float(blk.w)
		var bh := float(blk.h)
		if bw < 22.0 or bh < 18.0:
			continue
		_built_home_blocks[str(blk.id)] = true
		var kind := "multistorey" if q == 0 else "closed"
		var levels := 3 if kind == "multistorey" else 1
		var mid: Vector2 = blk.mid
		var p_in: Vector2 = blk.get("front_mid", mid + Vector2(0, bh * 0.5))
		var fwd := (p_in - mid).normalized()
		if fwd == Vector2.ZERO:
			fwd = Vector2(0, 1)
		var yaw := atan2(fwd.x, fwd.y)
		var lot := _make_lot(
			"home_%s" % kind, kind, "San Lorenzo Centro",
			Vector3(mid.x, 0.05, mid.y), yaw,
			minf(bw - 4.0, 32.0), minf(bh - 4.0, 26.0), levels,
			Vector3(mid.x + fwd.x * (minf(bh - 4.0, 26.0) * 0.5), 0.05, mid.y + fwd.y * (minf(bh - 4.0, 26.0) * 0.5)),
			Vector3(p_in.x + fwd.x * 5.0, 0.04, p_in.y + fwd.y * 5.0),
			true
		)
		_register(lot)
		_build_lot(parent, lot, car_instances)
		done += 1
		if done >= 2:
			break
	_commit_parked_cars(parent, car_instances)


func _build_lot(parent: Node3D, lot: Dictionary, car_instances: Dictionary) -> void:
	var n := Node3D.new()
	n.name = String(lot.id)
	n.position = lot.pos
	n.rotation.y = float(lot.yaw)
	parent.add_child(n)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	n.add_child(body)
	var faces := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(lot.id)
	var w: float = float(lot.w)
	var d: float = float(lot.d)
	var kind := String(lot.kind)
	# Conector asfaltado real entre la boca (+Z local) y road_link en espacio mundo
	_build_apron(parent, lot)
	match kind:
		"open":
			_build_open_or_closed(n, body, faces, w, d, false, rng, car_instances, String(lot.zone))
		"closed":
			_build_open_or_closed(n, body, faces, w, d, true, rng, car_instances, String(lot.zone))
		"multistorey":
			_build_multistorey(n, body, faces, w, d, int(lot.levels), rng, car_instances, String(lot.zone))
		"underground":
			_build_underground(n, body, faces, w, d, rng, car_instances, String(lot.zone))
	if not faces.is_empty():
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(faces)
		cs.shape = sh
		body.add_child(cs)


func _build_apron(parent: Node3D, lot: Dictionary) -> void:
	var a: Vector3 = lot.gate
	var b: Vector3 = lot.road_link
	if Vector2(b.x - a.x, b.z - a.z).length() < 0.8:
		return
	var dir_v := ((b - a) * Vector3(1, 0, 1)).normalized()
	var side := dir_v.cross(Vector3.UP).normalized()
	var hw := 3.6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := maxi(2, int(a.distance_to(b) / 2.5))
	for i in steps:
		var t0 := float(i) / steps
		var t1 := float(i + 1) / steps
		var p0 := a.lerp(b, t0)
		var p1 := a.lerp(b, t1)
		if not bool(lot.get("home", false)):
			p0.y = maxf(gen.surface_height(p0.x, p0.z), gen.ground(p0.x, p0.z)) + 0.06
			p1.y = maxf(gen.surface_height(p1.x, p1.z), gen.ground(p1.x, p1.z)) + 0.06
		else:
			# Superar suavemente la acera de San Lorenzo (~8.5..12.5 m) con un vado limpio sin escalón
			var sw0 := maxf(0.0, 1.0 - absf(minf(absf(p0.x), absf(p0.z)) - 10.2) / 3.0) * 0.125
			var sw1 := maxf(0.0, 1.0 - absf(minf(absf(p1.x), absf(p1.z)) - 10.2) / 3.0) * 0.125
			p0.y = lerpf(a.y, b.y, t0) + 0.04 + sw0
			p1.y = lerpf(a.y, b.y, t1) + 0.04 + sw1
		_add_quad(st, p0 - side * hw, p0 + side * hw, p1 + side * hw, p1 - side * hw)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat("asphalt")
	parent.add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(mesh.get_faces())
	var cs := CollisionShape3D.new()
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)


func _build_open_or_closed(n: Node3D, body: StaticBody3D, faces: PackedVector3Array, w: float, d: float, closed: bool, rng: RandomNumberGenerator, car_instances: Dictionary, _zone: String) -> void:
	var st_asphalt := _st()
	var st_lines := _st()
	var st_blue := _st()
	var st_conc := _st()
	var hw := w * 0.5
	var hd := d * 0.5
	# Solera asfaltada + losa colisionable
	_add_box_faces(st_asphalt, faces, Vector3(w, 0.24, d), Vector3(0, -0.06, 0))
	# Bordillo perimetral con hueco en puerta (+Z local, |x| < 3.6)
	var kh := 0.16
	var kw := 0.35
	for side_z in [-1.0]:
		_add_box_faces(st_conc, faces, Vector3(w, kh, kw), Vector3(0, kh * 0.5, side_z * (hd - kw * 0.5)))
	for seg_x in [[-hw, -3.6], [3.6, hw]]:
		var sw: float = float(seg_x[1]) - float(seg_x[0])
		if sw > 0.5:
			var cx: float = (float(seg_x[0]) + float(seg_x[1])) * 0.5
			_add_box_faces(st_conc, faces, Vector3(sw, kh, kw), Vector3(cx, kh * 0.5, hd - kw * 0.5))
	for side_x in [-1.0, 1.0]:
		_add_box_faces(st_conc, faces, Vector3(kw, kh, d), Vector3(side_x * (hw - kw * 0.5), kh * 0.5, 0))
	# Valla perimetral + barrera + garita + marquesinas si es parking cerrado
	if closed:
		var st_fence := _st()
		var fh := 1.45
		_add_box_faces(st_fence, faces, Vector3(w, fh, 0.16), Vector3(0, fh * 0.5, -hd + 0.2))
		for side_x in [-1.0, 1.0]:
			_add_box_faces(st_fence, faces, Vector3(0.16, fh, d), Vector3(side_x * (hw - 0.2), fh * 0.5, 0))
		for seg_x in [[-hw, -3.8], [3.8, hw]]:
			var sw: float = float(seg_x[1]) - float(seg_x[0])
			if sw > 0.5:
				_add_box_faces(st_fence, faces, Vector3(sw, fh, 0.16), Vector3((float(seg_x[0]) + float(seg_x[1])) * 0.5, fh * 0.5, hd - 0.2))
		_commit_st(n, st_fence, _mat("fence"))
		# Garita y barrera en puerta
		_add_box_faces(st_conc, faces, Vector3(1.8, 2.3, 1.8), Vector3(-4.8, 1.15, hd - 1.4))
		_build_gate_arm(n, Vector3(-3.6, 0.95, hd - 0.9), true)
	else:
		# Parquímetro en entrada
		_add_box_faces(st_conc, faces, Vector3(0.5, 1.4, 0.4), Vector3(-4.2, 0.7, hd - 1.2))
	# Filas de plazas (-Z y bordes laterales si hay ancho)
	var stall_w := 2.75
	var stall_d := 5.0
	var cols := maxi(2, int((w - 5.0) / stall_w))
	var start_x := -float(cols) * stall_w * 0.5 + stall_w * 0.5
	var rows := [-hd + stall_d * 0.5 + 1.0]
	if d >= 22.0:
		rows.append(0.0)
	var st_canopy := _st()
	for r_i in rows.size():
		var rz: float = float(rows[r_i])
		if closed:
			# Marquesina metálica sobre toda la fila
			_add_box_faces(st_canopy, faces, Vector3(float(cols) * stall_w + 1.0, 0.16, stall_d + 0.6), Vector3(0, 2.85, rz))
			for p_i in range(0, cols + 1, maxi(2, cols / 3)):
				var px := start_x - stall_w * 0.5 + float(p_i) * stall_w
				_add_box_faces(st_canopy, faces, Vector3(0.18, 2.85, 0.18), Vector3(px, 1.425, rz))
		for c_i in cols:
			var sx := start_x + float(c_i) * stall_w
			var pmr := (r_i == 0 and c_i < 2)
			var line_st := st_blue if pmr else st_lines
			for edge_x in [-stall_w * 0.5, stall_w * 0.5]:
				_add_quad(line_st,
					Vector3(sx + edge_x - 0.05, 0.08, rz - stall_d * 0.46),
					Vector3(sx + edge_x + 0.05, 0.08, rz - stall_d * 0.46),
					Vector3(sx + edge_x + 0.05, 0.08, rz + stall_d * 0.46),
					Vector3(sx + edge_x - 0.05, 0.08, rz + stall_d * 0.46))
			if pmr:
				_add_quad(st_blue,
					Vector3(sx - 0.45, 0.082, rz - 0.45), Vector3(sx + 0.45, 0.082, rz - 0.45),
					Vector3(sx + 0.45, 0.082, rz + 0.45), Vector3(sx - 0.45, 0.082, rz + 0.45))
			# Ocupación realista (~55 % de plazas con vehículo)
			if absf(sx) > 2.8 or r_i == 0:
				if rng.randf() < (0.58 if closed else 0.50):
					_queue_car(n, body, car_instances, Vector3(sx, 0.06, rz), 0.0 if r_i == 0 else PI, rng)
	# Farolas en esquina
	for lx in [-hw + 1.2, hw - 1.2]:
		_add_lamp_post(n, Vector3(lx, 0.06, hd - 1.2), 4.6)
	_commit_st(n, st_asphalt, _mat("asphalt"))
	_commit_st(n, st_lines, _mat("white"))
	_commit_st(n, st_blue, _mat("blue"))
	_commit_st(n, st_conc, _mat("concrete"))
	if closed:
		_commit_st(n, st_canopy, _mat("metal"))
		_sign_board(n, "PARKING CERRADO", Vector3(4.2, 2.7, hd + 0.35), 0.0, Color("#1f3a60"))
	else:
		_sign_board(n, "P  APARCAMIENTO", Vector3(-4.2, 2.5, hd + 0.35), 0.0, Color("#0f4f8a"))


func _build_multistorey(n: Node3D, body: StaticBody3D, faces: PackedVector3Array, w: float, d: float, levels: int, rng: RandomNumberGenerator, car_instances: Dictionary, _zone: String) -> void:
	var st_conc := _st()
	var st_asphalt := _st()
	var st_lines := _st()
	var hw := w * 0.5
	var hd := d * 0.5
	var floor_h := 3.1
	var ramp_w := clampf(w * 0.22, 4.4, 5.8)
	var ramp_x := hw - ramp_w * 0.5 - 1.0  # rampa en el costado derecho (+X)
	var main_w := w - ramp_w - 1.6
	var main_cx := -hw + main_w * 0.5
	var bay_d := d - 2.0
	for lv in levels + 1:  # 0..levels-1 son plantas cubiertas + cubierta superior en lv == levels
		var y := float(lv) * floor_h
		var is_roof := (lv == levels)
		# Forjado principal (zona de plazas y pasillo, dejando carril de rampa abierto excepto en planta baja y techo)
		if lv == 0 or is_roof:
			_add_box_faces(st_asphalt if lv > 0 else st_asphalt, faces, Vector3(w, 0.26, d), Vector3(0, y - 0.13, 0))
		else:
			_add_box_faces(st_asphalt, faces, Vector3(main_w, 0.26, d), Vector3(main_cx, y - 0.13, 0))
			# Tramos horizontales delante/detrás del carril de rampa para poder girar hacia la siguiente rampa
			var apron_d := 4.8
			_add_box_faces(st_asphalt, faces, Vector3(ramp_w + 1.6, 0.26, apron_d), Vector3(ramp_x, y - 0.13, hd - apron_d * 0.5))
			_add_box_faces(st_asphalt, faces, Vector3(ramp_w + 1.6, 0.26, apron_d), Vector3(ramp_x, y - 0.13, -hd + apron_d * 0.5))
		# Muretes perimetrales (en planta 0 deja puerta de entrada en +Z)
		var ph := 1.05 if is_roof else 1.0
		_add_box_faces(st_conc, faces, Vector3(w, ph, 0.3), Vector3(0, y + ph * 0.5, -hd + 0.15))
		for sx in [-1.0, 1.0]:
			_add_box_faces(st_conc, faces, Vector3(0.3, ph, d), Vector3(sx * (hw - 0.15), y + ph * 0.5, 0))
		if lv == 0:
			for seg_x in [[-hw, -4.0], [4.0, hw]]:
				var sw: float = float(seg_x[1]) - float(seg_x[0])
				if sw > 0.5:
					_add_box_faces(st_conc, faces, Vector3(sw, ph, 0.3), Vector3((float(seg_x[0]) + float(seg_x[1])) * 0.5, y + ph * 0.5, hd - 0.15))
		else:
			_add_box_faces(st_conc, faces, Vector3(w, ph, 0.3), Vector3(0, y + ph * 0.5, hd - 0.15))
		if not is_roof:
			# Pilares estructurales entre plantas
			for px in [-hw + 0.5, main_cx, hw - ramp_w - 1.4, hw - 0.5]:
				for pz in [-hd + 0.5, 0.0, hd - 0.5]:
					_add_box_faces(st_conc, faces, Vector3(0.45, floor_h, 0.45), Vector3(px, y + floor_h * 0.5, pz))
			# Rampa inclinada subiendo de lv a lv+1 en el carril derecho
			var z_bot := hd - 5.0 if lv % 2 == 0 else -hd + 5.0
			var z_top := -hd + 5.0 if lv % 2 == 0 else hd - 5.0
			_add_ramp_faces(st_asphalt, faces, Vector3(ramp_x, y, z_bot), Vector3(ramp_x, y + floor_h, z_top), ramp_w - 0.5)
			# Barrera + luz interior por planta
			var light := OmniLight3D.new()
			light.position = Vector3(main_cx, y + floor_h - 0.45, 0.0)
			light.omni_range = 18.0
			light.light_energy = 0.75
			light.light_color = Color("#fff2d4")
			light.distance_fade_enabled = true
			light.distance_fade_begin = 38.0
			n.add_child(light)
		# Plazas y coches en la fila trasera (-Z) en todas las plantas + azotea
		var cols := maxi(2, int((main_w - 2.0) / 2.8))
		var bx0 := -hw + 1.4 + 1.4
		for c_i in cols:
			var cx := bx0 + float(c_i) * 2.8
			if cx > hw - ramp_w - 2.8:
				break
			var rz := -hd + 3.2
			for edge_x in [-1.35, 1.35]:
				_add_quad(st_lines,
					Vector3(cx + edge_x - 0.05, y + 0.02, rz - 2.2),
					Vector3(cx + edge_x + 0.05, y + 0.02, rz - 2.2),
					Vector3(cx + edge_x + 0.05, y + 0.02, rz + 2.2),
					Vector3(cx + edge_x - 0.05, y + 0.02, rz + 2.2))
			if rng.randf() < 0.52:
				_queue_car(n, body, car_instances, Vector3(cx, y + 0.01, rz), 0.0, rng)
		# Segunda fila en azotea o plantas anchas
		if bay_d >= 20.0:
			for c_i in cols:
				var cx := bx0 + float(c_i) * 2.8
				if cx > hw - ramp_w - 3.6:
					break
				var rz := 2.4
				for edge_x in [-1.35, 1.35]:
					_add_quad(st_lines,
						Vector3(cx + edge_x - 0.05, y + 0.02, rz - 2.2),
						Vector3(cx + edge_x + 0.05, y + 0.02, rz - 2.2),
						Vector3(cx + edge_x + 0.05, y + 0.02, rz + 2.2),
						Vector3(cx + edge_x - 0.05, y + 0.02, rz + 2.2))
				if rng.randf() < 0.35:
					_queue_car(n, body, car_instances, Vector3(cx, y + 0.01, rz), PI, rng)
	_build_gate_arm(n, Vector3(-3.6, 0.95, hd - 0.8), true)
	_commit_st(n, st_asphalt, _mat("asphalt"))
	_commit_st(n, st_conc, _mat("concrete"))
	_commit_st(n, st_lines, _mat("white"))
	_sign_board(n, "PARKING · %d PLANTAS" % (levels + 1), Vector3(0.0, 3.25, hd + 0.45), 0.0, Color("#15437a"))


func _build_underground(n: Node3D, body: StaticBody3D, faces: PackedVector3Array, w: float, d: float, rng: RandomNumberGenerator, car_instances: Dictionary, _zone: String) -> void:
	var st_conc := _st()
	var st_asphalt := _st()
	var st_lines := _st()
	var st_plaza := _st()
	var hw := w * 0.5
	var hd := d * 0.5
	var sub_y := -3.8
	var ramp_hw := 3.8
	var r_z0 := -6.5
	var r_z1 := hd + 0.6
	# 1. Cajón subterráneo: solera a -3.8 m, muros perimetrales cerrados de hormigón y techo en superficie salvo hueco exacto de la rampa
	_add_box_faces(st_asphalt, faces, Vector3(w, 0.3, d), Vector3(0, sub_y - 0.15, 0))
	for sx in [-1.0, 1.0]:
		_add_box_faces(st_conc, faces, Vector3(0.4, 3.9, d), Vector3(sx * (hw - 0.2), sub_y * 0.5, 0))
	_add_box_faces(st_conc, faces, Vector3(w, 3.9, 0.4), Vector3(0, sub_y * 0.5, -hd + 0.2))
	_add_box_faces(st_conc, faces, Vector3(w, 3.9, 0.4), Vector3(0, sub_y * 0.5, hd - 0.2))
	# Cubierta transitable superior (en y=0.05) dejando abertura limpia [ -ramp_hw..+ramp_hw, r_z0..r_z1 ]
	_add_box_faces(st_plaza, faces, Vector3(w, 0.24, r_z0 + hd), Vector3(0, -0.10, (-hd + r_z0) * 0.5))
	var side_w := hw - ramp_hw
	if side_w > 0.5:
		_add_box_faces(st_plaza, faces, Vector3(side_w, 0.24, r_z1 - r_z0), Vector3(-hw + side_w * 0.5, -0.10, (r_z0 + r_z1) * 0.5))
		_add_box_faces(st_plaza, faces, Vector3(side_w, 0.24, r_z1 - r_z0), Vector3(hw - side_w * 0.5, -0.10, (r_z0 + r_z1) * 0.5))
	# 2. Rampa descendente desde calle (z = r_z1, y = 0) hasta sótano (z = r_z0, y = sub_y)
	_add_ramp_faces(st_asphalt, faces, Vector3(0, 0.0, r_z1), Vector3(0, sub_y, r_z0), ramp_hw * 2.0 - 0.4)
	# Muretes guardacuerpo alrededor de la boca en superficie + pórtico gálibo 2.20m + caseta escalera peatonal
	for sx in [-1.0, 1.0]:
		_add_box_faces(st_conc, faces, Vector3(0.35, 3.9, r_z1 - r_z0), Vector3(sx * (ramp_hw + 0.17), sub_y * 0.5 + 0.45, (r_z0 + r_z1) * 0.5))
	_add_box_faces(st_conc, faces, Vector3(ramp_hw * 2.0 + 0.7, 0.9, 0.35), Vector3(0, 0.45, r_z0 - 0.17))
	# Pórtico de entrada en superficie
	for sx in [-1.0, 1.0]:
		_add_box_faces(st_conc, faces, Vector3(0.4, 3.0, 0.4), Vector3(sx * (ramp_hw + 0.15), 1.5, r_z1 - 0.6))
	_add_box_faces(st_conc, faces, Vector3(ramp_hw * 2.0 + 0.8, 0.7, 0.45), Vector3(0, 2.85, r_z1 - 0.6))
	# Caseta de acceso peatonal en superficie (esquina izq)
	_add_box_faces(st_conc, faces, Vector3(3.2, 2.6, 3.6), Vector3(-hw + 3.4, 1.3, -hd + 3.6))
	# Columnas subterráneas + iluminación interna + plazas bajo tierra
	for cx in [-hw + 4.5, hw - 4.5]:
		for cz in [-hd + 5.0, 2.0]:
			_add_box_faces(st_conc, faces, Vector3(0.55, 3.6, 0.55), Vector3(cx, sub_y + 1.8, cz))
	for lz in [-hd + 5.5, 0.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(0.0, sub_y + 3.25, lz)
		light.omni_range = 18.0
		light.light_energy = 1.25
		light.light_color = Color("#e8f4ff")
		light.distance_fade_enabled = true
		light.distance_fade_begin = 38.0
		n.add_child(light)
	var cols := maxi(2, int((w - 4.0) / 2.85))
	var bx0 := -float(cols) * 2.85 * 0.5 + 1.42
	for c_i in cols:
		var sx := bx0 + float(c_i) * 2.85
		var rz := -hd + 3.3
		for edge_x in [-1.35, 1.35]:
			_add_quad(st_lines,
				Vector3(sx + edge_x - 0.05, sub_y + 0.02, rz - 2.3),
				Vector3(sx + edge_x + 0.05, sub_y + 0.02, rz - 2.3),
				Vector3(sx + edge_x + 0.05, sub_y + 0.02, rz + 2.3),
				Vector3(sx + edge_x - 0.05, sub_y + 0.02, rz + 2.3))
		if rng.randf() < 0.55:
			_queue_car(n, body, car_instances, Vector3(sx, sub_y + 0.01, rz), 0.0, rng)
	_build_gate_arm(n, Vector3(-ramp_hw + 0.3, 0.95, r_z1 - 1.2), true)
	_commit_st(n, st_asphalt, _mat("asphalt"))
	_commit_st(n, st_conc, _mat("concrete"))
	_commit_st(n, st_lines, _mat("white"))
	_commit_st(n, st_plaza, _mat("plaza"))
	_sign_board(n, "PARKING SUBTERRÁNEO", Vector3(0.0, 2.88, r_z1 - 0.12), 0.0, Color("#0d5c3e"))


func _build_gate_arm(n: Node3D, at: Vector3, up: bool) -> void:
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.28, 1.05, 0.28)
	post.mesh = pm
	post.position = Vector3(at.x, at.y - 0.45, at.z)
	post.material_override = _mat("yellow")
	n.add_child(post)
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(3.4, 0.1, 0.08)
	arm.mesh = am
	arm.material_override = _mat("red_barrier")
	var pivot := Node3D.new()
	pivot.position = at
	pivot.rotation.z = deg_to_rad(52.0 if up else 0.0)
	arm.position = Vector3(1.7, 0.0, 0.0)
	pivot.add_child(arm)
	n.add_child(pivot)


func _add_lamp_post(n: Node3D, at: Vector3, h: float) -> void:
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.1
	cm.height = h
	pole.mesh = cm
	pole.position = at + Vector3(0, h * 0.5, 0)
	pole.material_override = _mat("dark_iron")
	n.add_child(pole)
	var bulb := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.42, 0.1, 0.26)
	bulb.mesh = bm
	bulb.position = at + Vector3(0, h + 0.05, 0)
	bulb.material_override = _mat("glow")
	n.add_child(bulb)


func _sign_board(n: Node3D, txt: String, at: Vector3, yaw: float, bg: Color) -> void:
	var l := Label3D.new()
	l.text = txt
	l.font_size = 72
	l.pixel_size = 0.0085
	l.outline_size = 6
	l.position = at
	l.rotation.y = yaw
	l.double_sided = false
	n.add_child(l)
	PropFactory.board(l, bg)


func _queue_car(n: Node3D, body: StaticBody3D, car_instances: Dictionary, local_pos: Vector3, local_yaw: float, rng: RandomNumberGenerator) -> void:
	var v_i := rng.randi() % 4
	var xform := n.transform * Transform3D(Basis(Vector3.UP, local_yaw), local_pos)
	if not car_instances.has(v_i):
		car_instances[v_i] = []
	car_instances[v_i].append(xform)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.86, 1.4, 4.3)
	cs.shape = bx
	cs.transform = Transform3D(Basis(Vector3.UP, local_yaw), local_pos + Vector3(0, 0.72, 0))
	body.add_child(cs)


func _commit_parked_cars(root: Node3D, car_instances: Dictionary) -> void:
	for v_i in car_instances:
		var list: Array = car_instances[v_i]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = StreetKit.mesh("car%d" % int(v_i))
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i] as Transform3D)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_end = 180.0
		root.add_child(mmi)


func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _commit_st(n: Node3D, st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if mi.mesh != null and mi.mesh.get_surface_count() > 0:
		mi.material_override = mat
		n.add_child(mi)


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var cr := (b - a).cross(c - a)
	if cr.length_squared() < 1e-6:
		return
	var pts := [a, b, c, d] if cr.y <= 0.0 else [a, d, c, b]
	for k in [0, 1, 2, 0, 2, 3]:
		var v: Vector3 = pts[k]
		st.set_uv(Vector2(v.x, v.z) * 0.15)
		st.add_vertex(v)


func _add_box_faces(st: SurfaceTool, faces: PackedVector3Array, size: Vector3, center: Vector3) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var c := center
	var p := [
		c + Vector3(-hx, -hy, -hz), c + Vector3(hx, -hy, -hz), c + Vector3(hx, -hy, hz), c + Vector3(-hx, -hy, hz),
		c + Vector3(-hx, hy, -hz),  c + Vector3(hx, hy, -hz),  c + Vector3(hx, hy, hz),  c + Vector3(-hx, hy, hz),
	]
	var quads := [
		[p[4], p[5], p[6], p[7]], # +Y top
		[p[3], p[2], p[1], p[0]], # -Y bottom
		[p[7], p[6], p[2], p[3]], # +Z front
		[p[5], p[4], p[0], p[1]], # -Z back
		[p[6], p[5], p[1], p[2]], # +X right
		[p[4], p[7], p[3], p[0]], # -X left
	]
	for q: Array in quads:
		for k in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = q[k]
			st.set_uv(Vector2(v.x + v.z, v.y) * 0.2)
			st.add_vertex(v)
			faces.append(v)


func _add_ramp_faces(st: SurfaceTool, faces: PackedVector3Array, from_p: Vector3, to_p: Vector3, w: float) -> void:
	var fwd := (to_p - from_p) * Vector3(1, 0, 1)
	if fwd.length_squared() < 1e-4:
		return
	var right := fwd.normalized().cross(Vector3.UP).normalized() * (w * 0.5)
	var t := Vector3(0, -0.22, 0)
	var a0 := from_p - right
	var a1 := from_p + right
	var b0 := to_p - right
	var b1 := to_p + right
	var quads := [
		[a0, b0, b1, a1],         # cara superior CW hacia arriba
		[a1 + t, b1 + t, b0 + t, a0 + t],
		[a0, a0 + t, b0 + t, b0],
		[b1, b1 + t, a1 + t, a1],
	]
	for q: Array in quads:
		for k in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = q[k]
			st.set_uv(Vector2(v.x, v.z) * 0.15)
			st.add_vertex(v)
			faces.append(v)


static func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m: Material
	match key:
		"asphalt":
			m = CityDetail.asphalt()
		"plaza":
			m = SidewalkBuilder.material(SidewalkBuilder.Kind.GRANITE)
		"concrete":
			m = CityDetail.flat(Color("#9fa3a8"), 0.88)
		"metal":
			m = CityDetail.flat(Color("#54606b"), 0.4, 0.7)
		"fence":
			var fm := CityDetail.flat(Color("#4c5660"), 0.5, 0.6)
			fm.cull_mode = BaseMaterial3D.CULL_DISABLED
			m = fm
		"white":
			var wm := CityDetail.flat(Color("#ecece6"), 0.75)
			wm.cull_mode = BaseMaterial3D.CULL_DISABLED
			m = wm
		"blue":
			var bm := CityDetail.flat(Color("#1f74d4"), 0.7)
			bm.cull_mode = BaseMaterial3D.CULL_DISABLED
			m = bm
		"yellow":
			m = CityDetail.flat(Color("#e6a91c"), 0.4, 0.2)
		"red_barrier":
			m = CityDetail.flat(Color("#d93629"), 0.45, 0.2)
		"dark_iron":
			m = CityDetail.flat(Color("#2d3136"), 0.45, 0.75)
		"glow":
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color("#fff3cf")
			gm.emission_enabled = true
			gm.emission = Color("#ffe5a3")
			gm.emission_energy_multiplier = 1.6
			m = gm
		_:
			m = CityDetail.flat(Color("#888888"), 0.8)
	_mats[key] = m
	return m
