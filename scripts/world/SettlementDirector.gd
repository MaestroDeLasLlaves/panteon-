class_name SettlementDirector
extends RefCounted
## Reparte asentamientos por macro-celdas de 2 km (vacío, punto aislado, aldea, ciudad, metrópoli),
## les da ficha (población, delitos, historia) y construye su geometría solo en los chunks cargados.
## info() solo se llama desde el hilo principal; level() y blocked() solo leen.

const REGION := 2048.0
const BLOCK := 64.0
const RADII := {"wild": 0.0, "isolated": 0.0, "village": 110.0, "town": 300.0, "metro": 950.0, "home": 0.0}
const TYPE_NAMES := {"wild": "Zona despoblada", "isolated": "Punto aislado", "village": "Pueblo", "town": "Ciudad", "metro": "Metrópolis", "home": "Ciudad"}
const CRIMES := ["alcoholemia", "robado", "reyerta", "accidente", "requisitoria"]
const CRIME_NAMES := {"alcoholemia": "alcoholemia al volante", "robado": "robo de vehículos", "reyerta": "reyertas",
	"accidente": "accidentes de tráfico", "requisitoria": "delincuentes reclamados"}

var gen: WorldGenerator
var cells := {}          # Vector2i -> ficha
var _local_roles := {}   # Vector2i -> tipo asignado cerca del origen según semilla
var _role_cells := {}    # role -> Vector2i
var _mutex := Mutex.new()


func _init(g: WorldGenerator) -> void:
	gen = g
	_setup_local_roles()


func _setup_local_roles() -> void:
	var sr := RandomNumberGenerator.new()
	sr.seed = gen.seed_ ^ 0x7A31
	_local_roles = {Vector2i(0, 0): "home"}
	var axes := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]
	# barajar ejes cardinales de tierra según semilla
	for i in range(axes.size() - 1, 0, -1):
		var j := sr.randi() % (i + 1)
		var tmp: Vector2i = axes[i]
		axes[i] = axes[j]
		axes[j] = tmp
	var metro_dir: Vector2i = axes[0]
	var town_dir: Vector2i = axes[1]
	var third_dir: Vector2i = axes[2]
	var metro_cell := metro_dir * 2
	var village_main := metro_dir
	var town_cell := town_dir
	var remote_cell := Vector2i(1, 1) if sr.randf() < 0.5 else Vector2i(-1, 1)
	var iso_cell := Vector2i(-remote_cell.x, 1)
	_local_roles[metro_cell] = "metro"
	_local_roles[village_main] = "village"
	_local_roles[town_cell] = "town"
	_local_roles[third_dir] = "wild" if sr.randf() < 0.5 else "village"
	_local_roles[Vector2i(0, 1)] = "village"
	_local_roles[remote_cell] = "village"
	_local_roles[iso_cell] = "isolated"
	_role_cells = {
		"metro": metro_cell,
		"town": town_cell,
		"village": village_main,
		"remote": remote_cell,
		"isolated": iso_cell,
	}


func role_cell(role: String) -> Vector2i:
	return _role_cells.get(role, Vector2i(0, 0))


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / REGION + 0.5), floori(z / REGION + 0.5))


func info(c: Vector2i) -> Dictionary:
	_mutex.lock()
	var existing = cells.get(c)
	_mutex.unlock()
	if existing != null:
		return existing
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(c) * 31 + gen.seed_
	var fixed := _local_roles.has(c)
	var type := String(_local_roles.get(c, ""))
	if type == "":
		var r := rng.randf()
		type = "wild" if r < 0.40 else ("isolated" if r < 0.62 else ("village" if r < 0.82 else ("town" if r < 0.94 else "metro")))
	var island := false
	var remote: bool = (c == _role_cells.get("remote", Vector2i(1, 1)))
	var centre := Vector3(c.x * REGION, 0, c.y * REGION)
	var pos := centre
	var found := false
	if c != Vector2i.ZERO:
		for i in 8:
			var p := centre + Vector3(rng.randf_range(-370, 370), 0, rng.randf_range(-370, 370))
			if fixed and type == "metro":
				p = centre + Vector3(rng.randf_range(-120, 120), 0, rng.randf_range(-120, 120))
			pos = p
			if gen.raw_height(p.x, p.z) > WorldGenerator.SEA_LEVEL + 3.0:
				found = true
				break
		if not found:  # mar abierto: isla (unida por puente o solo con ferry) o nada
			if fixed or rng.randf() < 0.22:
				island = true
				remote = remote or (not fixed and rng.randf() < 0.4)
				if type in ["wild", "metro", "town"] and not fixed:
					type = "village"
			else:
				type = "sea"
		var sum := 0.0
		for off in [Vector2.ZERO, Vector2(80, 0), Vector2(-80, 0), Vector2(0, 80), Vector2(0, -80)]:
			sum += gen.raw_height(pos.x + off.x, pos.z + off.y)
		pos.y = 3.0 if remote else clampf(sum / 5.0, 2.0, 70.0 if type == "wild" else 34.0)
	if remote:
		island = true
	var d := {"cell": c, "type": type, "pos": pos, "radius": float(RADII.get(type, 0.0)), "island": island, "remote": remote}
	_ficha(d, rng)
	_mutex.lock()
	if not cells.has(c):
		cells[c] = d
	else:
		d = cells[c]
	_mutex.unlock()
	return d


