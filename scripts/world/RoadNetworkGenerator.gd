class_name RoadNetworkGenerator
extends RefCounted
## Red viaria jerárquica e infinita: autovía (1) ↔ enlace/glorieta (2) ↔ carretera o calle (3) ↔
## camino de tierra (4). La red entre regiones es una rejilla de vecinos (sin cruces por construcción)
## y cada vía nueva se audita: cruce a nivel = intersección real; si interviene una autovía = paso
## elevado con ramales. Calcula perfil, peralte, explanación, puentes y túneles.
## Se planifica solo en el hilo principal; flatten()/near_road() solo leen.

const STEP := 8.0
const HUB := 345.0
const RING := 140.0          # donde la salida de la ciudad inicial pasa a ser autovía
const MAX_GRADE := 0.09
const MAX_BANK := 0.035
const TUNNEL_DEPTH := 11.0
const CELL := 64.0
const RURAL := ["mirador", "granja", "cantera", "aserradero", "bodega"]
const STREETS := ["pueblo_montana", "pueblo_agricola", "poligono", "comercial", "cooperativa", "hospital", "cuartel"]
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var gen: WorldGenerator
var dir: SettlementDirector
var roads: Array = []        # {pts, width, bridge, tunnel, bank, name, level, from, rect}
var roundabouts: Array = []  # {pos, radius, type, arms: Array[Vector3]}
var junctions: Array = []    # {a, b, pos, kind: "node" | "apron" | "cross" | "over", size}
var bad: Array = []          # cruces que no se han podido resolver
var _hash := {}              # Vector2i -> Array de [a, b, semiancho, puente, nivel, túnel, vía]
var _by_chunk := {}          # Vector2i -> Array de [vía, índice]
var _cells := {}             # celdas ya planificadas
var _edges := {}
var _urban := {}
var _home_sites: Array = []
var rail: RailwayNetworkGenerator
var _rb_hash := {}           # Vector2i -> Array de glorietas que afectan a esa celda
var _rb_map := {}            # Vector2i (celda) -> Dictionary {Vector2i dir -> glorieta}
var _home_hubs := {}         # String ("N","S","E","O") -> glorieta


func _init(g: WorldGenerator) -> void:
	gen = g


func plan(sites: Array) -> void:
	_home_sites = sites
	var hubs := {"N": Vector3(0, 0, -HUB), "S": Vector3(0, 0, HUB), "E": Vector3(HUB, 0, 0), "O": Vector3(-HUB, 0, 0)}
	var dirs := {"N": Vector3(0, 0, -1), "S": Vector3(0, 0, 1), "E": Vector3(1, 0, 0), "O": Vector3(-1, 0, 0)}
	var hub_rbs := {}
	for k in hubs:
		var d: Vector3 = dirs[k]
		var hp: Vector3 = hubs[k]
		var rb_h := _roundabout_at(hp, 15.0, "multi", [-d, d], false, 0.0)
		hub_rbs[k] = rb_h
		_home_hubs[k] = rb_h
		hubs[k] = rb_h.pos
		var enlace_end := d * RING
		var a_start := d * RING
		var a_end := _rb_anchor(rb_h, -d)
		_add_road([d * 117.0, enlace_end], 12.0, "Enlace %s" % k, [], {}, 2, 0.0, 0.0)
		_add_road([a_start, a_start.lerp(a_end, 0.33), a_start.lerp(a_end, 0.67), a_end], 14.0, "A-%s" % k, [], {}, 1, 0.0, rb_h.pos.y, false, "", true)
		for j in [[3, 2, d * 117.0], [2, 1, d * RING], [1, 2, a_end]]:
			_junction(j[0], j[1], j[2], "node")
	for o in [Vector2i(1, 0), Vector2i(0, 1)]:
		_edge(Vector2i.ZERO, o)
		_edge(-o, Vector2i.ZERO)
	var rural: Array = []
	for s in sites:
		if s.type in RURAL:
			rural.append(s)
			continue
		var p: Vector3 = s.pos
		var key := "N"
		var best := 1.0e12
		for k in hubs:
			var d := p.distance_to(hubs[k])
			if _crosses_highway(Vector2(hubs[k].x, hubs[k].z), Vector2(p.x, p.z)):
				d += 1200.0
			if d < best:
				best = d
				key = k
		var h: Vector3 = hubs[key]
		var rb_h: Dictionary = hub_rbs[key]
		var out := ((p - h) * Vector3(1, 0, 1)).normalized()
		var from := _rb_anchor(rb_h, out)
		_register_rb_arm(rb_h, out)
		var r: float = float(s.radius)
		var to: Vector3 = p - out * r * 0.55
		var rb_port := {}
		if bool(s.coastal):
			var gate := Vector3(p.x, p.y, p.z - r * 0.86)
			if String(s.type) != "paseo":
				rb_port = _roundabout_at(gate, 7.5, "simple", [Vector3(0, 0, -1), Vector3(0, 0, 1)], true, p.y)
				to = _rb_anchor(rb_port, Vector3(0, 0, -1))
			else:
				to = gate
		elif String(s.type) in ["comercial", "hospital", "poligono", "cooperativa", "cuartel"]:
			to = p - out * r * 0.68
		_junction(2, 3, from, "node")
		var ctrl := _bends(from, to, hash(s.id))
		if bool(s.coastal):
			var approach := to + Vector3(0, 0, -28.0)
			approach.y = gen.ground(approach.x, approach.z)
			ctrl = [from, from.lerp(approach, 0.45), approach, to]
		var last := _add_road(ctrl, 9.0 if best > 500.0 else 7.5, s.name, sites, s, 3, rb_h.pos.y, float(rb_port.pos.y) if not rb_port.is_empty() else (p.y if bool(s.coastal) else NAN), not bool(s.coastal), "", true)
		var arrive := last[last.size() - 1] - last[maxi(0, last.size() - 4)]
		if not bool(s.coastal):
			s.yaw = atan2(-arrive.x, -arrive.z)  # el eje -Z local del recinto sigue la carretera
		if not rb_port.is_empty():
			var rb_y: float = float(rb_port.pos.y)
			var in_anchor := _rb_anchor(rb_port, Vector3(0, 0, 1))
			var quay_y_z := -36.0 if s.type == "puerto_comercial" else (-36.0 if s.type == "puerto_deportivo" else -42.0)
			var quay_x_off := -32.0 if s.type in ["puerto_comercial", "puerto_deportivo"] else 8.0
			var quay_mid := Vector3(p.x, rb_y, p.z + quay_y_z)
			var quay_end := Vector3(p.x + quay_x_off, rb_y, p.z + quay_y_z)
			_junction(2, 3, in_anchor, "node")
			var q_ctrl := [in_anchor, quay_mid, quay_end] if absf(quay_x_off) > 12.0 else [in_anchor, in_anchor.lerp(quay_end, 0.5), quay_end]
			_add_road(q_ctrl, 8.0, "Muelle " + String(s.name), [], s, 3, rb_y, rb_y, false, "", true)
			_add_culdesac_at(quay_end, ((quay_mid - quay_end) * Vector3(1, 0, 1)).normalized(), 6.2, 8.8, 8.0, true, "asphalt")
		elif s.type in STREETS:
			var basis_ := Basis(Vector3.UP, s.yaw)
			var is_village := String(s.type) in ["pueblo_montana", "pueblo_agricola"]
			var street_end := p + basis_ * Vector3(0, 0, -r * (0.54 if is_village else 0.5))
			street_end.y = p.y
			_junction(3, 3, last[last.size() - 1], "node")
			_add_road([last[last.size() - 1], p + basis_ * Vector3(0, 0, r * 0.2), street_end],
				7.0, "Calle " + String(s.name), [], s, 3, last[last.size() - 1].y, p.y, false, "", true)
			if is_village:
				var in_v := ((last[last.size() - 1] - street_end) * Vector3(1, 0, 1)).normalized()
				_add_culdesac_at(street_end, in_v if in_v != Vector3.ZERO else Vector3.BACK, 4.6, 7.2, 7.0, true, "asphalt")
				_connect_village_through(s, p, basis_, street_end, sites)
	# caminos de tierra: nacen en una carretera secundaria, nunca en autovía, puente ni glorieta
	for s in rural:
		var p: Vector3 = s.pos
		var from := Vector3.ZERO
		var best := 1.0e12
		for road in roads:
			if road.level != 3 or String(road.name).begins_with("Calle") or road.name == "Servicio":
				continue
			var pts: PackedVector3Array = road.pts
			var br: PackedByteArray = road.bridge
			for i in range(6, pts.size() - 6):
				var d := Vector2(pts[i].x - p.x, pts[i].z - p.z).length()
				if d < best and br[i] == 0 and br[i - 2] == 0 and br[i + 2] == 0 and d > float(s.radius) + 20.0:
					var score := d + (1500.0 if _crosses_highway(Vector2(pts[i].x, pts[i].z), Vector2(p.x, p.z)) else 0.0)
					if score < best:
						best = score
						from = pts[i]
		if best > 1.0e11:
			continue
		var to: Vector3 = p - ((p - from) * Vector3(1, 0, 1)).normalized() * float(s.radius) * 0.55
		_junction(3, 4, from, "apron", 7.0)
		var last := _add_road(_bends(from, to, hash(s.id)), 4.2, s.name, sites, s, 4, from.y)
		var arrive := last[last.size() - 1] - last[maxi(0, last.size() - 4)]
		s.yaw = atan2(-arrive.x, -arrive.z)
	_finalize_endpoints()


var _finalized_roads := 0


# ---------------------------------------------------------------- red infinita entre regiones
## true si al cargar la celda `c` hay que planificar algo nuevo (hay que parar los hilos antes).
func needs(c: Vector2i) -> bool:
	return not _cells.has(c)


## Planifica todas las vías que pueden tocar la celda `c` y sus vecinas de forma simétrica en los 4 ejes.
func ensure(c: Vector2i) -> void:
	if _cells.has(c):
		return
	_cells[c] = true
	for dx in range(-4, 5):
		for dz in range(-4, 5):
			var info_d := dir.info(c + Vector2i(dx, dz))
			if absi(dx) <= 2 and absi(dz) <= 2 and String(info_d.type) in ["village", "town", "metro"]:
				ProceduralArchitectAI.layout(info_d)
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var a := c + Vector2i(dx, dz)
			_urban_roads(dir.info(a))
			_edge(a, a + Vector2i(1, 0))
			_edge(a, a + Vector2i(0, 1))
	_finalize_endpoints()


