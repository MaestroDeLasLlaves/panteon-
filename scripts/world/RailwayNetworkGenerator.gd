class_name RailwayNetworkGenerator
extends RefCounted
## Red ferroviaria de la región: línea de cercanías entre las ciudades y ramal de mercancías al puerto.
## El trazado reutiliza RoadNetworkGenerator (nivel 5): explanación, puentes, túneles y pasos a nivel.

const LEVEL := 5
const WIDTH := 5.0

var roads: RoadNetworkGenerator
var lines: Array = []      # {name, kind, pts, dist, stations: [{s, name, active}]}
var stations: Array = []   # {pos, along, name, active}


class Crossing extends Node3D:
	## Paso a nivel: barreras y luces que se activan cuando hay un tren cerca.
	var closed := false
	var half := 4.0
	var _arms: Array[Node3D] = []
	var _lamps: Array[StandardMaterial3D] = []
	var _lift := 1.0
	var _t := 0.0

	func _ready() -> void:
		add_to_group("rail_crossings")
		var post := CityDetail.flat(Color("#d7d9dc"), 0.5, 0.4)
		for side in [-1.0, 1.0]:
			var base := Vector3(side * (half + 0.6), 0, side * 5.2)
			_box(self, Vector3(0.18, 1.3, 0.18), base + Vector3(0, 0.65, 0), post)
			var lamp := StandardMaterial3D.new()
			lamp.albedo_color = Color("#3a0605")
			lamp.emission_enabled = true
			lamp.emission = Color("#ff1a10")
			lamp.emission_energy_multiplier = 0.0
			_box(self, Vector3(0.26, 0.26, 0.12), base + Vector3(0, 1.55, 0), lamp)
			_lamps.append(lamp)
			var pivot := Node3D.new()
			pivot.position = base + Vector3(0, 1.05, 0)
			add_child(pivot)
			for i in 6:
				var tone := CityDetail.flat(Color("#c8201a") if i % 2 == 0 else Color("#f1f1ec"), 0.6)
				_box(pivot, Vector3(half / 6.0, 0.11, 0.08), Vector3(-side * (i + 0.5) * half / 6.0, 0, 0), tone)
			pivot.set_meta("side", side)
			_arms.append(pivot)
			var sign_ := Label3D.new()
			sign_.text = "✕"
			sign_.font_size = 160
			sign_.pixel_size = 0.006
			sign_.modulate = Color("#e8e8e2")
			sign_.outline_modulate = Color("#c8201a")
			sign_.outline_size = 30
			sign_.position = base + Vector3(0, 2.1, 0)
			add_child(sign_)

	func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		mi.position = at
		parent.add_child(mi)

	func _process(delta: float) -> void:
		_t += delta
		var trains := get_tree().get_first_node_in_group("train_controller")
		closed = trains != null and trains.train_near(global_position, 110.0)
		_lift = move_toward(_lift, 0.0 if closed else 1.0, delta * 0.6)
		for a in _arms:
			a.rotation.z = -float(a.get_meta("side")) * _lift * 1.45
		for i in _lamps.size():
			_lamps[i].emission_energy_multiplier = 4.0 if closed and int(_t * 2.5) % 2 == i % 2 else 0.0


func _init(r: RoadNetworkGenerator) -> void:
	roads = r


func plan(sites: Array) -> void:
	var town := roads.dir.info(roads.dir.role_cell("town"))
	var metro := roads.dir.info(roads.dir.role_cell("metro"))
	var village := roads.dir.info(roads.dir.role_cell("village"))
	var home := Vector3(-170, 0, 300)
	var town_st: Vector3 = (town.pos as Vector3) + Vector3(0, 0, float(town.radius) + 110.0)
	var metro_st: Vector3 = (metro.pos as Vector3) + Vector3(0, 0, float(metro.radius) + 110.0)
	var halt: Vector3 = Vector3(float(village.pos.x), 0, float(village.pos.z) + 260.0)
	var tx := ((home - town_st) * Vector3(1, 0, 1)).normalized() * 70.0
	var mx := ((metro_st - halt) * Vector3(1, 0, 1)).normalized() * 70.0
	var hx := ((halt - home) * Vector3(1, 0, 1)).normalized() * 70.0
	var ctrl := [town_st - tx, town_st + tx, town_st.lerp(home, 0.5) + Vector3(0, 0, 40), home - Vector3(70, 0, 0), home + Vector3(70, 0, 0),
		home.lerp(halt, 0.5) + Vector3(0, 0, 60), halt - hx, halt + hx, halt.lerp(metro_st, 0.5) + Vector3(0, 0, -60), metro_st - mx, metro_st + mx]
	_line("Cercanías C-1", "pasajeros", ctrl, sites, {}, [
		[town_st, String(town.name), true], [home, "San Lorenzo", true], [halt, "Apeadero (sin servicio)", false], [metro_st, String(metro.name), true]])
	for s in sites:
		if s.type == "puerto_comercial":
			var from := Vector3(-620, 0, 330)
			var to: Vector3 = (s.pos as Vector3) + Vector3(-float(s.radius) * 0.52, 0.0, -2.0)
			_line("Ramal del puerto", "mercancías", [from, from.lerp(to, 0.35) + Vector3(-70, 0, 0), to - Vector3(48, 0, 12), to - Vector3(18, 0, 0), to], sites, s,
				[[from, "Apartadero", true], [to, "Terminal de mercancías", true]])
			break


