class_name FloraLibrary
extends RefCounted
## Vegetación por bioma: cada especie es una malla repetida con MultiMeshInstance3D. Los árboles
## tienen dos niveles de detalle: ramas y ramilletes de hojas cerca, copas sencillas lejos.

const TREES := ["pine", "oak", "olive", "cypress", "poplar", "almond", "bush"]
const GRASSY := ["grass", "dry", "flowers", "wheat", "poppy"]
const LOD := 120.0

static var _meshes := {}
static var _mat: ShaderMaterial
static var _leaf := {}


static func scatter(parent: Node3D, kind: String, xforms: Array) -> void:
	var lod := kind in TREES
	for level in (2 if lod else 1):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh(kind) if level == 0 else mesh(kind + "_far")
		mm.instance_count = xforms.size()
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := FloraBatch.new()
		mmi.multimesh = mm
		mmi.is_grass = kind in GRASSY
		if lod:
			mmi.near_only = level == 0
			mmi.far_only = level == 1
		parent.add_child(mmi)


## Masa irregular (copa, arbusto, roca) con color por vértice más oscuro abajo.
static func _blob(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, seed_: int, segments: int = 8) -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = segments
	sm.rings = maxi(3, segments / 2)
	var a := sm.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in idx:
		var p := v[i]
		var k := 1.0 + 0.28 * sin(p.x * 5.3 + seed_) * sin(p.y * 4.7) * sin(p.z * 5.9 + seed_ * 2) + 0.14 * sin(p.x * 11.0 + p.z * 9.0)
		st.set_color(col * (0.68 + 0.42 * clampf(p.y * 0.5 + 0.5, 0.0, 1.0)))
		st.set_normal((p / r).normalized())
		st.add_vertex(c + p * r * k)


static func _cone(st: SurfaceTool, base: Vector3, r: float, top_r: float, h: float, col: Color, sides: int = 7) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := base + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := base + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var q0 := base + Vector3(cos(a0) * top_r, h, sin(a0) * top_r)
		var q1 := base + Vector3(cos(a1) * top_r, h, sin(a1) * top_r)
		for t in [[p0, q0, p1, a0, a0, a1], [p1, q0, q1, a1, a0, a1]]:
			for k in 3:
				var ang: float = t[3 + k]
				st.set_color(col * (0.8 if (t[k] as Vector3).y <= base.y + 0.01 else 1.1))
				st.set_normal(Vector3(cos(ang), (r - top_r) / maxf(h, 0.01), sin(ang)).normalized())
				st.add_vertex(t[k])


## Rama entre dos puntos.
static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, col: Color) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
	var y := d.cross(x)
	for i in 5:
		var u0 := x * cos(TAU * i / 5.0) + y * sin(TAU * i / 5.0)
		var u1 := x * cos(TAU * (i + 1) / 5.0) + y * sin(TAU * (i + 1) / 5.0)
		for v in [[a + u0 * r0, u0], [b + u0 * r1, u0], [a + u1 * r0, u1], [a + u1 * r0, u1], [b + u0 * r1, u0], [b + u1 * r1, u1]]:
			st.set_color(col)
			st.set_normal(v[1])
			st.add_vertex(v[0])


static func _blade(st: SurfaceTool, p: Vector3, tip: Vector3, w: float, col: Color) -> void:
	var side := Vector3(-(tip - p).z, 0, (tip - p).x).normalized() * w
	if side == Vector3.ZERO:
		side = Vector3(w, 0, 0)
	for v in [[p - side, 0.6], [p + side, 0.6], [tip, 1.25]]:
		st.set_color(col * float(v[1]))
		st.set_normal(Vector3.UP)
		st.add_vertex(v[0])


