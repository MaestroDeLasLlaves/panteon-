class_name ProceduralArchitectAI
extends RefCounted
## Arquitecta procedural determinista. Dos trabajos: el plano orgánico de cada población (plaza
## irregular, calles radiales curvas, anillos ondulados y manzanas trapezoidales) y los edificios sobre
## cualquier huella (L, chaflán, trapecio), con tejado, cornisas, balcones y colisión convexa.

const FH := 3.1
const MARGIN := 0.75   # igual que en facade.gdshader
## plaza, paso entre anillos, semiancho avenida/radial/anillo, acera, arco objetivo, radiales extra
const PLANS := {
	"village": {"r0": 25.0, "step": 36.0, "axis": 6.5, "radial": 3.5, "ring": 3.5, "walk": 1.5, "arc": 46.0, "extra": 1},
	"town": {"r0": 52.0, "step": 58.0, "axis": 10.0, "radial": 5.5, "ring": 5.0, "walk": 2.0, "arc": 72.0, "extra": 2},
	"metro": {"r0": 66.0, "step": 72.0, "axis": 10.5, "radial": 6.0, "ring": 6.0, "walk": 2.3, "arc": 86.0, "extra": 2},
}

static var _plans := {}
static var _plans_mutex := Mutex.new()
static var director: SettlementDirector   # para conocer el barrio de cada sector
static var _mats := {}
static var _meshes := {}


static func clear_cache() -> void:
	_plans_mutex.lock()
	_plans.clear()
	_plans_mutex.unlock()

var rng := RandomNumberGenerator.new()
var _walls: SurfaceTool
var _roofs: SurfaceTool
var _parts := {}       # pieza -> [[Transform3D, Color]]
var _shapes: Array = []
var _any_wall := false
var _any_roof := false


# ================================================================ plano urbano
## Plano de una población (se calcula una vez). Las cuatro avenidas la parten en cuadrantes; cada uno
## se trocea en franjas (calles largas, algo inclinadas) y cada franja en manzanas de largos muy
## distintos, con cortes sesgados que no coinciden con los de al lado (cruces en T). El conjunto se
## ondula con una deformación suave y el contorno es irregular: ni cuadrado ni circular.
## Tamaño de manzana por barrio: largo, fondo y semiancho de sus calles.
const GRAIN := {
	"historico": [34.0, 25.0, 3.0], "centro": [58.0, 40.0, 4.5], "financiero": [76.0, 54.0, 6.0],
	"residencial": [92.0, 42.0, 5.0], "obrero": [78.0, 38.0, 4.5], "poligono": [130.0, 68.0, 6.0],
	"puerto": [118.0, 60.0, 6.0], "": [46.0, 29.0, 3.5],
}
const QUADS := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]