func _line(line_name: String, kind: String, ctrl: Array, sites: Array, target: Dictionary, stops: Array) -> void:
	var end_y: float = float(target.pos.y) if not target.is_empty() else NAN
	var pts := roads._add_road(ctrl, WIDTH, line_name, sites, target, LEVEL, NAN, end_y)
	var dist := PackedFloat32Array()
	dist.resize(pts.size())
	for i in range(1, pts.size()):
		dist[i] = dist[i - 1] + pts[i].distance_to(pts[i - 1])
	var line := {"name": line_name, "kind": kind, "pts": pts, "dist": dist, "stations": []}
	for st in stops:
		var want: Vector3 = st[0]
		var best := 1.0e12
		var k := 0
		for i in pts.size():
			var d := Vector2(pts[i].x - want.x, pts[i].z - want.z).length_squared()
			if d < best:
				best = d
				k = i
		var along := ((pts[mini(k + 2, pts.size() - 1)] - pts[maxi(k - 2, 0)]) * Vector3(1, 0, 1)).normalized()
		line.stations.append({"s": clampf(dist[k], 40.0, dist[dist.size() - 1] - 40.0), "name": st[1], "active": st[2]})
		stations.append({"pos": pts[k], "along": along, "name": st[1], "active": st[2]})
	lines.append(line)


## Punto de la línea a `s` metros del principio.
static func point_at(line: Dictionary, s: float) -> Vector3:
	var dist: PackedFloat32Array = line.dist
	var pts: PackedVector3Array = line.pts
	var i := clampi(dist.bsearch(s), 1, dist.size() - 1)
	return pts[i - 1].lerp(pts[i], clampf((s - dist[i - 1]) / maxf(0.001, dist[i] - dist[i - 1]), 0.0, 1.0))


# ---------------------------------------------------------------- geometría
## Balasto, carriles y traviesas de un tramo.
static func segment(surf: Dictionary, sleepers: Array, a: Vector3, b: Vector3, sa: Vector3, sb: Vector3, on_bridge: bool) -> void:
	var st: SurfaceTool = surf.ballast[0]
	var up := Vector3(0, 0.05, 0)
	_quad(st, a - sa * 1.9 + up, a + sa * 1.9 + up, b + sb * 1.9 + up, b - sb * 1.9 + up)
	if not on_bridge:
		var drop := Vector3(0, -0.45, 0)
		_quad(st, a - sa * 2.9 + drop, a - sa * 1.9 + up, b - sb * 1.9 + up, b - sb * 2.9 + drop)
		_quad(st, a + sa * 1.9 + up, a + sa * 2.9 + drop, b + sb * 2.9 + drop, b + sb * 1.9 + up)
	surf.ballast[1] += 3
	var steel: SurfaceTool = surf.rail[0]
	var top := Vector3(0, 0.24, 0)
	for side in [-0.83, 0.83]:
		var l0: Vector3 = a + sa * (side - 0.05)
		var r0: Vector3 = a + sa * (side + 0.05)
		var l1: Vector3 = b + sb * (side - 0.05)
		var r1: Vector3 = b + sb * (side + 0.05)
		_quad(steel, l0 + top, r0 + top, r1 + top, l1 + top)
		_quad(steel, l0 + up, l0 + top, l1 + top, l1 + up)
		_quad(steel, r0 + top, r0 + up, r1 + up, r1 + top)
	surf.rail[1] += 6
	var length := a.distance_to(b)
	var n := int(length / 0.7)
	var basis_ := Basis.looking_at((b - a).normalized(), Vector3.UP)
	for k in n:
		sleepers.append(Transform3D(basis_, a.lerp(b, (k + 0.5) / n) + Vector3(0, 0.1, 0)))


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p in [a, c, b, a, d, c]:
		st.add_vertex(p)


