class_name InteriorFurniture
extends RefCounted
## Biblioteca de muebles de los interiores (ver PROMPT_FUTURO_INTERIORES.md para ampliarla).

const WOODS := ["#8a5a34", "#5f3d24", "#b08557", "#d8c3a0"]
const FABRICS := ["#3f5a7a", "#7a3f3a", "#4f6b48", "#6b6470", "#b59a6a"]


static func _m(c: String, rough: float = 0.75, metal: float = 0.0) -> StandardMaterial3D:
	return CityDetail.flat(Color(c), rough, metal)


static func _box(n: Node3D, s: Vector3, p: Vector3, m: Material) -> void:
	CityDetail.box(n, s, p, m)


static func _group(root: Node3D, pos: Vector3, yaw: float, solid: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	root.add_child(n)
	if solid != Vector3.ZERO:
		PropFactory._body(n, solid, Vector3(0, solid.y * 0.5, 0))
	return n


static func furnish(root: Node3D, kind: String, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var light := OmniLight3D.new()
	light.position = Vector3(0, minf(h, 4.5) - 0.35, 0)
	light.omni_range = maxf(w, d) * 0.9
	light.light_energy = 0.9
	light.light_color = Color(["#ffe4b8", "#fff4e0", "#dfeaff"][rng.randi() % 3])
	light.shadow_enabled = true
	root.add_child(light)
	_box(root, Vector3(0.6, 0.05, 0.6), Vector3(0, minf(h, 4.5) - 0.12, 0), PropFactory._glow(light.light_color))
	if kind == "nave":
		_warehouse(root, w, d, rng)
	else:
		_home(root, w, d, rng)


static func _home(root: Node3D, w: float, d: float, rng: RandomNumberGenerator) -> void:
	var wood: String = WOODS[rng.randi() % WOODS.size()]
	var fab: String = FABRICS[rng.randi() % FABRICS.size()]
	var mirror := 1.0 if rng.randf() < 0.5 else -1.0
	_box(root, Vector3(minf(w, 3.0), 0.012, 2.0), Vector3(-mirror * w * 0.18, 0.006, 0.2), _m(FABRICS[rng.randi() % FABRICS.size()], 0.98))
	# salón: sofá, mesa baja y televisor
	var sofa := _group(root, Vector3(-mirror * (w * 0.5 - 0.55), 0, 0.3), mirror * PI * 0.5, Vector3(2.0, 0.8, 0.85))
	_box(sofa, Vector3(2.0, 0.28, 0.85), Vector3(0, 0.28, 0), _m(fab, 0.95))
	_box(sofa, Vector3(2.0, 0.55, 0.22), Vector3(0, 0.68, -0.32), _m(fab, 0.95))
	for x in [-0.92, 0.92]:
		_box(sofa, Vector3(0.18, 0.36, 0.85), Vector3(x, 0.55, 0), _m(fab, 0.95))
	for x in [-0.42, 0.42]:
		_box(sofa, Vector3(0.78, 0.14, 0.6), Vector3(x, 0.49, 0.08), _m(fab, 0.9))
	var table := _group(root, Vector3(-mirror * (w * 0.5 - 1.75), 0, 0.3), 0.0, Vector3(0.6, 0.45, 1.0))
	_box(table, Vector3(0.6, 0.05, 1.0), Vector3(0, 0.43, 0), _m(wood, 0.45))
	for x in [-0.24, 0.24]:
		for z in [-0.43, 0.43]:
			_box(table, Vector3(0.05, 0.42, 0.05), Vector3(x, 0.21, z), _m(wood, 0.45))
	var tv := _group(root, Vector3(-mirror * (w * 0.5 - 3.2), 0, 0.3), -mirror * PI * 0.5, Vector3(1.4, 0.5, 0.4))
	_box(tv, Vector3(1.4, 0.45, 0.4), Vector3(0, 0.22, 0), _m(wood))
	_box(tv, Vector3(1.15, 0.66, 0.05), Vector3(0, 0.85, 0), _m("#0c0e12", 0.12, 0.3))
	# cocina al fondo
	var k := _group(root, Vector3(mirror * (w * 0.5 - 1.2), 0, -d * 0.5 + 0.34), 0.0, Vector3(2.2, 0.9, 0.62))
	_box(k, Vector3(2.2, 0.86, 0.6), Vector3(0, 0.43, 0), _m("#e7e3da", 0.4))
	_box(k, Vector3(2.24, 0.05, 0.64), Vector3(0, 0.89, 0), _m("#3a3d42", 0.2, 0.2))
	_box(k, Vector3(0.6, 0.015, 0.4), Vector3(-0.5, 0.92, 0), _m("#101114", 0.1))
	_box(k, Vector3(0.45, 0.03, 0.34), Vector3(0.55, 0.91, 0), _m("#c3c9cf", 0.2, 0.9))
	_box(k, Vector3(2.2, 0.6, 0.35), Vector3(0, 1.85, -0.12), _m(wood))
	var fridge := _group(root, Vector3(mirror * (w * 0.5 - 2.75), 0, -d * 0.5 + 0.36), 0.0, Vector3(0.65, 1.8, 0.65))
	_box(fridge, Vector3(0.65, 1.8, 0.65), Vector3(0, 0.9, 0), _m("#dfe3e6", 0.25, 0.4))
	_box(fridge, Vector3(0.03, 0.6, 0.03), Vector3(0.22, 1.25, 0.34), _m("#8b9299", 0.25, 0.9))
	# comedor
	if d > 4.5:
		var dt := _group(root, Vector3(mirror * (w * 0.5 - 1.5), 0, d * 0.5 - 1.3), 0.0, Vector3(1.1, 0.76, 0.8))
		_box(dt, Vector3(1.1, 0.05, 0.8), Vector3(0, 0.74, 0), _m(wood, 0.4))
		for x in [-0.48, 0.48]:
			for z in [-0.33, 0.33]:
				_box(dt, Vector3(0.06, 0.74, 0.06), Vector3(x, 0.37, z), _m(wood))
		for s in [-1.0, 1.0]:
			_box(dt, Vector3(0.42, 0.05, 0.42), Vector3(s * 0.85, 0.45, 0), _m(wood))
			_box(dt, Vector3(0.05, 0.5, 0.42), Vector3(s * 1.04, 0.72, 0), _m(wood))
			for x in [-0.17, 0.17]:
				for z in [-0.17, 0.17]:
					_box(dt, Vector3(0.04, 0.44, 0.04), Vector3(s * 0.85 + x, 0.22, z), _m(wood))
	# armario registrable
	var cab := _group(root, Vector3(-mirror * (w * 0.5 - 0.75), 0, -d * 0.5 + 0.32), 0.0, Vector3(1.2, 2.0, 0.55))
	cab.name = "Cabinet"
	_box(cab, Vector3(1.2, 2.0, 0.5), Vector3(0, 1.0, -0.03), _m(wood, 0.6))
	var door := Node3D.new()
	door.name = "Door"
	door.position = Vector3(0.0, 0, 0.24)
	cab.add_child(door)
	_box(door, Vector3(0.56, 1.86, 0.03), Vector3(0.29, 1.0, 0), _m(wood, 0.4))
	_box(door, Vector3(0.03, 0.18, 0.04), Vector3(0.08, 1.05, 0.03), _m("#c8a24a", 0.3, 0.9))
	# cuadro y planta
	_box(root, Vector3(0.04, 0.6, 0.85), Vector3(-mirror * (w * 0.5 - 0.02), 1.7, 0.3), _m(FABRICS[rng.randi() % FABRICS.size()], 0.5))
	var plant := _group(root, Vector3(mirror * (w * 0.5 - 0.35), 0, 0.2 + rng.randf()), 0.0)
	PropFactory.cylinder(plant, 0.18, 0.34, Vector3(0, 0.17, 0), _m("#a45a38", 0.9), false)
	for i in 5:
		var leaf := SphereMesh.new()
		leaf.radius = 0.16
		leaf.height = 0.42
		PropFactory._mesh(plant, leaf, Vector3(rng.randf_range(-0.12, 0.12), 0.55 + rng.randf() * 0.35, rng.randf_range(-0.12, 0.12)), _m("#3d6b2f", 0.9))


static func _warehouse(root: Node3D, w: float, d: float, rng: RandomNumberGenerator) -> void:
	var steel := _m("#2f5f9e", 0.45, 0.6)
	var cols := int((w - 3.0) / 3.6)
	for c in cols:
		var x := -w * 0.5 + 2.0 + c * 3.6
		var z0 := -d * 0.5 + 0.8
		while z0 < d * 0.5 - 4.5:
			var rack := _group(root, Vector3(x, 0, z0 + 1.2), 0.0, Vector3(1.0, 2.8, 2.4))
			for px in [-0.48, 0.48]:
				for pz in [-1.18, 1.18]:
					_box(rack, Vector3(0.08, 3.0, 0.08), Vector3(px, 1.5, pz), steel)
			for y in [0.15, 1.15, 2.15]:
				_box(rack, Vector3(1.0, 0.06, 2.4), Vector3(0, y, 0), _m("#d9812a", 0.5, 0.4))
				for k in 3:
					if rng.randf() < 0.75:
						var s := rng.randf_range(0.42, 0.68)
						_box(rack, Vector3(s, s * rng.randf_range(0.7, 1.1), s), Vector3(0, y + s * 0.45, -0.75 + k * 0.75),
							_m(["#b98f5a", "#a67c48", "#8a9096", "#4f6b48"][rng.randi() % 4], 0.9))
			z0 += 3.6
	var desk := _group(root, Vector3(w * 0.5 - 1.2, 0, d * 0.5 - 1.6), -PI * 0.5, Vector3(1.4, 0.78, 0.7))
	_box(desk, Vector3(1.4, 0.05, 0.7), Vector3(0, 0.76, 0), _m("#8a5a34", 0.5))
	for x in [-0.66, 0.66]:
		_box(desk, Vector3(0.05, 0.76, 0.66), Vector3(x, 0.38, 0), _m("#4a4f55", 0.4, 0.6))
	_box(desk, Vector3(0.5, 0.32, 0.03), Vector3(0, 1.02, -0.2), _m("#10151d", 0.15))
	var cab := _group(root, Vector3(-w * 0.5 + 0.4, 0, d * 0.5 - 1.4), PI * 0.5, Vector3(1.0, 1.9, 0.5))
	cab.name = "Cabinet"
	_box(cab, Vector3(1.0, 1.9, 0.45), Vector3(0, 0.95, -0.02), _m("#6d747c", 0.4, 0.7))
	var door := Node3D.new()
	door.name = "Door"
	door.position = Vector3(0.0, 0, 0.21)
	cab.add_child(door)
	_box(door, Vector3(0.48, 1.8, 0.03), Vector3(0.24, 0.95, 0), _m("#7d858e", 0.35, 0.7))
	for i in 3:
		var pal := _group(root, Vector3(rng.randf_range(-1.0, 2.0), 0, d * 0.5 - 3.2 + rng.randf()), rng.randf(), Vector3(1.0, 0.8, 1.0))
		_box(pal, Vector3(1.1, 0.14, 1.1), Vector3(0, 0.07, 0), _m("#a67c48", 0.95))
		_box(pal, Vector3(0.9, 0.62, 0.9), Vector3(0, 0.45, 0), _m("#b98f5a", 0.9))
		if i == 0:
			break


## Bloque de viviendas: forjados con hueco, escalera recta por planta (con rellano), hueco de ascensor
## y un piso amueblado en cada planta.
static func stairwell(root: Node3D, w: float, d: float, floors: int, rng: RandomNumberGenerator) -> void:
	const FH := 3.1
	const SW := 1.5  # ancho de escalera
	var left := -w * 0.5
	var z0 := -d * 0.5 + 1.2
	var z1 := d * 0.5 - 1.6
	var run := z1 - z0
	var concrete := _m("#b9b4aa", 0.9)
	var floor_m := _m("#9b7a52", 0.7)
	var metal := _m("#7d858d", 0.35, 0.8)
	var sx := left + SW * 0.5 + 0.05
	for k in floors:
		var base := k * FH - 0.085
		if k > 0:
			# forjado: todo menos el hueco sobre el tramo que llega desde abajo
			var rest := w - SW - 0.1
			_slab(root, Vector3(rest, 0.18, d), Vector3(left + SW + 0.1 + rest * 0.5, base - 0.09, 0), floor_m)
			var back := z0 + run * 0.3 + d * 0.5
			_slab(root, Vector3(SW + 0.1, 0.18, back), Vector3(left + (SW + 0.1) * 0.5, base - 0.09, -d * 0.5 + back * 0.5), floor_m)
			_slab(root, Vector3(SW + 0.1, 0.18, d * 0.5 - z1), Vector3(left + (SW + 0.1) * 0.5, base - 0.09, (d * 0.5 + z1) * 0.5), floor_m)
		if k < floors - 1:
			var angle := atan2(FH, run)
			var ramp := _slab(root, Vector3(SW, 0.16, Vector2(run, FH).length()), Vector3(sx, base + FH * 0.5 - 0.08, (z0 + z1) * 0.5), concrete, false)
			ramp.rotation.x = -angle
			for i in 17:
				_box(root, Vector3(SW, FH / 17.0, run / 17.0), Vector3(sx, base + (i + 0.5) * FH / 17.0, z0 + (i + 0.5) * run / 17.0), concrete)
			var rail := Node3D.new()
			rail.position = Vector3(sx + SW * 0.5, base + FH * 0.5 + 0.95, (z0 + z1) * 0.5)
			rail.rotation.x = -angle
			root.add_child(rail)
			_box(rail, Vector3(0.05, 0.05, Vector2(run, FH).length()), Vector3.ZERO, metal)
		# ascensor: puertas metálicas en cada rellano
		_box(root, Vector3(1.5, 2.2, 0.08), Vector3(w * 0.5 - 0.95, base + 1.1, -d * 0.5 + 1.62), metal)
		_box(root, Vector3(0.02, 2.2, 0.09), Vector3(w * 0.5 - 0.95, base + 1.1, -d * 0.5 + 1.625), _m("#2a2d31"))
		_slab(root, Vector3(1.7, FH, 1.5), Vector3(w * 0.5 - 0.95, base + FH * 0.5, -d * 0.5 + 0.8), concrete)
		var light := OmniLight3D.new()
		light.position = Vector3(0.6, base + 2.6, 0.5)
		light.omni_range = 7.0
		light.light_energy = 0.8
		light.light_color = Color("#fff1d8")
		root.add_child(light)
		var flat := Node3D.new()
		flat.position = Vector3(SW * 0.5 + 0.1, base + 0.01, 0.6)
		root.add_child(flat)
		_home(flat, w - SW - 1.0, d - 2.4, rng)


static func _slab(root: Node3D, size: Vector3, at: Vector3, m: Material, visible_: bool = true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	if visible_:
		_box(body, size, Vector3.ZERO, m)
	root.add_child(body)
	return body