## Textura de ramillete generada: hojas (o agujas) sueltas sobre fondo transparente.
static func leaf_material(needles: bool) -> ShaderMaterial:
	if _leaf.has(needles):
		return _leaf[needles]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.6, 0.6, 0.6, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 if needles else 9
	for i in (120 if needles else 75):
		var ang := rng.randf() * TAU
		var dist := sqrt(rng.randf()) * 50.0
		var c := Vector2(64, 64) + Vector2.from_angle(ang) * dist
		var axis := Vector2.from_angle(ang + rng.randf_range(-0.9, 0.9))
		var long_ := rng.randf_range(10.0, 15.0) if needles else rng.randf_range(7.0, 12.0)
		var short_ := 1.6 if needles else long_ * 0.48
		var tone := rng.randf_range(0.6, 1.0)
		for py in range(maxi(0, int(c.y - long_)), mini(size, int(c.y + long_) + 1)):
			for px in range(maxi(0, int(c.x - long_)), mini(size, int(c.x + long_) + 1)):
				var d := Vector2(px, py) - c
				var u := d.dot(axis) / long_
				var v := d.dot(axis.orthogonal()) / short_
				if u * u + v * v <= 1.0:
					var shade := tone * (1.0 if absf(v) > 0.12 else 1.18)
					img.set_pixel(px, py, Color(shade, shade, shade * 0.92, 1.0))
	img.generate_mipmaps()
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/world/leaf.gdshader")
	m.set_shader_parameter("card", ImageTexture.create_from_image(img))
	_leaf[needles] = m
	return m


## `count` ramilletes repartidos en un elipsoide; la normal sale del centro de la copa.
static func _cluster(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, r: Vector3, count: int, card: float, col: Color) -> void:
	for i in count:
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var p := c + d * r * rng.randf_range(0.62, 1.08)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.9, 0.9), rng.randf() * TAU, rng.randf_range(-0.9, 0.9)))
		var x := b.x * card * rng.randf_range(0.8, 1.2)
		var y := b.y * card * rng.randf_range(0.8, 1.2)
		var n := (d + Vector3.UP * 0.55).normalized()
		var tone := col * clampf(0.82 + d.y * 0.34 + rng.randf_range(-0.12, 0.12), 0.5, 1.35)
		tone.a = 1.0
		var q := [[p - x - y, Vector2(0, 1)], [p - x + y, Vector2(0, 0)], [p + x + y, Vector2(1, 0)], [p + x - y, Vector2(1, 1)]]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_color(tone)
			st.set_uv(q[k][1])
			st.add_vertex(q[k][0])


static func _solid_material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://scripts/world/flora.gdshader")
		var n := FastNoiseLite.new()
		n.frequency = 0.09
		var tex := NoiseTexture2D.new()
		tex.seamless = true
		tex.noise = n
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.6, 0.6, 0.6))
		ramp.set_color(1, Color(1.25, 1.25, 1.25))
		tex.color_ramp = ramp
		_mat.set_shader_parameter("leaves", tex)
	return _mat


