class_name BiomeEconomyPlanner
extends RefCounted
## Coloca asentamientos, industrias e infraestructuras según bioma, altitud y cercanía al agua,
## y describe los objetos de cada recinto (datos puros: se guardan en la caché de chunks).

## tipo, nombre, x, z, radio, costero
const PLAN := [
	["puerto_deportivo", "Puerto Deportivo de Santa Marina", -420.0, 900.0, 62.0, true],
	["puerto_comercial", "Puerto Comercial de Levante", 130.0, 900.0, 80.0, true],
	["astillero", "Astilleros Bahía", 980.0, 900.0, 62.0, true],
	["paseo", "Playa de la Caleta", -900.0, 900.0, 52.0, true],
	["pueblo_montana", "Valdepiedra", -340.0, -860.0, 66.0, false],
	["pueblo_montana", "Robledal de la Sierra", 250.0, -1240.0, 54.0, false],
	["presa", "Embalse de Las Hoces", 0.0, -930.0, 46.0, false],
	["cantera", "Cantera El Berrocal", -950.0, -990.0, 58.0, false],
	["aserradero", "Maderas del Pinar", -880.0, -610.0, 46.0, false],
	["mirador", "Mirador y Refugio del Águila", 130.0, -760.0, 30.0, false],
	["pueblo_agricola", "Villanueva del Campo", -880.0, 80.0, 72.0, false],
	["cooperativa", "Cooperativa San Isidro", -700.0, -260.0, 50.0, false],
	["invernaderos", "Invernaderos La Vega", -740.0, 420.0, 56.0, false],
	["granja", "Granja Los Álamos", -1220.0, -200.0, 50.0, false],
	["bodega", "Bodega y Almazara El Molino", -1180.0, 360.0, 46.0, false],
	["poligono", "Polígono Industrial Las Arenas", -430.0, 520.0, 74.0, false],
	["gasolinera", "Estación de Servicio Km 4", 400.0, 210.0, 30.0, false],
	["comercial", "Centro Comercial La Ronda", 380.0, -300.0, 62.0, false],
	["hospital", "Hospital Comarcal", -470.0, -250.0, 52.0, false],
	["cuartel", "Cuartel de la Guardia Civil", -470.0, 180.0, 36.0, false],
	["solar", "Planta Solar Los Llanos", 1050.0, -160.0, 84.0, false],
	["eolico", "Parque Eólico El Viento", 1280.0, 380.0, 80.0, false],
	["area_servicio", "Área de Servicio El Oasis", 860.0, 160.0, 38.0, false],
	["cantera", "Áridos del Desierto", 1350.0, -520.0, 54.0, false],
]

var gen: WorldGenerator
var sites: Array = []


func _init(g: WorldGenerator) -> void:
	gen = g