## Remata cualquier extremo de vía abierto que no conecte con otra carretera o glorieta
## mediante un cul-de-sac / plazoleta de retorno (nunca cortes abruptos al vacío).
func _finalize_endpoints() -> void:
	while _finalized_roads < roads.size():
		var rid := _finalized_roads
		_finalized_roads += 1
		var road: Dictionary = roads[rid]
		var lvl: int = road.level
		if lvl == RailwayNetworkGenerator.LEVEL or lvl == 2 or road.name == "Servicio":
			continue
		var pts: PackedVector3Array = road.pts
		if pts.size() < 2:
			continue
		var br: PackedByteArray = road.bridge
		var tn: PackedByteArray = road.tunnel
		for end_idx in [0, pts.size() - 1]:
			if br[end_idx] == 1 or tn[end_idx] == 1:
				continue
			if end_idx == 0 and String(road.name).begins_with("Avenida"):
				continue
			if end_idx == pts.size() - 1 and bool(road.get("site_end", false)):
				continue
			var p := pts[end_idx]
			if maxf(absf(p.x), absf(p.z)) < RING - 4.0:
				continue
			if not _rb_at_flat(p, 10.5).is_empty():
				continue
			var linked := false
			var reach: float = float(road.width) * 0.5 + 10.5
			for s in _hash.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
				if int(s[6]) == rid or int(s[4]) == RailwayNetworkGenerator.LEVEL:
					continue
				var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z))
				if q.distance_to(Vector2(p.x, p.z)) <= float(s[2]) + reach:
					linked = true
					break
			if linked:
				continue
			var prev := pts[1] if end_idx == 0 else pts[pts.size() - 2]
			var in_dir := ((prev - p) * Vector3(1, 0, 1)).normalized()
			if in_dir == Vector3.ZERO:
				in_dir = Vector3.FORWARD
			var rad := 4.8 if lvl == 4 else (float(road.width) * 0.5 + 4.2)
			var outer := rad + (2.6 if lvl == 4 else 3.0)
			var center := p - in_dir * outer
			var wl := gen.water_level(center.x, center.z)
			if p.y < wl + 0.65 or gen.ground(center.x, center.z) < wl + 0.65:
				continue
			var near_bridge := false
			for s in _hash.get(Vector2i(floori(center.x / CELL), floori(center.z / CELL)), []):
				if bool(s[3]):
					var qb := Geometry2D.get_closest_point_to_segment(Vector2(center.x, center.z), Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z))
					if qb.distance_to(Vector2(center.x, center.z)) <= outer + float(s[2]) + 4.0:
						near_bridge = true
						break
			if near_bridge:
				continue
			var r := _add_culdesac_at(center, in_dir, rad, outer, float(road.width), String(road.name).begins_with("Calle") or String(road.name).begins_with("Avenida"), "dirt" if lvl == 4 else "asphalt")
			roundabouts.append(r) if not roundabouts.has(r) else null


func _add_culdesac_at(center: Vector3, in_dir: Vector3, rad: float, outer: float, road_w: float, urban: bool, surface: String) -> Dictionary:
	var r := {
		"pos": center,
		"radius": rad,
		"outer": outer,
		"inner": 0.0 if surface == "dirt" else 2.2,
		"type": "culdesac",
		"arms": [in_dir],
		"urban": urban,
		"surface": surface,
		"road_w": road_w,
	}
	roundabouts.append(r)
	var reach_c := outer + 42.0
	for cx in range(floori((center.x - reach_c) / CELL), floori((center.x + reach_c) / CELL) + 1):
		for cz in range(floori((center.z - reach_c) / CELL), floori((center.z + reach_c) / CELL) + 1):
			var k := Vector2i(cx, cz)
			if not _rb_hash.has(k):
				_rb_hash[k] = []
			_rb_hash[k].append(r)
	return r


func _connect_village_through(s: Dictionary, p: Vector3, basis_: Basis, street_end: Vector3, sites: Array) -> void:
	var fwd := (basis_ * Vector3(0, 0, -1)).normalized()
	var best := 1550.0
	var target_pt := Vector3.ZERO
	for road: Dictionary in roads:
		if int(road.level) != 3 or road.name == "Servicio" or String(road.name).begins_with("Calle") or String(road.name).begins_with("Avenida") or String(road.name) == String(s.name):
			continue
		var pts: PackedVector3Array = road.pts
		var br: PackedByteArray = road.bridge
		for i in range(6, pts.size() - 6, 2):
			if br[i] == 1:
				continue
			var q := pts[i]
			var rel := (q - p) * Vector3(1, 0, 1)
			var dist := rel.length()
			if dist < float(s.radius) + 45.0 or dist > best:
				continue
			if rel.normalized().dot(fwd) < 0.15:
				continue
			if _crosses_highway(Vector2(p.x, p.z), Vector2(q.x, q.z)):
				continue
			if gen.base_height(q.x, q.z) < WorldGenerator.SEA_LEVEL + 1.2:
				continue
			best = dist
			target_pt = q
	if target_pt == Vector3.ZERO:
		return
	var r: float = float(s.radius)
	var bypass_turn := p + basis_ * Vector3(12.0, 0.0, -r * 0.62)
	bypass_turn.y = gen.ground(bypass_turn.x, bypass_turn.z)
	var bypass_side := p + basis_ * Vector3(26.0, 0.0, -r * 0.78)
	bypass_side.y = gen.ground(bypass_side.x, bypass_side.z)
	var exit_pt := p + basis_ * Vector3(18.0, 0.0, -r * 1.15)
	exit_pt.y = gen.ground(exit_pt.x, exit_pt.z)
	var ctrl := [street_end, bypass_turn, bypass_side, exit_pt]
	ctrl.append_array(_bends(exit_pt, target_pt, hash(s.id) ^ 0x3F1).slice(1))
	_add_road(ctrl, 6.5, "Salida " + String(s.name), sites, s, 3, street_end.y, target_pt.y, false, "", true)
	_junction(3, 3, target_pt, "cross", 7.0)


func _ring_radius(d: Dictionary) -> float:
	return {"village": 11.0, "town": 14.0, "metro": 18.0}.get(d.type, 11.0)


func _rb_anchor(r: Dictionary, out_dir: Vector3) -> Vector3:
	var n := (out_dir * Vector3(1, 0, 1)).normalized()
	return (r.pos as Vector3) + n * float(r.outer)


func _register_rb_arm(r: Dictionary, out_dir: Vector3) -> void:
	var n := (out_dir * Vector3(1, 0, 1)).normalized()
	if n == Vector3.ZERO:
		return
	var arms: Array = r.arms
	for existing: Vector3 in arms:
		if existing.dot(n) > 0.78:
			return
	arms.append(n)


## Punto donde una carretera entre regiones llega al nodo `d` viniendo por el lado `side`.
func _port(d: Dictionary, side: Vector3) -> Vector3:
	var s := (side * Vector3(1, 0, 1)).normalized()
	if d.type == "home":
		var card := "E" if absf(s.x) > absf(s.z) and s.x > 0.0 else ("O" if absf(s.x) > absf(s.z) else ("S" if s.z > 0.0 else "N"))
		if _home_hubs.has(card):
			return _rb_anchor(_home_hubs[card], s)
		var hp := s * HUB
		hp.y = gen.ground(hp.x, hp.z)
		return hp + s * 22.0
	var cell_rbs: Dictionary = _rb_map.get(d.cell, {})
	var key := Vector2i(int(roundf(s.x)), int(roundf(s.z))) if d.radius > 0.0 else Vector2i.ZERO
	if cell_rbs.has(key):
		return _rb_anchor(cell_rbs[key], s)
	var rb := _ring_radius(d)
	var out_r := rb + (4.0 if d.type == "village" or d.radius <= 0.0 else 7.0)
	if d.radius > 0.0:
		var pt := (d.pos as Vector3) + s * (float(d.radius) + 35.0 + rb + out_r)
		pt.y = gen.ground(pt.x, pt.z)
		return pt
	var pt2 := (d.pos as Vector3) + s * out_r
	pt2.y = gen.ground(pt2.x, pt2.z)
	return pt2


func _arms(d: Dictionary) -> Array:
	var out: Array = []
	for o in DIRS:
		var other := dir.info(d.cell + o)
		if dir.has_node(other):
			out.append(Vector3(o.x, 0, o.y))
	return out


## Glorietas de entrada, avenidas y circunvalación de una población (o glorieta suelta en el campo).
func _urban_roads(d: Dictionary) -> void:
	if d.type == "home" or not dir.has_node(d) or _urban.has(d.cell):
		return
	_urban[d.cell] = true
	var p: Vector3 = d.pos
	var arms := _arms(d)
	if arms.is_empty():
		return
	var rb := _ring_radius(d)
	_rb_map[d.cell] = {}
	if d.radius <= 0.0:
		_rb_map[d.cell][Vector2i.ZERO] = _roundabout_at(p, rb, "simple", arms)
		return
	var ring_r: float = d.radius + 35.0 + rb
	var first := true
	var rbs_by_dir := {}
	for k in 4:
		var ang := TAU * float(k) / 4.0
		var a := Vector3(roundf(cos(ang)), 0.0, roundf(sin(ang)))
		var rb_pt := p + a * ring_r
		var on_land := gen.ground(rb_pt.x, rb_pt.z) > WorldGenerator.SEA_LEVEL + 0.8
		var has_ext := arms.any(func(o: Vector3): return o.dot(a) > 0.85)
		if not has_ext and not on_land:
			continue
		var type := "simple"
		if d.type == "town":
			type = "multi" if has_ext else "simple"
		elif d.type == "metro":
			type = ("monumental" if first else "turbo") if has_ext else "simple"
		first = false
		var tang := Vector3(-a.z, 0.0, a.x)
		var rb_arms: Array = [a, -a, tang, -tang] if has_ext else [-a, tang, -tang]
		var r := _roundabout_at(rb_pt, rb, type, rb_arms, true)
		var dkey := Vector2i(int(roundf(a.x)), int(roundf(a.z)))
		_rb_map[d.cell][dkey] = r
		rbs_by_dir[dkey] = r
		var av_start := Vector3(p.x + a.x * 20.0, gen.ground(p.x + a.x * 20.0, p.z + a.z * 20.0), p.z + a.z * 20.0)
		var av_end := _rb_anchor(r, -a)
		_add_road([av_start, av_start.lerp(av_end, 0.33), av_start.lerp(av_end, 0.67), av_end], 8.5 if d.type == "village" else 14.0,
			"Avenida de " + String(d.name), [], {}, 3, av_start.y, r.pos.y, false, "", true)
		_junction(3, 2, av_end, "node")
	# circunvalación / ronda perimetral (también en pueblos): conecta glorietas de entrada entre cuadrantes
	var ring_w := 8.0 if d.type == "village" else 11.0
	var ring_name := ("Ronda de " if d.type == "village" else "Circunvalación de ") + String(d.name)
	for k in 4:
		var a0 := TAU * k / 4.0
		var a1 := a0 + TAU / 4.0
		var v0 := Vector3(roundf(cos(a0)), 0, roundf(sin(a0)))
		var v1 := Vector3(roundf(cos(a1)), 0, roundf(sin(a1)))
		var k0 := Vector2i(int(v0.x), int(v0.z))
		var k1 := Vector2i(int(v1.x), int(v1.z))
		var r0: Dictionary = rbs_by_dir.get(k0, {})
		var r1: Dictionary = rbs_by_dir.get(k1, {})
		if r0.is_empty() or r1.is_empty():
			continue
		var tan0 := Vector3(-sin(a0), 0.0, cos(a0))
		var tan1 := Vector3(sin(a1), 0.0, -cos(a1))
		var p_start: Vector3 = _rb_anchor(r0, tan0) if not r0.is_empty() else (p + Vector3(cos(a0) * ring_r, 0, sin(a0) * ring_r))
		var p_end: Vector3 = _rb_anchor(r1, tan1) if not r1.is_empty() else (p + Vector3(cos(a1) * ring_r, 0, sin(a1) * ring_r))
		if r0.is_empty():
			p_start.y = gen.ground(p_start.x, p_start.z)
		if r1.is_empty():
			p_end.y = gen.ground(p_end.x, p_end.z)
		var ang0 := atan2(p_start.z - p.z, p_start.x - p.x)
		var ang1 := atan2(p_end.z - p.z, p_end.x - p.x)
		if ang1 <= ang0:
			ang1 += TAU
		var ctrl: Array = [p_start]
		var mid_steps := 6
		for m in range(1, mid_steps):
			var frac := float(m) / mid_steps
			var ang := lerpf(ang0, ang1, frac)
			var bulge := sin(PI * frac) * (8.0 + 18.0 * sin(float(hash(d.cell) % 97) + k * 2.3)) + sin(TAU * 2.0 * frac) * 5.0 * sin(PI * frac)
			var q := p + Vector3(cos(ang) * (ring_r + bulge), 0.0, sin(ang) * (ring_r + bulge))
			q.y = gen.ground(q.x, q.z)
			ctrl.append(q)
		ctrl.append(p_end)
		_add_road(ctrl, ring_w, ring_name, [], {}, 3, p_start.y, p_end.y, false, "", true)
		if not r0.is_empty():
			_junction(3, 2, p_start, "node")
		if not r1.is_empty():
			_junction(3, 2, p_end, "node")


