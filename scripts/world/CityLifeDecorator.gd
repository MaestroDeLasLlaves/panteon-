class_name CityLifeDecorator
extends RefCounted
## Vida de calle por barrio con MultiMesh: terrazas, marquesinas, quioscos, contenedores, bolardos,
## parquímetros, maceteros, vallas de obra y pintadas. Publica sitios donde sentarse o esperar.

static var _meshes := {}
static var _mats := {}

var rng := RandomNumberGenerator.new()
var gen: WorldGenerator
var roads: RoadNetworkGenerator
var spots: Array = []      # {pos, yaw, action}
var _parts := {}           # pieza -> [[Transform3D, Color]]
var _solid: Array = []     # [BoxShape3D, Transform3D]
var _signs := 0
var _walkable: Array = []  # Array[PackedVector2Array] de aceras, plazas y calles peatonales
var _pedestrian: Array = [] # Array[PackedVector2Array] de calles peatonales exclusivas
var _obstacles: Array = [] # Array[PackedVector2Array] de edificios, fuentes, monumentos
var _placed_2d: Array = [] # [Vector2, radius] para evitar solapes entre props


func begin(seed_: int) -> void:
	rng.seed = seed_
	spots = []
	_parts = {}
	_solid = []
	_signs = 0
	clear_masks()


func clear_masks() -> void:
	_walkable.clear()
	_pedestrian.clear()
	_obstacles.clear()
	_placed_2d.clear()


func add_walkable(poly: PackedVector2Array, pedestrian_street: bool = false) -> void:
	if poly.size() < 3:
		return
	_walkable.append(poly)
	if pedestrian_street:
		_pedestrian.append(poly)


func add_obstacle(poly: PackedVector2Array) -> void:
	if poly.size() >= 3:
		_obstacles.append(poly)


func _ground_y(x: float, z: float, fallback_y: float) -> float:
	if gen != null:
		return gen.height(x, z) + 0.148
	return fallback_y + 0.148


static func _in_polys(pt: Vector2, polys: Array) -> bool:
	for poly: PackedVector2Array in polys:
		if Geometry2D.is_point_in_polygon(pt, poly):
			return true
	return false


## Máscara de superficie estricta: valida que centro + perímetro (+ margen de bordillo) estén 100%
## sobre acera, plaza o zona peatonal, lejos de calzadas, obstáculos y otros props.
func can_place(p2: Vector2, radius: float, curb_margin: float = 0.45) -> bool:
	if _walkable.is_empty():
		return false
	for prev in _placed_2d:
		if p2.distance_to(prev[0]) < radius + float(prev[1]) + 0.12:
			return false
	var r := radius + curb_margin
	var checks: Array[Vector2] = [p2]
	for k in 8:
		var ang := TAU * k / 8.0
		checks.append(p2 + Vector2(cos(ang), sin(ang)) * r)
	for pt in checks:
		if not _in_polys(pt, _walkable):
			return false
		if _in_polys(pt, _obstacles):
			return false
		if roads != null and not _in_polys(pt, _pedestrian):
			if roads.near_road(pt.x, pt.y, 0.35):
				return false
	return true


static func density() -> float:
	return GraphicsScaler.value("decor")


func spot(pos: Vector3, yaw: float, action: String) -> void:
	spots.append({"pos": pos, "yaw": yaw, "action": action})


func _add(name_: String, pos: Vector3, facing: Vector2, color: Color = Color.WHITE, solid: Vector3 = Vector3.ZERO, snap_y: bool = true) -> void:
	var p := pos
	if snap_y:
		p.y = _ground_y(p.x, p.z, p.y - 0.07)
	if not _parts.has(name_):
		_parts[name_] = []
	var basis := Basis(Vector3.UP, atan2(facing.x, facing.y))
	_parts[name_].append([Transform3D(basis, p), color])
	if solid != Vector3.ZERO:
		var shape := BoxShape3D.new()
		shape.size = solid
		_solid.append([shape, Transform3D(basis, p + Vector3(0, solid.y * 0.5, 0))])
		_placed_2d.append([Vector2(p.x, p.z), maxf(solid.x, solid.z) * 0.5])


