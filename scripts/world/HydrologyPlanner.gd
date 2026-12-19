class_name HydrologyPlanner
extends RefCounted
## Ríos, lagos y arroyos siguiendo la pendiente real. Una "inundación por prioridad" sobre una
## rejilla de 32 m da a cada celda su camino de bajada hasta el mar o el embalse; desde los
## manantiales altos se recorre ese camino y se excava el cauce con agua siempre descendente.

const CELL := 32.0
const HASH := 64.0
const MARGIN := 48.0

var gen: WorldGenerator
var streams: Array = []   # {pts: PackedVector3Array (y = lámina), half: PackedFloat32Array, end: String}
var lakes: Array = []     # {pos: Vector3 (y = lámina), radius}
var _hash := {}           # Vector2i -> Array de [a, b, semiancho_a, semiancho_b]
var _n := 0


func _init(g: WorldGenerator) -> void:
	gen = g


func plan(sites: Array) -> void:
	var half := WorldGenerator.HALF_WORLD
	_n = int(half * 2.0 / CELL) + 1
	var total := _n * _n
	var h := PackedFloat32Array()
	var cost := PackedFloat32Array()   # altura + penalización: el agua rodea ciudad y recintos
	var filled := PackedFloat32Array()
	var parent := PackedInt32Array()
	var seen := PackedByteArray()
	h.resize(total)
	cost.resize(total)
	filled.resize(total)
	parent.resize(total)
	seen.resize(total)
	var heap: Array = []
	for j in _n:
		for i in _n:
			var c := j * _n + i
			var x := -half + i * CELL
			var z := -half + j * CELL
			h[c] = gen.raw_height(x, z)
			cost[c] = h[c]
			if maxf(absf(x), absf(z)) < 430.0:
				cost[c] += 60.0
			for s in sites:
				if Vector2(x - s.pos.x, z - s.pos.z).length() < float(s.radius) + 40.0 and s.type != "presa":
					cost[c] += 40.0
			parent[c] = -1
			var reservoir := z < WorldGenerator.DAM_Z and gen.river_distance(x, z) < 70.0
			var outlet := h[c] < WorldGenerator.SEA_LEVEL - 0.5 or reservoir or i == 0 or j == 0 or i == _n - 1 or j == _n - 1
			if outlet:
				filled[c] = WorldGenerator.RESERVOIR_LEVEL if reservoir else cost[c]
				seen[c] = 1
				_push(heap, filled[c], c)
	while not heap.is_empty():
		var top: Array = _pop(heap)
		var c: int = top[1]
		var ci := c % _n
		var cj := c / _n
		for dj in range(-1, 2):
			for di in range(-1, 2):
				var i := ci + di
				var j := cj + dj
				if (di == 0 and dj == 0) or i < 0 or j < 0 or i >= _n or j >= _n:
					continue
				var k := j * _n + i
				if seen[k] == 1:
					continue
				seen[k] = 1
				parent[k] = c
				filled[k] = maxf(cost[k], filled[c] + 0.01 * (1.4 if di != 0 and dj != 0 else 1.0))
				_push(heap, filled[k], k)
	_trace(h, parent)
	_place_lakes(sites)
	_index()


func _push(heap: Array, key: float, id: int) -> void:
	heap.append([key, id])
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if heap[p][0] <= heap[i][0]:
			break
		var t = heap[p]
		heap[p] = heap[i]
		heap[i] = t
		i = p


func _pop(heap: Array) -> Array:
	var out: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i := 0
		var n := heap.size()
		while true:
			var l := i * 2 + 1
			var m := i
			if l < n and heap[l][0] < heap[m][0]:
				m = l
			if l + 1 < n and heap[l + 1][0] < heap[m][0]:
				m = l + 1
			if m == i:
				break
			var t = heap[m]
			heap[m] = heap[i]
			heap[i] = t
			i = m
	return out