## Árbol completo: tronco y ramas (superficie 0) + ramilletes (superficie 1).
static func _tree(kind: String, far: bool) -> ArrayMesh:
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf := SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var bark := Color("#5b4129")
	var needles := kind == "pine" or kind == "cypress"
	# [centro, radios] de cada masa de copa, color, ramilletes y tamaño
	var masses: Array = []
	var col := Color("#5c8a36")
	var per := 40
	var card := 0.55
	match kind:
		"oak":
			_limb(wood, Vector3.ZERO, Vector3(0.05, 2.1, 0), 0.32, 0.2, bark)
			for c in [Vector3(0, 4.3, 0.1), Vector3(1.45, 3.4, 0.3), Vector3(-1.35, 3.5, -0.5), Vector3(0.2, 3.1, -1.4), Vector3(-0.3, 3.2, 1.35), Vector3(0.7, 4.0, -0.6)]:
				masses.append([c, Vector3(1.15, 0.9, 1.15)])
				_limb(wood, Vector3(0.05, 1.9, 0), c * Vector3(0.75, 0.86, 0.75), 0.13, 0.05, bark)
			col = Color("#557f31")
		"olive":
			bark = Color("#6e6052")
			_limb(wood, Vector3.ZERO, Vector3(0.12, 0.9, 0.05), 0.34, 0.24, bark)
			for c in [Vector3(0.85, 2.1, 0.2), Vector3(-0.8, 2.0, 0.5), Vector3(0.05, 2.6, -0.55), Vector3(0.0, 2.2, 0.2)]:
				masses.append([c, Vector3(0.82, 0.62, 0.82)])
				_limb(wood, Vector3(0.12, 0.85, 0.05), c * Vector3(0.8, 0.85, 0.8), 0.15, 0.04, bark)
			col = Color("#93a67c")
			per = 34
			card = 0.42
		"almond":
			_limb(wood, Vector3.ZERO, Vector3(0, 1.3, 0), 0.2, 0.14, bark)
			for c in [Vector3(0.8, 2.6, 0), Vector3(-0.75, 2.45, 0.4), Vector3(0, 3.1, -0.5)]:
				masses.append([c, Vector3(0.85, 0.75, 0.85)])
				_limb(wood, Vector3(0, 1.25, 0), c * Vector3(0.85, 0.9, 0.85), 0.09, 0.03, bark)
			col = Color("#a9b86a")
			per = 30
			card = 0.4
		"pine":
			_limb(wood, Vector3.ZERO, Vector3(0.1, 4.6, 0), 0.25, 0.12, Color("#6b4a33"))
			# pino piñonero: copa ancha y aplanada
			for c in [Vector3(0.1, 5.5, 0), Vector3(1.5, 4.9, 0.3), Vector3(-1.4, 5.0, -0.4), Vector3(0.2, 4.9, 1.4), Vector3(-0.1, 4.95, -1.45)]:
				masses.append([c, Vector3(1.25, 0.55, 1.25)])
				_limb(wood, Vector3(0.1, 4.2, 0), c - Vector3(0, 0.2, 0), 0.1, 0.04, Color("#6b4a33"))
			col = Color("#3f6b3c")
			per = 44
		"cypress":
			_limb(wood, Vector3.ZERO, Vector3(0, 1.0, 0), 0.18, 0.14, bark)
			for i in 6:
				masses.append([Vector3(0, 1.4 + i * 0.95, 0), Vector3(0.72 - i * 0.09, 0.75, 0.72 - i * 0.09)])
			col = Color("#32583a")
			per = 34
			card = 0.34
		"poplar":
			_limb(wood, Vector3.ZERO, Vector3(0, 3.2, 0), 0.22, 0.1, Color("#8d8676"))
			for i in 6:
				masses.append([Vector3(rng.randf_range(-0.2, 0.2), 2.6 + i * 1.0, rng.randf_range(-0.2, 0.2)), Vector3(1.15 - i * 0.13, 0.85, 1.15 - i * 0.13)])
			col = Color("#6f9a3a")
			per = 30
			card = 0.45
		"bush":
			for c in [Vector3(0, 0.5, 0), Vector3(0.5, 0.36, 0.2), Vector3(-0.4, 0.34, -0.35)]:
				masses.append([c, Vector3(0.55, 0.45, 0.55)])
			col = Color("#5b7a36")
			per = 24
			card = 0.3
	for m in masses:
		var c: Vector3 = m[0]
		var r: Vector3 = m[1]
		if far:
			_blob(wood, c, r * 1.05, col.darkened(0.12), rng.randi() % 9, 7)
		else:
			# núcleo oscuro para que no se vea a través
			_blob(wood, c, r * 0.5, col.darkened(0.45), rng.randi() % 9, 6)
			_cluster(leaf, rng, c, r, per, card, col)
	var out := wood.commit()
	out.surface_set_material(0, _solid_material())
	if not far:
		leaf.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, leaf_material(needles))
	return out


