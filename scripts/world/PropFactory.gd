class_name PropFactory
extends RefCounted
## Construye en la escena los objetos descritos por BiomeEconomyPlanner (casas, grúas, placas…).


static func mat(c: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	return CityDetail.flat(c, rough, metal)


static func build(parent: Node3D, d: Dictionary, interiors: BuildingInteriorSystem) -> void:
	var kind := String(d.k)
	if kind == "house" or kind == "nave":
		interiors.create_building(parent, d)
		return
	var n := Node3D.new()
	n.position = d.p
	n.rotation.y = d.r
	parent.add_child(n)
	var s: Vector3 = d.s
	var c: Color = d.c
	match kind:
		"block":
			solid(n, s, Vector3(0, s.y * 0.5, 0), CityDetail.facade(c, false))
			CityDetail.box(n, Vector3(s.x + 0.4, 0.35, s.z + 0.4), Vector3(0, s.y + 0.17, 0), mat(c.darkened(0.35)))
		"church":
			solid(n, s, Vector3(0, s.y * 0.5, 0), mat(c, 0.95))
			_roof(n, s.x + 0.6, s.z + 0.6, 2.6, s.y, mat(Color("#8a4630")))
			solid(n, Vector3(3.6, s.y * 1.9, 3.6), Vector3(s.x * 0.5 + 1.6, s.y * 0.95, s.z * 0.5 - 1.8), mat(c.darkened(0.06), 0.95))
			_roof(n, 4.0, 4.0, 2.4, s.y * 1.9, mat(Color("#8a4630")), Vector3(s.x * 0.5 + 1.6, 0, s.z * 0.5 - 1.8))
			CityDetail.box(n, Vector3(2.0, 3.0, 0.2), Vector3(0, 1.5, s.z * 0.5 + 0.02), mat(Color("#4a2f1c")))
		"box":
			solid(n, s, Vector3.ZERO, mat(c, 0.6, 0.2))
			if s.x > 8.0:  # contenedor: nervaduras
				for i in 10:
					CityDetail.box(n, Vector3(0.12, s.y - 0.2, s.z + 0.08), Vector3(-s.x * 0.45 + i * s.x * 0.1, 0, 0), mat(c.darkened(0.18), 0.6, 0.2))
		"cyl":
			cylinder(n, s.x * 0.5, s.y, Vector3.ZERO, mat(c, 0.4, 0.5), true)
		"silo":
			cylinder(n, s.x * 0.5, s.y, Vector3(0, s.y * 0.5, 0), mat(c, 0.4, 0.6), true)
			var dome := SphereMesh.new()
			dome.radius = s.x * 0.5
			dome.height = s.x * 0.45
			dome.is_hemisphere = true
			_mesh(n, dome, Vector3(0, s.y, 0), mat(c.darkened(0.15), 0.4, 0.6))
		"pier":
			solid(n, s, Vector3.ZERO, mat(c, 0.9))
			var k := -s.z * 0.5 + 2.0
			while k < s.z * 0.5:
				for side in [-1.0, 1.0]:
					cylinder(n, 0.22, 7.0, Vector3(side * (s.x * 0.5 - 0.3), -3.5, k), mat(c.darkened(0.3), 0.95), false)
					cylinder(n, 0.14, 0.45, Vector3(side * (s.x * 0.5 - 0.35), s.y * 0.5 + 0.2, k), mat(Color("#2a2c30"), 0.4, 0.8), false)
				k += 8.0
		"boat", "ship":
			_boat(n, s, c, kind == "ship")
		"crane":
			var m := mat(c, 0.5, 0.3)
			for x in [-s.x * 0.5, s.x * 0.5]:
				for z in [-s.z * 0.5, s.z * 0.5]:
					solid(n, Vector3(0.8, s.y, 0.8), Vector3(x, s.y * 0.5, z), m)
				CityDetail.box(n, Vector3(0.6, 0.6, s.z), Vector3(x, s.y * 0.6, 0), m)
			CityDetail.box(n, Vector3(s.x + 1.0, 1.4, s.z + 1.0), Vector3(0, s.y, 0), m)
			CityDetail.box(n, Vector3(1.6, 1.0, s.z + 26.0), Vector3(0, s.y + 1.2, 9.0), m)
			CityDetail.box(n, Vector3(3.0, 2.2, 3.0), Vector3(0, s.y - 2.0, 2.0), mat(Color("#dfe6ee"), 0.3, 0.3))
			CityDetail.box(n, Vector3(0.08, s.y * 0.55, 0.08), Vector3(0, s.y * 0.75, 18.0), mat(Color("#222428"), 0.4, 0.8))
		"conveyor":
			var belt := CityDetail.box(n, Vector3(s.x, 0.4, s.z), Vector3(0, s.y * 0.5, 0), mat(c, 0.6, 0.4))
			belt.rotation.x = atan2(s.y, s.z)
			for z in [-s.z * 0.25, s.z * 0.25]:
				solid(n, Vector3(0.4, s.y * 0.5, 0.4), Vector3(0, s.y * 0.25, z), mat(c.darkened(0.3), 0.6, 0.4))
		"rock":
			var sm := SphereMesh.new()
			sm.radius = 0.5
			sm.height = 1.0
			sm.radial_segments = 7
			sm.rings = 4
			var mi := _mesh(n, sm, Vector3(0, s.y * 0.3, 0), mat(c, 0.98))
			mi.scale = s
			_body(n, Vector3(s.x * 0.7, s.y * 0.7, s.z * 0.7), Vector3(0, s.y * 0.3, 0))
		"logs":
			for row in 3:
				for k in 5 - row:
					var log_ := cylinder(n, 0.36, s.x, Vector3(0, 0.36 + row * 0.62, -1.4 + k * 0.72 + row * 0.36), mat(c, 0.95), false)
					log_.rotation.z = PI * 0.5
			_body(n, Vector3(s.x, s.y, s.z), Vector3(0, s.y * 0.5, 0))
		"hay":
			var bale := cylinder(n, s.y * 0.5, s.x, Vector3(0, s.y * 0.5, 0), mat(c, 1.0), true)
			bale.rotation.z = PI * 0.5
		"greenhouse":
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(c.r, c.g, c.b, 0.42)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.12
			glass.cull_mode = BaseMaterial3D.CULL_DISABLED
			CityDetail.box(n, Vector3(s.x, s.y * 0.6, s.z), Vector3(0, s.y * 0.3, 0), glass)
			var roof := PrismMesh.new()
			roof.size = Vector3(s.z, s.y * 0.4, s.x)
			var r := _mesh(n, roof, Vector3(0, s.y * 0.8, 0), glass)
			r.rotation.y = PI * 0.5
			for i in int(s.x / 3.0) + 1:
				CityDetail.box(n, Vector3(0.08, s.y * 0.6, s.z + 0.05), Vector3(-s.x * 0.5 + i * 3.0, s.y * 0.3, 0), mat(Color("#e6e9ea"), 0.4, 0.5))
			for i in 4:
				CityDetail.box(n, Vector3(s.x - 2.0, 0.5, 1.1), Vector3(0, 0.25, -s.z * 0.33 + i * s.z * 0.22), mat(Color("#3f7a2e"), 0.95))
			_body(n, Vector3(s.x, s.y * 0.6, s.z), Vector3(0, s.y * 0.3, 0))
		"canopy":
			for x in [-s.x * 0.35, s.x * 0.35]:
				for z in [-s.z * 0.35, s.z * 0.35]:
					solid(n, Vector3(0.35, s.y, 0.35), Vector3(x, s.y * 0.5, z), mat(Color("#dfe2e6"), 0.3, 0.6))
			CityDetail.box(n, Vector3(s.x, 0.7, s.z), Vector3(0, s.y + 0.35, 0), mat(c, 0.4))
			CityDetail.box(n, Vector3(s.x + 0.05, 0.2, s.z + 0.05), Vector3(0, s.y + 0.32, 0), mat(Color.WHITE, 0.4))
			label(n, String(d.get("text", "")), Vector3(-s.x * 0.5 - 0.05, s.y + 0.4, 0), -PI * 0.5, 0.008)
			_lamp_light(n, Vector3(0, s.y - 0.4, 0), 14.0)
		"pump":
			solid(n, s, Vector3(0, s.y * 0.5, 0), mat(c, 0.35, 0.4))
			CityDetail.box(n, Vector3(s.x * 0.6, 0.35, s.z + 0.03), Vector3(0, s.y * 0.75, 0), mat(Color("#10161f"), 0.1))
			CityDetail.box(n, Vector3(s.x + 0.05, 0.25, s.z + 0.05), Vector3(0, s.y - 0.12, 0), mat(Color("#d33a2c"), 0.4))
		"car":
			_parked_car(n, c)
		"lamp":
			cylinder(n, 0.07, 4.2, Vector3(0, 2.1, 0), mat(Color("#2f3338"), 0.4, 0.8), false)
			CityDetail.box(n, Vector3(0.5, 0.16, 0.3), Vector3(0, 4.25, 0), mat(Color("#2f3338"), 0.4, 0.8))
			CityDetail.box(n, Vector3(0.42, 0.04, 0.24), Vector3(0, 4.16, 0), _glow(Color("#ffe9b8")))
		"parasol":
			cylinder(n, 0.04, s.y, Vector3(0, s.y * 0.5, 0), mat(Color("#dddddd"), 0.4, 0.5), false)
			var cone := CylinderMesh.new()
			cone.top_radius = 0.02
			cone.bottom_radius = s.x * 0.5
			cone.height = 0.55
			_mesh(n, cone, Vector3(0, s.y, 0), mat(c, 0.8))
		"solar":
			for x in [-s.x * 0.4, s.x * 0.4]:
				CityDetail.box(n, Vector3(0.14, 1.2, 0.14), Vector3(x, 0.6, 0), mat(Color("#8a9096"), 0.4, 0.7))
			var panel := Node3D.new()
			panel.position.y = 1.35
			panel.rotation.x = deg_to_rad(28.0)
			n.add_child(panel)
			CityDetail.box(panel, Vector3(s.x, 0.08, s.z), Vector3.ZERO, mat(Color("#c8ccd2"), 0.35, 0.8))
			CityDetail.box(panel, Vector3(s.x - 0.2, 0.02, s.z - 0.2), Vector3(0, 0.05, 0), mat(c, 0.08, 0.6))
			for i in 5:
				CityDetail.box(panel, Vector3(0.05, 0.03, s.z - 0.2), Vector3(-s.x * 0.4 + i * s.x * 0.2, 0.06, 0), mat(Color("#c8ccd2"), 0.35, 0.8))
			_body(n, Vector3(s.x, 1.8, s.z * 0.8), Vector3(0, 0.9, 0))
		"turbine":
			var white := mat(c, 0.35, 0.1)
			var tower := CylinderMesh.new()
			tower.bottom_radius = s.x * 0.55
			tower.top_radius = s.x * 0.28
			tower.height = s.y
			_mesh(n, tower, Vector3(0, s.y * 0.5, 0), white)
			_body(n, Vector3(s.x, 6.0, s.x), Vector3(0, 3.0, 0))
			CityDetail.box(n, Vector3(1.6, 1.6, 4.0), Vector3(0, s.y, 0.5), white)
			var rotor := WindRotor.new()
			rotor.position = Vector3(0, s.y, 2.7)
			n.add_child(rotor)
			for k in 3:
				var arm := Node3D.new()
				arm.rotation.z = TAU * k / 3.0
				rotor.add_child(arm)
				var blade := CityDetail.box(arm, Vector3(1.1, 17.0, 0.18), Vector3(0.25, 9.0, 0), white)
				blade.rotation.y = 0.18
		"dam":
			var wall := mat(c, 0.95)
			var h := s.y
			solid(n, Vector3(s.x, h, s.z), Vector3(0, h * 0.5 - 6.0, 0), wall)
			solid(n, Vector3(s.x, 0.4, s.z + 3.0), Vector3(0, h - 5.8, 0), mat(c.darkened(0.2), 0.9))
			for i in 11:
				CityDetail.box(n, Vector3(2.2, h, 3.0), Vector3(-s.x * 0.45 + i * s.x * 0.09, h * 0.5 - 6.0, s.z * 0.5 + 1.0), wall)
			for side in [-1.0, 1.0]:
				solid(n, Vector3(s.x, 1.1, 0.3), Vector3(0, h - 5.1, side * (s.z * 0.5 + 1.3)), wall)
			for i in 3:  # aliviaderos
				var spill := CityDetail.box(n, Vector3(5.0, h - 5.0, 0.15), Vector3(-9.0 + i * 9.0, (h - 5.0) * 0.5 - 4.0, s.z * 0.5 + 2.7), _foam())
				spill.rotation.x = -0.08
	if d.has("text") and kind == "block":
		label(n, String(d.text), Vector3(0, minf(s.y - 1.0, 5.0), s.z * 0.5 + 0.12), 0.0, 0.012)


static func _mesh(n: Node3D, mesh: Mesh, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	n.add_child(mi)
	return mi


static func _body(n: Node3D, dims: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = dims
	cs.shape = bs
	body.add_child(cs)
	n.add_child(body)


static func solid(n: Node3D, dims: Vector3, pos: Vector3, m: Material) -> void:
	CityDetail.box(n, dims, pos, m)
	_body(n, dims, pos)


static func cylinder(n: Node3D, radius: float, height: float, pos: Vector3, m: Material, collide: bool) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 20
	var mi := _mesh(n, cm, pos, m)
	if collide:
		_body(n, Vector3(radius * 1.7, height, radius * 1.7), pos)
	return mi


static func _roof(n: Node3D, w: float, d: float, h: float, y: float, m: Material, offset: Vector3 = Vector3.ZERO) -> void:
	var pm := PrismMesh.new()
	pm.size = Vector3(w, h, d)
	_mesh(n, pm, offset + Vector3(0, y + h * 0.5, 0), m)


static func label(n: Node3D, text: String, pos: Vector3, yaw: float, px: float) -> void:
	if text == "":
		return
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = px
	l.outline_size = 14
	l.position = pos
	l.rotation.y = yaw
	l.double_sided = false
	n.add_child(l)
	board(l, Color("#17324f"))


## Placa con marco detrás de un rótulo, a la medida del texto.
static func board(l: Label3D, color: Color) -> void:
	var w := ThemeDB.fallback_font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x * l.pixel_size + l.font_size * l.pixel_size * 0.8
	var h := l.font_size * l.pixel_size * 1.55
	for layer in [[w + h * 0.22, h * 1.22, -0.09, Color("#c9b98a")], [w, h, -0.06, color]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(layer[0], layer[1], 0.05)
		mi.mesh = bm
		mi.material_override = CityDetail.flat(layer[3], 0.5, 0.2)
		mi.position = Vector3(0, 0, layer[2])
		mi.visibility_range_end = 220.0
		l.add_child(mi)


static func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 1.6
	return m


static func _foam() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.97, 1.0, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.2
	return m


static func _lamp_light(n: Node3D, pos: Vector3, rng_: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.omni_range = rng_
	l.light_energy = 0.7
	l.light_color = Color("#fff1d0")
	l.distance_fade_enabled = true
	l.distance_fade_begin = 60.0
	n.add_child(l)


static func _boat(n: Node3D, s: Vector3, c: Color, big: bool) -> void:
	var hull := mat(c, 0.35, 0.2)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for i in 9:  # secciones de proa a popa
		var t := i / 8.0
		var z := (t - 0.5) * s.z
		var w := s.x * 0.5 * clampf(sin(PI * clampf(t * 0.82 + 0.02, 0.0, 1.0)) * 1.25, 0.04, 1.0) if t > 0.25 else s.x * 0.5 * 0.9
		if t >= 1.0:
			w = 0.05
		rings.append([Vector3(-w, s.y, z), Vector3(-w * 0.75, s.y * 0.35, z), Vector3(0, 0, z), Vector3(w * 0.75, s.y * 0.35, z), Vector3(w, s.y, z)])
	for i in 8:
		for k in 4:
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][k + 1]
			var cc: Vector3 = rings[i + 1][k + 1]
			var d: Vector3 = rings[i + 1][k]
			for v in [a, b, cc, a, cc, d]:
				st.add_vertex(v)
		for v in [rings[i][0], rings[i + 1][0], rings[i + 1][4], rings[i][0], rings[i + 1][4], rings[i][4]]:
			st.add_vertex(v)
	for v in [rings[0][0], rings[0][2], rings[0][1], rings[0][0], rings[0][4], rings[0][2], rings[0][4], rings[0][3], rings[0][2]]:
		st.add_vertex(v)
	st.generate_normals()
	var h := hull.duplicate() as StandardMaterial3D
	h.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(n, st.commit(), Vector3.ZERO, h)
	var white := mat(Color("#eef0ee"), 0.35)
	var cabin := Vector3(s.x * 0.62, s.y * (0.9 if big else 0.6), s.z * (0.18 if big else 0.3))
	var cz := -s.z * (0.30 if big else 0.12)
	CityDetail.box(n, cabin, Vector3(0, s.y + cabin.y * 0.5, cz), white)
	CityDetail.box(n, Vector3(cabin.x + 0.04, cabin.y * 0.28, cabin.z + 0.04), Vector3(0, s.y + cabin.y * 0.68, cz), mat(Color("#14222f"), 0.05, 0.5))
	cylinder(n, 0.08 if not big else 0.3, s.y * 1.6, Vector3(0, s.y + cabin.y + s.y * 0.8, cz), mat(Color("#c8ccd2"), 0.3, 0.7), false)
	_body(n, Vector3(s.x * 0.85, s.y, s.z * 0.85), Vector3(0, s.y * 0.5, 0))


static func _parked_car(n: Node3D, c: Color) -> void:
	var idx := absi(int(round((c.r + c.g * 2.0 + c.b * 3.0) * 100.0))) % 3
	var ppath := "res://assets/models/Parked_%d.glb" % idx
	if ResourceLoader.exists(ppath):
		var m := (load(ppath) as PackedScene).instantiate() as Node3D
		var paint := mat(c, 0.22, 0.5)
		for child in m.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var sm := mi.mesh.surface_get_material(s)
				if sm != null and String(sm.resource_name).begins_with("MAT_Body"):
					mi.set_surface_override_material(s, paint)
		n.add_child(m)
		_body(n, Vector3(1.88, 1.5, 4.5), Vector3(0, 0.78, 0))
		return
	var paint2 := mat(c, 0.2, 0.55)
	CityDetail.box(n, Vector3(1.86, 0.55, 4.3), Vector3(0, 0.62, 0), paint2)
	_body(n, Vector3(1.86, 1.4, 4.3), Vector3(0, 0.75, 0))