static func layout(d: Dictionary) -> Dictionary:
	_plans_mutex.lock()
	var cached = _plans.get(d.cell)
	_plans_mutex.unlock()
	if cached != null:
		return cached
	var cfg: Dictionary = PLANS[d.type]
	var r := RandomNumberGenerator.new()
	var gseed: int = director.gen.seed_ if director != null and director.gen != null else 13
	r.seed = hash(d.cell) * 977 + gseed
	var limit := float(d.radius) + 4.0
	var stretch := Vector2(1.0, r.randf_range(0.66, 0.9))   # casi todas las ciudades son alargadas
	if r.randf() < 0.5:
		stretch = Vector2(stretch.y, stretch.x)
	var plan := {"cfg": cfg, "wob": [0.0, 0.0, 0.0], "blocks": [], "gaps": [], "sectors": [], "cell": d.cell, "type": d.type,
		"centre": Vector2(d.pos.x, d.pos.z), "radius": float(cfg.r0),
		"warp": [r.randf_range(6.0, 15.0), r.randf_range(0.011, 0.022), r.randf() * TAU, r.randf_range(0.011, 0.022), r.randf() * TAU],
		"rim": [r.randf() * TAU, r.randf() * TAU]}
	var axis := float(cfg.axis)
	var hole := float(cfg.r0) + float(cfg.ring)   # la plaza
	for q in 4:
		var sign_: Vector2 = QUADS[q]
		var swap := r.randf() < 0.5
		var outer := float(cfg.r0)
		var b0 := axis
		var m0 := 0.0
		var k := 0
		while b0 < limit - 16.0 and k < 24:
			var probe := Vector2(b0 + 20.0, limit * 0.3) if swap else Vector2(limit * 0.3, b0 + 20.0)
			var g: Array = GRAIN[_district(d, probe * sign_)]
			var depth := float(g[1]) * r.randf_range(0.72, 1.4)
			var lane := float(g[2])
			# el borde de fuera se inclina un poco: franjas en cuña, nunca paralelas perfectas
			var m1 := clampf(r.randf_range(-0.075, 0.075), m0 - (depth - 19.0) / limit, m0 + depth * 0.6 / limit)
			var c0 := axis
			var skew0 := 0.0
			var j := 0
			while c0 < limit - 18.0 and j < 40:
				var mid_b := b0 + depth * 0.5
				var at := Vector2(mid_b, c0 + 30.0) if swap else Vector2(c0 + 30.0, mid_b)
				var gg: Array = GRAIN[_district(d, at * sign_)]
				var length := float(gg[0]) * r.randf_range(0.5, 1.6)
				if r.randf() < 0.13:
					length *= 1.9   # tramo largo sin bocacalles
				var c1 := c0 + length
				var skew1 := r.randf_range(-7.0, 7.0) if r.randf() < 0.55 else 0.0
				var half := float(gg[2])
				var block := {"k": k, "swap": swap, "q": q, "s0": c0 - skew0, "t0": c0 + skew0, "s1": c1 - skew1, "t1": c1 + skew1,
					"b0": b0, "m0": m0, "b1": b0 + depth, "m1": m1, "hole": hole, "hw0": axis if j == 0 else half,
					"hw1": half, "ring": lane, "id": Vector3i(q, k, j)}
				c0 = c1 + half * 2.0
				skew0 = skew1
				j += 1
				# recorte contra el contorno irregular del municipio
				var fits := false
				for attempt in 12:
					fits = _inside(plan, block, limit, stretch)
					if fits or float(block.s1) - float(block.s0) < 28.0:
						break
					block.s1 = float(block.s1) - 10.0
					block.t1 = float(block.t1) - 10.0
				if not fits:
					continue
				block.mid = point(plan, block, 0.5, 0.5)
				block.w = point(plan, block, 0.0, 0.5).distance_to(point(plan, block, 1.0, 0.5))
				block.h = point(plan, block, 0.5, 0.0).distance_to(point(plan, block, 0.5, 1.0))
				if block.w < 17.0 or block.h < 15.0:
					continue
				if r.randf() < 0.11:
					plan.gaps.append(block)   # plaza arbolada, parque o mirador de barrio
				else:
					var bkey := _district(d, block.mid - (plan.centre as Vector2))
					block.park = (bkey == "residencial" and r.randf() < 0.16) or (bkey == "obrero" and r.randf() < 0.14) or (bkey in ["centro", "financiero"] and r.randf() < 0.10)
					plan.blocks.append(block)
				for corner in [Vector2(0, 0), Vector2(1, 1), Vector2(1, 0), Vector2(0, 1)]:
					var rel := point(plan, block, corner.x, corner.y) - (plan.centre as Vector2)
					outer = maxf(outer, maxf(absf(rel.x), absf(rel.y)))
			b0 = b0 + depth + lane * 2.0
			m0 = m1
			k += 1
		plan.sectors.append({"a": TAU * q / 4.0, "span": TAU / 4.0, "outer": outer})
		plan.radius = maxf(plan.radius, outer)
	var grid := {}
	var max_ring := {0: -1, 1: -1, 2: -1, 3: -1}
	var axis_reach := [0.0, 0.0, 0.0, 0.0]
	for blk: Dictionary in plan.blocks + plan.gaps:
		var q_id := int(blk.q)
		var k_id := int(blk.k)
		if k_id > int(max_ring[q_id]):
			max_ring[q_id] = k_id
		for c_pt in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var rel := point(plan, blk, c_pt.x, c_pt.y) - (plan.centre as Vector2)
			for ax_i in 4:
				var ax_v := Vector2.from_angle(TAU * ax_i / 4.0)
				var along := rel.dot(ax_v)
				var perp := absf(rel.dot(ax_v.orthogonal()))
				if along > 0.0 and perp < float(cfg.axis) + 18.0:
					axis_reach[ax_i] = maxf(axis_reach[ax_i], along)
	for blk: Dictionary in plan.blocks:
		var du := (maxf(float(blk.hw0), float(blk.hw1)) + 1.5) / float(blk.w)
		var dv := (float(blk.ring) + 1.5) / float(blk.h)
		var poly := PackedVector2Array([
			point(plan, blk, -du, -dv), point(plan, blk, 1.0 + du, -dv),
			point(plan, blk, 1.0 + du, 1.0 + dv), point(plan, blk, -du, 1.0 + dv)])
		var rect := Rect2(poly[0], Vector2.ZERO)
		for pt in poly:
			rect = rect.expand(pt)
		var entry := {"poly": poly, "rect": rect, "park": bool(blk.get("park", false))}
		for gx in range(floori(rect.position.x / 64.0), floori(rect.end.x / 64.0) + 1):
			for gz in range(floori(rect.position.y / 64.0), floori(rect.end.y / 64.0) + 1):
				var gk := Vector2i(gx, gz)
				if not grid.has(gk):
					grid[gk] = []
				grid[gk].append(entry)
	for blk: Dictionary in plan.blocks + plan.gaps:
		blk["outer_edge"] = int(blk.k) >= int(max_ring[int(blk.q)])
	plan["axis_reach"] = axis_reach
	plan.block_grid = grid
	_plans_mutex.lock()
	if not _plans.has(d.cell):
		_plans[d.cell] = plan
	else:
		plan = _plans[d.cell]
	_plans_mutex.unlock()
	return plan


