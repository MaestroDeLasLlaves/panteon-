class_name LotConnector
extends RefCounted
## Une cada puerta con la calle más cercana (acera, vado o camino) y nivela la parcela del
## edificio para que ninguna puerta quede enterrada ni flotando.

const CELL := 64.0
const KINDS := ["house", "nave", "block", "church"]

var gen: WorldGenerator
var paths: Array = []   # {pts: PackedVector3Array, width, mat: "paving" | "asphalt" | "dirt", door}
var pads: Array = []    # {c, r, hx, hz, y, id}
var unconnected := 0
var _hash := {}         # Vector2i -> Array de parcelas


func _init(g: WorldGenerator) -> void:
	gen = g


func plan(props: Array) -> void:
	var buildings: Array = []
	for p in props:
		if p.k in KINDS:
			buildings.append(p)
			var pad := {"c": Vector2(p.p.x, p.p.z), "r": float(p.r), "hx": p.s.x * 0.5 + 0.8, "hz": p.s.z * 0.5 + 0.8, "y": float(p.p.y), "id": p.id}
			pads.append(pad)
			var reach: float = Vector2(pad.hx, pad.hz).length() + 6.0
			for cx in range(floori((pad.c.x - reach) / CELL), floori((pad.c.x + reach) / CELL) + 1):
				for cz in range(floori((pad.c.y - reach) / CELL), floori((pad.c.y + reach) / CELL) + 1):
					var k := Vector2i(cx, cz)
					if not _hash.has(k):
						_hash[k] = []
					_hash[k].append(pad)
	for p in buildings:
		_connect(p)


func _connect(p: Dictionary) -> void:
	var out := Basis(Vector3.UP, p.r) * Vector3(0, 0, 1)
	var door: Vector3 = p.p + out * (p.s.z * 0.5)
	var pre := door + out * 2.2
	var found: Array = []
	for road in gen.roads.roads:
		if road.level == 1 or road.level == 2:
			continue
		var pts: PackedVector3Array = road.pts
		var br: PackedByteArray = road.bridge
		for i in pts.size():
			var d := Vector2(pts[i].x - pre.x, pts[i].z - pre.z).length()
			if d < 140.0 and br[i] == 0:
				found.append([d, pts[i]])
	found.sort_custom(func(a, b): return a[0] < b[0])
	for cand in found:
		var target: Vector3 = cand[1]
		if _crosses(pre, target, p.id):
			continue
		var line := PackedVector3Array([door])
		var n := maxi(1, int(pre.distance_to(target) / 2.5))
		for i in n + 1:
			line.append(pre.lerp(target, float(i) / n))
		var mat := "paving"
		if p.k == "nave":
			mat = "asphalt"
		for type in RoadNetworkGenerator.RURAL:
			if String(p.id).begins_with(type):
				mat = "dirt"
		paths.append({"pts": line, "width": 3.6 if p.k == "nave" else 1.7, "mat": mat, "door": door, "end": target.y})
		return
	unconnected += 1


func _crosses(a: Vector3, b: Vector3, own: String) -> bool:
	var n := int(a.distance_to(b) / 2.0)
	for i in n + 1:
		var q := a.lerp(b, float(i) / maxi(n, 1))
		for pad in _hash.get(Vector2i(floori(q.x / CELL), floori(q.z / CELL)), []):
			if pad.id != own and _outside(pad, q.x, q.z) <= 0.0:
				return true
	return false


## Distancia en planta desde (x, z) al borde de la parcela (0 = dentro).
func _outside(pad: Dictionary, x: float, z: float) -> float:
	var l := Basis(Vector3.UP, -pad.r) * Vector3(x - pad.c.x, 0, z - pad.c.y)
	return Vector2(maxf(absf(l.x) - pad.hx, 0.0), maxf(absf(l.z) - pad.hz, 0.0)).length()


func level(x: float, z: float, h: float) -> float:
	for pad in _hash.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var d := _outside(pad, x, z)
		if d < 4.5:
			# un poco por debajo de la solera para que la hierba no asome dentro
			h = lerpf(pad.y - 0.05, h, smoothstep(0.0, 4.5, d))
	return h


static func material(kind: String) -> Material:
	match kind:
		"asphalt":
			return CityDetail.asphalt()
		"dirt":
			return RoadNetworkGenerator.dirt()
	return SidewalkBuilder.material(SidewalkBuilder.Kind.CONCRETE)


## Cinta plana sobre el suelo (sin colisión: el terreno ya la da y así no engancha).
static func ribbon(parent: Node3D, pts: PackedVector3Array, width: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size() - 1:
		var d := pts[i + 1] - pts[i]
		var side := Vector3(d.x, 0, d.z).normalized().cross(Vector3.UP) * width * 0.5
		var a := pts[i]
		var b := pts[i + 1]
		for v: Vector3 in [a - side, b - side, b + side, a - side, b + side, a + side]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func build_chunk(parent: Node3D, origin: Vector2, size: float) -> void:
	var area := Rect2(origin, Vector2.ONE * size)
	for path in paths:
		if not area.has_point(Vector2(path.door.x, path.door.z)):
			continue
		var pts := (path.pts as PackedVector3Array).duplicate()
		for i in pts.size():
			pts[i].y = gen.height(pts[i].x, pts[i].z) + 0.07
		pts[pts.size() - 1].y = float(path.end) + 0.05
		ribbon(parent, pts, path.width, material(path.mat))