func _edge(ca: Vector2i, cb: Vector2i) -> void:
	var key := [ca, cb]
	if _edges.has(key):
		return
	_edges[key] = true
	var a := dir.info(ca)
	var b := dir.info(cb)
	if not dir.has_node(a) or not dir.has_node(b):
		return
	_urban_roads(a)
	_urban_roads(b)
	var d := Vector3(cb.x - ca.x, 0, cb.y - ca.y)
	var pa := _port(a, d)
	var pb := _port(b, -d)
	# un brazo de mar demasiado ancho no se puentea
	var sea := 0.0
	var steps := maxi(1, int(pa.distance_to(pb) / 100.0))
	for i in steps:
		var q := pa.lerp(pb, float(i) / steps)
		sea = sea + 100.0 if gen.base_height(q.x, q.z) < -9.0 else 0.0
		if sea > (1700.0 if a.island or b.island else 900.0):
			return
	var urban := ["town", "metro", "home"]
	# las que salen de la ciudad inicial son carreteras: los accesos a recintos entroncan en T con ellas
	var level := 1 if (a.type in urban or b.type in urban) and a.type != "home" and b.type != "home" else 3
	var lead_len := minf(130.0, maxf(18.0, (pb - pa).dot(d) * 0.22))
	var lead := d * lead_len
	var side_scale := clampf((pb - pa).dot(d) / 600.0, 0.05, 1.0)
	var side := d.cross(Vector3.UP)
	var seed_ := hash(key) + gen.seed_
	var j1 := sin(float(seed_ % 628) / 100.0) * 170.0 * side_scale
	var j2 := sin(float((seed_ / 11) % 628) / 100.0) * 170.0 * side_scale
	if absf(pb.y - pa.y) > maxf(pa.distance_to(pb) * 0.085, 1.0):
		var s_dir := 1.0 if j1 >= 0.0 else -1.0
		var sw_m := clampf(absf(pb.y - pa.y) * 2.1, 140.0 * side_scale, 240.0)
		j1 = s_dir * sw_m
		j2 = -s_dir * sw_m
	var ctrl := [pa, pa + lead, (pa + lead).lerp(pb - lead, 0.33) + side * j1, (pa + lead).lerp(pb - lead, 0.67) + side * j2, pb - lead, pb]
	if (pb - pa).dot(d) <= 40.0:
		ctrl = [pa, pb]
	var sites: Array = _home_sites if (a.type == "home" or b.type == "home") else []
	_add_road(ctrl, 14.0 if level == 1 else 8.0, String(b.name), sites, {}, level, pa.y, pb.y, false, String(a.name), true)
	_junction(2, level, pa, "node")
	_junction(level, 2, pb, "node")


# ---------------------------------------------------------------- trazado
func _bends(from: Vector3, to: Vector3, seed_: int) -> Array:
	var flat := (to - from) * Vector3(1, 0, 1)
	var dist := flat.length()
	if dist < 1.0:
		return [from, to]
	var dir_f := flat / dist
	var side := dir_f.cross(Vector3.UP)
	if dist > 140.0 and absf(to.y - from.y) > dist * 0.08:
		var s := 1.0 if sin(float(seed_ % 628) / 100.0) >= 0.0 else -1.0
		var sw := clampf(absf(to.y - from.y) * 2.2, 65.0, 210.0)
		return [from, from + dir_f * 26.0, from.lerp(to, 0.34) + side * (s * sw), from.lerp(to, 0.68) - side * (s * sw), to - dir_f * 22.0, to]
	var amp := minf(60.0, dist * 0.13)
	var a := sin(float(seed_ % 628) / 100.0) * amp
	var b := sin(float((seed_ / 7) % 628) / 100.0) * amp
	return [from, from.lerp(to, 0.33) + side * a, from.lerp(to, 0.67) + side * b, to]


func _catmull(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	return 0.5 * ((2.0 * b) + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (-a + 3.0 * b - 3.0 * c + d) * t * t * t)


## Vía ya trazada más cercana en planta: [distancia, cota, semiancho, puente, punto]. `high` = solo autovías.
func _closest(p: Vector3, max_d: float, high: bool) -> Array:
	var best := max_d
	var out: Array = []
	for s in _hash.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
		if high != (s[4] == 1):
			continue
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(a.x, a.z), Vector2(b.x, b.z))
		var d := q.distance_to(Vector2(p.x, p.z))
		if d < best:
			best = d
			var y := lerpf(a.y, b.y, q.distance_to(Vector2(a.x, a.z)) / maxf(Vector2(b.x - a.x, b.z - a.z).length(), 0.01))
			out = [d, y, s[2], s[3], Vector3(q.x, y, q.y)]
	return out


func _add_road(ctrl: Array, width: float, road_name: String, sites: Array, target: Dictionary, level: int,
		start_y: float = NAN, end_y: float = NAN, merge: bool = false, from_name: String = "", lock_ends: bool = false) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in ctrl.size() - 1:
		var a: Vector3 = ctrl[maxi(i - 1, 0)]
		var b: Vector3 = ctrl[i]
		var c: Vector3 = ctrl[i + 1]
		var d: Vector3 = ctrl[mini(i + 2, ctrl.size() - 1)]
		var n := maxi(2, int(b.distance_to(c) / STEP))
		for k in n:
			pts.append(_catmull(a, b, c, d, float(k) / n))
	pts.append(ctrl[ctrl.size() - 1])
	# rodear recintos y suavizar (manteniendo las tangentes de enlace con glorietas intactas)
	var lo_i := 2 if lock_ends and pts.size() > 5 else 1
	var hi_i := pts.size() - (2 if lock_ends and pts.size() > 5 else 1)
	for i in range(lo_i, hi_i):
		for s in sites:
			if s == target:
				continue
			var off := Vector3(pts[i].x - s.pos.x, 0, pts[i].z - s.pos.z)
			var lim := float(s.radius) + 12.0
			if off.length() < lim:
				pts[i] += off.normalized() * (lim - off.length())
	for _n in 10:
		for i in range(lo_i, hi_i):
			pts[i] = pts[i] * 0.5 + (pts[i - 1] + pts[i + 1]) * 0.25
	# si arranca pegada a otra vía, se ramifica de ella (intersección en T) en vez de solaparse
	if merge:
		var cut := 0
		var join: Array = []
		var start_scan := 4 if lock_ends and pts.size() > 8 else 1
		for i in range(start_scan, int(pts.size() * 0.7)):
			var other := _closest(pts[i], width * 0.5 + 6.0, false)
			if not other.is_empty() and float(other[0]) < width * 0.5 + float(other[2]):
				cut = i
				join = other
		if cut > 1:
			pts = pts.slice(cut)
			pts[0] = join[4]
			for i in range(1, mini(4, pts.size() - 1)):
				pts[i] = pts[i] * 0.5 + (pts[i - 1] + pts[i + 1]) * 0.25
			start_y = join[1]
			lock_ends = false
			_junction(3, 3, join[4], "cross", width)
	# perfil longitudinal: suavizado, pendiente limitada, gálibo sobre el agua y cruces
	var n_pts := pts.size()
	var ys := PackedFloat32Array()
	ys.resize(n_pts)
	var floor_y := PackedFloat32Array()
	floor_y.resize(n_pts)
	var pin := PackedFloat32Array()
	pin.resize(n_pts)
	var land := PackedFloat32Array()
	land.resize(n_pts)
	for i in n_pts:
		var p := pts[i]
		var lvl := gen.water_level(p.x, p.z)
		land[i] = gen.ground(p.x, p.z)
		ys[i] = land[i]
		floor_y[i] = -1.0e9
		pin[i] = NAN
		if ys[i] < lvl + 0.6 and (not lock_ends or (i >= 3 and i <= n_pts - 4)):
			floor_y[i] = lvl + (4.5 if lvl <= WorldGenerator.SEA_LEVEL + 0.1 or lvl >= WorldGenerator.RESERVOIR_LEVEL else 1.8)
		var near_rb := not _rb_at_flat(p, 36.0).is_empty()
		var free := maxf(absf(p.x), absf(p.z)) > WorldGenerator.CORE - 20.0 and i >= 4 and i <= n_pts - 5 and not near_rb
		if level >= 3 and free:
			var high := _closest(p, width * 0.5 + 13.0, true)
			if not high.is_empty():
				floor_y[i] = maxf(floor_y[i], float(high[1]) + 5.8)  # paso elevado sobre la autovía
		var other := _closest(p, width * 0.5 + 2.0, false) if (not lock_ends or (i >= 2 and i <= n_pts - 3)) else []
		if not other.is_empty() and not other[3]:
			if level == 1 and free:
				floor_y[i] = maxf(floor_y[i], float(other[1]) + 5.8)  # la autovía salta por encima
			elif floor_y[i] < -1.0e8:
				pin[i] = other[1]
		if maxf(absf(p.x), absf(p.z)) < WorldGenerator.CORE - 8.0:
			ys[i] = 0.0
			floor_y[i] = -1.0e9
			pin[i] = 0.0
	var y0 := land[0] if is_nan(start_y) else start_y
	var y1 := end_y if not is_nan(end_y) else (float(target.pos.y) if not target.is_empty() else land[n_pts - 1])
	var passes := mini(90, maxi(40, n_pts / 3))
	for _n in passes:
		ys[0] = y0
		ys[n_pts - 1] = y1
		for i in range(1, n_pts - 1):
			var v := (ys[i - 1] + ys[i] + ys[i + 1]) / 3.0
			v = maxf(v, floor_y[i])
			ys[i] = v if is_nan(pin[i]) else pin[i]
		if lock_ends and n_pts >= 4:
			ys[1] = lerpf(y0, ys[1], 0.45)
			ys[n_pts - 2] = lerpf(y1, ys[n_pts - 2], 0.45)
	var seg_len := PackedFloat32Array()
	seg_len.resize(n_pts)
	var total_run := 0.0
	for i in range(1, n_pts):
		seg_len[i] = maxf(0.2, Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length())
		total_run += seg_len[i]
	var grade_lim := MAX_GRADE
	if total_run > 1.0 and absf(y1 - y0) > total_run * MAX_GRADE * 0.90:
		grade_lim = clampf(absf(y1 - y0) / (total_run * 0.88), MAX_GRADE, 0.24)
	var rise := PackedFloat32Array()  # desnivel máximo de cada tramo según su longitud real
	rise.resize(n_pts)
	for i in range(1, n_pts):
		rise[i] = seg_len[i] * grade_lim
	ys[0] = y0
	for i in range(1, n_pts):
		ys[i] = clampf(ys[i], ys[i - 1] - rise[i], ys[i - 1] + rise[i])
	ys[n_pts - 1] = y1
	for i in range(n_pts - 2, -1, -1):
		ys[i] = clampf(ys[i], ys[i + 1] - rise[i + 1], ys[i + 1] + rise[i + 1])
	var bridge := PackedByteArray()
	bridge.resize(n_pts)
	var tunnel := PackedByteArray()
	tunnel.resize(n_pts)
	for i in n_pts:
		var p := pts[i]
		var ground := land[i]
		bridge[i] = 1 if (ys[i] - ground > 3.2 or ground < gen.water_level(p.x, p.z) + 0.3) else 0
		tunnel[i] = 1 if ground - ys[i] > TUNNEL_DEPTH and i > 3 and i < n_pts - 4 else 0
		if maxf(absf(p.x), absf(p.z)) < WorldGenerator.CORE - 8.0:
			ys[i] = 0.0
			bridge[i] = 0
		pts[i] = Vector3(p.x, ys[i], p.z)
	for i in range(2, n_pts - 2):  # ni túneles ni huecos de un solo tramo
		if tunnel[i] == 1 and tunnel[i - 1] == 0 and tunnel[i + 1] == 0:
			tunnel[i] = 0
		elif tunnel[i] == 0 and tunnel[i - 1] == 1 and (tunnel[i + 1] == 1 or tunnel[i + 2] == 1):
			tunnel[i] = 1
	# peralte proporcional a la curvatura (cero en enlaces a glorieta para unión plana)
	var bank := PackedFloat32Array()
	bank.resize(n_pts)
	var b_lo := 4 if lock_ends else 3
	var b_hi := n_pts - (4 if lock_ends else 3)
	for i in range(b_lo, b_hi):
		if bridge[i] == 1 or level == 4 or maxf(absf(pts[i].x), absf(pts[i].z)) < WorldGenerator.CORE:
			continue
		var d0 := ((pts[i] - pts[i - 1]) * Vector3(1, 0, 1)).normalized()
		var d1 := ((pts[i + 1] - pts[i]) * Vector3(1, 0, 1)).normalized()
		bank[i] = clampf(d0.cross(d1).y * 0.45, -MAX_BANK, MAX_BANK)
	for _n in 4:
		for i in range(1, n_pts - 1):
			bank[i] = bank[i] * 0.5 + (bank[i - 1] + bank[i + 1]) * 0.25
	if lock_ends and n_pts >= 4:
		bank[0] = 0.0
		bank[1] = bank[1] * 0.3
		bank[n_pts - 1] = 0.0
		bank[n_pts - 2] = bank[n_pts - 2] * 0.3
	var over := _audit(pts, width, level, bridge, road_name)
	_register(pts, width, bridge, tunnel, bank, road_name, level, from_name, not target.is_empty())
	for o in over:
		_ramps(pts, o)
	return pts