## Manantiales en lo alto (montaña y lomas) y recorrido aguas abajo hasta mar, embalse o confluencia.
func _trace(h: PackedFloat32Array, parent: PackedInt32Array) -> void:
	var half := WorldGenerator.HALF_WORLD
	var candidates: Array = []
	for j in range(4, _n - 4, 2):
		for i in range(4, _n - 4, 2):
			var c := j * _n + i
			var x := -half + i * CELL
			var z := -half + j * CELL
			if h[c] > 6.0 and maxf(absf(x), absf(z)) > 600.0 and z < gen.coast_z(x) - 400.0:
				candidates.append([h[c], c, Vector2(x, z)])
	candidates.sort_custom(func(a, b): return a[0] > b[0])
	var springs: Array = []
	var west := 0
	for cand in candidates:
		var p: Vector2 = cand[2]
		var is_west := p.x < -500.0 and p.y > -400.0
		if springs.size() >= 9 or (is_west and west >= 3) or (not is_west and springs.size() - west >= 6):
			continue
		var near := false
		for s in springs:
			if (s[2] as Vector2).distance_to(p) < 430.0:
				near = true
		if near:
			continue
		springs.append(cand)
		if is_west:
			west += 1
	var used := {}  # celda -> lámina del río que ya pasa por ella
	for s in springs:
		var cells: Array = [int(s[1])]
		while parent[cells[-1]] >= 0 and not used.has(cells[-1]) and cells.size() < 400:
			cells.append(parent[cells[-1]])
		if cells.size() < 10:
			continue
		var last: int = cells[-1]
		var lx := -half + (last % _n) * CELL
		var lz := -half + (last / _n) * CELL
		var kind := "mar"
		var end_level := WorldGenerator.SEA_LEVEL
		if used.has(last):
			kind = "confluencia"
			end_level = used[last]
		elif lz < WorldGenerator.DAM_Z and gen.river_distance(lx, lz) < 110.0:
			kind = "embalse"
			end_level = WorldGenerator.RESERVOIR_LEVEL
		var ctrl := PackedVector3Array()
		for c in cells:
			ctrl.append(Vector3(-half + (c % _n) * CELL, 0, -half + (c / _n) * CELL))
		for _pass in 3:
			for i in range(1, ctrl.size() - 1):
				ctrl[i] = ctrl[i] * 0.5 + (ctrl[i - 1] + ctrl[i + 1]) * 0.25
		var pts := PackedVector3Array()
		for i in ctrl.size() - 1:
			for k in 4:
				pts.append(ctrl[i].lerp(ctrl[i + 1], k / 4.0))
		pts.append(ctrl[ctrl.size() - 1])
		var widths := PackedFloat32Array()
		var level := 1.0e9
		for i in pts.size():
			var p := pts[i]
			level = maxf(end_level, minf(level, gen.raw_height(p.x, p.z) - 0.6))
			pts[i] = Vector3(p.x, level, p.z)
			widths.append(2.2 + 4.6 * float(i) / pts.size())
		for c in cells:
			if not used.has(c):
				var x: float = -half + (int(c) % _n) * CELL
				var z: float = -half + (int(c) / _n) * CELL
				used[c] = maxf(end_level, gen.raw_height(x, z) - 0.6) if c != last else end_level
		streams.append({"pts": pts, "half": widths, "end": kind})


## Dos o tres lagos en mitad de los arroyos más largos, lejos de recintos.
func _place_lakes(sites: Array) -> void:
	var order := streams.duplicate()
	order.sort_custom(func(a, b): return a.pts.size() > b.pts.size())
	for st in order:
		if lakes.size() >= 3:
			break
		var pts: PackedVector3Array = st.pts
		for frac in [0.45, 0.62, 0.3]:
			var i := int(pts.size() * frac)
			var c := pts[i]
			if gen.base_height_uncarved(c.x, c.z) - c.y > 6.0 or c.y < WorldGenerator.SEA_LEVEL + 1.5 or maxf(absf(c.x), absf(c.z)) < 560.0:
				continue
			var clear := true
			for s in sites:
				if Vector2(c.x - s.pos.x, c.z - s.pos.z).length() < float(s.radius) + 120.0:
					clear = false
			if not clear:
				continue
			var radius := 42.0 + (hash(i) % 20)
			lakes.append({"pos": c, "radius": radius})
			for k in pts.size():  # lámina plana dentro del lago, sin dejar de bajar
				var d := Vector2(pts[k].x - c.x, pts[k].z - c.z).length()
				if d < radius + 4.0:
					pts[k].y = c.y
				elif k < i:
					pts[k].y = maxf(pts[k].y, c.y)
				else:
					pts[k].y = minf(pts[k].y, c.y)
			st.pts = pts
			break


func _index() -> void:
	for st in streams:
		var pts: PackedVector3Array = st.pts
		var w: PackedFloat32Array = st.half
		for i in pts.size() - 1:
			var seg := [pts[i], pts[i + 1], w[i], w[i + 1]]
			var lo := Vector2(minf(pts[i].x, pts[i + 1].x), minf(pts[i].z, pts[i + 1].z)) - Vector2.ONE * MARGIN
			var hi := Vector2(maxf(pts[i].x, pts[i + 1].x), maxf(pts[i].z, pts[i + 1].z)) + Vector2.ONE * MARGIN
			for cx in range(floori(lo.x / HASH), floori(hi.x / HASH) + 1):
				for cz in range(floori(lo.y / HASH), floori(hi.y / HASH) + 1):
					var k := Vector2i(cx, cz)
					if not _hash.has(k):
						_hash[k] = []
					_hash[k].append(seg)


## [distancia, lámina, semiancho] del cauce más cercano, o [] si no hay ninguno en la zona.
func nearest(x: float, z: float) -> Array:
	var best := 1.0e18
	var out: Array = []
	for s in _hash.get(Vector2i(floori(x / HASH), floori(z / HASH)), []):
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var abx := b.x - a.x
		var abz := b.z - a.z
		var t := clampf(((x - a.x) * abx + (z - a.z) * abz) / maxf(0.001, abx * abx + abz * abz), 0.0, 1.0)
		var dx := x - a.x - abx * t
		var dz := z - a.z - abz * t
		var d := dx * dx + dz * dz
		if d < best:
			best = d
			out = [d, lerpf(a.y, b.y, t), lerpf(s[2], s[3], t)]
	if not out.is_empty():
		out[0] = sqrt(out[0])
	return out