static func is_built_at(d: Dictionary, x: float, z: float) -> bool:
	if not String(d.type) in ["village", "town", "metro"]:
		return false
	var plan := layout(d)
	var rel := Vector2(x, z) - (plan.centre as Vector2)
	var ax := float(plan.cfg.axis) + 2.5
	if absf(rel.x) < ax or absf(rel.y) < ax:
		return true
	var p2 := Vector2(x, z)
	for entry: Dictionary in (plan.block_grid as Dictionary).get(Vector2i(floori(x / 64.0), floori(z / 64.0)), []):
		if (entry.rect as Rect2).has_point(p2) and Geometry2D.is_point_in_polygon(p2, entry.poly):
			return true
	return false


static func _district(d: Dictionary, local: Vector2) -> String:
	if director != null:
		return director.district_key(d, local.x, local.y)
	return ""


static func _inside(plan: Dictionary, block: Dictionary, limit: float, stretch: Vector2) -> bool:
	for corner in [Vector2(0, 0), Vector2(1, 1), Vector2(1, 0), Vector2(0, 1)]:
		var rel := point(plan, block, corner.x, corner.y) - (plan.centre as Vector2)
		if rel.length() > limit:
			return false
		var a := atan2(rel.y, rel.x)
		var reach := (0.95 if plan.type == "village" else 0.86) + 0.1 * sin(a * 3.0 + plan.rim[0]) + 0.07 * sin(a * 5.0 + plan.rim[1])
		if (rel / stretch).length() > limit * reach * 1.08:
			return false
	return true


## Punto de una manzana: u a lo largo de su franja, v desde la calle interior a la exterior.
static func point(plan: Dictionary, block: Dictionary, u: float, v: float) -> Vector2:
	var a := lerpf(lerpf(block.s0, block.t0, v), lerpf(block.s1, block.t1, v), u)
	var b := lerpf(float(block.b0) + float(block.m0) * a, float(block.b1) + float(block.m1) * a, v)
	var hole: float = block.hole
	if b < hole:   # las manzanas que asoman a la plaza se curvan con ella
		a = maxf(a, sqrt(hole * hole - b * b) + u * 16.0)
	var p: Vector2 = (Vector2(b, a) if block.swap else Vector2(a, b)) * (QUADS[block.q] as Vector2)
	if plan.has("round"):   # centro inicial: las manzanas de las esquinas siguen la curva del anillo
		var off := p.abs() - Vector2(85, 85)
		if off.x > 0.0 and off.y > 0.0 and off.length() > 13.0:
			p = (Vector2(85, 85) + off.normalized() * 13.0) * p.sign()
	var w: Array = plan.warp
	return plan.centre + p + Vector2(sin(p.y * w[1] + w[2]) * smoothstep(0.0, 75.0, absf(p.x)), sin(p.x * w[3] + w[4]) * smoothstep(0.0, 75.0, absf(p.y))) * float(w[0])

## Cuadrilátero interior de una manzana entre fracciones (con la curvatura del anillo).
static func quad(plan: Dictionary, block: Dictionary, u0: float, u1: float, v0: float, v1: float) -> PackedVector2Array:
	return PackedVector2Array([point(plan, block, u0, v0), point(plan, block, u1, v0), point(plan, block, u1, v1), point(plan, block, u0, v1)])


