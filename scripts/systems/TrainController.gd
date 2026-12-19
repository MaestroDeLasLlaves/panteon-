class_name TrainController
extends Node
## Trenes y tranvía autónomos: recorren su línea, frenan en el andén, abren puertas, suben y bajan
## viajeros y dan la vuelta en las cabeceras. Lejos del jugador solo se calcula su posición.

const VISIBLE := 800.0
const DWELL := 14.0

var world: WorldBuilder
var player: Node3D
var services: Array = []   # {line, s, dir, v, wait, next, node, cars, doors, kind, cruise, n, len}
var _tracks: Node3D
var _tram_line := {}
var _riders: Array = []   # viajeros reutilizables, creados al cargar
var _rider_next := 0


func setup(w: WorldBuilder, p: Node3D) -> void:
	add_to_group("train_controller")
	world = w
	player = p
	var rail: RailwayNetworkGenerator = world.chunks.gen.roads.rail
	for line: Dictionary in rail.lines:
		var freight: bool = line.kind == "mercancías"
		_add(line, "mercancias" if freight else "tren", 6 if freight else 3, 13.0 if freight else 15.0, 14.0 if freight else 24.0)
	_tram_line = _tram()
	if not _tram_line.is_empty():
		_add(_tram_line, "tranvia", 3, 8.0, 9.0)
	for k in 4:
		var npc := CharacterModel.npc({"sex": "F" if k % 2 == 0 else "M"})
		add_child(npc)
		npc.visible = false
		_riders.append(npc)


func _add(line: Dictionary, kind: String, cars: int, car_len: float, cruise: float) -> void:
	var first := 0
	while first < line.stations.size() - 1 and not line.stations[first].active:
		first += 1
	services.append({"line": line, "kind": kind, "n": cars, "len": car_len, "cruise": cruise, "dir": 1, "v": 0.0,
		"s": float(line.stations[first].s), "wait": 6.0, "next": first, "node": null, "cars": [], "doors": [], "boarded": false})


## Tranvía por las dos avenidas principales de la metrópolis.
func _tram() -> Dictionary:
	var roads: RoadNetworkGenerator = world.chunks.gen.roads
	var d := roads.dir.info(roads.dir.role_cell("metro"))
	if d.type != "metro":
		return {}
	var arms := roads._arms(d)
	if arms.is_empty():
		return {}
	var p: Vector3 = d.pos
	var reach: float = d.radius + 20.0
	var first: Vector3 = arms[0]
	var other: Vector3 = arms[1] if arms.size() > 1 else -first
	var pts := PackedVector3Array()
	for i in range(30, 0, -1):
		pts.append(p + first * reach * i / 30.0)
	for i in 31:
		pts.append(p + other * reach * i / 30.0)
	for i in pts.size():
		pts[i].y = world.chunks.gen.surface_height(pts[i].x, pts[i].z) + 0.05
	var dist := PackedFloat32Array()
	dist.resize(pts.size())
	for i in range(1, pts.size()):
		dist[i] = dist[i - 1] + pts[i].distance_to(pts[i - 1])
	var total := dist[dist.size() - 1]
	var stops: Array = []
	for k in 4:
		stops.append({"s": lerpf(30.0, total - 30.0, k / 3.0), "name": "Parada %d" % (k + 1), "active": true})
	return {"name": "Tranvía de " + String(d.name), "kind": "tranvia", "pts": pts, "dist": dist, "stations": stops}


func train_near(pos: Vector3, radius: float) -> bool:
	for t in services:
		if t.kind == "tranvia":
			continue
		var head := RailwayNetworkGenerator.point_at(t.line, t.s)
		var tail := RailwayNetworkGenerator.point_at(t.line, float(t.s) - float(t.dir) * t.n * t.len)
		if head.distance_to(pos) < radius or tail.distance_to(pos) < radius * 0.5:
			return true
	return false


func _physics_process(delta: float) -> void:
	for t in services:
		_drive(t, delta)
		_show(t)
	_tram_tracks()