func _crosses_highway(a: Vector2, b: Vector2) -> bool:
	if (b - a).length() < 4.0:
		return false
	var a0 := a.lerp(b, 0.04)
	var b0 := b.lerp(a, 0.04)
	var r := Rect2(a0, Vector2.ZERO).expand(b0)
	for road in roads:
		if road.level != 1 or not r.intersects(road.rect):
			continue
		var rpts: PackedVector3Array = road.pts
		for k in rpts.size() - 1:
			if Geometry2D.segment_intersects_segment(a0, b0, Vector2(rpts[k].x, rpts[k].z), Vector2(rpts[k + 1].x, rpts[k + 1].z)) != null:
				return true
	return false


## Detecta los cortes reales de una vía nueva con las existentes: intersección, paso elevado o fallo.
func _audit(pts: PackedVector3Array, width: float, level: int, bridge: PackedByteArray, road_name: String = "") -> Array:
	var over: Array = []
	for i in pts.size() - 1:
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[i + 1].x, pts[i + 1].z)
		var mid := a.lerp(b, 0.5)
		for s in _hash.get(Vector2i(floori(mid.x / CELL), floori(mid.y / CELL)), []):
			var hit = Geometry2D.segment_intersects_segment(a, b, Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z))
			if hit == null:
				continue
			var at := Vector3(hit.x, (pts[i].y + pts[i + 1].y) * 0.5, hit.y)
			if _near_node(at):
				continue
			var other_y: float = (s[0].y + s[1].y) * 0.5
			if absf(at.y - other_y) >= 4.5:
				if _junction(level, s[4], at, "over") and level == 1 and s[4] == 3 and at.y > other_y:
					over.append({"i": i, "low": Vector3(hit.x, other_y, hit.y), "low_dir": ((s[1] - s[0]) * Vector3(1, 0, 1)).normalized()})
			elif level != 1 and s[4] != 1:
				if level == RailwayNetworkGenerator.LEVEL or s[4] == RailwayNetworkGenerator.LEVEL:
					if level != s[4]:  # paso a nivel: se guarda el sentido y el ancho de la carretera
						var rail_new: bool = level == RailwayNetworkGenerator.LEVEL
						var road_dir: Vector3 = (s[1] - s[0]) if rail_new else (pts[i + 1] - pts[i])
						if _junction(level, s[4], at, "rail", s[2] * 2.0 if rail_new else width):
							junctions[-1]["dir"] = (road_dir * Vector3(1, 0, 1)).normalized()
				else:
					_junction(level, s[4], at, "cross", maxf(width, s[2] * 2.0))
			elif not bridge[i]:
				bad.append("cruce a nivel con autovía en %s (%s lvl=%d)" % [at, road_name, level])
	return over


func _near_node(at: Vector3) -> bool:
	for r in roundabouts:
		if Vector2(at.x - r.pos.x, at.z - r.pos.z).length() < float(r.radius) + 12.0:
			return true
	for j in junctions:
		if j.kind != "over" and Vector2(at.x - j.pos.x, at.z - j.pos.z).length() < 14.0:
			return true
	return false


func _junction(a: int, b: int, pos: Vector3, kind: String, size: float = 9.0) -> bool:
	for j in junctions:
		if j.kind == kind and (j.pos as Vector3).distance_squared_to(pos) < 144.0 and j.a == a and j.b == b:
			return false
	junctions.append({"a": a, "b": b, "pos": pos, "kind": kind, "size": size})
	return true


## Enlace de diamante: dos ramales entre la autovía elevada y la carretera de abajo.
func _ramps(pts: PackedVector3Array, o: Dictionary) -> void:
	var i: int = o.i
	var low: Vector3 = o.low
	var along: Vector3 = o.low_dir
	for side in [-1, 1]:
		var k := clampi(i + side * 18, 0, pts.size() - 2)
		var start := pts[k]
		var forward := ((pts[k + 1] - pts[k]) * Vector3(1, 0, 1)).normalized()
		var right := forward.cross(Vector3.UP)
		var s := signf(along.dot(right * float(side)))
		var end := low + along * s * 48.0
		var out := right * signf(right.dot(end - start))
		var ctrl := [start, start.lerp(end, 0.45) + out * 16.0, end]
		var ramp := PackedVector3Array()
		for n in 17:
			var t := n / 16.0
			var q: Vector3 = ctrl[0].lerp(ctrl[1], t).lerp(ctrl[1].lerp(ctrl[2], t), t)
			q.y = lerpf(start.y, end.y, smoothstep(0.0, 1.0, t))
			ramp.append(q)
		var br := PackedByteArray()
		br.resize(ramp.size())
		for n in ramp.size():
			br[n] = 1 if ramp[n].y - gen.ground(ramp[n].x, ramp[n].z) > 3.2 else 0
		var zeros := PackedByteArray()
		zeros.resize(ramp.size())
		var bank := PackedFloat32Array()
		bank.resize(ramp.size())
		_register(ramp, 5.0, br, zeros, bank, "Enlace", 2, "")
		_junction(1, 2, start, "node")
		_junction(2, 3, end, "cross", 7.0)


func _register(pts: PackedVector3Array, width: float, bridge: PackedByteArray, tunnel: PackedByteArray, bank: PackedFloat32Array, road_name: String, level: int, from_name: String, site_end: bool = false) -> void:
	var id := roads.size()
	var rect := Rect2(Vector2(pts[0].x, pts[0].z), Vector2.ZERO)
	for p in pts:
		rect = rect.expand(Vector2(p.x, p.z))
	roads.append({"pts": pts, "width": width, "bridge": bridge, "tunnel": tunnel, "bank": bank, "name": road_name, "level": level, "from": from_name, "rect": rect, "site_end": site_end})
	for i in pts.size() - 1:
		var seg := [pts[i], pts[i + 1], width * 0.5, bridge[i] == 1 or bridge[i + 1] == 1, level, tunnel[i] == 1 or tunnel[i + 1] == 1, id]
		var mid := pts[i].lerp(pts[i + 1], 0.5)
		var ck := Vector2i(floori(mid.x / ChunkManager.SIZE), floori(mid.z / ChunkManager.SIZE))
		if not _by_chunk.has(ck):
			_by_chunk[ck] = []
		_by_chunk[ck].append([id, i])
		var lo := Vector2(minf(pts[i].x, pts[i + 1].x), minf(pts[i].z, pts[i + 1].z)) - Vector2.ONE * 56.0
		var hi := Vector2(maxf(pts[i].x, pts[i + 1].x), maxf(pts[i].z, pts[i + 1].z)) + Vector2.ONE * 56.0
		for cx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
			for cz in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
				var k := Vector2i(cx, cz)
				if not _hash.has(k):
					_hash[k] = []
				_hash[k].append(seg)


func _roundabout_at(pos: Vector3, radius: float, type: String, arms: Array, urban: bool = false, hint_y: float = NAN) -> Dictionary:
	var outer := radius + (4.0 if type == "simple" else 7.0)
	var inner := radius - (6.5 if type == "simple" else 5.0)
	var clean_arms: Array = []
	for a: Vector3 in arms:
		var n := (a * Vector3(1, 0, 1)).normalized()
		if n != Vector3.ZERO and not clean_arms.any(func(o: Vector3): return o.dot(n) > 0.78):
			clean_arms.append(n)
	var samples: Array[float] = [gen.ground(pos.x, pos.z)]
	for a: Vector3 in clean_arms:
		var probe := pos + a * (outer + 16.0)
		samples.append(gen.ground(probe.x, probe.z))
	if not is_nan(hint_y):
		samples.append(hint_y)
		samples.append(hint_y)
	var sum_y := 0.0
	for sy in samples:
		sum_y += sy
	var rb_y := sum_y / maxf(1.0, float(samples.size()))
	var wl := gen.water_level(pos.x, pos.z)
	var min_clear := 2.4 if not is_nan(hint_y) else (4.5 if wl <= WorldGenerator.SEA_LEVEL + 0.1 else 2.2)
	if rb_y < wl + min_clear:
		rb_y = wl + min_clear
	var final_pos := Vector3(pos.x, rb_y, pos.z)
	var r := {"pos": final_pos, "radius": radius, "outer": outer, "inner": inner, "type": type, "arms": clean_arms, "urban": urban}
	roundabouts.append(r)
	var reach := outer + 42.0
	for cx in range(floori((final_pos.x - reach) / CELL), floori((final_pos.x + reach) / CELL) + 1):
		for cz in range(floori((final_pos.z - reach) / CELL), floori((final_pos.z + reach) / CELL) + 1):
			var k := Vector2i(cx, cz)
			if not _rb_hash.has(k):
				_rb_hash[k] = []
			_rb_hash[k].append(r)
	return r