func carve(x: float, z: float, h: float) -> float:
	var near := nearest(x, z)
	if not near.is_empty():
		var d: float = near[0]
		var level: float = near[1]
		var w: float = near[2]
		if d < w:
			h = minf(h, level - 1.3 + 0.8 * pow(d / w, 2.0))
		else:
			if h < level + 0.35 and level > WorldGenerator.SEA_LEVEL + 0.1:  # ribera que contiene el agua
				h = lerpf(level + 0.35, h, smoothstep(w + 3.0, w + 12.0, d))
				if d < w + 1.0:
					h = lerpf(level - 0.5, h, (d - w))
			var bank := 5.0 + clampf((h - level) * 1.5, 0.0, 34.0)
			if d < w + bank and h > level:
				h = lerpf(level + 0.1, h, smoothstep(w, w + bank, d))
	for l in lakes:
		var p: Vector3 = l.pos
		var r: float = l.radius
		var dl := Vector2(x - p.x, z - p.z).length()
		if dl < r:
			h = minf(h, p.y - 0.5 - 2.3 * (1.0 - pow(dl / r, 2.0)))
		elif dl < r + 30.0:
			var shore := p.y + 0.4
			h = lerpf(shore, h, smoothstep(r + 4.0, r + 30.0, dl)) if dl > r + 4.0 else lerpf(p.y - 0.5, shore, (dl - r) / 4.0)
	return h


## Cota del agua dulce en el punto, o NAN si no hay cauce ni lago.
func level_at(x: float, z: float) -> float:
	for l in lakes:
		if Vector2(x - l.pos.x, z - l.pos.z).length() < float(l.radius) + 2.0:
			return l.pos.y
	var near := nearest(x, z)
	if not near.is_empty() and float(near[0]) < float(near[2]) + 1.0:
		return near[1]
	return NAN


## true si el punto está en agua o en la orilla inmediata (no sembrar árboles).
func near_water(x: float, z: float, margin: float) -> bool:
	for l in lakes:
		if Vector2(x - l.pos.x, z - l.pos.z).length() < float(l.radius) + margin:
			return true
	var near := nearest(x, z)
	return not near.is_empty() and float(near[0]) < float(near[2]) + margin


# ---------------------------------------------------------------- geometría por chunk
func build_chunk(parent: Node3D, origin: Vector2, size: float) -> void:
	var area := Rect2(origin, Vector2.ONE * size)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for stream in streams:
		var pts: PackedVector3Array = stream.pts
		var w: PackedFloat32Array = stream.half
		for i in pts.size() - 1:
			var mid := pts[i].lerp(pts[i + 1], 0.5)
			if not area.has_point(Vector2(mid.x, mid.z)) or mid.y <= WorldGenerator.SEA_LEVEL + 0.05:
				continue
			any = true
			var sa := _side(pts, i) * (w[i] + 0.7)
			var sb := _side(pts, i + 1) * (w[i + 1] + 0.7)
			var quad := [pts[i] - sa, pts[i + 1] - sb, pts[i + 1] + sb, pts[i] - sa, pts[i + 1] + sb, pts[i] + sa]
			for v: Vector3 in quad:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
			if i % 3 == 0:  # volumen de vadeo
				var end := pts[mini(i + 3, pts.size() - 1)]
				var d := end - pts[i]
				var centre := pts[i].lerp(end, 0.5)
				var zone := WaterZone.create(centre, Vector2(w[i] * 2.0, Vector2(d.x, d.z).length() + 1.0), 1.4, false)
				zone.rotation.y = atan2(d.x, d.z)
				parent.add_child(zone)
	for l in lakes:
		var p: Vector3 = l.pos
		if not area.has_point(Vector2(p.x, p.z)):
			continue
		any = true
		var r: float = l.radius + 2.5
		for k in 40:
			var a0 := TAU * k / 40.0
			var a1 := TAU * (k + 1) / 40.0
			for ring in 4:
				var r0 := r * ring / 4.0
				var r1 := r * (ring + 1) / 4.0
				var q := [Vector3(cos(a0) * r0, 0, sin(a0) * r0), Vector3(cos(a0) * r1, 0, sin(a0) * r1),
					Vector3(cos(a1) * r1, 0, sin(a1) * r1), Vector3(cos(a1) * r0, 0, sin(a1) * r0)]
				for idx in [0, 1, 2, 0, 2, 3]:
					st.set_normal(Vector3.UP)
					st.add_vertex(p + q[idx] + Vector3(0, 0.01, 0))
		parent.add_child(WaterZone.create(p, Vector2.ONE * l.radius * 1.7, 2.8, false))
	if not any:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = WaterZone.material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _side(pts: PackedVector3Array, i: int) -> Vector3:
	var d := pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
	d.y = 0.0
	return d.normalized().cross(Vector3.UP)