## Punto de la acera exterior de la manzana (u a lo ancho, `inset` metros desde el bordillo).
func _walk(plan: Dictionary, block: Dictionary, u: float, inset: float, y: float) -> Array:
	var p := ProceduralArchitectAI.point(plan, block, u, 1.0 - inset / float(block.h))
	var out := (ProceduralArchitectAI.point(plan, block, u, 1.0) - ProceduralArchitectAI.point(plan, block, u, 0.8)).normalized()
	return [Vector3(p.x, _ground_y(p.x, p.y, y), p.y), out]


func block(plan: Dictionary, blk: Dictionary, key: String, y: float, walking: bool = false) -> void:
	var w: float = blk.w
	var sw: float = plan.cfg.walk
	var items: Dictionary = {
		"financiero": ["bollards", "kiosk", "shelter", "meter", "planter"],
		"centro": ["terrace", "planter", "bollards", "kiosk", "terrace"],
		"historico": ["terrace", "planter", "terrace", "bollards"],
		"residencial": ["bins", "planter", "shelter", "meter", "planter"],
		"obrero": ["bins", "graffiti", "works", "bins", "graffiti"],
		"poligono": ["bins", "works", "graffiti"],
		"puerto": ["bins", "works", "bollards"],
		"": ["planter", "bins", "planter"],
	}
	var pool: Array = items.get(key, items[""])
	var inset := clampf(sw * 0.52, 0.85, 1.35)
	var u := 7.0 / w
	while u < 1.0 - 7.0 / w:
		if rng.randf() < 0.55 * density():
			var kind: String = pool[rng.randi() % pool.size()]
			var at := _walk(plan, blk, u, inset, y)
			var p: Vector3 = at[0]
			var out: Vector2 = at[1]
			var side := Vector2(-out.y, out.x)
			match kind:
				"terrace":
					if walking:
						_terrace(p + Vector3(out.x, 0, out.y) * (inset + 2.2), out)
					elif sw >= 2.1:
						_terrace(p - Vector3(out.x, 0, out.y) * 0.15, out)
				"shelter":
					var sp := p - Vector3(out.x, 0, out.y) * 0.15
					if can_place(Vector2(sp.x, sp.z), 1.45, 0.45):
						_add("shelter", sp, out, Color.WHITE, Vector3(3.2, 2.3, 0.2))
						for k: float in [-0.7, 0.5]:
							var wpos := sp + Vector3(side.x, 0, side.y) * k
							wpos.y = _ground_y(wpos.x, wpos.z, y)
							spot(wpos, atan2(-out.x, -out.y), "wait")
				"kiosk":
					var kp := p - Vector3(out.x, 0, out.y) * 0.35
					if can_place(Vector2(kp.x, kp.z), 1.25, 0.45):
						_add("kiosk", kp, out, Color("#2f5d46"), Vector3(2.2, 2.4, 1.6))
						var kspot := kp + Vector3(side.x, 0, side.y) * 0.4 + Vector3(out.x, 0, out.y) * 1.15
						kspot.y = _ground_y(kspot.x, kspot.z, y)
						spot(kspot, atan2(out.x, out.y), "wait")
				"bins":
					for k in 3:
						var tint: Color = [Color("#2e7d3c"), Color("#d9b21f"), Color("#2560a8")][k]
						var bp := p + Vector3(side.x, 0, side.y) * (k * 1.05 - 1.05)
						if can_place(Vector2(bp.x, bp.z), 0.48, 0.42):
							_add("bin", bp, out, tint, Vector3(0.9, 1.2, 0.8))
				"bollards":
					for k in 5:
						var blp := p + Vector3(side.x, 0, side.y) * (k * 1.4 - 2.8) + Vector3(out.x, 0, out.y) * (inset - 0.35)
						if can_place(Vector2(blp.x, blp.z), 0.12, 0.24):
							_add("bollard", blp, out, Color("#2a2d31"), Vector3(0.16, 0.9, 0.16))
				"meter":
					if can_place(Vector2(p.x, p.z), 0.22, 0.35):
						_add("meter", p, out, Color("#3b4f6b"), Vector3(0.35, 1.3, 0.3))
				"planter":
					if can_place(Vector2(p.x, p.z), 0.65, 0.42):
						_add("planter", p, out, Color("#8d857a"), Vector3(1.3, 0.55, 0.6))
				"works":
					for k in 4:
						var wp := p + Vector3(side.x, 0, side.y) * (k * 1.5 - 2.25)
						if can_place(Vector2(wp.x, wp.z), 0.72, 0.35):
							_add("barrier", wp, out, Color.WHITE, Vector3(1.4, 1.0, 0.25))
				"graffiti":
					var wall := ProceduralArchitectAI.point(plan, blk, u, 1.0 - (sw - 0.04) / float(blk.h))
					var wy := _ground_y(wall.x, wall.y, y) + 1.28
					_add("graffiti%d" % (rng.randi() % 4), Vector3(wall.x, wy, wall.y), out, Color.WHITE, Vector3.ZERO, false)
		u += 7.5 / w


