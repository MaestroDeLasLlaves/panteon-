class_name StreetKit
extends RefCounted
## Mobiliario urbano y arbolado repetido: una malla por tipo y un MultiMesh por lote.

static var _meshes := {}
static var _solid_mat: ShaderMaterial
static var _glow_mat: StandardMaterial3D
static var _shapes := {}

var _items := {}  # tipo -> Array[Transform3D]


func add(kind: String, at: Vector3, face: Vector3 = Vector3.FORWARD, scale: float = 1.0) -> void:
	var basis_ := Basis(Vector3.UP, atan2(-face.x, -face.z)).scaled(Vector3.ONE * scale)
	if not _items.has(kind):
		_items[kind] = []
	_items[kind].append(Transform3D(basis_, at))


## Piezas lineales (vallas): se estiran de `a` a `b` sobre su longitud base.
func add_span(kind: String, a: Vector3, b: Vector3, base_len: float) -> void:
	var d := b - a
	if d.length() < 0.5:
		return
	var basis_ := Basis.looking_at(d.normalized(), Vector3.UP)
	basis_.z *= d.length() / base_len
	if not _items.has(kind):
		_items[kind] = []
	_items[kind].append(Transform3D(basis_, a))


func commit(parent: Node3D) -> void:
	var body: StaticBody3D = null
	for kind in _items:
		var list: Array = _items[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh(kind)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if not kind.begins_with("tree") and kind != "lamp":
			mmi.visibility_range_end = 140.0
		parent.add_child(mmi)
		var shape := _shape(kind)
		if shape.is_empty():
			continue
		if body == null:
			body = StaticBody3D.new()
			body.collision_layer = 1
			parent.add_child(body)
		for xf: Transform3D in list:
			var cs := CollisionShape3D.new()
			cs.shape = shape[0]
			cs.transform = Transform3D(xf.basis.orthonormalized(), xf.origin + xf.basis.orthonormalized() * (shape[1] as Vector3))
			body.add_child(cs)
	_items.clear()


static func _shape(kind: String) -> Array:
	if _shapes.has(kind):
		return _shapes[kind]
	var out: Array = []
	match kind:
		"lamp", "tree0", "tree1", "tree2":
			var c := CylinderShape3D.new()
			c.radius = 0.12 if kind == "lamp" else 0.24
			c.height = 3.0
			out = [c, Vector3(0, 1.5, 0)]
		"bench":
			var b := BoxShape3D.new()
			b.size = Vector3(1.7, 0.8, 0.55)
			out = [b, Vector3(0, 0.4, 0)]
		"bin":
			var c := CylinderShape3D.new()
			c.radius = 0.28
			c.height = 0.9
			out = [c, Vector3(0, 0.45, 0)]
		"car0", "car1", "car2", "car3":
			var b := BoxShape3D.new()
			b.size = Vector3(1.86, 1.4, 4.3)
			out = [b, Vector3(0, 0.75, 0)]
		"bollard":
			var c := CylinderShape3D.new()
			c.radius = 0.09
			c.height = 0.9
			out = [c, Vector3(0, 0.45, 0)]
	_shapes[kind] = out
	return out


static func _prim(st: SurfaceTool, prim: PrimitiveMesh, pos: Vector3, color: Color) -> void:
	var a := prim.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in a[Mesh.ARRAY_INDEX] as PackedInt32Array:
		st.set_color(color)
		st.set_normal(n[i])
		st.add_vertex(v[i] + pos)


static func _box(st: SurfaceTool, size: Vector3, pos: Vector3, color: Color) -> void:
	var b := BoxMesh.new()
	b.size = size
	_prim(st, b, pos, color)


static func _cyl(st: SurfaceTool, r0: float, r1: float, h: float, pos: Vector3, color: Color) -> void:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = h
	c.radial_segments = 10
	c.rings = 1
	_prim(st, c, pos, color)


static func mesh(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	if _solid_mat == null:
		_solid_mat = ShaderMaterial.new()
		_solid_mat.shader = load("res://scripts/world/vcolor.gdshader")
		_solid_mat.set_shader_parameter("rough", 0.6)
		_solid_mat.set_shader_parameter("metal", 0.2)
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.albedo_color = Color("#fff2c8")
		_glow_mat.emission_enabled = true
		_glow_mat.emission = Color("#ffe9a8")
		_glow_mat.emission_energy_multiplier = 1.5
	if kind.begins_with("tree"):
		_meshes[kind] = FloraLibrary.mesh(["oak", "poplar", "almond"][int(kind.substr(4)) % 3])
		return _meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron := Color("#30343a")
	match kind:
		"lamp":
			_cyl(st, 0.09, 0.06, 6.0, Vector3(0, 3.0, 0), iron)
			_box(st, Vector3(0.1, 0.1, 1.6), Vector3(0, 5.95, -0.7), iron)
			_box(st, Vector3(0.4, 0.14, 0.74), Vector3(0, 5.93, -1.4), iron)
		"bench":
			_box(st, Vector3(1.7, 0.06, 0.5), Vector3(0, 0.48, 0), Color("#8a5a33"))
			_box(st, Vector3(1.7, 0.4, 0.06), Vector3(0, 0.75, 0.22), Color("#8a5a33"))
			for x in [-0.75, 0.75]:
				_box(st, Vector3(0.06, 0.48, 0.5), Vector3(x, 0.24, 0), iron)
		"bin":
			_cyl(st, 0.24, 0.28, 0.9, Vector3(0, 0.45, 0), Color("#3b6b4a"))
			_cyl(st, 0.3, 0.3, 0.07, Vector3(0, 0.93, 0), iron)
		"bollard":
			_cyl(st, 0.07, 0.07, 0.8, Vector3(0, 0.55, 0), Color("#c8cbd0"))
		"car0", "car1", "car2", "car3":
			var idx := clampi(int(kind.substr(3)), 0, 3)
			var gpath := "res://assets/models/Parked_%d.glb" % idx
			if ResourceLoader.exists(gpath):
				var inst := (load(gpath) as PackedScene).instantiate() as Node3D
				var mdt := MeshDataTool.new()
				for child in inst.find_children("*", "MeshInstance3D", true, false):
					var mi := child as MeshInstance3D
					if mi.mesh == null:
						continue
					for s in mi.mesh.get_surface_count():
						var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
						var col := mat.albedo_color if mat != null else Color("#7d828a")
						if mdt.create_from_surface(mi.mesh, s) == OK:
							for f_i in mdt.get_face_count():
								for k_i in 3:
									var vi := mdt.get_face_vertex(f_i, k_i)
									st.set_color(col)
									st.set_normal(mdt.get_vertex_normal(vi))
									st.add_vertex(mi.transform * mdt.get_vertex(vi))
							mdt.clear()
				inst.free()
			else:
				var paint: Color = [Color("#e8e8e8"), Color("#7a1f1f"), Color("#23344f"), Color("#8b9096")][idx]
				_box(st, Vector3(1.86, 0.55, 4.3), Vector3(0, 0.62, 0), paint)
				_box(st, Vector3(1.70, 0.52, 2.3), Vector3(0, 1.15, 0.25), paint)
		"pit":
			_cyl(st, 0.7, 0.7, 0.02, Vector3(0, 0.012, 0), Color("#3a2c20"))
		"fence":
			var wood := Color("#7a5a38")
			for z in [0.0, -2.67, -5.33, -8.0]:
				_box(st, Vector3(0.12, 1.2, 0.12), Vector3(0, 0.5, z), wood)
			for y in [0.55, 0.95]:
				_box(st, Vector3(0.06, 0.1, 8.0), Vector3(0, y, -4.0), wood)
		_:  # árboles: tronco + copa de hojas sueltas
			_cyl(st, 0.26, 0.14, 3.0, Vector3(0, 1.5, 0), Color("#5a4330"))
	var m := st.commit()
	m.surface_set_material(0, _solid_mat)
	if kind == "lamp":
		var glow := SurfaceTool.new()
		glow.begin(Mesh.PRIMITIVE_TRIANGLES)
		_box(glow, Vector3(0.3, 0.05, 0.6), Vector3(0, 5.84, -1.4), Color.WHITE)
		glow.commit(m)
		m.surface_set_material(1, _glow_mat)
	_meshes[kind] = m
	return m