func _drive(t: Dictionary, delta: float) -> void:
	var stations: Array = t.line.stations
	if t.wait > 0.0:
		t.wait -= delta
		if t.wait <= 0.0:
			var n: int = int(t.next) + int(t.dir)
			while n >= 0 and n < stations.size() and not stations[n].active:
				n += int(t.dir)
			if n < 0 or n >= stations.size():
				t.dir = -int(t.dir)
				n = int(t.next) + int(t.dir)
				while n >= 0 and n < stations.size() and not stations[n].active:
					n += int(t.dir)
				# el maquinista cambia de cabina: la cabeza pasa al otro extremo
				t.s = float(t.s) + float(t.dir) * (t.n - 1) * t.len
			t.next = clampi(n, 0, stations.size() - 1)
			t.boarded = false
		return
	# la cabeza para de modo que el centro del tren quede en el andén
	var goal: float = float(stations[t.next].s) + float(t.dir) * (t.n - 1) * t.len * 0.5
	goal = clampf(goal, 0.0, float(t.line.dist[t.line.dist.size() - 1]))
	var left := (goal - float(t.s)) * float(t.dir)
	var want := minf(t.cruise, sqrt(maxf(0.0, 1.4 * left)))
	t.v = move_toward(t.v, want, 0.9 * delta if want > t.v else 2.0 * delta)
	t.s = float(t.s) + float(t.dir) * float(t.v) * delta
	if left < 0.8 or (t.v < 0.2 and left < 3.0):
		t.v = 0.0
		t.wait = DWELL


func _show(t: Dictionary) -> void:
	var head := RailwayNetworkGenerator.point_at(t.line, t.s)
	var near := head.distance_to(player.global_position) < VISIBLE
	if not near:
		if t.node != null:
			t.node.queue_free()
			t.node = null
			t.cars = []
			t.doors = []
		return
	if t.node == null:
		_build(t)
	var open: float = 1.0 if t.wait > 2.0 and t.wait < DWELL - 1.5 else 0.0
	for i in t.cars.size():
		var mid: float = float(t.s) - float(t.dir) * (i + 0.5) * t.len
		var a := RailwayNetworkGenerator.point_at(t.line, mid + float(t.dir) * t.len * 0.35)
		var b := RailwayNetworkGenerator.point_at(t.line, mid - float(t.dir) * t.len * 0.35)
		var car: AnimatableBody3D = t.cars[i]
		# un vagón que aún no ha entrado en la vía no se ve (antes se quedaba en el centro del mapa)
		car.visible = a.distance_to(b) > 0.5
		if car.visible:
			car.global_transform = Transform3D(Basis.looking_at((a - b).normalized(), Vector3.UP), (a + b) * 0.5)
		else:
			car.global_position = a + Vector3(0, -60, 0)
	for door: Node3D in t.doors:
		door.position.z = move_toward(door.position.z, float(door.get_meta("home")) + open * 1.0, 0.02)
	if open > 0.0 and not t.boarded and head.distance_to(player.global_position) < 220.0:
		t.boarded = true
		_passengers(t)