func has_node(d: Dictionary) -> bool:
	return d.type != "sea" and not d.remote


# ---------------------------------------------------------------- fichas
func _name(rng: RandomNumberGenerator, type: String) -> String:
	var pre := ["Villa", "San ", "Santa ", "Puerto ", "Torre", "Fuente", "Monte", "Val", "Casas de ", "Alcalá de ", "Los ", "La "]
	var mid := ["nueva", "rrubia", "hermosa", "seca", "franca", "blanca", "mayor", "piedra", "robles", "olmos", "encina", "vieja", "alba", "real", "clara"]
	var saints := ["Martín", "Pedro", "Andrés", "Vicente", "Roque", "Isidro"]
	var women := ["Lucía", "Elena", "Águeda", "Marina", "Clara"]
	var post := ["", "", " del Río", " de la Sierra", " de los Infantes", " del Marqués", " de la Vega", " de Arriba", " del Mar", " de la Frontera"]
	var a: String = pre[rng.randi() % pre.size()]
	var b: String = mid[rng.randi() % mid.size()]
	if a == "San ":
		b = saints[rng.randi() % saints.size()]
	elif a == "Santa ":
		b = women[rng.randi() % women.size()]
	elif a.ends_with(" "):
		b = b.capitalize()
	return a + b + String(post[rng.randi() % post.size()])

func _ficha(d: Dictionary, rng: RandomNumberGenerator) -> void:
	var type: String = d.type
	d.name = "Ciudad de San Lorenzo" if type == "home" else _name(rng, type)
	var pop := {"wild": 0, "sea": 0, "isolated": rng.randi_range(2, 25), "village": rng.randi_range(180, 2400),
		"town": rng.randi_range(14000, 78000), "metro": rng.randi_range(640000, 1900000), "home": 46000}
	d.population = pop[type]
	d.wealth = ["bajo", "medio-bajo", "medio", "medio-alto", "alto"][rng.randi() % 5]
	d.crime = rng.randi_range(5, 30) if type in ["wild", "isolated", "village"] else rng.randi_range(25, 80)
	var w := {}
	for k in CRIMES:
		w[k] = rng.randf_range(0.2, 1.0)
	if type in ["wild", "isolated"]:
		w.accidente += 1.2
		w.reyerta *= 0.2
	d.crimes = w
	var economy := {
		"wild": ["monte y ganadería extensiva"], "sea": ["pesca de altura"],
		"isolated": ["hostelería de carretera", "agricultura", "servicios a la autovía"],
		"village": ["agricultura y olivar", "ganadería", "pesca artesanal", "turismo rural", "cantería"],
		"town": ["industria agroalimentaria", "puerto pesquero", "logística", "textil y calzado", "turismo"],
		"metro": ["servicios financieros y puerto de mercancías", "industria, tecnología y servicios", "comercio internacional y turismo"],
		"home": ["administración, comercio y puerto"],
	}
	d.economy = economy[type][rng.randi() % economy[type].size()]
	var past := ["puerto pesquero", "villa de mercado", "poblado minero", "fortaleza de frontera", "colonia agrícola del siglo XVIII",
		"parada de postas del camino real", "aldea de carboneros", "sede episcopal"]
	var change := ["se convirtió en polo logístico en los años 80", "creció con la llegada del ferrocarril en 1887",
		"perdió la mitad de sus vecinos en los años 60", "vive del turismo desde los 90", "celebra cada octubre una feria muy concurrida",
		"se industrializó tras la guerra", "se reconstruyó después de la gran riada de 1957", "hoy crece como ciudad dormitorio"]
	d.history = "Nació como %s; %s." % [past[rng.randi() % past.size()], change[rng.randi() % change.size()]]
	if type == "wild" or type == "sea":
		d.history = "Sin núcleo de población."
	d.districts = {}
	if type in ["metro", "town"]:
		var list := ["financiero", "historico", "residencial", "obrero", "puerto", "poligono"] if type == "metro" else ["centro", "historico", "residencial", "poligono"]
		var titles := {"financiero": "Distrito Financiero", "historico": "Casco Histórico", "residencial": "Ensanche Residencial",
			"obrero": "Barrio Obrero", "puerto": "Zona Portuaria", "poligono": "Polígono Logístico", "centro": "Centro"}
		for k in list:
			var dw: Dictionary = w.duplicate()
			var crime: int = d.crime
			var wealth: String = d.wealth
			match k:
				"financiero":
					wealth = "alto"
					crime = int(crime * 0.7)
					dw.alcoholemia += 0.6
				"obrero":
					wealth = "bajo"
					crime = mini(95, int(crime * 1.6))
					dw.reyerta += 1.0
					dw.requisitoria += 0.8
				"historico":
					dw.reyerta += 0.6
				"puerto", "poligono":
					dw.robado += 1.0
			d.districts[k] = {"title": titles[k], "wealth": wealth, "crime": crime, "crimes": dw,
				"population": int(float(d.population) / list.size() * rng.randf_range(0.6, 1.4))}