func pick_sites() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_
	for i in PLAN.size():
		var d: Array = PLAN[i]
		var flip := -1.0 if (d[2] > 500.0 or d[2] < -450.0) and not bool(d[5]) and gen.desert_dir < 0.0 else 1.0
		var x: float = float(d[2]) * flip + rng.randf_range(-42.0, 42.0)
		var z: float = float(d[3]) + rng.randf_range(-42.0, 42.0)
		var coastal: bool = d[5]
		var rad: float = float(d[4])
		var y := 0.0
		if d[0] == "presa":
			x = gen.river_x(WorldGenerator.DAM_Z)
			z = WorldGenerator.DAM_Z + 70.0
			y = WorldGenerator.SEA_LEVEL + 1.0
		elif coastal:  # buscar línea de costa oceánica real (evitando arroyos/depresiones tierra adentro y solapes con polígonos)
			var rx := gen.river_x(gen.coast_base_z)
			if absf(x - rx) < rad + 150.0:
				x = rx + (rad + 165.0) * (-1.0 if x < rx else 1.0)
			# asegurar separación mínima con recintos ya colocados
			for attempt in 8:
				var conflict := false
				for other: Dictionary in sites:
					if Vector2(x - float(other.pos.x), gen.coast_z(x) - float(other.pos.z)).length() < rad + float(other.radius) + 95.0:
						conflict = true
						break
				if not conflict:
					break
				x += (rad + 140.0) * (-1.0 if i % 2 == 0 else 1.0)
				if absf(x - rx) < rad + 150.0:
					x = rx + (rad + 165.0) * (1.0 if x >= rx else -1.0)
			z = maxf(660.0, gen.coast_z(x) - 180.0)
			while z < 1420.0:
				var bh := gen.base_height(x, z)
				if bh <= WorldGenerator.SEA_LEVEL + 0.55 and gen.base_height(x, z + 36.0) < WorldGenerator.SEA_LEVEL - 0.5 and gen.base_height(x, z + 72.0) < WorldGenerator.SEA_LEVEL - 1.0:
					break
				z += 6.0
			z -= 16.0
			y = maxf(WorldGenerator.SEA_LEVEL + 2.8, 0.7)
		else:
			var rx := gen.river_x(z)
			if z > -1500.0 and absf(x - rx) < rad + 65.0:
				x = rx + (rad + 75.0) * (-1.0 if x < rx else 1.0)
			var sum := 0.0
			for off in [Vector2.ZERO, Vector2(30, 0), Vector2(-30, 0), Vector2(0, 30), Vector2(0, -30)]:
				sum += gen.base_height(x + off.x, z + off.y)
			y = maxf(sum / 5.0, gen.water_level(x, z) + 1.5)
		sites.append({"id": "%s_%d" % [d[0], i], "type": d[0], "name": d[1], "pos": Vector3(x, y, z),
			"radius": rad, "coastal": coastal, "yaw": 0.0, "biome": gen.biome(x, z)})
	return sites


## Objetos de todos los recintos, en coordenadas del mundo.
func build_props() -> Array:
	var all: Array = []
	for s in sites:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(s.id) + gen.seed_
		var local: Array = []
		_layout(s, rng, local)
		var basis_ := Basis(Vector3.UP, s.yaw)
		if s.coastal:
			basis_ = Basis()  # los muelles miran al mar (+Z)
		if s.type == "presa":
			basis_ = Basis()
		var n := 0
		for p in local:
			var world_pos: Vector3 = (s.pos as Vector3) + basis_ * (p.p as Vector3)
			p.p = world_pos
			p.r = float(p.r) + basis_.get_euler().y
			p.id = "%s:%d" % [s.id, n]
			p.site = s.name
			n += 1
			all.append(p)
	return all


func _o(list: Array, kind: String, p: Vector3, size: Vector3 = Vector3.ONE, color: Color = Color.WHITE, yaw: float = 0.0, extra: Dictionary = {}) -> void:
	var d := {"k": kind, "p": p, "s": size, "c": color, "r": yaw}
	d.merge(extra)
	list.append(d)


func _houses(list: Array, rng: RandomNumberGenerator, r: float, count: int, stone: bool) -> void:
	# dos filas a cada lado de la calle central (libre en |x| < 8)
	var colors := [Color("#8d877c"), Color("#7b7468"), Color("#a39a8a")] if stone else [Color("#e8ddc6"), Color("#d9b48a"), Color("#f0e9dc"), Color("#c98d6a")]
	for i in count:
		var side := -1.0 if i % 2 == 0 else 1.0
		var row := i / 2
		var x := side * (13.0 + float(row / 4) * 15.0)
		var z := r * 0.55 - float(row % 4) * (r * 0.36)
		_o(list, "house", Vector3(x, 0, z), Vector3(8.0 + rng.randf() * 2.0, 3.2 + (2.8 if rng.randf() < 0.35 else 0.0), 7.0 + rng.randf() * 1.5),
			colors[rng.randi() % colors.size()], -side * PI * 0.5, {"roof": Color("#4a4d55") if stone else Color("#a8502f")})
	for k in 4:
		_o(list, "lamp", Vector3(-6.0, 0, r * 0.5 - k * r * 0.32))