func _build(t: Dictionary) -> void:
	var root := Node3D.new()
	add_child(root)
	t.node = root
	var tram: bool = t.kind == "tranvia"
	var freight: bool = t.kind == "mercancias"
	var body := CityDetail.flat(Color("#d9dde2") if not tram else Color("#1f8a5b"), 0.3, 0.45)
	var stripe := CityDetail.flat(Color("#c8201a") if not tram else Color("#f1f1ec"), 0.4, 0.2)
	var dark := CityDetail.flat(Color("#1b1f26"), 0.5, 0.5)
	var glass := CityDetail.flat(Color("#2c4256"), 0.06, 0.6)
	for i in int(t.n):
		var car := AnimatableBody3D.new()
		car.sync_to_physics = false
		car.collision_layer = 2
		car.collision_mask = 0
		root.add_child(car)
		t.cars.append(car)
		var length: float = float(t.len) - 0.7
		var width := 2.4 if tram else 2.9
		var floor_y := 0.45 if tram else 1.0
		var put := func(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = size
			mi.mesh = bm
			mi.material_override = mat
			mi.position = at
			car.add_child(mi)
			return mi
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(width, 2.8, length)
		cs.shape = shape
		cs.position.y = floor_y + 1.4
		car.add_child(cs)
		for z in [-length * 0.34, length * 0.34]:  # bogies y ruedas
			put.call(Vector3(width * 0.7, 0.3, 2.2), Vector3(0, floor_y - 0.3, z), dark)
			for sx in [-0.83, 0.83]:
				for dz in [-0.7, 0.7]:
					var wheel := MeshInstance3D.new()
					var cm := CylinderMesh.new()
					cm.top_radius = 0.36
					cm.bottom_radius = 0.36
					cm.height = 0.12
					wheel.mesh = cm
					wheel.material_override = dark
					wheel.rotation.z = PI * 0.5
					wheel.position = Vector3(sx, 0.6, z + dz)
					car.add_child(wheel)
		if freight and i > 0:
			put.call(Vector3(width, 0.25, length), Vector3(0, floor_y, 0), dark)
			var tones := ["#8c3b2e", "#2e5d8c", "#c98a1e", "#3f7045"]
			put.call(Vector3(width - 0.2, 2.5, length - 0.8), Vector3(0, floor_y + 1.4, 0), CityDetail.flat(Color(tones[i % 4]), 0.6, 0.3))
			RailwayNetworkGenerator.merge(car)
			continue
		put.call(Vector3(width, 1.0, length), Vector3(0, floor_y + 0.5, 0), body)
		put.call(Vector3(width - 0.08, 1.0, length - 0.1), Vector3(0, floor_y + 1.5, 0), glass)
		put.call(Vector3(width, 0.55, length), Vector3(0, floor_y + 2.27, 0), body)
		put.call(Vector3(width + 0.02, 0.16, length + 0.02), Vector3(0, floor_y + 0.82, 0), stripe)
		put.call(Vector3(width * 0.6, 0.18, length * 0.6), Vector3(0, floor_y + 2.64, 0), dark)
		var z := -length * 0.5 + 0.1
		while z < length * 0.5:  # montantes entre ventanas
			put.call(Vector3(width, 1.0, 0.16), Vector3(0, floor_y + 1.5, z), body)
			z += (length - 0.2) / 6.0
		for sx in [-1.0, 1.0]:
			for dz in [-length * 0.22, length * 0.22]:
				var door: MeshInstance3D = put.call(Vector3(0.05, 2.0, 1.1), Vector3(sx * (width * 0.5 + 0.02), floor_y + 1.05, dz), stripe)
				door.set_meta("home", dz)
				t.doors.append(door)
		RailwayNetworkGenerator.merge(car, t.doors)


## Unos viajeros bajan y otros suben mientras las puertas están abiertas.
func _passengers(t: Dictionary) -> void:
	for k in 3:
		var car: Node3D = t.cars[k % t.cars.size()]
		var side := car.global_transform.basis.x
		var door := car.global_position + car.global_transform.basis.z * (2.0 if k % 2 == 0 else -2.0) + side * 1.7
		var far := door + side * 2.2
		door.y = car.global_position.y + (0.72 if t.kind != "tranvia" else 0.1)
		far.y = door.y
		var npc: CharacterModel = _riders[_rider_next % _riders.size()]
		_rider_next += 1
		npc.visible = true
		var boarding := k != 1
		npc.global_position = far if boarding else door
		var to: Vector3 = door if boarding else far
		var d: Vector3 = to - npc.global_position
		npc.rotation.y = atan2(-d.x, -d.z)
		if npc.anim != null and npc.anim.has_animation("Walk"):
			npc.anim.get_animation("Walk").loop_mode = Animation.LOOP_LINEAR
			npc.anim.play("Walk")
		var tween := npc.create_tween()
		tween.tween_interval(0.8 * k)
		tween.tween_property(npc, "global_position", to, 3.0)
		tween.tween_callback(func(): npc.visible = false)


## Carriles embutidos y catenaria del tranvía (solo con la ciudad a la vista).
func _tram_tracks() -> void:
	if _tram_line.is_empty():
		return
	var pts: PackedVector3Array = _tram_line.pts
	var near := pts[pts.size() / 2].distance_to(player.global_position) < 1400.0
	if not near:
		if _tracks != null:
			_tracks.queue_free()
			_tracks = null
		return
	if _tracks != null:
		return
	_tracks = Node3D.new()
	add_child(_tracks)
	var steel := CityDetail.flat(Color("#8b9198"), 0.3, 0.8)
	var put := func(size: Vector3, at: Vector3, basis_: Basis):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = steel
		mi.transform = Transform3D(basis_, at)
		mi.visibility_range_end = 450.0
		_tracks.add_child(mi)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var length := a.distance_to(b)
		if length < 0.1:
			continue
		var basis_ := Basis.looking_at((b - a).normalized(), Vector3.UP)
		for side in [-0.83, 0.83]:
			put.call(Vector3(0.09, 0.05, length), (a + b) * 0.5 + basis_.x * side + Vector3(0, 0.03, 0), basis_)
		put.call(Vector3(0.03, 0.03, length), (a + b) * 0.5 + Vector3(0, 4.6, 0), basis_)
		if i % 2 == 0:
			put.call(Vector3(0.14, 4.9, 0.14), a + basis_.x * 1.7 + Vector3(0, 2.45, 0), basis_)
			put.call(Vector3(1.8, 0.07, 0.07), a + basis_.x * 0.85 + Vector3(0, 4.75, 0), basis_)
	RailwayNetworkGenerator.merge(_tracks, [], 450.0)