# ================================================================ geometría de edificios
static func _facade_mat() -> ShaderMaterial:
	if not _mats.has("f"):
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/world/facade.gdshader")
		_mats.f = m
	return _mats.f


static func colored_mat() -> ShaderMaterial:
	if not _mats.has("c"):
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/world/vcolor.gdshader")
		_mats.c = m
	return _mats.c


func begin(seed_: int) -> void:
	rng.seed = seed_
	_walls = SurfaceTool.new()
	_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	_roofs = SurfaceTool.new()
	_roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
	_parts = {}
	_shapes = []
	_any_wall = false
	_any_roof = false


static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return s


func _wall_quad(a: Vector2, b: Vector2, y0: float, y1: float, v0: float, style: float, color: Color) -> void:
	var t := b - a
	var length := t.length()
	if length < 0.05:
		return
	var n := Vector3(-t.y, 0, t.x).normalized()
	var p := [Vector3(a.x, y0, a.y), Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(b.x, y0, b.y)]
	var uv := [Vector2(0, v0), Vector2(0, v0 + y1 - y0), Vector2(length, v0 + y1 - y0), Vector2(length, v0)]
	for i in [0, 1, 2, 0, 2, 3]:
		_walls.set_normal(n)
		_walls.set_color(color)
		_walls.set_uv(uv[i])
		_walls.set_uv2(Vector2(length, style))
		_walls.add_vertex(p[i])
	_any_wall = true


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color, tiles: float) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.y < 0.0:
		var tmp := b
		b = c
		c = tmp
		n = -n
	for p: Vector3 in [a, b, c]:
		_roofs.set_normal(n)
		var col := color
		if tiles > 0.0:  # tejas: hiladas de tono alterno según la altura
			col = color.darkened(0.04) if int(p.y * 7.0) % 2 == 0 else color
		_roofs.set_color(col)
		_roofs.add_vertex(p)
	_any_roof = true


func part(name_: String, t: Transform3D, color: Color = Color.WHITE) -> void:
	if not _parts.has(name_):
		_parts[name_] = []
	_parts[name_].append([t, color])


## Levanta un edificio sobre `fp` (x, z). opts: front (Vector2, fachada principal), balconies, pipes,
## shops_name, roof ("flat", "hip", "none"), roof_color, parapet, solid.
func building(fp: PackedVector2Array, y: float, floors: int, color: Color, style: int, opts: Dictionary = {}) -> float:
	var poly := fp.duplicate()
	if _area(poly) > 0.0:
		poly.reverse()
	var h := floors * FH + 0.35
	var min_y: float = float(opts.get("min_y", y))
	var skirt_y: float = minf(y, min_y - 1.2) if min_y < y - 0.05 else y
	var plinth_col := color.darkened(0.45)
	plinth_col.a = 0.0
	var tone := color
	tone.a = float(rng.randi() % 250) / 255.0
	var front: Vector2 = opts.get("front", Vector2.ZERO)
	var balconies: bool = opts.get("balconies", false)
	var count := poly.size()
	# portal: en el tramo de fachada más largo que mira a la calle, a pie de acera
	var door_edge := -1
	if front != Vector2.ZERO and opts.get("solid", true) and opts.get("door", true):
		var longest := 2.6
		for i in count:
			var e := poly[(i + 1) % count] - poly[i]
			if Vector2(-e.y, e.x).normalized().dot(front) > 0.75 and e.length() > longest:
				longest = e.length()
				door_edge = i
	for i in count:
		var a := poly[i]
		var b := poly[(i + 1) % count]
		var t := b - a
		var n := Vector2(-t.y, t.x).normalized()
		var faces_front := front != Vector2.ZERO and n.dot(front) > 0.75
		if skirt_y < y - 0.02:
			_wall_quad(a, b, skirt_y, y + 0.02, 0.0, 4.0, plinth_col)
		_wall_quad(a, b, y, y + h, 0.0, style + (0.5 if balconies and faces_front else 0.0), tone)
		if faces_front:
			_details(a, b, n, y, floors, style, balconies, color, String(opts.get("zone", "")))
			_extras(a, b, n, y, floors, style, i == door_edge, color, String(opts.get("zone", "")))
		if i == door_edge:
			var along: float = 0.5 if t.length() < 7.0 else float([0.32, 0.5, 0.68][rng.randi() % 3])
			var mid: Vector2 = a + t * along + n * 0.02
			var basis_ := Basis(Vector3(t.x, 0, t.y).normalized(), Vector3.UP, Vector3(n.x, 0, n.y))
			var at_door := Transform3D(basis_, Vector3(mid.x, y, mid.y))
			part("doorframe", at_door, Color("#d8d2c4") if style != 6 else Color("#2c2f34"))
			part("door", at_door, [Color("#5a3b26"), Color("#2f4a3a"), Color("#263447"), Color("#6b2a24"), Color("#3a3d42")][rng.randi() % 5])
		if opts.get("pipes", false) and faces_front and t.length() > 5.0:
			var at := a + t.normalized() * 0.42 + n * 0.09
			part("pipe", Transform3D(Basis().scaled(Vector3(1, h, 1)), Vector3(at.x, y, at.y)), Color("#5c6066"))
	var roof: String = opts.get("roof", "flat")
	var roof_color: Color = opts.get("roof_color", Color("#77736c"))
	if roof == "hip" and poly.size() == 4:
		_hip_roof(poly, y + h, roof_color)
	elif roof != "none":
		_flat_roof(poly, y + h, color, roof_color, opts.get("parapet", true))
	if opts.get("solid", true):
		for piece in Geometry2D.decompose_polygon_in_convex(poly):
			var pts := PackedVector3Array()
			for p in piece:
				pts.append(Vector3(p.x, skirt_y, p.y))
				pts.append(Vector3(p.x, y + h, p.y))
			var shape := ConvexPolygonShape3D.new()
			shape.points = pts
			_shapes.append(shape)
	return h