static func mesh(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var far := kind.ends_with("_far")
	var base := kind.trim_suffix("_far")
	if base in TREES:
		_meshes[kind] = _tree(base, far)
		return _meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	match kind:
		"palm":
			for i in 5:
				_cone(st, Vector3(i * i * 0.04, i * 1.05, 0), 0.24 - i * 0.02, 0.22 - i * 0.02, 1.1, Color("#8a6c46"), 9)
			var top := Vector3(0.64, 5.25, 0)
			for i in 9:
				var a := TAU * i / 9.0
				var dir := Vector3(cos(a), 0, sin(a))
				var mid := top + dir * 1.3 + Vector3(0, 0.35, 0)
				_blade(st, top, mid, 0.12, Color("#4d7a2c"))
				for k in 6:
					var at := top.lerp(mid, k / 6.0)
					_blade(st, at, at + dir * 0.5 + Vector3(-dir.z, -0.25, dir.x) * 0.55, 0.11, Color("#4d7a2c"))
					_blade(st, at, at + dir * 0.5 + Vector3(dir.z, -0.25, -dir.x) * 0.55, 0.11, Color("#4d7a2c"))
				_blade(st, mid, top + dir * 2.6 - Vector3(0, 0.5, 0), 0.3, Color("#4d7a2c"))
		"cactus":
			_cone(st, Vector3.ZERO, 0.24, 0.2, 2.3, Color("#4c7a46"), 10)
			_blob(st, Vector3(0, 2.3, 0), Vector3(0.2, 0.2, 0.2), Color("#4c7a46"), 1)
			for sgn in [-1.0, 1.0]:
				var y := 0.9 if sgn < 0 else 1.3
				_blob(st, Vector3(sgn * 0.34, y, 0), Vector3(0.28, 0.13, 0.13), Color("#4c7a46"), 2)
				_cone(st, Vector3(sgn * 0.55, y, 0), 0.13, 0.11, 0.9, Color("#4c7a46"), 8)
		"flowers", "poppy":
			for i in (34 if kind == "flowers" else 22):
				var p := Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.7, 0.7))
				var top := p + Vector3(0, rng.randf_range(0.16, 0.34), 0)
				_blade(st, p, top, 0.012, Color("#4f7a30"))
				var petal: Color = [Color("#e2463a"), Color("#f2c530"), Color("#f4f0e8"), Color("#9b59c4")][i % 4] if kind == "flowers" else Color("#d8281c")
				_blob(st, top, Vector3(0.05, 0.03, 0.05), petal, i, 5)
		"grass", "dry", "wheat":
			var col := Color("#6f9b3a") if kind == "grass" else (Color("#a8945a") if kind == "dry" else Color("#d9b654"))
			var tall := 2.2 if kind == "wheat" else 1.0
			for i in (38 if kind == "wheat" else 26):
				var p := Vector3(rng.randf_range(-0.55, 0.55), 0, rng.randf_range(-0.55, 0.55))
				var tip := p + Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.18, 0.42) * tall, rng.randf_range(-0.12, 0.12))
				_blade(st, p, tip, 0.022, col)
				if kind == "wheat":
					_blade(st, tip, tip + Vector3(0, 0.12, 0), 0.035, col.lightened(0.15))
		"vine":
			_cone(st, Vector3.ZERO, 0.05, 0.04, 0.7, Color("#5b4129"), 5)
			for c in [Vector3(0, 0.75, 0), Vector3(0.3, 0.65, 0), Vector3(-0.32, 0.68, 0.05)]:
				_blob(st, c, Vector3(0.3, 0.26, 0.2), Color("#5f7d2e"), rng.randi() % 9, 6)
		"rock":
			_blob(st, Vector3(0, 0.25, 0), Vector3(0.9, 0.55, 0.7), Color("#8d8a82"), 3, 7)
			_blob(st, Vector3(0.75, 0.1, 0.35), Vector3(0.4, 0.3, 0.4), Color("#7c7970"), 5, 6)
		"haybale":
			var straw := Color("#cfa94e")
			for i in 14:
				var a0 := TAU * i / 14.0
				var a1 := TAU * (i + 1) / 14.0
				var n0 := Vector3(0, sin(a0), cos(a0))
				var n1 := Vector3(0, sin(a1), cos(a1))
				var q := [n0 * 0.7 + Vector3(-0.65, 0.68, 0), n0 * 0.7 + Vector3(0.65, 0.68, 0), n1 * 0.7 + Vector3(0.65, 0.68, 0), n1 * 0.7 + Vector3(-0.65, 0.68, 0)]
				var ns := [n0, n0, n1, n1]
				for k in [0, 1, 2, 0, 2, 3]:
					st.set_color(straw * (0.85 + 0.25 * float(i % 2)))
					st.set_normal(ns[k])
					st.add_vertex(q[k])
				for side in [-0.65, 0.65]:
					for v in [Vector3(side, 0.68, 0), n0 * 0.7 + Vector3(side, 0.68, 0), n1 * 0.7 + Vector3(side, 0.68, 0)]:
						st.set_color(straw * 0.78)
						st.set_normal(Vector3(signf(side), 0, 0))
						st.add_vertex(v)
		"wall":  # tramo de muro de piedra seca (4 m)
			for i in 12:
				_blob(st, Vector3(rng.randf_range(-0.1, 0.1), 0.18 + 0.3 * (i % 2), -1.8 + i * 0.33), Vector3(0.28, 0.2, 0.3), Color("#938d80") * rng.randf_range(0.85, 1.12), i, 6)
	var m := st.commit()
	m.surface_set_material(0, _solid_material())
	_meshes[kind] = m
	return m