## Barrio según la posición relativa al centro.
func district_key(d: Dictionary, lx: float, lz: float) -> String:
	var r := Vector2(lx, lz).length() / maxf(1.0, d.radius)
	var a := fposmod(rad_to_deg(atan2(lz, lx)), 360.0)
	if d.type == "town":
		if a > 180.0 and a < 285.0 and r < 0.7:
			return "historico"
		return "centro" if r < 0.36 else ("poligono" if a > 20.0 and a < 90.0 and r > 0.55 else "residencial")
	if d.type != "metro":
		return ""
	if r < 0.22:
		return "financiero"
	if a > 20.0 and a < 100.0 and r > 0.55:
		return "puerto" if a < 60.0 else "poligono"
	if a > 180.0 and a < 290.0 and r < 0.55:
		return "historico"
	if a > 110.0 and a < 200.0 and r > 0.55:
		return "obrero"
	return "residencial"


## Datos de la zona que pisa el jugador (para el aviso en pantalla, el MDT y los avisos).
func zone_at(p: Vector3) -> Dictionary:
	var d := info(cell_of(p.x, p.z))
	var near := {}
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var o := info(cell_of(p.x, p.z) + Vector2i(dx, dz))
			if o.radius > 0.0 and Vector2(p.x - o.pos.x, p.z - o.pos.z).length() < o.radius + 60.0:
				near = o
	if near.is_empty():
		if d.type == "home" and maxf(absf(p.x), absf(p.z)) < 300.0:
			return {"title": d.name, "kind": "Ciudad", "data": d, "district": ""}
		for s in gen.sites:
			if Vector2(p.x - s.pos.x, p.z - s.pos.z).length() < float(s.radius) + 20.0:
				return {"title": s.name, "kind": "Recinto", "data": d, "district": ""}
		if d.type == "isolated" and Vector2(p.x - d.pos.x, p.z - d.pos.z).length() < 120.0:
			return {"title": d.name, "kind": TYPE_NAMES.isolated, "data": d, "district": ""}
		return {"title": "Campo abierto", "kind": "Zona despoblada", "data": {}, "district": ""}
	var key := district_key(near, p.x - near.pos.x, p.z - near.pos.z)
	var title: String = near.name
	if key != "":
		title += " · " + String(near.districts[key].title)
	return {"title": title, "kind": TYPE_NAMES[near.type], "data": near, "district": key}