static func add_sleepers(parent: Node3D, sleepers: Array) -> void:
	if sleepers.is_empty():
		return
	var bm := BoxMesh.new()
	bm.size = Vector3(2.5, 0.12, 0.26)
	bm.material = CityDetail.flat(Color("#4a3a2c"), 0.95)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = sleepers.size()
	for i in sleepers.size():
		mm.set_instance_transform(i, sleepers[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = 220.0
	parent.add_child(mi)


## Une las piezas fijas de un nodo en una malla por material (menos llamadas de dibujo).
static func merge(node: Node3D, keep: Array = [], range_end: float = 0.0) -> void:
	var tools := {}
	for child in node.get_children():
		var mi := child as MeshInstance3D
		if mi == null or keep.has(mi) or mi.material_override == null:
			continue
		var mat := mi.material_override
		if not tools.has(mat):
			tools[mat] = SurfaceTool.new()
		(tools[mat] as SurfaceTool).append_from(mi.mesh, 0, mi.transform)
		node.remove_child(mi)
		mi.free()
	for mat in tools:
		var out := MeshInstance3D.new()
		out.mesh = (tools[mat] as SurfaceTool).commit()
		out.material_override = mat
		out.visibility_range_end = range_end
		node.add_child(out)


## Andén, marquesina y rótulo (el apeadero abandonado queda pelado y oxidado).
func build_station(parent: Node3D, st: Dictionary) -> void:
	var root := Node3D.new()
	root.position = st.pos
	root.basis = Basis.looking_at(st.along, Vector3.UP)
	parent.add_child(root)
	var active: bool = st.active
	var concrete := CityDetail.flat(Color("#a8a59c") if active else Color("#6f6a5e"), 0.95)
	var steel := CityDetail.flat(Color("#3c5a80") if active else Color("#6b4a36"), 0.55, 0.5)
	var put := func(size: Vector3, at: Vector3, mat: Material, solid: bool):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		mi.position = at
		root.add_child(mi)
		if solid:
			var body := StaticBody3D.new()
			body.collision_layer = 1
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = size
			cs.shape = shape
			body.add_child(cs)
			body.position = at
			root.add_child(body)
	put.call(Vector3(3.4, 1.5, 56.0), Vector3(3.55, -0.05, 0), concrete, true)
	put.call(Vector3(0.22, 0.04, 56.0), Vector3(2.0, 0.72, 0), CityDetail.flat(Color("#e8c22c") if active else Color("#7a6a3a"), 0.8), false)
	for k in 3:  # escalones hasta el suelo
		put.call(Vector3(0.45, 1.2 - k * 0.3, 4.0), Vector3(5.45 + k * 0.45, -0.2 - k * 0.15, 0), concrete, true)
	if active:
		for z in [-14.0, -5.0, 5.0, 14.0]:
			put.call(Vector3(0.18, 3.0, 0.18), Vector3(4.6, 2.2, z), steel, false)
		put.call(Vector3(3.0, 0.14, 32.0), Vector3(3.7, 3.75, 0), steel, false)
		for z in [-9.0, 9.0]:
			put.call(Vector3(0.45, 0.08, 2.2), Vector3(4.4, 1.15, z), CityDetail.flat(Color("#8a5a2e"), 0.8), false)
	for z in [-22.0, 22.0]:
		put.call(Vector3(0.1, 2.4, 0.1), Vector3(4.6, 1.9, z), steel, false)
		for face in [-1.0, 1.0]:
			var label := Label3D.new()
			label.text = st.name
			label.font_size = 64
			label.pixel_size = 0.008
			label.modulate = Color.WHITE if active else Color("#b9a98a")
			label.outline_modulate = Color("#12325c")
			label.outline_size = 24
			label.position = Vector3(4.6 + face * 0.09, 3.2, z)
			label.rotation.y = face * PI * 0.5
			label.double_sided = false
			root.add_child(label)
	merge(root, [], 500.0)


func build_crossing(parent: Node3D, j: Dictionary) -> void:
	var c := Crossing.new()
	c.half = float(j.size) * 0.5
	c.position = j.pos
	var d: Vector3 = j.get("dir", Vector3.FORWARD)
	c.basis = Basis.looking_at(d, Vector3.UP)
	parent.add_child(c)