func _flat_roof(poly: PackedVector2Array, top: float, wall: Color, floor_color: Color, parapet: bool) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	for i in range(0, idx.size(), 3):
		var v := []
		for k in 3:
			var p := poly[idx[i + k]]
			v.append(Vector3(p.x, top + 0.02, p.y))
		_tri(v[0], v[1], v[2], floor_color, 0.0)
	if not parapet:
		return
	var stone := wall.lightened(0.22)
	stone.a = 0.0
	# cornisa volada y antepecho
	var outer := Geometry2D.offset_polygon(poly, 0.28)
	if outer.size() > 0:
		var o: PackedVector2Array = outer[0]
		if _area(o) > 0.0:
			o.reverse()
		for i in o.size():
			_wall_quad(o[i], o[(i + 1) % o.size()], top - 0.28, top + 0.02, 0.0, 4.0, stone)
		var oi := Geometry2D.triangulate_polygon(o)
		for i in range(0, oi.size(), 3):
			_tri(Vector3(o[oi[i]].x, top, o[oi[i]].y), Vector3(o[oi[i + 1]].x, top, o[oi[i + 1]].y),
				Vector3(o[oi[i + 2]].x, top, o[oi[i + 2]].y), stone, 0.0)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		_wall_quad(a, b, top, top + 0.85, 0.0, 4.0, stone)
		_wall_quad(b, a, top, top + 0.85, 0.0, 4.0, stone)  # cara interior
	# casetón, chimeneas y aire acondicionado
	var c := Vector2.ZERO
	for p in poly:
		c += p
	c /= poly.size()
	if rng.randf() < 0.65:
		var s := rng.randf_range(1.4, 2.6)
		var box := PackedVector2Array([c + Vector2(-s, -s), c + Vector2(-s, s), c + Vector2(s, s), c + Vector2(s, -s)])
		if _area(box) > 0.0:
			box.reverse()
		for i in 4:
			_wall_quad(box[i], box[(i + 1) % 4], top, top + 2.3, 0.0, 4.0, stone)
		_flat_roof(box, top + 2.3, wall, floor_color, false)
	for k in rng.randi_range(0, 3):
		var at := c.lerp(poly[rng.randi() % poly.size()], rng.randf_range(0.35, 0.75))
		part("ac", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(at.x, top + 0.3, at.y)), Color("#c9ccd0"))