static func card_text(z: Dictionary) -> String:
	var d: Dictionary = z.data
	if d.is_empty():
		return "Sin población. Monte y caminos: rescates y persecuciones fuera del asfalto."
	var src: Dictionary = d.districts[z.district] if z.district != "" else d
	var top: Array = src.crimes.keys()
	top.sort_custom(func(a, b): return src.crimes[a] > src.crimes[b])
	return "Población: %s · Nivel: %s · Criminalidad: %d/100\nDelitos frecuentes: %s, %s\nEconomía: %s\n%s" % [
		_thousands(src.population), src.wealth, src.crime, CRIME_NAMES[top[0]], CRIME_NAMES[top[1]], d.economy, d.history]


static func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "." + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out


func save_fichas(path: String) -> void:
	_mutex.lock()
	var snap := cells.duplicate()
	_mutex.unlock()
	var out := {}
	for c in snap:
		var d: Dictionary = snap[c]
		if d.type in ["wild", "sea"]:
			continue
		var districts := {}
		for k in d.districts:
			districts[d.districts[k].title] = {"poblacion": d.districts[k].population, "nivel": d.districts[k].wealth, "criminalidad": d.districts[k].crime}
		out["%d,%d" % [c.x, c.y]] = {"nombre": d.name, "tipo": TYPE_NAMES[d.type], "poblacion": d.population, "nivel": d.wealth,
			"criminalidad": d.crime, "economia": d.economy, "historia": d.history, "barrios": districts,
			"posicion": [int(d.pos.x), int(d.pos.z)]}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))


# ---------------------------------------------------------------- terreno
func _near_cells(x: float, z: float) -> Array:
	var c := cell_of(x, z)
	var out: Array = []
	_mutex.lock()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var d = cells.get(c + Vector2i(dx, dz))
			if d != null:
				out.append(d)
	_mutex.unlock()
	return out


## Relieve urbano real: centro suave para la plaza y cuestas/desniveles naturales por los barrios.
func level(x: float, z: float, h: float) -> float:
	for d in _near_cells(x, z):
		var type: String = d.type
		if type == "home" or type == "sea" or (type == "wild" and not d.island):
			continue
		var p: Vector3 = d.pos
		var r := maxf(float(d.radius), 70.0)
		var dist := Vector2(x - p.x, z - p.z).length()
		if d.remote:  # isla exenta con relieve interior suave y brazo de mar alrededor
			if dist < r * 4.0:
				var moat := lerpf(-12.0, h, smoothstep(r * 3.0, r * 4.0, dist))
				var hill := p.y + 8.0 * tanh((h - p.y) / 10.0) * smoothstep(32.0, r + 20.0, dist)
				h = lerpf(hill, moat, smoothstep(r + 40.0, r + 170.0, dist))
			continue
		if d.island and dist < r * 2.2:
			h = maxf(h, lerpf(p.y, -12.0, smoothstep(r + 40.0, r * 2.2, dist)))
		if type == "isolated":
			if dist < r + 180.0:
				h = lerpf(p.y, h, smoothstep(42.0, r + 160.0, dist))
			continue
		var outer_blend := r + 260.0
		if dist < outer_blend:
			var plaza_r := 28.0 if type == "village" else (52.0 if type == "town" else 68.0)
			var max_dev := 10.0 if type == "village" else (18.0 if type == "town" else 30.0)
			var damped := max_dev * tanh((h - p.y) / max_dev)
			var relief_w := lerpf(0.05, 0.88, smoothstep(plaza_r, r * 0.65 + 40.0, dist))
			var urban_h := p.y + damped * relief_w
			if not d.island and dist < r + 40.0:
				urban_h = maxf(urban_h, WorldGenerator.SEA_LEVEL + 2.4)
			h = lerpf(urban_h, h, smoothstep(r - 20.0, outer_blend, dist))
	return h


## true si no se debe sembrar vegetación silvestre ahí (solo plazas y manzanas edificadas).
func blocked(x: float, z: float) -> bool:
	for d in _near_cells(x, z):
		var dist := Vector2(x - d.pos.x, z - d.pos.z).length()
		if d.type == "isolated" and dist < 56.0:
			return true
		if d.radius <= 0.0:
			continue
		var plaza_r := 32.0 if d.type == "village" else (56.0 if d.type == "town" else 74.0)
		if dist < plaza_r:
			return true
		if dist < float(d.radius) + 32.0 and ProceduralArchitectAI.is_built_at(d, x, z):
			return true
	return false
