class_name Building
extends Node3D
## Edificio hueco con puerta y ventanas interactivas/rompibles. El interior no existe hasta que
## se abre o rompe algo (lo pide BuildingInteriorSystem).

const DOOR_W := 1.3
const DOOR_H := 2.35
const WALL := 0.22

var id := ""
var seed_ := 0
var kind := "house"
var dims := Vector3(8, 3.2, 7)
var color := Color.WHITE
var door: Node3D
var door_point := Vector3.ZERO
var door_open := false
var door_locked := false
var windows: Array = []  # {node, pane, body, pos (local), open, broken, side}
var interior: Node3D
var _glass_merged: Array = []  # hojas fusionadas mientras ninguna ventana se ha tocado
var _glass_parts: Array = []
var base_depth := 1.6
static var _glass: StandardMaterial3D


func setup(d: Dictionary) -> void:
	id = d.id
	seed_ = hash(id)
	kind = d.k
	dims = d.s
	color = d.c
	position = d.p
	rotation.y = d.r
	base_depth = maxf(1.6, float(d.get("base_depth", 1.6)))
	door_locked = seed_ % 5 < 2


func _ready() -> void:
	_construct()
	_bake()


## Cientos de cajas sueltas cuestan un dibujo cada una: se funden en una malla por material. La puerta
## queda aparte porque gira; las hojas de ventana, hasta que se toca alguna.
func _bake() -> void:
	var fixed: Array = []
	var panes: Array = []
	var pane_nodes := {}
	for win in windows:
		pane_nodes[win.pane] = true
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if door != null and door.is_ancestor_of(mi):
			continue
		if _inside(mi, pane_nodes):
			panes.append(mi)
		else:
			fixed.append(mi)
	_merge(fixed)
	for mi: MeshInstance3D in fixed:
		mi.free()
	_glass_merged = _merge(panes)
	_glass_parts = panes
	for mi: MeshInstance3D in panes:
		mi.visible = false


func _inside(n: Node, set_: Dictionary) -> bool:
	while n != null and n != self:
		if set_.has(n):
			return true
		n = n.get_parent()
	return false