func _terrace(at: Vector3, out: Vector2) -> void:
	var side := Vector3(-out.y, 0, out.x)
	var cloth: Color = [Color("#b3382e"), Color("#e8e2d2"), Color("#2f6b4f"), Color("#d69a2d")][rng.randi() % 4]
	for k in rng.randi_range(2, 3):
		var p := at + side * (k * 2.3 - 2.3)
		if not can_place(Vector2(p.x, p.z), 0.55, 0.50):
			continue
		_add("table", p, out, Color("#c9ccd0"), Vector3(0.7, 0.75, 0.7))
		_add("canopy", p, out, cloth)
		for s: float in [-1.0, 1.0]:
			var chair := p + side * s * 0.66
			if not can_place(Vector2(chair.x, chair.z), 0.32, 0.42):
				continue
			var look := -Vector2(side.x, side.z) * s
			_add("chair", chair, look, Color("#565b61"))
			if rng.randf() < 0.5:
				var sy := _ground_y(chair.x, chair.z, chair.y - 0.07)
				spot(Vector3(chair.x, sy, chair.z), atan2(-look.x, -look.y), "sit")


## Terrazas y quiosco estrictamente dentro de los cuadrantes peatonales de la plaza (nunca sobre las avenidas).
func plaza(centre: Vector2, off: float, y: float, corridor: float = 10.5) -> void:
	var diag_dist := maxf(corridor + 12.0, off * 0.95)
	for q_vec: Vector2 in [Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		if rng.randf() < 0.85 * density():
			var dir_v := q_vec.normalized()
			var p: Vector2 = centre + dir_v * diag_dist
			if absf(p.x - centre.x) < corridor + 4.5 or absf(p.y - centre.y) < corridor + 4.5:
				p = centre + Vector2(signf(q_vec.x), signf(q_vec.y)) * (corridor + 6.5)
			_terrace(Vector3(p.x, y, p.y), -dir_v)
	var k := centre + Vector2(1, 1).normalized() * maxf(corridor + 9.0, off * 0.82)
	if can_place(k, 1.3, 0.5):
		_add("kiosk", Vector3(k.x, y, k.y), Vector2(-1, -1).normalized(), Color("#6b2f2f"), Vector3(2.2, 2.4, 1.6))


# ---------------------------------------------------------------- mallas
static func _mesh(name_: String) -> Mesh:
	if _meshes.has(name_):
		return _meshes[name_]
	if name_.begins_with("graffiti"):
		return _graffiti(int(name_.substr(8)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := func(size: Vector3, at: Vector3, color: Color = Color.WHITE):
		ProceduralArchitectAI._box_into(st, size, at, color)
	match name_:
		"table":
			box.call(Vector3(0.7, 0.04, 0.7), Vector3(0, 0.74, 0))
			box.call(Vector3(0.06, 2.3, 0.06), Vector3(0, 1.15, 0), Color(0.6, 0.6, 0.62))
			box.call(Vector3(0.45, 0.04, 0.45), Vector3(0, 0.02, 0), Color(0.5, 0.5, 0.52))
			box.call(Vector3(0.09, 0.13, 0.09), Vector3(0.18, 0.83, 0.1), Color(1.4, 1.2, 0.5))
		"canopy":  # sombrilla octogonal
			for i in 8:
				var a := TAU * i / 8.0
				var b := TAU * (i + 1) / 8.0
				for tri in [[Vector3(0, 2.45, 0), Vector3(cos(b) * 1.15, 2.15, sin(b) * 1.15), Vector3(cos(a) * 1.15, 2.15, sin(a) * 1.15)],
						[Vector3(0, 2.4, 0), Vector3(cos(a) * 1.15, 2.14, sin(a) * 1.15), Vector3(cos(b) * 1.15, 2.14, sin(b) * 1.15)]]:
					var n: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
					for p: Vector3 in tri:
						st.set_normal(n)
						st.set_color(Color.WHITE if i % 2 == 0 else Color(0.85, 0.85, 0.85))
						st.add_vertex(p)
		"chair":
			box.call(Vector3(0.46, 0.05, 0.44), Vector3(0, 0.46, 0))
			box.call(Vector3(0.46, 0.45, 0.04), Vector3(0, 0.72, -0.2))
			for x in [-0.2, 0.2]:
				for z in [-0.19, 0.19]:
					box.call(Vector3(0.035, 0.46, 0.035), Vector3(x, 0.23, z), Color(0.7, 0.7, 0.72))
		"shelter":
			box.call(Vector3(3.2, 0.1, 1.3), Vector3(0, 2.45, 0.35), Color(0.35, 0.37, 0.4))
			for x in [-1.55, 1.55]:
				box.call(Vector3(0.08, 2.45, 0.08), Vector3(x, 1.22, -0.2), Color(0.55, 0.57, 0.6))
			box.call(Vector3(3.1, 1.5, 0.03), Vector3(0, 1.35, -0.22), Color(0.45, 0.62, 0.72))
			box.call(Vector3(2.2, 0.07, 0.36), Vector3(-0.3, 0.48, -0.02), Color(0.55, 0.42, 0.28))
			box.call(Vector3(0.62, 1.25, 0.05), Vector3(1.15, 1.35, -0.17), Color(2.2, 2.1, 1.9))
		"kiosk":
			box.call(Vector3(2.2, 2.3, 1.6), Vector3(0, 1.15, 0))
			box.call(Vector3(2.6, 0.18, 2.1), Vector3(0, 2.4, 0.15), Color(0.7, 0.7, 0.7))
			box.call(Vector3(1.6, 0.9, 0.04), Vector3(0, 1.4, 0.81), Color(0.15, 0.18, 0.2))
			for i in 7:
				box.call(Vector3(0.2, 0.28, 0.03), Vector3(-0.66 + i * 0.22, 0.72, 0.83), Color(1.0 + (i % 3) * 0.8, 1.6 - (i % 2) * 0.7, 0.8 + (i % 4) * 0.4))
		"bin":
			box.call(Vector3(0.9, 0.95, 0.75), Vector3(0, 0.6, 0))
			box.call(Vector3(0.96, 0.1, 0.82), Vector3(0, 1.13, 0), Color(0.6, 0.6, 0.6))
			for x in [-0.34, 0.34]:
				box.call(Vector3(0.1, 0.14, 0.7), Vector3(x, 0.07, 0), Color(0.15, 0.15, 0.15))
		"bollard":
			box.call(Vector3(0.11, 0.85, 0.11), Vector3(0, 0.42, 0))
			box.call(Vector3(0.15, 0.08, 0.15), Vector3(0, 0.88, 0), Color(1.7, 1.7, 1.7))
		"meter":
			box.call(Vector3(0.1, 0.8, 0.1), Vector3(0, 0.4, 0), Color(0.6, 0.6, 0.6))
			box.call(Vector3(0.36, 0.55, 0.28), Vector3(0, 1.05, 0))
			box.call(Vector3(0.24, 0.14, 0.02), Vector3(0, 1.16, 0.15), Color(0.6, 1.6, 1.4))
		"planter":
			box.call(Vector3(1.3, 0.5, 0.6), Vector3(0, 0.25, 0))
			for i in 9:
				var tint := Color(0.45, 0.95, 0.4) if i % 3 != 1 else Color(2.0, 0.5, 0.55)
				box.call(Vector3(0.24, 0.2 + (i % 3) * 0.08, 0.3), Vector3(-0.5 + i * 0.125, 0.6, 0.08 if i % 2 == 0 else -0.08), tint)
		"barrier":
			for i in 7:
				box.call(Vector3(0.2, 0.22, 0.05), Vector3(-0.6 + i * 0.2, 0.82, 0), Color(2.3, 0.5, 0.2) if i % 2 == 0 else Color(2.2, 2.2, 2.2))
			for x in [-0.6, 0.6]:
				box.call(Vector3(0.07, 0.95, 0.07), Vector3(x, 0.47, 0), Color(0.6, 0.6, 0.6))
				box.call(Vector3(0.14, 0.06, 0.5), Vector3(x, 0.03, 0), Color(0.3, 0.3, 0.3))
	var m := st.commit()
	m.surface_set_material(0, ProceduralArchitectAI.colored_mat())
	_meshes[name_] = m
	return m


## Pintada: trazos de espray sobre fondo transparente.
static func _graffiti(variant: int) -> Mesh:
	var img := Image.create(256, 128, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = 900 + variant
	var inks := [Color("#e8443a"), Color("#29b6d8"), Color("#f4d02c"), Color("#7ed957"), Color("#d25ad6"), Color("#f2f2f2")]
	for stroke in 9:
		var ink: Color = inks[r.randi() % inks.size()]
		var at := Vector2(r.randf_range(30, 220), r.randf_range(30, 100))
		var vel := Vector2.from_angle(r.randf() * TAU) * 2.2
		var thick := r.randi_range(2, 6)
		for step in r.randi_range(25, 70):
			vel = vel.rotated(r.randf_range(-0.45, 0.45))
			at = (at + vel).clamp(Vector2(8, 8), Vector2(247, 119))
			for dx in range(-thick, thick + 1):
				for dy in range(-thick, thick + 1):
					if dx * dx + dy * dy <= thick * thick:
						img.set_pixel(int(at.x) + dx, int(at.y) + dy, ink)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.roughness = 0.8
	var q := QuadMesh.new()
	q.size = Vector2(2.8, 1.4)
	q.material = m
	_meshes["graffiti%d" % variant] = q
	return q


func commit(parent: Node3D) -> void:
	for name_: String in _parts:
		var list: Array = _parts[name_]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = not name_.begins_with("graffiti")
		mm.mesh = _mesh(name_)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			if mm.use_colors:
				mm.set_instance_color(i, list[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_end = 140.0
		parent.add_child(mmi)
	if not _solid.is_empty():
		var body := StaticBody3D.new()
		body.collision_layer = 1
		for s in _solid:
			var cs := CollisionShape3D.new()
			cs.shape = s[0]
			cs.transform = s[1]
			body.add_child(cs)
		parent.add_child(body)