## Tejado a cuatro aguas sobre un cuadrilátero: cumbrera entre los dos lados cortos.
func _hip_roof(poly: PackedVector2Array, top: float, color: Color) -> void:
	var eaves := poly.duplicate()
	var c := (poly[0] + poly[1] + poly[2] + poly[3]) * 0.25
	for i in 4:
		eaves[i] = poly[i] + (poly[i] - c).normalized() * 0.55
	var shift := 0 if eaves[0].distance_to(eaves[1]) + eaves[2].distance_to(eaves[3]) <= eaves[1].distance_to(eaves[2]) + eaves[3].distance_to(eaves[0]) else 1
	var p := []
	for i in 4:
		p.append(eaves[(i + shift) % 4])
	var m0: Vector2 = (p[0] + p[1]) * 0.5
	var m1: Vector2 = (p[2] + p[3]) * 0.5
	var short: float = p[0].distance_to(p[1])
	var rise := clampf(short * 0.27, 1.0, 3.6)
	var inset := clampf(short * 0.45 / maxf(1.0, m0.distance_to(m1)), 0.05, 0.45)
	var r0 := m0.lerp(m1, inset)
	var r1 := m1.lerp(m0, inset)
	var v := func(q: Vector2, up: float) -> Vector3:
		return Vector3(q.x, top + up, q.y)
	_tri(v.call(p[0], 0.0), v.call(p[1], 0.0), v.call(r0, rise), color, 1.0)
	_tri(v.call(p[2], 0.0), v.call(p[3], 0.0), v.call(r1, rise), color, 1.0)
	for side in [[p[1], p[2], r1, r0], [p[3], p[0], r0, r1]]:
		_tri(v.call(side[0], 0.0), v.call(side[1], 0.0), v.call(side[2], rise), color, 1.0)
		_tri(v.call(side[0], 0.0), v.call(side[2], rise), v.call(side[3], rise), color, 1.0)
	# alero visto por debajo
	for i in [[0, 1, 2], [0, 2, 3]]:
		_roofs.set_normal(Vector3.DOWN)
		for k in [i[0], i[2], i[1]]:
			_roofs.set_color(color.darkened(0.45))
			_roofs.set_normal(Vector3.DOWN)
			_roofs.add_vertex(Vector3(p[k].x, top - 0.02, p[k].y))


## Balcones, aparatos de aire y toldos, colocados con el mismo reparto que usa el shader.
func _details(a: Vector2, b: Vector2, n: Vector2, y: float, floors: int, style: int, balconies: bool, wall: Color, zone: String = "") -> void:
	var t := b - a
	var length := t.length()
	var dir_ := t / length
	var basis := Basis(Vector3(dir_.x, 0, dir_.y), Vector3.UP, Vector3(n.x, 0, n.y))
	var module := 1.55 if style == 1 else (6.0 if style == 2 else (2.5 if style == 3 else 3.0))
	var count := int(floorf((length - 2.0 * MARGIN) / module))
	var off := (length - count * module) * 0.5
	var at := func(u: float, up: float, out: float) -> Vector3:
		var p := a + dir_ * u + n * out
		return Vector3(p.x, y + up, p.y)
	if count >= 1 and style in [0, 3, 5, 6]:
		for f in range(1, floors):
			for i in count:
				var u := off + (i + 0.5) * module
				if balconies and count >= 2 and i % 2 == 1:
					part("balcony", Transform3D(basis, at.call(u, f * FH + 0.12, 0.0)), Color("#3a3d42"))
				elif rng.randf() < 0.09:
					part("ac", Transform3D(basis, at.call(u + 0.7, f * FH + 0.55, 0.2)), Color("#d8dade"))
	if style == 6:
		var shops := int(floorf((length - 2.0 * MARGIN) / 3.5))
		var start := (length - shops * 3.5) * 0.5
		var cloth: Color = [Color("#8c2f2a"), Color("#1f4d6b"), Color("#2e5e3a"), Color("#c99a2e"), Color("#444a55")][rng.randi() % 5]
		# cada local recibe el negocio que encaja en el barrio, o queda cerrado con su cartel
		var names := ShopSigns.choose(zone, maxi(0, shops), rng)
		for i in names.size():
			var u := start + (i + 0.5) * 3.5
			var closed: bool = ShopSigns.CLOSED.has(names[i])
			part("sign", Transform3D(basis, at.call(u, 2.9, 0.07)), Color(ShopSigns.index_of(names[i]), 0, 0, 1))
			part("signbox", Transform3D(basis, at.call(u, 2.9, 0.0)), Color("#2a2c30"))
			if closed:   # persiana bajada y cartel pegado
				part("shutter", Transform3D(basis, at.call(u, 0.0, 0.0)), Color("#8d9095").darkened(rng.randf() * 0.35))
				part("sign", Transform3D(basis.scaled_local(Vector3(0.62, 0.9, 1.0)), at.call(u, 1.55, 0.1)), Color(ShopSigns.index_of(names[i]), 0, 0, 1))
			elif rng.randf() < 0.5:
				part("awning", Transform3D(basis, at.call(u, 2.62, 0.0)), cloth)