static func outer_radius(r: Dictionary) -> float:
	if String(r.type) == "culdesac":
		return float(r.get("outer", float(r.radius) + 3.0))
	return float(r.radius) + (4.0 if r.type == "simple" else 7.0)


## Glorieta cuyo anillo contiene el punto (en planta), o {}.
func _rb_at(p: Vector3, margin: float = 0.0) -> Dictionary:
	for r: Dictionary in _rb_hash.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
		if Vector2(p.x - r.pos.x, p.z - r.pos.z).length() < outer_radius(r) + margin and absf(p.y - r.pos.y) < 3.5:
			return r
	return {}


func _rb_at_flat(p: Vector3, margin: float = 0.0) -> Dictionary:
	for r: Dictionary in _rb_hash.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
		if Vector2(p.x - r.pos.x, p.z - r.pos.z).length() < outer_radius(r) + margin:
			return r
	return {}


## true si el punto cae sobre el firme de otra vía a la misma altura (ahí no se pintan marcas ni arcén).
func _covered(p: Vector3, own: int, paved_only: bool = false) -> bool:
	for s in _hash.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
		if s[6] == own or s[4] == RailwayNetworkGenerator.LEVEL or (paved_only and s[4] == 4):
			continue
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(a.x, a.z), Vector2(b.x, b.z))
		if q.distance_to(Vector2(p.x, p.z)) < float(s[2]) - 0.25 and absf(p.y - (a.y + b.y) * 0.5) < 1.6:
			return true
	return false


## Último punto de fuera a dentro antes de cumplirse `test` (bisección).
func _edge_point(outside: Vector3, inside_: Vector3, test: Callable) -> Vector3:
	var lo := 0.0
	var hi := 1.0
	for i in 8:
		var m := (lo + hi) * 0.5
		if test.call(outside.lerp(inside_, m)):
			hi = m
		else:
			lo = m
	return outside.lerp(inside_, lo)


## Recorta un tramo contra las glorietas (y los caminos, contra el asfalto). [] si queda todo dentro.
func _trim(a: Vector3, b: Vector3, level: int, id: int) -> Array:
	var test := func(p: Vector3) -> bool:
		return not _rb_at(p, -2.0).is_empty() or (level == 4 and _covered(p, id, true))
	var ina: bool = test.call(a)
	var inb: bool = test.call(b)
	if ina and inb:
		return []
	if ina:
		a = _edge_point(b, a, test)
	elif inb:
		b = _edge_point(a, b, test)
	return [a, b]



## Uniones que saltan niveles y puntos donde una vía menor toca una autovía a la misma cota.
func violations() -> Array:
	var out: Array = bad.duplicate()
	for j in junctions:
		if j.kind != "over" and j.kind != "rail" and absi(int(j.a) - int(j.b)) > 1:
			out.append("unión %d-%d en %s" % [j.a, j.b, j.pos])
	return out


# ---------------------------------------------------------------- terreno
## Acopla el terreno a las calzadas con desmontes y terraplenes en talud; bajo puentes solo rebaja.
func flatten(x: float, z: float, h: float) -> float:
	var list: Array = _hash.get(Vector2i(floori(x / CELL), floori(z / CELL)), [])
	var best := 1.0e9
	var y := h
	var half := 0.0
	var covered := false
	var cut := 1.0e9
	for s in list:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var abx := b.x - a.x
		var abz := b.z - a.z
		var t := clampf(((x - a.x) * abx + (z - a.z) * abz) / maxf(0.001, abx * abx + abz * abz), 0.0, 1.0)
		var dx := x - a.x - abx * t
		var dz := z - a.z - abz * t
		var d := dx * dx + dz * dz
		if s[3]:
			if d < (s[2] + 2.5) * (s[2] + 2.5):
				cut = minf(cut, lerpf(a.y, b.y, t) - 0.8)
		else:
			var edge := sqrt(d) - float(s[2])
			if edge < best:
				best = edge
				y = lerpf(a.y, b.y, t)
				half = s[2]
				covered = s[5]
	var in_rb := false
	var rb_y := 0.0
	for r: Dictionary in _rb_hash.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var edge := Vector2(x - r.pos.x, z - r.pos.z).length() - outer_radius(r) - 2.2
		if edge <= 0.0:
			in_rb = true
			rb_y = r.pos.y
		if edge < best:
			best = edge
			y = r.pos.y
			half = 0.0
			covered = false
	if in_rb:
		var want_rb := rb_y - 0.24
		return want_rb if cut > rb_y - 3.5 else minf(want_rb, cut)
	if best < 1.0e8 and not covered:
		var want := y - (0.24 if half <= 0.0 else 0.34)
		var talud := clampf(absf(h - want) * 2.0, 14.0, 48.0)
		h = lerpf(want, h, smoothstep(2.0, 6.0 + talud, best))
	return minf(h, cut)


## Cota superior visible de calzada/glorieta en (x, z), o terrain_h si no hay vía.
func surface_height(x: float, z: float, terrain_h: float) -> float:
	var cell := Vector2i(floori(x / CELL), floori(z / CELL))
	for r: Dictionary in _rb_hash.get(cell, []):
		if Vector2(x - r.pos.x, z - r.pos.z).length() <= outer_radius(r) + 1.0:
			return float(r.pos.y) + 0.048
	var best_d := 1.0e9
	var best_y := terrain_h
	for s in _hash.get(cell, []):
		if s[3] or s[5]:
			continue
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var q := Geometry2D.get_closest_point_to_segment(Vector2(x, z), Vector2(a.x, a.z), Vector2(b.x, b.z))
		var d := q.distance_to(Vector2(x, z)) - float(s[2])
		if d <= 0.5 and d < best_d:
			best_d = d
			var seg_len := maxf(0.001, Vector2(b.x - a.x, b.z - a.z).length())
			var t := clampf(q.distance_to(Vector2(a.x, a.z)) / seg_len, 0.0, 1.0)
			best_y = lerpf(a.y, b.y, t) + (0.02 if int(s[4]) == 4 else 0.042)
	return best_y if best_d < 1.0e8 else terrain_h


## true si el triángulo de terreno tapa la boca de un túnel (no se genera).
func hole(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var m := (a + b + c) / 3.0
	for s in _hash.get(Vector2i(floori(m.x / CELL), floori(m.z / CELL)), []):
		if not s[5]:
			continue
		var p: Vector3 = s[0]
		var q: Vector3 = s[1]
		var at := Geometry2D.get_closest_point_to_segment(Vector2(m.x, m.z), Vector2(p.x, p.z), Vector2(q.x, q.z))
		if at.distance_to(Vector2(m.x, m.z)) > float(s[2]) + 2.5:
			continue
		var y := (p.y + q.y) * 0.5
		if minf(a.y, minf(b.y, c.y)) < y + 6.4 and maxf(a.y, maxf(b.y, c.y)) > y + 0.2:
			return true
	return false


func in_tunnel(pos: Vector3) -> bool:
	for s in _hash.get(Vector2i(floori(pos.x / CELL), floori(pos.z / CELL)), []):
		if s[5]:
			var at := Geometry2D.get_closest_point_to_segment(Vector2(pos.x, pos.z), Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z))
			if at.distance_to(Vector2(pos.x, pos.z)) < float(s[2]) + 3.0 and pos.y < maxf(s[0].y, s[1].y) + 7.0:
				return true
	return false


## true si el punto está sobre una calzada (para no sembrar árboles en ella).
func near_road(x: float, z: float, margin: float) -> bool:
	for s in _hash.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var p := Geometry2D.get_closest_point_to_segment(Vector2(x, z), Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z))
		if p.distance_to(Vector2(x, z)) < float(s[2]) + margin:
			return true
	for r in _rb_hash.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		if Vector2(x - r.pos.x, z - r.pos.z).length() < float(r.radius) + 9.0 + margin:
			return true
	return false


## Punto de calzada (no puente ni túnel) a una distancia entre min_d y max_d de `pos`, o {}.
func sample_near(pos: Vector3, min_d: float, max_d: float) -> Dictionary:
	var found: Array = []
	for road in roads:
		if not (road.rect as Rect2).grow(max_d).has_point(Vector2(pos.x, pos.z)) or road.level >= 4:
			continue
		var pts: PackedVector3Array = road.pts
		for i in range(2, pts.size() - 2, 2):
			var d := Vector2(pts[i].x - pos.x, pts[i].z - pos.z).length()
			if d >= min_d and d <= max_d and road.bridge[i] == 0 and road.tunnel[i] == 0:
				var fwd := ((pts[i + 1] - pts[i]) * Vector3(1, 0, 1)).normalized()
				found.append({"idx": i, "pos": pts[i], "fwd": fwd, "right": fwd.cross(Vector3.UP), "road": road})
	if found.is_empty():
		return {}
	return found[GameState.rng.randi() % found.size()]


static func dirt() -> ShaderMaterial:
	return PuddleSystem.wet(CityDetail._grain("dirt", Color("#8c6f4a"), 0.22, 0.16, 0.1, 0.22, 0.98, 4.0), PuddleSystem.Surface.MUD, "dirt")