## Se funde a partir de los datos en CPU: releer cada caja de la tarjeta gráfica daba tirones.
func _merge(list: Array) -> Array:
	var groups := {}   # material -> [vértices, normales, tangentes, uv, índices]
	var arrays_of := {}
	for mi: MeshInstance3D in list:
		var xf := mi.transform
		var up := mi.get_parent() as Node3D
		while up != self:
			xf = up.transform * xf
			up = up.get_parent() as Node3D
		var src = arrays_of.get(mi.mesh)
		if src == null:
			src = (mi.mesh as PrimitiveMesh).get_mesh_arrays()
			arrays_of[mi.mesh] = src
		var g = groups.get(mi.material_override)
		if g == null:
			g = [PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(), PackedVector2Array(), PackedInt32Array()]
			groups[mi.material_override] = g
		var first: int = g[0].size()
		var turn := Transform3D(xf.basis, Vector3.ZERO)
		g[0].append_array(xf * (src[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		g[1].append_array(turn * (src[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		var tan: PackedFloat32Array = src[Mesh.ARRAY_TANGENT]
		for i in range(0, tan.size(), 4):
			var v := xf.basis * Vector3(tan[i], tan[i + 1], tan[i + 2])
			g[2].push_back(v.x)
			g[2].push_back(v.y)
			g[2].push_back(v.z)
			g[2].push_back(tan[i + 3])
		g[3].append_array(src[Mesh.ARRAY_TEX_UV])
		for i: int in src[Mesh.ARRAY_INDEX]:
			g[4].push_back(first + i)
	var out: Array = []
	for m: Material in groups:
		var g: Array = groups[m]
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = g[0]
		data[Mesh.ARRAY_NORMAL] = g[1]
		data[Mesh.ARRAY_TANGENT] = g[2]
		data[Mesh.ARRAY_TEX_UV] = g[3]
		data[Mesh.ARRAY_INDEX] = g[4]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		var merged := MeshInstance3D.new()
		merged.mesh = mesh
		merged.material_override = m
		add_child(merged)
		out.append(merged)
	return out

func _split_glass() -> void:
	for mi: Node in _glass_merged:
		mi.queue_free()
	_glass_merged = []
	for mi: MeshInstance3D in _glass_parts:
		mi.visible = true
	_glass_parts = []


func _construct() -> void:
	var w := dims.x
	var h := dims.y
	var depth := dims.z
	var wall := PropFactory.mat(color, 0.92)
	var trim := PropFactory.mat(color.darkened(0.35), 0.7)
	if kind == "block":
		_build_block(wall, trim)
		return
	var nave := kind == "nave"
	var door_w := 3.2 if nave else DOOR_W
	var door_h := 3.4 if nave else DOOR_H
	# cimentación hasta el terreno y solera
	PropFactory.solid(self, Vector3(w + 0.3, base_depth, depth + 0.3), Vector3(0, 0.06 - base_depth * 0.5, 0), PropFactory.mat(Color("#77736c"), 0.95))
	CityDetail.box(self, Vector3(w - 0.1, 0.03, depth - 0.1), Vector3(0, 0.07, 0), PropFactory.mat(Color("#8c8780") if nave else Color("#9b6b43"), 0.7))
	# fachada principal (+Z) con hueco de puerta y dos ventanas
	var front := depth * 0.5 - WALL * 0.5
	var side_w := (w - door_w) * 0.5
	for sgn in [-1.0, 1.0]:
		var cx: float = sgn * (door_w * 0.5 + side_w * 0.5)
		_wall_with_window(Vector3(cx, 0, front), side_w, h, 0.0, wall, side_w > 1.9)
	PropFactory.solid(self, Vector3(door_w, h - door_h, WALL), Vector3(0, door_h + (h - door_h) * 0.5, front), wall)
	# trasera y laterales
	_wall_with_window(Vector3(0, 0, -front), w, h, PI, wall, true)
	for sgn in [-1.0, 1.0]:
		_wall_with_window(Vector3(sgn * (w * 0.5 - WALL * 0.5), 0, 0), depth - WALL * 2.0, h, sgn * PI * 0.5, wall, true)
	# puerta con bisagra
	door = Node3D.new()
	door.position = Vector3(-door_w * 0.5, 0, front)
	add_child(door)
	var leaf := PropFactory.mat(Color("#53616c") if nave else Color("#5a3820"), 0.55, 0.4 if nave else 0.0)
	PropFactory.solid(door, Vector3(door_w - 0.04, door_h - 0.04, 0.07), Vector3(door_w * 0.5, door_h * 0.5, 0), leaf)
	CityDetail.box(door, Vector3(0.16, 0.05, 0.14), Vector3(door_w - 0.2, 1.05, 0), PropFactory.mat(Color("#c8a24a"), 0.25, 0.95))
	for y in [0.7, 1.7]:
		CityDetail.box(door, Vector3(door_w * 0.7, 0.6, 0.09), Vector3(door_w * 0.5, y, 0), trim)
	CityDetail.box(self, Vector3(door_w + 0.5, 0.12, 0.7), Vector3(0, 0.06, depth * 0.5 + 0.3), PropFactory.mat(Color("#a7a39b"), 0.95))
	door_point = Vector3(0, 0, depth * 0.5)
	# cubierta
	if nave:
		PropFactory.solid(self, Vector3(w + 0.5, 0.25, depth + 0.5), Vector3(0, h + 0.12, 0), PropFactory.mat(Color("#6d7379"), 0.5, 0.6))
		for i in int(w / 2.5):
			CityDetail.box(self, Vector3(0.12, 0.14, depth + 0.5), Vector3(-w * 0.5 + 1.2 + i * 2.5, h + 0.3, 0), PropFactory.mat(Color("#5b6066"), 0.5, 0.6))
	else:
		PropFactory.solid(self, Vector3(w, 0.18, depth), Vector3(0, h + 0.09, 0), PropFactory.mat(Color("#e4ddd0"), 0.95))
		var roof := PrismMesh.new()
		roof.size = Vector3(w + 0.9, 1.9, depth + 0.7)
		var mi := MeshInstance3D.new()
		mi.mesh = roof
		mi.material_override = PropFactory.mat(dims_roof(), 0.85)
		mi.position.y = h + 0.18 + 0.95
		add_child(mi)
		CityDetail.box(self, Vector3(0.6, 1.4, 0.6), Vector3(w * 0.25, h + 1.6, -depth * 0.2), trim)


var roof_color := Color("#a8502f")


## Bloque de varias plantas: cada muro se divide en vanos con su ventana (misma posición por dentro
## y por fuera), portal en planta baja, pilastras de esquina, cornisas y azotea con antepecho.
func _build_block(wall: Material, trim: Material) -> void:
	var w := dims.x
	var h := dims.y
	var depth := dims.z
	var floors := roundi(h / 3.1)
	var stone := PropFactory.mat(color.lightened(0.25), 0.9)
	PropFactory.solid(self, Vector3(w + 0.3, base_depth, depth + 0.3), Vector3(0, 0.06 - base_depth * 0.5, 0), PropFactory.mat(Color("#77736c"), 0.95))
	CityDetail.box(self, Vector3(w - 0.1, 0.03, depth - 0.1), Vector3(0, 0.07, 0), PropFactory.mat(Color("#8c8780"), 0.8))
	var front := depth * 0.5 - WALL * 0.5
	var sides := [[Vector3(0, 0, front), w, 0.0], [Vector3(0, 0, -front), w, PI],
		[Vector3(w * 0.5 - WALL * 0.5, 0, 0), depth - WALL * 2.0, PI * 0.5], [Vector3(-w * 0.5 + WALL * 0.5, 0, 0), depth - WALL * 2.0, -PI * 0.5]]
	for f in floors:
		var base := f * 3.1
		for i in sides.size():
			var at: Vector3 = sides[i][0] + Vector3(0, base, 0)
			var length: float = sides[i][1]
			var yaw: float = sides[i][2]
			var along := Basis(Vector3.UP, yaw) * Vector3.RIGHT
			var bays := maxi(1, int(length / 3.3))
			if i == 0 and f == 0:  # portal en el centro y un vano a cada lado
				var side_w := (w - DOOR_W) * 0.5
				for sgn in [-1.0, 1.0]:
					_wall_with_window(at + along * sgn * (DOOR_W * 0.5 + side_w * 0.5), side_w, 3.1, yaw, wall, side_w > 1.9)
				PropFactory.solid(self, Vector3(DOOR_W, 3.1 - DOOR_H, WALL), Vector3(0, DOOR_H + (3.1 - DOOR_H) * 0.5, front), wall)
				continue
			for k in bays:
				var x := (k + 0.5) * length / bays - length * 0.5
				_wall_with_window(at + along * x, length / bays, 3.1, yaw, wall, true)
		CityDetail.box(self, Vector3(w + 0.16, 0.14, depth + 0.16) if f == floors - 1 else Vector3(w + 0.14, 0.1, 0.1), Vector3(0, base + 3.1, 0.0 if f == floors - 1 else front + WALL * 0.5), stone)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			CityDetail.box(self, Vector3(0.42, h, 0.42), Vector3(sx * (w * 0.5 - 0.17), h * 0.5, sz * (depth * 0.5 - 0.17)), stone)
	# azotea
	PropFactory.solid(self, Vector3(w, 0.2, depth), Vector3(0, h + 0.1, 0), PropFactory.mat(Color("#8a857c"), 0.95))
	for sgn in [-1.0, 1.0]:
		PropFactory.solid(self, Vector3(w, 0.8, 0.16), Vector3(0, h + 0.6, sgn * (depth * 0.5 - 0.08)), stone)
		PropFactory.solid(self, Vector3(0.16, 0.8, depth), Vector3(sgn * (w * 0.5 - 0.08), h + 0.6, 0), stone)
	door = Node3D.new()
	door.position = Vector3(-DOOR_W * 0.5, 0, front)
	add_child(door)
	PropFactory.solid(door, Vector3(DOOR_W - 0.04, DOOR_H - 0.04, 0.07), Vector3(DOOR_W * 0.5, DOOR_H * 0.5, 0), PropFactory.mat(Color("#2f3438"), 0.4, 0.5))
	CityDetail.box(door, Vector3(0.05, 0.5, 0.14), Vector3(DOOR_W - 0.2, 1.1, 0), PropFactory.mat(Color("#c8a24a"), 0.25, 0.95))
	CityDetail.box(self, Vector3(DOOR_W + 0.7, 0.08, 0.7), Vector3(0, DOOR_H + 0.2, depth * 0.5 + 0.3), trim)
	door_point = Vector3(0, 0, depth * 0.5)


func dims_roof() -> Color:
	return roof_color


## Muro de ancho `len` centrado en `at` y girado `yaw`, con una ventana centrada si cabe.
func _wall_with_window(at: Vector3, len: float, h: float, yaw: float, wall: Material, has_window: bool) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = yaw
	add_child(n)
	if not has_window:
		PropFactory.solid(n, Vector3(len, h, WALL), Vector3(0, h * 0.5, 0), wall)
		return
	var ww := minf(1.5, len - 0.7)
	var y0 := 1.0
	var y1 := 2.25
	var side := (len - ww) * 0.5
	for sgn in [-1.0, 1.0]:
		PropFactory.solid(n, Vector3(side, h, WALL), Vector3(sgn * (ww + side) * 0.5, h * 0.5, 0), wall)
	PropFactory.solid(n, Vector3(ww, y0, WALL), Vector3(0, y0 * 0.5, 0), wall)
	PropFactory.solid(n, Vector3(ww, h - y1, WALL), Vector3(0, y1 + (h - y1) * 0.5, 0), wall)
	var frame := PropFactory.mat(Color("#e9e6de"), 0.5)
	CityDetail.box(n, Vector3(ww + 0.16, 0.08, WALL + 0.1), Vector3(0, y0, 0), frame)
	CityDetail.box(n, Vector3(ww + 0.16, 0.08, WALL + 0.06), Vector3(0, y1, 0), frame)
	for x in [-ww * 0.5, ww * 0.5]:
		CityDetail.box(n, Vector3(0.08, y1 - y0, WALL + 0.06), Vector3(x, (y0 + y1) * 0.5, 0), frame)
	var pane := Node3D.new()
	pane.position = Vector3(0, (y0 + y1) * 0.5, 0)
	n.add_child(pane)
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.45, 0.65, 0.78, 0.34)
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.roughness = 0.04
		_glass.metallic = 0.4
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	PropFactory.solid(pane, Vector3(ww - 0.06, y1 - y0 - 0.08, 0.03), Vector3.ZERO, _glass)
	CityDetail.box(pane, Vector3(0.05, y1 - y0 - 0.08, 0.05), Vector3.ZERO, frame)
	var local := at + Basis(Vector3.UP, yaw) * Vector3(0, (y0 + y1) * 0.5, 0)  # at.y = base de la planta
	windows.append({"node": n, "pane": pane, "pos": local, "open": false, "broken": false, "width": ww})


func _set_solid(n: Node, on: bool) -> void:
	for cs in n.find_children("*", "CollisionShape3D", true, false):
		(cs as CollisionShape3D).set_deferred("disabled", not on)


func set_door(open: bool, instant: bool = false) -> void:
	door_open = open
	var target := deg_to_rad(105.0) if open else 0.0
	_set_solid(door, not open)
	if instant or not is_inside_tree():
		door.rotation.y = target
	else:
		create_tween().tween_property(door, "rotation:y", target, 0.45).set_trans(Tween.TRANS_SINE)


func set_window(i: int, open: bool, broken: bool) -> void:
	if open or broken:
		_split_glass()
	var w: Dictionary = windows[i]
	w.open = open
	w.broken = broken
	var pane := w.pane as Node3D
	pane.visible = not broken
	pane.position.x = float(w.width) * 0.85 if open and not broken else 0.0
	_set_solid(pane, not (open or broken))


func shatter(i: int) -> void:
	var w: Dictionary = windows[i]
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 40
	p.lifetime = 0.8
	p.explosiveness = 0.95
	p.spread = 80.0
	p.direction = Vector3(0, 0.3, 1)
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.6
	var shard := PrismMesh.new()
	shard.size = Vector3(0.07, 0.1, 0.006)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.9, 1.0, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.5
	m.roughness = 0.05
	shard.material = m
	p.mesh = shard
	p.position = (w.pane as Node3D).position
	(w.node as Node3D).add_child(p)
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)


func closed() -> bool:
	if door_open:
		return false
	for w in windows:
		if w.open or w.broken:
			return false
	return true


func contains(world_pos: Vector3) -> bool:
	var l := to_local(world_pos)
	return absf(l.x) < dims.x * 0.5 and absf(l.z) < dims.z * 0.5 and l.y > -0.5 and l.y < dims.y
