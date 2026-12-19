class_name SidewalkBuilder
extends Node3D
## Aceras, bordillos, pasos de cebra, plazas de aparcamiento, farolas, bancos y arbolado.
## Varios tipos de acera: losa de hormigón, baldosa hidráulica, adoquín y granito de plaza.

enum Kind { CONCRETE, HYDRAULIC, COBBLE, GRANITE, KERB, TACTILE }

const H := 0.15                 # altura de la acera sobre la calzada
const KERB_W := 0.22

static var _mats := {}

var world: WorldBuilder
var _st := {}                    # SurfaceTool por tipo de material
var _paint: SurfaceTool          # marcas viales blancas
var _paint_blue: SurfaceTool


# ---------------------------------------------------------------- texturas procedurales
static func _noise(rng: RandomNumberGenerator, amp: float) -> float:
	return rng.randf_range(-amp, amp)


static func _make_image(kind: int) -> Image:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + kind
	match kind:
		Kind.CONCRETE:
			for y in n:
				for x in n:
					var c := 0.66 + _noise(rng, 0.025)
					if x % 64 < 2 or y % 64 < 2:
						c = 0.40
					img.set_pixel(x, y, Color(c, c * 1.005, c * 0.99))
		Kind.HYDRAULIC:
			for y in n:
				for x in n:
					var cx := x % 32
					var cy := y % 32
					var col := Color("#a9503f")
					var edge := minf(minf(cx, 31 - cx), minf(cy, 31 - cy))
					if edge < 2:
						col = Color("#5a2f27")
					elif edge < 8 and edge > 5:
						col = Color("#d8a897")
					elif (cx > 12 and cx < 19) or (cy > 12 and cy < 19):
						col = Color("#8f4033")
					var j := _noise(rng, 0.03)
					img.set_pixel(x, y, Color(col.r + j, col.g + j, col.b + j))
		Kind.COBBLE:
			for y in n:
				for x in n:
					var row := y / 16
					var xo := (x + (row % 2) * 16) % 32
					var cell := (x + (row % 2) * 16) / 32
					var yy := y % 16
					var base := 0.36 + 0.02 * float((cell * 7 + row * 13) % 7)
					if xo < 2 or yy < 2:
						base = 0.20
					base += _noise(rng, 0.02)
					img.set_pixel(x, y, Color(base, base * 1.02, base * 1.06))
		Kind.GRANITE:
			for y in n:
				for x in n:
					var c := 0.60 + _noise(rng, 0.03)
					if x % 128 < 2 or y % 64 < 2:
						c = 0.52
					img.set_pixel(x, y, Color(c, c * 0.96, c * 0.86))
		Kind.KERB:
			for y in n:
				for x in n:
					var c := 0.74 + _noise(rng, 0.03)
					if x % 64 < 1:
						c = 0.5
					img.set_pixel(x, y, Color(c, c, c * 1.02))
		Kind.TACTILE:
			for y in n:
				for x in n:
					var dot := ((x % 16) - 8) * ((x % 16) - 8) + ((y % 16) - 8) * ((y % 16) - 8) < 14
					var c := Color("#f0cc1c") if dot else Color("#c9a410")
					img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return img


static func material(kind: int) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(_make_image(kind))
	m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	m.roughness = 0.92
	_mats[kind] = PuddleSystem.wet(m, PuddleSystem.Surface.COBBLE if kind == Kind.COBBLE else PuddleSystem.Surface.PAVING, "walk%d" % kind)
	return _mats[kind]


# ---------------------------------------------------------------- geometría
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, up_hint: Vector3) -> void:
	var cr := (b - a).cross(c - a)
	if cr.length_squared() < 1e-6:
		return
	var nrm := cr.normalized()
	if nrm.dot(up_hint) < 0.0:
		var t := b
		b = d
		d = t
		nrm = -nrm
	for p: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(nrm)
		st.set_uv(Vector2(p.x, p.z) * 0.2)
		st.add_vertex(p)


func _get_st(kind: int) -> SurfaceTool:
	if not _st.has(kind):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[kind] = s
	return _st[kind]