## Variedad de casas: zócalos, cocheras, jardineras con flores en las ventanas.
func _extras(a: Vector2, b: Vector2, n: Vector2, y: float, floors: int, style: int, has_door: bool, wall: Color, zone: String) -> void:
	var t := b - a
	var length := t.length()
	if style == 6 or length < 4.0:
		return
	var dir_ := t / length
	var basis := Basis(Vector3(dir_.x, 0, dir_.y), Vector3.UP, Vector3(n.x, 0, n.y))
	var at := func(u: float, up: float, out: float) -> Vector3:
		var p := a + dir_ * u + n * out
		return Vector3(p.x, y + up, p.y)
	var low: bool = zone == "" or zone == "historico"
	if low or rng.randf() < 0.35:
		var tint: Color = [wall.darkened(0.35), Color("#7b6a58"), Color("#8a8d90"), Color("#9c5a3c")][rng.randi() % 4]
		part("plinth", Transform3D(basis.scaled_local(Vector3(length, 1, 1)), at.call(length * 0.5, 0.0, 0.0)), tint)
	if (zone == "" or zone == "residencial" or zone == "obrero") and length > 9.0 and rng.randf() < 0.4:
		var u := length * (0.14 if rng.randf() < 0.5 else 0.86) if has_door else length * 0.5
		if u > 1.6 and u < length - 1.6:
			part("garage", Transform3D(basis, at.call(u, 0.0, 0.0)), [Color("#6b4a30"), Color("#5c6268"), Color("#e8e4da"), Color("#2f4a3a")][rng.randi() % 4])
	if low or rng.randf() < 0.15:
		var module := 2.5 if style == 3 else 3.0
		var count := int(floorf((length - 2.0 * MARGIN) / module))
		var off := (length - count * module) * 0.5
		for f in range(1, floors):
			for i in count:
				if rng.randf() < 0.3:
					part("flowerbox", Transform3D(basis, at.call(off + (i + 0.5) * module, f * FH + 0.82, 0.0)),
						[Color("#d8433a"), Color("#e86aa0"), Color("#f0c232"), Color("#e9e4f2")][rng.randi() % 4])


# ---------------------------------------------------------------- piezas repetidas
static func _box_into(st: SurfaceTool, size: Vector3, at: Vector3, color: Color = Color.WHITE, basis := Basis()) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)]]
	for f in faces:
		var n: Vector3 = f[0]
		var r: Vector3 = f[1]
		var up: Vector3 = f[2]
		var c := n * (n.abs().dot(h))
		var x := r * (r.abs().dot(h))
		var z := up * (up.abs().dot(h))
		for p: Vector3 in [c - x - z, c - x + z, c + x + z, c - x - z, c + x + z, c + x - z]:
			st.set_normal(basis * n)
			st.set_color(color)
			st.add_vertex(at + basis * p)