# ---------------------------------------------------------------- geometría por chunk
func build_chunk(parent: Node3D, origin: Vector2, size: float) -> void:
	var concrete := CityDetail.flat(Color("#9b9a94"), 0.92)
	var steel := CityDetail.flat(Color("#aab2bb"), 0.35, 0.8)
	var surf := {}
	var sleepers: Array = []
	for k in ["asphalt", "dirt", "shoulder", "lines", "ballast", "rail"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		surf[k] = [st, 0]
	var kit := StreetKit.new()
	var area := Rect2(origin, Vector2.ONE * size)
	var inside := func(p: Vector3) -> bool:
		return area.has_point(Vector2(p.x, p.z))
	var ck := Vector2i(floori(origin.x / size + 0.5), floori(origin.y / size + 0.5))
	for entry in _by_chunk.get(ck, []):
		var road: Dictionary = roads[entry[0]]
		var i: int = entry[1]
		var pts: PackedVector3Array = road.pts
		var half: float = road.width * 0.5
		var br: PackedByteArray = road.bridge
		var tn: PackedByteArray = road.tunnel
		var bank: PackedFloat32Array = road.bank
		var level: int = road.level
		var paved := level < 4
		var a := pts[i]
		var b := pts[i + 1]
		var mid := a.lerp(b, 0.5)
		var sa := _side(pts, i)
		var sb := _side(pts, i + 1)
		var own: int = entry[0]
		if level != RailwayNetworkGenerator.LEVEL:
			var cut := _trim(a, b, level, own)
			if cut.is_empty():
				continue
			a = cut[0]
			b = cut[1]
			if Vector2(b.x - a.x, b.z - a.z).length() < 0.14:
				continue
		if level == RailwayNetworkGenerator.LEVEL:
			var up_bridge := br[i] == 1 or br[i + 1] == 1
			RailwayNetworkGenerator.segment(surf, sleepers, a, b, sa, sb, up_bridge)
			if up_bridge:
				_bridge_span(parent, a, b, half, concrete, steel, i)
			if tn[i] == 1 or tn[i + 1] == 1:
				_tunnel_span(parent, road, i, concrete)
			continue
		var core := maxf(absf(mid.x), absf(mid.z))
		var lift := 0.042 if core < 125.0 else 0.036
		if level == 4:
			lift = 0.024
		var la := a - sa * half + Vector3(0, lift - bank[i] * half, 0)
		var ra := a + sa * half + Vector3(0, lift + bank[i] * half, 0)
		var lb := b - sb * half + Vector3(0, lift - bank[i + 1] * half, 0)
		var rb := b + sb * half + Vector3(0, lift + bank[i + 1] * half, 0)
		var key := "asphalt" if paved else "dirt"
		_quad(surf[key][0], la, ra, rb, lb)
		surf[key][1] += 1
		var on_bridge := br[i] == 1 or br[i + 1] == 1
		var in_tunnel_ := tn[i] == 1 or tn[i + 1] == 1
		if not on_bridge and not in_tunnel_ and core > WorldGenerator.CORE:  # arcén en talud
			var drop := Vector3(0, -0.46, 0)
			var off := (sa + sb) * 0.35
			if not _covered((la + lb) * 0.5 - off, own):
				_quad(surf.shoulder[0], la - sa * 1.35 + drop, la, lb, lb - sb * 1.35 + drop)
				surf.shoulder[1] += 1
			if not _covered((ra + rb) * 0.5 + off, own):
				_quad(surf.shoulder[0], ra, ra + sa * 1.35 + drop, rb + sb * 1.35 + drop, rb)
				surf.shoulder[1] += 1
		if paved and level != 2:
			var offs := [-1.0, 1.0]
			for side in offs:
				var f: float = (half - 0.42) / half
				var pa: Vector3 = a + sa * side * half * f + Vector3(0, lift + side * bank[i] * half * f + 0.022, 0)
				var pb: Vector3 = b + sb * side * half * f + Vector3(0, lift + side * bank[i + 1] * half * f + 0.022, 0)
				if not (_covered(pa, own) or _covered(pb, own) or _covered((pa + pb) * 0.5, own)):
					_quad(surf.lines[0], pa - sa * 0.08, pa + sa * 0.08, pb + sb * 0.08, pb - sb * 0.08)
					surf.lines[1] += 1
			var up := Vector3(0, lift + 0.022, 0)
			var dashes := [-0.5, 0.5] if level == 1 else [0.0]
			var junction_here := _covered(a, own) or _covered(b, own) or _covered(a.lerp(b, 0.5), own)
			if level == 1 and not junction_here:  # doble línea continua central en autovía
				for o in [-0.2, 0.2]:
					_quad(surf.lines[0], a + sa * (o - 0.07) + up, a + sa * (o + 0.07) + up, b + sb * (o + 0.07) + up, b + sb * (o - 0.07) + up)
			if i % 2 == 0 and not junction_here:
				var m := a.lerp(b, 0.55) + up
				for o in dashes:
					var shift: float = o * half
					_quad(surf.lines[0], a + up + sa * (shift - 0.08), a + up + sa * (shift + 0.08), m + sb * (shift + 0.08), m + sb * (shift - 0.08))
		if on_bridge:
			_bridge_span(parent, a, b, half, concrete, steel, i)
		if in_tunnel_:
			_tunnel_span(parent, road, i, concrete)
			continue
		if on_bridge:
			continue
		var town := String(road.name).begins_with("Calle") or String(road.name).begins_with("Avenida")
		var plain: bool = not town and road.name != "Servicio" and road.name != "Enlace" and not String(road.name).begins_with("Circunval")
		if i + 3 < pts.size() and tn[i + 3] == 1 and tn[i + 2] == 0:
			_sign_direction(parent, a + sa * (half + 2.0), b - a, "TÚNEL", 0, steel)
		if level < 3 and plain and core > 160.0 and i % 22 == 6:
			_sign_limit(parent, a + sa * (half + 1.6), b - a, "120" if core > 600.0 else "90", steel)
		elif level == 3 and plain and core > 170.0 and i % 40 == 20:
			_sign_limit(parent, a + sa * (half + 1.6), b - a, "70", steel)
		if i == 5 and level != 2 and plain:
			_sign_direction(parent, a + sa * (half + 2.2), b - a, String(road.name), int(pts.size() * STEP), steel)
		if level != 2 and plain:
			if i == pts.size() - 10:
				_sign_town(parent, a + sa * (half + 1.8), b - a, String(road.name), steel)
			if i == 10 and String(road.from) != "":
				_sign_town(parent, a - sa * (half + 1.8), a - b, String(road.from), steel)
		if (town or (level >= 2 and level <= 3 and mid.length() < 640.0 and core > 135.0)) and i % 4 == 1:
			var s := 1.0 if (i / 4) % 2 == 0 else -1.0
			var at := a + sa * s * (half + 1.7)
			at.y = gen.height(at.x, at.z)
			if not near_road(at.x, at.z, 0.3) and (not town or dir == null or not dir.blocked(at.x, at.z)):
				kit.add("lamp", at, -sa * s)
		if level >= 3 and plain and core > WorldGenerator.CORE and mid.x < -420.0:
			var at := a + sa * (half + 3.4)
			if not near_road(at.x, at.z, 1.0):
				var next := b + sb * (half + 3.4)
				at.y = gen.height(at.x, at.z)
				next.y = gen.height(next.x, next.z)
				kit.add_span("fence", at, next, 8.0)
	for j in junctions:
		if inside.call(j.pos) and (j.kind == "apron" or j.kind == "cross"):
			_patch(parent, surf, j, steel)
	for r in roundabouts:
		if inside.call(r.pos):
			if String(r.get("surface", "asphalt")) == "dirt":
				surf.dirt[1] += 1
				_roundabout(parent, surf.dirt[0], surf.lines[0], r, concrete, steel)
			else:
				surf.asphalt[1] += 1
				_roundabout(parent, surf.asphalt[0], surf.lines[0], r, concrete, steel)
	kit.commit(parent)
	if rail != null:
		RailwayNetworkGenerator.add_sleepers(parent, sleepers)
		for st in rail.stations:
			if inside.call(st.pos):
				rail.build_station(parent, st)
		for j in junctions:
			if j.kind == "rail" and inside.call(j.pos):
				rail.build_crossing(parent, j)
	var mats := {"asphalt": CityDetail.asphalt(), "dirt": dirt(), "shoulder": CityDetail.gravel(), "lines": CityDetail.flat(Color("#e8e8e2"), 0.7),
		"ballast": CityDetail.gravel(), "rail": CityDetail.flat(Color("#9aa0a8"), 0.3, 0.85)}
	var faces := PackedVector3Array()
	for k in surf:
		if surf[k][1] == 0:
			continue
		var st: SurfaceTool = surf[k][0]
		st.generate_normals()
		var mesh := st.commit()
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mats[k]
		if k == "lines":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			faces.append_array(mesh.get_faces())
		parent.add_child(mi)
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)


## Intersección real: el firme une los bordes de cada calzada con esquinas en curva; con línea de ceda,
## paso de peatones y señal en cada acceso. Los caminos de tierra mueren contra el asfalto sin parche.
func _patch(parent: Node3D, surf: Dictionary, j: Dictionary, steel: Material) -> void:
	if j.kind != "cross":
		return
	var c: Vector3 = j.pos
	var reach: float = float(j.size) * 0.5 + 6.0
	var c2 := Vector2(c.x, c.z)
	# ejes (y semianchos) de las calzadas que confluyen (por extremos o pasando por el cruce)
	var arms: Array = []
	for s in _hash.get(Vector2i(floori(c.x / CELL), floori(c.z / CELL)), []):
		if s[4] == RailwayNetworkGenerator.LEVEL or s[3] or s[5]:
			continue
		var s0 := Vector2(s[0].x, s[0].z)
		var s1 := Vector2(s[1].x, s[1].z)
		var q := Geometry2D.get_closest_point_to_segment(c2, s0, s1)
		if q.distance_to(c2) > reach + 3.0 or absf(((s[0].y + s[1].y) * 0.5) - c.y) > 1.8:
			continue
		for end_v: Vector2 in [s0, s1]:
			var d := end_v - c2
			if d.length() < 2.2:
				continue
			var n := d.normalized()
			if arms.any(func(o): return (o.n as Vector2).dot(n) > 0.88):
				continue
			arms.append({"n": n, "w": float(s[2])})
	if arms.size() < 3:
		return
	arms.sort_custom(func(a, b): return (a.n as Vector2).angle() < (b.n as Vector2).angle())
	var o := Vector2(c.x, c.z)
	var poly := PackedVector2Array()
	for i in arms.size():
		var a: Dictionary = arms[i]
		var b: Dictionary = arms[(i + 1) % arms.size()]
		var an: Vector2 = a.n
		var bn: Vector2 = b.n
		var a0 := o + an * reach - an.orthogonal() * -float(a.w)
		var a1 := o + an * reach + an.orthogonal() * -float(a.w)
		# orientación creciente en ángulo: primero el borde anterior y luego el siguiente
		if (a0 - o).angle_to(a1 - o) < 0.0:
			var t := a0
			a0 = a1
			a1 = t
		var b0 := o + bn * reach + bn.orthogonal() * float(b.w)
		var b1 := o + bn * reach - bn.orthogonal() * float(b.w)
		if (b0 - o).angle_to(b1 - o) < 0.0:
			b0 = b1
		poly.append(a0)
		poly.append(a1)
		var corner = Geometry2D.line_intersects_line(a1, -an, b0, -bn)
		if corner == null or (corner as Vector2).distance_to(o) > reach * 1.2:
			corner = (a1 + b0) * 0.5
		for k in range(1, 7):
			var t := k / 7.0
			poly.append(a1.lerp(corner, t).lerp((corner as Vector2).lerp(b0, t), t))
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		return
	var y := c.y + 0.056
	var st: SurfaceTool = surf.asphalt[0]
	for i in range(0, idx.size(), 3):
		var t0 := poly[idx[i]]
		var t1 := poly[idx[i + 1]]
		var t2 := poly[idx[i + 2]]
		var a3 := Vector3(t0.x, y, t0.y)
		var b3 := Vector3(t1.x, y, t1.y)
		var c3 := Vector3(t2.x, y, t2.y)
		if (b3 - a3).cross(c3 - a3).length_squared() < 1e-6:
			continue
		if (b3 - a3).cross(c3 - a3).y > 0.0:
			var swap3 := b3
			b3 = c3
			c3 = swap3
		for v3: Vector3 in [a3, b3, c3]:
			st.set_uv(Vector2(v3.x, v3.z) * 0.1)
			st.add_vertex(v3)
	surf.asphalt[1] += 1
	var up := Vector3(0, y - c.y + 0.016, 0)
	for arm: Dictionary in arms:
		var n := Vector3(arm.n.x, 0, arm.n.y)
		var side := n.cross(Vector3.UP)
		var w: float = arm.w
		var at := c + n * (reach + 0.3) + up
		_quad(surf.lines[0], at - side * (w - 0.3), at, at + n * 0.45, at - side * (w - 0.3) + n * 0.45)  # línea de ceda
		var stripes := int((w * 2.0 - 0.8) / 1.2)
		for z in stripes:   # paso de peatones a lo ancho de su calzada
			var q := at + n * 1.6 + side * (-w + 0.6 + z * 1.2)
			_quad(surf.lines[0], q, q + side * 0.55, q + side * 0.55 + n * 2.4, q + n * 2.4)
		var post := _post(parent, c + n * (reach + 0.6) - side * (w + 1.4), -n, 1.9, steel)
		_yield_sign(post, Vector3(0, 2.1, 0))
	surf.lines[1] += 1