static func _normals(pts: PackedVector3Array, closed: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := pts.size()
	for i in n:
		var prev := pts[(i - 1 + n) % n] if (closed or i > 0) else pts[i]
		var nxt := pts[(i + 1) % n] if (closed or i < n - 1) else pts[i]
		var d := nxt - prev
		d.y = 0.0
		d = d.normalized()
		out.append(d.cross(Vector3.UP))
	return out


## Divide un trazado en tramos continuos descartando los puntos donde `skip` devuelve true.
static func _runs(pts: PackedVector3Array, closed: bool, skip: Callable) -> Array:
	var runs: Array = []
	var n := pts.size()
	var start := 0
	if closed:
		var found := -1
		for i in n:
			if skip.call(pts[i]):
				found = i
				break
		if found < 0:
			return [pts]
		start = found
	var cur := PackedVector3Array()
	for k in n:
		var i := (start + k) % n
		if skip.call(pts[i]):
			if cur.size() >= 2:
				runs.append(cur)
			cur = PackedVector3Array()
		else:
			cur.append(pts[i])
	if cur.size() >= 2:
		runs.append(cur)
	return runs


## Acera a lo largo de `pts`. `o_kerb` es el desplazamiento lateral del bordillo respecto a la línea
## y `side` (+1/-1) indica hacia dónde crece la acera. `kind_fn(punto)` elige el tipo de pavimento.
func _sidewalk(pts: PackedVector3Array, closed: bool, o_kerb: float, side: float, width: float, kind_fn: Callable) -> void:
	var nrm := _normals(pts, closed)
	var n := pts.size()
	var segs := n if closed else n - 1
	var k_st := _get_st(Kind.KERB)
	for i in segs:
		var j := (i + 1) % n
		var kind: int = kind_fn.call(pts[i])
		var w_st := _get_st(kind)
		var p0 := Vector3(pts[i].x, 0.0, pts[i].z)
		var p1 := Vector3(pts[j].x, 0.0, pts[j].z)
		if p0.distance_squared_to(p1) < 0.0025:
			continue
		var a_k := p0 + nrm[i] * o_kerb
		var b_k := p1 + nrm[j] * o_kerb
		var a_k2 := p0 + nrm[i] * (o_kerb + side * KERB_W)
		var b_k2 := p1 + nrm[j] * (o_kerb + side * KERB_W)
		var a_w := p0 + nrm[i] * (o_kerb + side * (KERB_W + width))
		var b_w := p1 + nrm[j] * (o_kerb + side * (KERB_W + width))
		var hv := Vector3(0, H, 0)
		var road_n := -nrm[i] * side
		_quad(k_st, a_k, b_k, b_k + hv, a_k + hv, road_n)          # cara vertical del bordillo
		_quad(k_st, a_k + hv, b_k + hv, b_k2 + hv, a_k2 + hv, Vector3.UP)  # canto superior
		_quad(w_st, a_k2 + hv, b_k2 + hv, b_w + hv, a_w + hv, Vector3.UP)  # acera
		_quad(k_st, a_w + hv, b_w + hv, b_w, a_w, nrm[i] * side)    # borde exterior
	if not closed and n >= 2:
		var hv := Vector3(0, H, 0)
		for cap_i in [0, n - 1]:
			var pc := Vector3(pts[cap_i].x, 0.0, pts[cap_i].z)
			var ak := pc + nrm[cap_i] * o_kerb
			var aw := pc + nrm[cap_i] * (o_kerb + side * (KERB_W + width))
			var cap_d := (pts[0] - pts[1]) if cap_i == 0 else (pts[n - 1] - pts[n - 2])
			cap_d.y = 0.0
			_quad(k_st, ak, aw, aw + hv, ak + hv, cap_d.normalized())


static func _arc_pts(center: Vector2, r: float, a0: float, a1: float, steps: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in steps + 1:
		var a := lerpf(a0, a1, float(i) / steps)
		out.append(Vector3(center.x + cos(a) * r, 0.0, center.y + sin(a) * r))
	return out


static func _append_line(dst: PackedVector3Array, from: Vector3, to: Vector3, step: float = 8.0) -> void:
	var n := maxi(1, int(from.distance_to(to) / step))
	for i in range(1, n + 1):
		dst.append(from.lerp(to, float(i) / n))


func _flat(st: SurfaceTool, center: Vector3, along: Vector3, across: Vector3, len: float, wid: float, y: float) -> void:
	var a := center - along * len * 0.5 - across * wid * 0.5
	var b := center + along * len * 0.5 - across * wid * 0.5
	var c := center + along * len * 0.5 + across * wid * 0.5
	var d := center - along * len * 0.5 + across * wid * 0.5
	for p in [a, b, c, d]:
		p.y = y
	a.y = y
	b.y = y
	c.y = y
	d.y = y
	_quad(st, a, b, c, d, Vector3.UP)


# ---------------------------------------------------------------- construcción principal
func build(w: WorldBuilder) -> void:
	world = w
	_paint = SurfaceTool.new()
	_paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	_paint_blue = SurfaceTool.new()
	_paint_blue.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hal := WorldBuilder.HALF
	var rw := WorldBuilder.ROAD_W * 0.5
	var c_off := hal - WorldBuilder.CORNER_R
	var r_in := WorldBuilder.CORNER_R - rw          # 14 m radio interior del anillo
	var r_out := WorldBuilder.CORNER_R + rw         # 30 m radio exterior del anillo
	var in_edge := hal - rw                         # 102 m borde interior de la calzada del anillo
	var out_edge := hal + rw                        # 118 m borde exterior de la calzada del anillo
	var arm_half := 6.0                             # semiancho de las calles transversales y enlaces (12 m)
	var ring_kind := func(p: Vector3) -> int:
		if absf(p.x) >= absf(p.z):
			return Kind.CONCRETE if p.x > 0.0 else Kind.GRANITE
		return Kind.HYDRAULIC if p.z < 0.0 else Kind.CONCRETE
	# 1) Anillo exterior: 4 tramos continuos con esquinas redondeadas, rematados exactamente en el borde de cada Enlace
	var out_specs := [
		# [start_x, start_z, corner_cx, corner_cz, a0, a1, end_x, end_z] en sentido antihorario
		[out_edge, -(arm_half + 0.3), c_off, -c_off, 0.0, -PI * 0.5, arm_half + 0.3, -out_edge],
		[-(arm_half + 0.3), -out_edge, -c_off, -c_off, -PI * 0.5, -PI, -out_edge, -(arm_half + 0.3)],
		[-out_edge, arm_half + 0.3, -c_off, c_off, -PI, -PI * 1.5, -(arm_half + 0.3), out_edge],
		[arm_half + 0.3, out_edge, c_off, c_off, -PI * 1.5, -TAU, out_edge, arm_half + 0.3],
	]
	for sp in out_specs:
		var run := PackedVector3Array([Vector3(sp[0], 0.0, sp[1])])
		var arc := _arc_pts(Vector2(sp[2], sp[3]), r_out, sp[4], sp[5], 12)
		_append_line(run, run[-1], arc[0])
		for k in range(1, arc.size()):
			run.append(arc[k])
		_append_line(run, run[-1], Vector3(sp[6], 0.0, sp[7]))
		_sidewalk(run, false, 0.0, 1.0, 3.2, ring_kind)
	# 2) 4 cuadrantes interiores continuos: glorieta -> calle transversal -> chaflán curvo -> anillo interior -> calle transversal -> glorieta
	var rb_r := 17.6
	var fillet := 3.5
	var rb_ang := asin(arm_half / rb_r)
	var rb_x := sqrt(rb_r * rb_r - arm_half * arm_half)
	var quad_signs := [[1.0, -1.0, 0.0, -PI * 0.5], [-1.0, -1.0, -PI * 0.5, -PI], [-1.0, 1.0, -PI, -PI * 1.5], [1.0, 1.0, -PI * 1.5, -TAU]]
	for q_idx in 4:
		var sx: float = quad_signs[q_idx][0]
		var sz: float = quad_signs[q_idx][1]
		var a_start: float = quad_signs[q_idx][2]
		var a_end: float = quad_signs[q_idx][3]
		var a_step := a_end - a_start  # -PI/2
		var q_pts := PackedVector3Array()
		# arco de glorieta (sentido a_start -> a_end, recortado a |z|>=6 y |x|>=6)
		var arc_rb := _arc_pts(Vector2.ZERO, rb_r, a_start + signf(a_step) * rb_ang, a_end - signf(a_step) * rb_ang, 10)
		var c1 := Vector2(sx * c_off, sz * c_off)
		var arc_ring := _arc_pts(c1, r_in, a_start, a_end, 10)
		# Nota: dependiendo de qué eje va primero en sentido antihorario, orientamos desde (rb sobre eje1) -> esquina -> anillo -> esquina -> (rb sobre eje2)
		var p_rb0 := arc_rb[0]
		var p_rb1 := arc_rb[arc_rb.size() - 1]
		var p_ring0 := arc_ring[0]
		var p_ring1 := arc_ring[arc_ring.size() - 1]
		# esquina 0 (entre p_rb1 y p_ring1? no: p_rb1 está junto al eje de destino a_end, p_rb0 junto a a_start)
		var along_x0 := absf(p_rb0.z) < absf(p_rb0.x)  # true si p_rb0 está cerca del eje X (|z| = arm_half)
		var corner0 := Vector3(sx * in_edge, 0.0, sz * arm_half) if along_x0 else Vector3(sx * arm_half, 0.0, sz * in_edge)
		var corner1 := Vector3(sx * arm_half, 0.0, sz * in_edge) if along_x0 else Vector3(sx * in_edge, 0.0, sz * arm_half)
		var pre0 := Vector3(sx * (in_edge - fillet), 0.0, sz * arm_half) if along_x0 else Vector3(sx * arm_half, 0.0, sz * (in_edge - fillet))
		var post0 := Vector3(sx * in_edge, 0.0, sz * (arm_half + fillet)) if along_x0 else Vector3(sx * (arm_half + fillet), 0.0, sz * in_edge)
		var pre1 := Vector3(sx * (arm_half + fillet), 0.0, sz * in_edge) if along_x0 else Vector3(sx * in_edge, 0.0, sz * (arm_half + fillet))
		var post1 := Vector3(sx * arm_half, 0.0, sz * (in_edge - fillet)) if along_x0 else Vector3(sx * (in_edge - fillet), 0.0, sz * arm_half)
		# Ensamblar la polilínea cerrada continua en sentido horario (normal interior hacia el borde de calzada)
		for pt in arc_rb:
			q_pts.append(pt)
		_append_line(q_pts, q_pts[-1], post1)
		for k in range(1, 6):
			var t := float(k) / 6.0
			q_pts.append(post1.lerp(corner1, t).lerp(corner1.lerp(pre1, t), t))
		q_pts.append(pre1)
		_append_line(q_pts, q_pts[-1], p_ring1)
		for k in range(arc_ring.size() - 2, -1, -1):
			q_pts.append(arc_ring[k])
		_append_line(q_pts, q_pts[-1], post0)
		for k in range(1, 6):
			var t := float(k) / 6.0
			q_pts.append(post0.lerp(corner0, t).lerp(corner0.lerp(pre0, t), t))
		q_pts.append(pre0)
		_append_line(q_pts, q_pts[-1], p_rb0)
		# verificar orientación: el vector normal debe apuntar hacia la calzada (o sea hacia fuera de la manzana)
		var q_kind := func(p: Vector3) -> int:
			if absf(p.x) > absf(p.z) and absf(p.z) < 12.0:
				return Kind.HYDRAULIC
			if absf(p.z) > absf(p.x) and absf(p.x) < 12.0:
				return Kind.CONCRETE
			return ring_kind.call(p)
		_sidewalk(q_pts, true, 0.0, 1.0, 2.4, q_kind)
	# Pasos de peatones y pavimento táctil en salidas del anillo y calles transversales
	var junctions := [Vector3(hal, 0, 0), Vector3(-hal, 0, 0), Vector3(0, 0, hal), Vector3(0, 0, -hal)]
	for j: Vector3 in junctions:
		_crosswalk(j.normalized() * (j.length() + rw + 2.0), j.normalized(), 12.0)
	var arm_len := hal - 12.0
	for axis in [0, 1]:
		var dir := Vector3(1, 0, 0) if axis == 0 else Vector3(0, 0, 1)
		for sgn in [-1.0, 1.0]:
			for tcw in [22.0, arm_len - 1.5]:
				_crosswalk(dir * tcw * sgn, dir, 12.0)
			for side2 in [-1.0, 1.0]:
				_tactile(dir * 24.5 * sgn, dir, side2, sgn)
			if axis == 0:
				_parking_bays(dir, sgn, arm_len)
	_commit()
	_furniture()


func _crosswalk(center: Vector3, dir: Vector3, width: float) -> void:
	var across := dir.cross(Vector3.UP).normalized()
	var u := -width * 0.5 + 0.7
	while u < width * 0.5 - 0.5:
		_flat(_paint, center + across * u, dir, across, 3.2, 0.5, 0.052)
		u += 1.0


func _tactile(center: Vector3, dir: Vector3, side: float, sgn: float) -> void:
	var across := dir.cross(Vector3.UP).normalized()
	var c := center + across * (6.0 + KERB_W + 1.3) * side
	var st := _get_st(Kind.TACTILE)
	_flat(st, c, dir, across, 1.0, 2.2, H + 0.004)


func _parking_bays(dir: Vector3, sgn: float, arm_len: float) -> void:
	var across := dir.cross(Vector3.UP).normalized()
	for side in [-1.0, 1.0]:
		var t := 30.0
		while t < arm_len - 6.0:   # zona azul (ORA): las plazas van marcadas con líneas azules
			var base := dir * t * sgn
			_flat(_paint_blue, base + across * side * 3.7, dir, across, 5.5, 0.12, 0.052)
			_flat(_paint_blue, base + across * side * 4.85, dir, across, 0.12, 2.2, 0.052)
			t += 5.5


func _commit() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	var faces := PackedVector3Array()
	for kind in _st:
		var st: SurfaceTool = _st[kind]
		var mesh := st.commit()
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = material(kind)
		add_child(mi)
		faces.append_array(mesh.get_faces())
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true   # sin esto se atraviesa la acera y luego no se puede salir
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("#ecece6")
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pm := MeshInstance3D.new()
	pm.mesh = _paint.commit()
	pm.material_override = wm
	add_child(pm)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color("#2f6fd0")
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pb := MeshInstance3D.new()
	pb.mesh = _paint_blue.commit()
	pb.material_override = bm
	add_child(pb)


# ---------------------------------------------------------------- mobiliario urbano
func _lamp(pos: Vector3, face: Vector3) -> void:
	world.kit.add("lamp", pos, face)


func _bench(pos: Vector3, face: Vector3) -> void:
	world.kit.add("bench", pos, face)


func _bin(pos: Vector3) -> void:
	world.kit.add("bin", pos)


func _bollard(pos: Vector3) -> void:
	world.kit.add("bollard", pos + Vector3(0, H * 0.0, 0))


func _tree_pit(pos: Vector3) -> void:
	world.kit.add("pit", pos + Vector3(0, H, 0))
	world.tree_at(pos + Vector3(0, H, 0), 0.75)

func _furniture() -> void:
	var ring := world.ring_center
	var rw := WorldBuilder.ROAD_W * 0.5
	var nrm := _normals(ring, true)
	var lamp_i := 0
	var i := 0
	var acc := 0.0
	while i < ring.size():
		var p := ring[i]
		var out := nrm[i]
		var on := p + out * (rw + KERB_W + 1.7)
		var near := false
		for j in [Vector3(WorldBuilder.HALF, 0, 0), Vector3(-WorldBuilder.HALF, 0, 0), Vector3(0, 0, WorldBuilder.HALF), Vector3(0, 0, -WorldBuilder.HALF)]:
			if p.distance_to(j) < 14.0:
				near = true
		if not near:
			match lamp_i % 6:
				0, 3:
					_lamp(Vector3(on.x, H, on.z), -out)
				1:
					_tree_pit(Vector3(on.x, 0, on.z))
				2:
					_bench(Vector3(on.x + out.x * 0.5, H, on.z + out.z * 0.5), -out)
				4:
					_bin(Vector3(on.x, H, on.z))
				_:
					pass
		lamp_i += 1
		i += 4
	# farolas en las calles transversales
	for axis in [0, 1]:
		var dir := Vector3(1, 0, 0) if axis == 0 else Vector3(0, 0, 1)
		var across := dir.cross(Vector3.UP)
		for sgn in [-1.0, 1.0]:
			var t := 36.0
			var flip := 1.0
			while t < WorldBuilder.HALF - 22.0:
				var pp: Vector3 = dir * t * sgn + across * (6.0 + KERB_W + 1.3) * flip
				_lamp(Vector3(pp.x, H, pp.z), -across * flip)
				flip = -flip
				t += 24.0
			# bolardos junto a cada paso de cebra
			for tc in [26.0, WorldBuilder.HALF - 16.0]:
				for side in [-1.0, 1.0]:
					var bp: Vector3 = dir * tc * sgn + across * (6.0 + KERB_W + 0.3) * side
					_bollard(Vector3(bp.x, H, bp.z))