func _layout(s: Dictionary, rng: RandomNumberGenerator, l: Array) -> void:
	var r: float = s.radius
	match String(s.type):
		"pueblo_montana":
			_houses(l, rng, r, 14, true)
			_o(l, "church", Vector3(0, 0, -r * 0.72), Vector3(9, 8, 14), Color("#8a8478"))
		"pueblo_agricola":
			_houses(l, rng, r, 18, false)
			_o(l, "church", Vector3(0, 0, -r * 0.74), Vector3(10, 9, 15), Color("#d8c7a0"))
		"puerto_deportivo":
			var sea_off := WorldGenerator.SEA_LEVEL - float(s.pos.y)
			_o(l, "block", Vector3(-34, 0, -14), Vector3(16, 6, 10), Color("#e9e4d8"), 0.0, {"text": "LONJA"})
			_o(l, "house", Vector3(-8, 0, -14), Vector3(11, 3.6, 8), Color("#f2efe6"), 0.0, {"roof": Color("#2c5f8a"), "text": "CLUB NÁUTICO"})
			for i in 4:
				var x := -36.0 + i * 24.0
				_o(l, "pier", Vector3(x, sea_off + 0.9, 40), Vector3(3.2, 0.5, 48), Color("#8b6f4e"))
				for k in 3:
					_o(l, "boat", Vector3(x + 5.0, sea_off - 0.72, 26.0 + k * 13.0), Vector3(2.6, 1.6, 7.5), [Color.WHITE, Color("#2b5f9e"), Color("#b8332a")][rng.randi() % 3])
		"puerto_comercial":
			var sea_off := WorldGenerator.SEA_LEVEL - float(s.pos.y)
			_o(l, "block", Vector3(-42, 0, -56), Vector3(16, 9, 12), Color("#c9ccd2"), 0.0, {"text": "ADUANA"})
			for i in 3:
				_o(l, "nave", Vector3(-32.0 + i * 26.0, 0, -18), Vector3(18, 7, 14), Color("#8fa0ac"), 0.0, {"text": "ALMACÉN %d" % (i + 1)})
			for gx in 6:
				for gz in 3:
					for k in rng.randi_range(1, 3):
						_o(l, "box", Vector3(-32.0 + gx * 14.0, 1.3 + k * 2.6, 2.0 + gz * 6.5), Vector3(12.2, 2.55, 2.45),
							[Color("#a8332b"), Color("#1f5f8b"), Color("#2f7a4a"), Color("#c9841f"), Color("#6b7078")][rng.randi() % 5])
			_o(l, "pier", Vector3(0, -1.0, 34), Vector3(124, 2.1, 26), Color("#8f8d86"))
			for i in 3:
				_o(l, "crane", Vector3(-38.0 + i * 38.0, 0.1, 36), Vector3(14, 24, 10), Color("#d97a1f"))
			_o(l, "ship", Vector3(6, sea_off - 2.6, 58), Vector3(14, 6, 62), Color("#27333f"), PI * 0.5)
		"astillero":
			var sea_off := WorldGenerator.SEA_LEVEL - float(s.pos.y)
			_o(l, "nave", Vector3(-26, 0, -14), Vector3(22, 12, 22), Color("#7d8b94"), 0.0, {"text": "ASTILLEROS"})
			_o(l, "nave", Vector3(-44, 0, 10), Vector3(14, 7, 14), Color("#9a8d7a"))
			_o(l, "ship", Vector3(14, sea_off - 2.0, 32), Vector3(10, 5, 34), Color("#8a2f26"))
			_o(l, "crane", Vector3(-12, 0, 14), Vector3(12, 20, 8), Color("#e0b21f"))
			_o(l, "pier", Vector3(0, -1.0, 36), Vector3(72, 2.1, 14), Color("#8f8d86"))
		"paseo":
			_o(l, "pier", Vector3(0, -0.45, 4), Vector3(84, 1.0, 9), Color("#c8b89a"))
			for i in 3:
				_o(l, "house", Vector3(-28.0 + i * 28.0, 0, -14), Vector3(8, 3, 6), Color("#f4ead2"), 0.0, {"roof": Color("#d9a441"), "text": "CHIRINGUITO" if i == 1 else ""})
			for i in 9:
				_o(l, "parasol", Vector3(-36.0 + i * 9.0, -0.6, 15.0 + rng.randf() * 4.0), Vector3(2.2, 2.3, 2.2), [Color("#d9402f"), Color("#2f8fd9"), Color("#f2c230")][i % 3])
				_o(l, "lamp", Vector3(-36.0 + i * 9.0, 0, -5))
		"presa":
			_o(l, "dam", Vector3(0, 0, -68), Vector3(190, WorldGenerator.RESERVOIR_LEVEL - WorldGenerator.SEA_LEVEL + 7.0, 9), Color("#a7a59c"))
			_o(l, "block", Vector3(-38, 0, -30), Vector3(16, 9, 12), Color("#b9b4a6"), 0.0, {"text": "CENTRAL HIDROELÉCTRICA"})
			for i in 3:
				_o(l, "cyl", Vector3(30.0 + i * 6.0, 2.0, -34), Vector3(4, 4, 4), Color("#5e6a74"))
		"cantera":
			for i in 16:
				var a := rng.randf() * TAU
				var d := rng.randf_range(18.0, r * 0.82)
				var q := Vector3(cos(a) * d, 0, sin(a) * d)
				if absf(q.x) > 9.0 or q.z < 0.0:
					var sz := rng.randf_range(3.0, 9.0)
					_o(l, "rock", q, Vector3(sz, sz * rng.randf_range(0.5, 1.2), sz), Color("#9c938a"), rng.randf() * TAU)
			_o(l, "nave", Vector3(-22, 0, 6), Vector3(12, 5, 10), Color("#c9a23a"), 0.0, {"text": "BÁSCULA"})
			_o(l, "conveyor", Vector3(20, 0, -8), Vector3(2, 7, 18), Color("#6c6f73"))
		"aserradero":
			_o(l, "nave", Vector3(-20, 0, -10), Vector3(18, 6, 22), Color("#8a5f3a"), 0.0, {"text": "ASERRADERO"})
			for i in 6:
				_o(l, "logs", Vector3(16.0 + (i % 2) * 9.0, 0, -24.0 + (i / 2) * 13.0), Vector3(7, 2.4, 3), Color("#7a5230"))
		"mirador":
			_o(l, "house", Vector3(-13, 0, -4), Vector3(9, 3.4, 7), Color("#8d877c"), PI * 0.5, {"roof": Color("#4a4d55"), "text": "REFUGIO"})
			for i in 9:
				_o(l, "box", Vector3(-20.0 + i * 5.0, 0.55, -r * 0.8), Vector3(4.6, 1.1, 0.25), Color("#8b6f4e"))
		"cooperativa":
			for i in 3:
				_o(l, "silo", Vector3(-22.0 + i * 0.5, 0, -22.0 + i * 11.0), Vector3(8, 16, 8), Color("#d7dade"))
			_o(l, "nave", Vector3(20, 0, -10), Vector3(16, 7, 24), Color("#b9a27c"), 0.0, {"text": "COOPERATIVA"})
		"invernaderos":
			for i in 4:
				for side in [-1.0, 1.0]:
					_o(l, "greenhouse", Vector3(side * 26.0, 0, -36.0 + i * 20.0), Vector3(30, 4, 13), Color("#d8ecec"))
		"granja":
			_o(l, "house", Vector3(-16, 0, 6), Vector3(10, 5.8, 8), Color("#e8ddc6"), PI * 0.5, {"roof": Color("#a8502f")})
			_o(l, "nave", Vector3(20, 0, -10), Vector3(14, 5, 26), Color("#a9452f"), 0.0, {"text": "ESTABLOS"})
			_o(l, "silo", Vector3(-24, 0, -22), Vector3(6, 11, 6), Color("#cfd3d6"))
			for i in 14:
				_o(l, "box", Vector3(-30.0 + i * 3.0, 0.6, -r * 0.7), Vector3(2.9, 0.12, 0.12), Color("#7a5a38"))
				_o(l, "box", Vector3(-30.0 + i * 3.0, 0.3, -r * 0.7), Vector3(0.14, 1.2, 0.14), Color("#7a5a38"))
			for i in 6:
				_o(l, "hay", Vector3(rng.randf_range(10, 28), 0, rng.randf_range(12, 30)), Vector3(1.6, 1.5, 1.6), Color("#d9b84e"), rng.randf() * TAU)
		"bodega":
			_o(l, "nave", Vector3(-18, 0, -12), Vector3(18, 6, 22), Color("#d9c9a3"), 0.0, {"text": "BODEGA"})
			_o(l, "house", Vector3(17, 0, -6), Vector3(10, 5.8, 8), Color("#f0e9dc"), -PI * 0.5, {"roof": Color("#a8502f"), "text": "ALMAZARA"})
			for i in 5:
				_o(l, "cyl", Vector3(14.0 + i * 3.4, 1.8, -26), Vector3(3, 3.6, 3), Color("#c3c8cc"))
		"poligono":
			for i in 3:
				for side in [-1.0, 1.0]:
					var names := ["FÁBRICA", "LOGÍSTICA", "TALLERES", "DESGUACE", "NAVE 5", "SUMINISTROS"]
					_o(l, "nave", Vector3(side * 28.0, 0, -44.0 + i * 34.0), Vector3(22, 8, 24),
						[Color("#8fa0ac"), Color("#b9a27c"), Color("#9aa892")][rng.randi() % 3], 0.0, {"text": names[i * 2 + (0 if side < 0 else 1)]})
			_o(l, "silo", Vector3(52, 0, -40), Vector3(6, 14, 6), Color("#c3c8cc"))
		"gasolinera", "area_servicio":
			_o(l, "canopy", Vector3(15, 0, 0), Vector3(12, 4.6, 16), Color("#d33a2c"), 0.0, {"text": "REPSOIL"})
			for i in 3:
				_o(l, "pump", Vector3(15, 0, -5.0 + i * 5.0), Vector3(0.7, 1.7, 0.45), Color("#e8e8e8"))
			_o(l, "house", Vector3(-15, 0, -4), Vector3(10, 3.6, 9), Color("#eeeae0"), PI * 0.5, {"roof": Color("#d33a2c"), "text": "TIENDA" if s.type == "gasolinera" else "BAR EL OASIS"})
		"comercial":
			_o(l, "nave", Vector3(-30, 0, -20), Vector3(28, 9, 34), Color("#d6d2c8"), 0.0, {"text": "HIPERMERCADO"})
			_o(l, "block", Vector3(28, 0, -26), Vector3(24, 8, 18), Color("#c48f72"), 0.0, {"text": "CENTRO COMERCIAL"})
		"hospital":
			_o(l, "block", Vector3(-24, 0, -14), Vector3(22, 16, 30), Color("#e9ecee"), 0.0, {"text": "HOSPITAL"})
			_o(l, "block", Vector3(20, 0, -26), Vector3(18, 9, 16), Color("#dfe3e6"), 0.0, {"text": "URGENCIAS"})
			_o(l, "box", Vector3(22, 0.1, 10), Vector3(14, 0.15, 14), Color("#4d545c"))
		"cuartel":
			_o(l, "house", Vector3(-14, 0, -8), Vector3(12, 6.2, 11), Color("#3f6b4c"), PI * 0.5, {"roof": Color("#8d3f2a"), "text": "GUARDIA CIVIL · 062"})
			_o(l, "nave", Vector3(16, 0, -10), Vector3(10, 4.5, 12), Color("#7f8a6a"), 0.0, {"text": "GARAJE"})
		"solar":
			for i in 7:
				for k in 8:
					var x := -56.0 + k * 16.0
					if absf(x) > 8.0 or i < 2:
						_o(l, "solar", Vector3(x, 0, -48.0 + i * 13.0), Vector3(11, 1.6, 4), Color("#1a2c55"))
			_o(l, "house", Vector3(-14, 0, 54), Vector3(8, 3.2, 6), Color("#d8d5cc"), PI * 0.5, {"roof": Color("#7a7d82"), "text": "CONTROL"})
		"eolico":
			for i in 7:
				var x := -66.0 + i * 22.0
				_o(l, "turbine", Vector3(x, 0, -20.0 + rng.randf_range(-35, 25)), Vector3(3, 42, 3), Color("#eef0f2"), rng.randf() * 0.4)