static func part_mesh(name_: String) -> Mesh:
	if _meshes.has(name_):
		return _meshes[name_]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match name_:
		"sign":
			return ShopSigns.mesh()
		"signbox":
			_box_into(st, Vector3(3.2, 0.52, 0.11), Vector3(0, 0, 0.0))
		"shutter":
			for k in 17:
				_box_into(st, Vector3(3.14, 0.145, 0.09 if k % 2 == 0 else 0.07), Vector3(0, 0.08 + k * 0.152, 0.03), Color.WHITE if k % 2 == 0 else Color(0.82, 0.82, 0.82))
		"plinth":
			_box_into(st, Vector3(1.0, 0.95, 0.09), Vector3(0, 0.475, 0.0))
		"garage":
			for k in 8:
				_box_into(st, Vector3(2.6, 0.29, 0.14 if k % 2 == 0 else 0.12), Vector3(0, 0.15 + k * 0.3, 0.03))
			_box_into(st, Vector3(2.9, 0.16, 0.18), Vector3(0, 2.52, 0.04), Color(1.5, 1.5, 1.5))
		"flowerbox":
			_box_into(st, Vector3(1.0, 0.16, 0.2), Vector3(0, 0, 0.12), Color(0.35, 0.3, 0.28))
			for k in 7:
				_box_into(st, Vector3(0.13, 0.13, 0.13), Vector3(-0.39 + k * 0.13, 0.13, 0.13 + (k % 2) * 0.04), Color.WHITE if k % 3 != 1 else Color(0.35, 0.8, 0.3))
		"doorframe":  # jambas, dintel, visera y peldaño
			for side in [-0.66, 0.66]:
				_box_into(st, Vector3(0.14, 2.5, 0.14), Vector3(side, 1.25, 0.05))
			_box_into(st, Vector3(1.46, 0.16, 0.14), Vector3(0, 2.56, 0.05))
			_box_into(st, Vector3(1.8, 0.09, 0.55), Vector3(0, 2.78, 0.26), Color(0.7, 0.7, 0.72))
			_box_into(st, Vector3(1.6, 0.1, 0.5), Vector3(0, 0.05, 0.27), Color(0.75, 0.74, 0.72))
		"door":  # dos hojas con cuarterones, cristal y tirador
			_box_into(st, Vector3(1.18, 2.4, 0.07), Vector3(0, 1.22, 0.04))
			for side in [-0.3, 0.3]:
				_box_into(st, Vector3(0.4, 0.75, 0.02), Vector3(side, 0.6, 0.085), Color(0.72, 0.72, 0.72))
				_box_into(st, Vector3(0.4, 0.95, 0.02), Vector3(side, 1.68, 0.085), Color(1.7, 2.2, 2.6))
				_box_into(st, Vector3(0.05, 0.2, 0.06), Vector3(side * 0.22, 1.1, 0.1), Color(5.0, 4.6, 3.4))
		"balcony":  # losa, barandilla y barrotes
			_box_into(st, Vector3(2.0, 0.12, 0.85), Vector3(0, -0.06, 0.42), Color(2.4, 2.3, 2.15))
			_box_into(st, Vector3(2.0, 0.06, 0.05), Vector3(0, 1.0, 0.82))
			for side in [-0.98, 0.98]:
				_box_into(st, Vector3(0.05, 0.06, 0.82), Vector3(side, 1.0, 0.41))
				_box_into(st, Vector3(0.04, 1.0, 0.04), Vector3(side, 0.5, 0.82))
				_box_into(st, Vector3(0.03, 1.0, 0.03), Vector3(side, 0.5, 0.42))
			for i in 11:
				_box_into(st, Vector3(0.022, 0.98, 0.022), Vector3(-0.9 + i * 0.18, 0.49, 0.82))
		"ac":
			_box_into(st, Vector3(0.8, 0.55, 0.32), Vector3(0, 0, 0))
			_box_into(st, Vector3(0.36, 0.36, 0.02), Vector3(0.14, 0, 0.17), Color(0.25, 0.25, 0.27))
		"pipe":
			_box_into(st, Vector3(0.1, 1.0, 0.1), Vector3(0, 0.5, 0))
		"awning":
			_box_into(st, Vector3(3.0, 0.05, 1.25), Vector3(0, -0.2, 0.6), Color.WHITE, Basis(Vector3.RIGHT, 0.34))
			_box_into(st, Vector3(3.0, 0.22, 0.03), Vector3(0, -0.52, 1.18), Color(0.8, 0.8, 0.8))
	var m := st.commit()
	m.surface_set_material(0, colored_mat())
	_meshes[name_] = m
	return m


## Vuelca lo construido: dos mallas, piezas en MultiMesh y colisiones en `body`.
func commit(parent: Node3D, body: StaticBody3D) -> void:
	if _any_wall:
		var mi := MeshInstance3D.new()
		mi.mesh = _walls.commit()
		mi.material_override = _facade_mat()
		parent.add_child(mi)
	if _any_roof:
		var mi := MeshInstance3D.new()
		mi.mesh = _roofs.commit()
		mi.material_override = colored_mat()
		parent.add_child(mi)
	for name_: String in _parts:
		var list: Array = _parts[name_]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var is_sign: bool = name_ == "sign"
		mm.use_colors = not is_sign
		mm.use_custom_data = is_sign
		mm.mesh = part_mesh(name_)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			if is_sign:
				mm.set_instance_custom_data(i, list[i][1])   # casilla del atlas
			else:
				mm.set_instance_color(i, list[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if not name_ in ["awning", "shutter", "garage", "sign", "signbox"] and not name_.begins_with("door"):
			mmi.visibility_range_end = 160.0  # el detalle fino solo de cerca
		parent.add_child(mmi)
	for shape in _shapes:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