func _yield_sign(n: Node3D, pos: Vector3) -> void:
	for spec in [[0.5, "#c4151c", 0.0], [0.34, "#f4f4f0", 0.012]]:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = spec[0]
		cm.bottom_radius = spec[0]
		cm.height = 0.03
		cm.radial_segments = 3
		mi.mesh = cm
		mi.material_override = CityDetail.flat(Color(spec[1]), 0.5)
		mi.position = pos + Vector3(0, 0, spec[2])
		mi.rotation = Vector3(PI * 0.5, 0, 0)
		n.add_child(mi)


func _side(pts: PackedVector3Array, i: int) -> Vector3:
	var d := pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
	d.y = 0.0
	return d.normalized().cross(Vector3.UP)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# orden horario visto desde arriba (cara frontal en Godot); evita triángulos degenerados (normales NaN)
	var emit_tri := func(p0: Vector3, p1: Vector3, p2: Vector3):
		var cr := (p1 - p0).cross(p2 - p0)
		if cr.length_squared() < 1e-6:
			return
		var seq := [p0, p2, p1] if cr.y > 0.0 else [p0, p1, p2]
		for v: Vector3 in seq:
			st.set_uv(Vector2(v.x, v.z) * 0.1)
			st.add_vertex(v)
	emit_tri.call(a, b, c)
	emit_tri.call(a, c, d)


func _solid(parent: Node3D, dims: Vector3, xf: Transform3D, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.transform = xf
	CityDetail.box(body, dims, Vector3.ZERO, mat)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = dims
	cs.shape = bs
	body.add_child(cs)
	parent.add_child(body)


func _bridge_span(parent: Node3D, a: Vector3, b: Vector3, half: float, concrete: Material, steel: Material, i: int) -> void:
	var d := b - a
	var basis_ := Basis.looking_at(d.normalized(), Vector3.UP)
	var mid := a.lerp(b, 0.5)
	var right := basis_.x
	_solid(parent, Vector3(half * 2.0 + 1.2, 0.7, d.length() + 0.4), Transform3D(basis_, mid - Vector3(0, 0.36, 0)), concrete)
	for side in [-1.0, 1.0]:
		_solid(parent, Vector3(0.3, 0.9, d.length() + 0.3), Transform3D(basis_, mid + right * side * (half + 0.45) + Vector3(0, 0.45, 0)), concrete)
		_solid(parent, Vector3(0.08, 0.1, d.length() + 0.3), Transform3D(basis_, mid + right * side * (half + 0.45) + Vector3(0, 1.12, 0)), steel)
		if i % 2 == 0:  # captafaros del guardarraíl
			var cat := CityDetail.box(parent, Vector3(0.02, 0.09, 0.14), Vector3.ZERO, PropFactory._glow(Color("#ffb02e")))
			cat.transform = Transform3D(basis_, mid + right * side * (half + 0.28) + Vector3(0, 0.72, 0))
	if i % 3 == 0:  # pilares hasta el lecho, salvo si debajo pasa otra vía
		var ground := gen.ground(mid.x, mid.z) - 1.0
		var top := mid.y - 0.7
		if top - ground > 1.0:
			for side in [0.0, -1.0, 1.0]:
				var at: Vector3 = mid + right * side * (half + 0.2)
				var free := true
				for s in _hash.get(Vector2i(floori(at.x / CELL), floori(at.z / CELL)), []):
					var q := Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z))
					if q.distance_to(Vector2(at.x, at.z)) < float(s[2]) + 1.0 and s[0].y < top - 3.0:
						free = false
				if free:
					var wide: float = half * 1.3 if side == 0.0 else 0.9
					_solid(parent, Vector3(wide, top - ground, 1.6), Transform3D(basis_, Vector3(at.x, (top + ground) * 0.5, at.z)), concrete)
					if side == 0.0:
						_solid(parent, Vector3(half * 2.0, 0.6, 2.2), Transform3D(basis_, Vector3(mid.x, top - 0.3, mid.z)), concrete)
					break


func _tunnel_span(parent: Node3D, road: Dictionary, i: int, concrete: Material) -> void:
	var pts: PackedVector3Array = road.pts
	var tn: PackedByteArray = road.tunnel
	var half: float = road.width * 0.5
	var a := pts[i]
	var b := pts[i + 1]
	var d := b - a
	var basis_ := Basis.looking_at(d.normalized(), Vector3.UP)
	var mid := a.lerp(b, 0.5)
	var wall := CityDetail.flat(Color("#7d7a72"), 0.9)
	for side in [-1.0, 1.0]:
		_solid(parent, Vector3(0.6, 6.4, d.length() + 0.5), Transform3D(basis_, mid + basis_.x * side * (half + 1.2) + Vector3(0, 3.0, 0)), wall)
	_solid(parent, Vector3(half * 2.0 + 3.0, 0.6, d.length() + 0.5), Transform3D(basis_, mid + Vector3(0, 6.3, 0)), wall)
	var strip := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.08, d.length() * 0.6)
	strip.mesh = bm
	strip.material_override = PropFactory._glow(Color("#ffd9a0"))
	strip.transform = Transform3D(basis_, mid + Vector3(0, 5.95, 0))
	parent.add_child(strip)
	if i % 3 == 0:
		var l := OmniLight3D.new()
		l.position = mid + Vector3(0, 5.0, 0)
		l.omni_range = 26.0
		l.light_energy = 1.3
		l.light_color = Color("#ffcf8a")
		l.distance_fade_enabled = true
		l.distance_fade_begin = 90.0
		parent.add_child(l)
	# bocas: aletas y dintel de hormigón hasta el terreno
	for end in [[i, a, tn[i] == 1 and (i == 0 or tn[i - 1] == 0)], [i + 1, b, tn[i + 1] == 1 and (i + 2 >= tn.size() or tn[i + 2] == 0)], [i, a, tn[i] == 0], [i + 1, b, tn[i + 1] == 0]]:
		if not end[2]:
			continue
		var p: Vector3 = end[1]
		var top := maxf(8.6, gen.ground(p.x, p.z) - p.y + 1.5)
		_solid(parent, Vector3(half * 2.0 + 3.0, top - 6.0, 1.2), Transform3D(basis_, p + Vector3(0, 6.0 + (top - 6.0) * 0.5, 0)), concrete)
		for side in [-1.0, 1.0]:
			_solid(parent, Vector3(5.0, top, 1.2), Transform3D(basis_, p + basis_.x * side * (half + 3.9) + Vector3(0, top * 0.5 - 0.3, 0)), concrete)


func _post(parent: Node3D, at: Vector3, direction: Vector3, height: float, steel: Material) -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(at.x, at.y - 0.25, at.z)
	n.rotation.y = atan2(-direction.x, -direction.z)  # la placa mira a quien se acerca
	parent.add_child(n)
	CityDetail.box(n, Vector3(0.09, height, 0.09), Vector3(0, height * 0.5, 0), steel)
	return n


func _text(n: Node3D, text: String, pos: Vector3, px: float, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = px
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	l.double_sided = false
	n.add_child(l)


func _disc(n: Node3D, radius: float, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.03
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.x = PI * 0.5
	n.add_child(mi)


## R-301: velocidad máxima.
func _sign_limit(parent: Node3D, at: Vector3, direction: Vector3, value: String, steel: Material) -> void:
	var n := _post(parent, at, direction, 2.3, steel)
	_disc(n, 0.45, Vector3(0, 2.5, 0.0), CityDetail.flat(Color("#c4151c"), 0.5))
	_disc(n, 0.35, Vector3(0, 2.5, 0.012), CityDetail.flat(Color("#f4f4f0"), 0.5))
	_text(n, value, Vector3(0, 2.5, 0.035), 0.0036, Color("#111111"))


## Cartel de dirección (azul).
func _sign_direction(parent: Node3D, at: Vector3, direction: Vector3, dest: String, meters: int, steel: Material) -> void:
	var n := _post(parent, at, direction, 2.4, steel)
	var label := "Autovía " + dest.substr(2) if dest.begins_with("A-") else dest
	if meters > 0:
		label += "\n%.1f km" % (meters / 1000.0)
	var w := maxf(2.2, dest.length() * 0.17)
	CityDetail.box(n, Vector3(w + 0.12, 1.12, 0.05), Vector3(0, 2.8, 0), CityDetail.flat(Color("#eef0f2"), 0.5))
	CityDetail.box(n, Vector3(w, 1.0, 0.06), Vector3(0, 2.8, 0.008), CityDetail.flat(Color("#1550a8"), 0.5))
	_text(n, label, Vector3(0, 2.8, 0.045), 0.0028, Color.WHITE)


## S-500: entrada a poblado.
func _sign_town(parent: Node3D, at: Vector3, direction: Vector3, town: String, steel: Material) -> void:
	var n := _post(parent, at, direction, 1.6, steel)
	var w := maxf(1.8, town.length() * 0.15)
	CityDetail.box(n, Vector3(w + 0.1, 0.62, 0.05), Vector3(0, 1.85, 0), CityDetail.flat(Color("#141414"), 0.5))
	CityDetail.box(n, Vector3(w, 0.52, 0.06), Vector3(0, 1.85, 0.008), CityDetail.flat(Color("#f2f2ee"), 0.5))
	_text(n, town.to_upper(), Vector3(0, 1.85, 0.045), 0.0022, Color("#101010"))


## Glorietas: simple, multicarril con isletas, turboglorieta, monumental y cul-de-sac.
func _roundabout(parent: Node3D, surf: SurfaceTool, lines: SurfaceTool, r: Dictionary, concrete: Material, steel: Material) -> void:
	var c: Vector3 = r.pos
	var type: String = r.type
	var is_cul := type == "culdesac"
	var is_dirt := String(r.get("surface", "asphalt")) == "dirt"
	var wide := type != "simple" and not is_cul
	var outer: float = outer_radius(r)
	var inner: float = float(r.get("inner", r.radius - (5.0 if wide else 6.5)))
	var mark := func(a0: float, a1: float, radius: float, w: float):
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var up := Vector3(0, 0.068, 0)
		_quad(lines, c + d0 * radius + up, c + d0 * (radius + w) + up, c + d1 * (radius + w) + up, c + d1 * radius + up)
	var segs := 36 if is_cul else 64
	for i in segs:
		var a0 := TAU * i / float(segs)
		var a1 := TAU * (i + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var up := Vector3(0, 0.026 if is_dirt else 0.048, 0)
		if inner > 0.2:
			_quad(surf, c + d0 * inner + up, c + d0 * outer + up, c + d1 * outer + up, c + d1 * inner + up)
		else:
			var t_v := [c + up, c + d0 * outer + up, c + d1 * outer + up]
			if (t_v[1] - t_v[0]).cross(t_v[2] - t_v[0]).y > 0.0:
				var sw: Vector3 = t_v[1]
				t_v[1] = t_v[2]
				t_v[2] = sw
			for v: Vector3 in t_v:
				surf.set_uv(Vector2(v.x, v.z) * 0.1)
				surf.add_vertex(v)
		if not is_cul and not is_dirt:
			mark.call(a0, a1, outer - 0.35, 0.15)
		if type == "multi" or type == "monumental":
			if i % 2 == 0:
				mark.call(a0, a1, (inner + outer) * 0.5, 0.14)
		elif type == "turbo":  # separador en espiral que impide cambiar de carril
			var turn := fposmod(float(i) / 32.0, 1.0)
			var rad := lerpf(inner + 2.2, (inner + outer) * 0.5 + 1.6, turn)
			if turn < 0.82:
				var at := c + d0.slerp(d1, 0.5) * rad
				_solid(parent, Vector3(0.28, 0.12, rad * TAU / 64.0 + 0.1), Transform3D(Basis(Vector3.UP, -(a0 + a1) * 0.5), at + Vector3(0, 0.1, 0)), concrete)
	# unión continua con cada vía entrante o saliente en su cota exacta
	for a: Vector3 in r.arms:
		var n := (a * Vector3(1, 0, 1)).normalized()
		var side := n.cross(Vector3.UP)
		var arm_half: float = float(r.get("road_w", 10.4)) * 0.5 + (0.6 if not is_cul else 0.25)
		var up_apron := Vector3(0, 0.025 if is_dirt else 0.046, 0)
		var p_in := c + n * (outer - 1.2) + up_apron
		var p_out := c + n * (outer + 0.65) + up_apron
		_quad(surf, p_in - side * arm_half, p_in + side * arm_half, p_out + side * arm_half, p_out - side * arm_half)
	# borde exterior continuo (bordillo biselado en cul-de-sac urbano o faldón de grava)
	var skirt := CityDetail.gravel()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var d0 := Vector3(cos(TAU * i / float(segs)), 0, sin(TAU * i / float(segs)))
		var d1 := Vector3(cos(TAU * (i + 1) / float(segs)), 0, sin(TAU * (i + 1) / float(segs)))
		if is_cul and not is_dirt:
			_quad(st, c + d0 * outer + Vector3(0, 0.04, 0), c + d0 * (outer + 0.25) + Vector3(0, 0.14, 0),
				c + d1 * (outer + 0.25) + Vector3(0, 0.14, 0), c + d1 * outer + Vector3(0, 0.04, 0))
			_quad(st, c + d0 * (outer + 0.25) + Vector3(0, 0.14, 0), c + d0 * (outer + 1.4) + Vector3(0, -0.24, 0),
				c + d1 * (outer + 1.4) + Vector3(0, -0.24, 0), c + d1 * (outer + 0.25) + Vector3(0, 0.14, 0))
		else:
			_quad(st, c + d0 * outer + Vector3(0, 0.02, 0), c + d0 * (outer + 1.8) + Vector3(0, -0.28, 0),
				c + d1 * (outer + 1.8) + Vector3(0, -0.28, 0), c + d1 * outer + Vector3(0, 0.02, 0))
	st.generate_normals()
	var ring := MeshInstance3D.new()
	ring.mesh = st.commit()
	ring.material_override = concrete if (is_cul and not is_dirt) else skirt
	parent.add_child(ring)
	# isleta central con bordillo biselado continuo, césped abombado bien triangulado y colisión cilíndrica
	if inner > 1.0:
		_garden(parent, c, inner)
		var kerb_st := SurfaceTool.new()
		kerb_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var dome_st := SurfaceTool.new()
		dome_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var inner_top := inner - 0.26
		for i in segs:
			var a0 := TAU * i / float(segs)
			var a1 := TAU * (i + 1) / float(segs)
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			_quad(kerb_st, c + d0 * (inner + 0.14) + Vector3(0, 0.03, 0), c + d0 * inner + Vector3(0, 0.22, 0),
				c + d1 * inner + Vector3(0, 0.22, 0), c + d1 * (inner + 0.14) + Vector3(0, 0.03, 0))
			_quad(kerb_st, c + d0 * inner + Vector3(0, 0.22, 0), c + d0 * inner_top + Vector3(0, 0.24, 0),
				c + d1 * inner_top + Vector3(0, 0.24, 0), c + d1 * inner + Vector3(0, 0.22, 0))
			var mid_r := inner_top * 0.55
			var mid_h := 0.34
			var ctr_h := 0.44
			_quad(dome_st, c + d0 * inner_top + Vector3(0, 0.22, 0), c + d0 * mid_r + Vector3(0, mid_h, 0),
				c + d1 * mid_r + Vector3(0, mid_h, 0), c + d1 * inner_top + Vector3(0, 0.22, 0))
			var fan := [c + Vector3(0, ctr_h, 0), c + d1 * mid_r + Vector3(0, mid_h, 0), c + d0 * mid_r + Vector3(0, mid_h, 0)]
			if (fan[1] - fan[0]).cross(fan[2] - fan[0]).y > 0.0:
				var sw: Vector3 = fan[1]
				fan[1] = fan[2]
				fan[2] = sw
			for v: Vector3 in fan:
				dome_st.set_uv(Vector2(v.x, v.z) * 0.15)
				dome_st.add_vertex(v)
		kerb_st.generate_normals()
		var kerb_mi := MeshInstance3D.new()
		kerb_mi.mesh = kerb_st.commit()
		kerb_mi.material_override = concrete
		parent.add_child(kerb_mi)
		dome_st.generate_normals()
		var island := MeshInstance3D.new()
		island.mesh = dome_st.commit()
		island.material_override = CityDetail.grass()
		parent.add_child(island)
		if inner > 1.8:
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = inner - 0.1
			cyl.height = 0.55
			cs.shape = cyl
			body.position = c + Vector3(0, 0.18, 0)
			body.add_child(cs)
			parent.add_child(body)
	if is_cul:
		return
	if type == "monumental":
		PropFactory.cylinder(parent, 5.0, 0.7, c + Vector3(0, 0.6, 0), concrete, true)
		PropFactory.cylinder(parent, 4.5, 0.1, c + Vector3(0, 0.97, 0), CityDetail.flat(Color("#3f86a8"), 0.08), false)
		PropFactory.cylinder(parent, 0.8, 14.0, c + Vector3(0, 7.6, 0), CityDetail.flat(Color("#d9d2bf"), 0.7), false)
		PropFactory.cylinder(parent, 1.5, 1.2, c + Vector3(0, 15.2, 0), CityDetail.flat(Color("#b8912f"), 0.3, 0.9), false)
	# accesos: isleta separadora biselada y bien triangulada, línea de ceda, paso de peatones y señales
	var sep_st := SurfaceTool.new()
	sep_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sep_faces := PackedVector3Array()
	for a: Vector3 in r.arms:
		var side := a.cross(Vector3.UP)
		var up := Vector3(0, 0.068, 0)
		var base := c + a * (outer + 0.3)
		_quad(lines, base - side * 4.0 + up, base + side * 4.0 + up, base + side * 4.0 + a * 0.4 + up, base - side * 4.0 + a * 0.4 + up)
		if wide:
			var s_mid := c + a * (outer + 6.4)
			var pts_w := [
				s_mid - a * 2.5 - side * 0.62, s_mid - a * 2.5 + side * 0.62,
				s_mid + a * 0.8 + side * 0.42, s_mid + a * 2.5 + side * 0.14,
				s_mid + a * 2.5 - side * 0.14, s_mid + a * 0.8 - side * 0.42,
			]
			var y_bot := Vector3(0, 0.03, 0)
			var y_top := Vector3(0, 0.19, 0)
			for wi in pts_w.size():
				var p0: Vector3 = pts_w[wi]
				var p1: Vector3 = pts_w[(wi + 1) % pts_w.size()]
				var in0: Vector3 = s_mid.lerp(p0, 0.78)
				var in1: Vector3 = s_mid.lerp(p1, 0.78)
				_quad(sep_st, p0 + y_bot, in0 + y_top, in1 + y_top, p1 + y_bot)
				var s_tri := [s_mid + y_top, in0 + y_top, in1 + y_top]
				if (s_tri[1] - s_tri[0]).cross(s_tri[2] - s_tri[0]).length_squared() >= 1e-6:
					if (s_tri[1] - s_tri[0]).cross(s_tri[2] - s_tri[0]).y > 0.0:
						var sws: Vector3 = s_tri[1]
						s_tri[1] = s_tri[2]
						s_tri[2] = sws
					for sv: Vector3 in s_tri:
						sep_st.set_uv(Vector2(sv.x, sv.z) * 0.1)
						sep_st.add_vertex(sv)
			for t in [pts_w[0], pts_w[1], pts_w[2], pts_w[0], pts_w[2], pts_w[5], pts_w[5], pts_w[2], pts_w[3], pts_w[5], pts_w[3], pts_w[4]]:
				sep_faces.append(t + y_top)
		if wide and r.urban:   # en carretera abierta no hay paso de peatones
			for z in 6:
				var q := c + a * (outer + 11.0) + side * (-5.0 + z * 2.0) + up
				_quad(lines, q, q + side * 0.8, q + side * 0.8 + a * 2.8, q + a * 2.8)
		var at := c + a * (outer + 2.0) - side * (outer * 0.45 + 2.0)
		var n := _post(parent, at, -a, 2.0, steel)
		_disc(n, 0.42, Vector3(0, 2.2, 0.0), CityDetail.flat(Color("#1550a8"), 0.5))  # R-402
		_text(n, "↻", Vector3(0, 2.2, 0.035), 0.0058, Color.WHITE)
		_yield_sign(n, Vector3(0, 1.35, 0.06))
	if wide and not r.arms.is_empty():
		sep_st.generate_normals()
		var sep_mi := MeshInstance3D.new()
		sep_mi.mesh = sep_st.commit()
		sep_mi.material_override = concrete
		parent.add_child(sep_mi)
		if not sep_faces.is_empty():
			var s_body := StaticBody3D.new()
			var s_cs := CollisionShape3D.new()
			var s_sh := ConcavePolygonShape3D.new()
			s_sh.backface_collision = true
			s_sh.set_faces(sep_faces)
			s_cs.shape = s_sh
			s_body.add_child(s_cs)
			parent.add_child(s_body)


## Isleta ajardinada: flores y arbustos.
func _garden(parent: Node3D, c: Vector3, inner: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(c)
	var out := {"flowers": [], "bush": []}
	var clear := 5.4 if inner > 9.0 else 0.0
	for i in mini(220, int(inner * inner * 1.4)):
		var a := rng.randf() * TAU
		var d := maxf(clear, sqrt(rng.randf()) * (inner - 0.6))
		var kind := "bush" if i % 7 == 0 else "flowers"
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.1))
		out[kind].append(Transform3D(b, c + Vector3(cos(a) * d, 0.32, sin(a) * d)))
	for k in out:
		if not out[k].is_empty():
			FloraLibrary.scatter(parent, k, out[k])
