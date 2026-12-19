class_name ChunkManager
extends Node3D
## Mundo por chunks: precarga síncrona alrededor del inicio, generación en segundo plano,
## caché persistente en user://world_cache/ y descarga al alejarse.

const SIZE := 128.0
const CELL := 4.0
const N := 33                 # muestras por lado (SIZE / CELL + 1)
const PRELOAD := 2            # 5 x 5 antes de activar la física
const LOAD_R := 4
const UNLOAD_R := 5
const VERSION := 22            # subir si cambia la generación (invalida la caché)

var gen: WorldGenerator
var planner: BiomeEconomyPlanner
var roads: RoadNetworkGenerator
var parking: ParkingDirector
var hydro: HydrologyPlanner
var settlements: SettlementDirector
var cities: CityBlocks
var _done: Array = []        # tareas ya esperadas, pendientes de instanciar
var _save_dir := ""
var lots: LotConnector
var load_r := LOAD_R
var interiors: BuildingInteriorSystem
var streaming: FrustumStreamingManager
var target: Node3D
var cache_dir := ""
var chunks := {}              # Vector2i -> Node3D
var _props := {}              # Vector2i -> Array de descripciones
var _pending := {}            # Vector2i -> id de tarea
var _ready_data := {}         # Vector2i -> datos terminados por el hilo
var _mutex := Mutex.new()
var _terrain_mat: ShaderMaterial
var stats := {"generated": 0, "cached": 0}


func setup(world_seed: int, spawn: Vector3) -> void:
	add_to_group("chunk_manager")
	gen = WorldGenerator.new(world_seed)
	planner = BiomeEconomyPlanner.new(gen)
	var sites := planner.pick_sites()
	gen.sites = sites
	var t_plan := Time.get_ticks_msec()
	hydro = HydrologyPlanner.new(gen)
	hydro.plan(sites)
	gen.hydro = hydro
	settlements = SettlementDirector.new(gen)
	gen.settlements = settlements
	ProceduralArchitectAI.director = settlements
	settlements.info(Vector2i.ZERO)
	roads = RoadNetworkGenerator.new(gen)
	roads.dir = settlements
	roads.plan(sites)
	roads.ensure(Vector2i.ZERO)
	roads.rail = RailwayNetworkGenerator.new(roads)
	roads.rail.plan(sites)
	gen.roads = roads
	parking = ParkingDirector.new(gen, settlements, roads)
	parking.plan(sites)
	parking.ensure(Vector2i.ZERO)
	gen.parking = parking
	var props := planner.build_props()
	lots = LotConnector.new(gen)
	lots.plan(props)
	gen.lots = lots
	print("WORLD plan %d ms · arroyos: %d, lagos: %d, accesos: %d, uniones: %d, uniones incoherentes: %d" % [
		Time.get_ticks_msec() - t_plan, hydro.streams.size(), hydro.lakes.size(), lots.paths.size(), roads.junctions.size(), roads.violations().size()])
	for p in props:
		var k := key_of(p.p)
		if not _props.has(k):
			_props[k] = []
		_props[k].append(p)
	cache_dir = "user://world_cache/%d_v%d" % [world_seed, VERSION]
	DirAccess.make_dir_recursive_absolute(cache_dir)
	interiors = BuildingInteriorSystem.new()
	add_child(interiors)
	_save_dir = "user://world_cache/%d" % world_seed  # puertas y fichas no dependen de la versión
	DirAccess.make_dir_recursive_absolute(_save_dir)
	interiors.setup(_save_dir)
	settlements.save_fichas(_save_dir + "/fichas.json")
	cities = CityBlocks.new(settlements, interiors)
	cities.parking = parking
	streaming = FrustumStreamingManager.new()
	add_child(streaming)
	streaming.chunks = self
	_terrain_mat = _terrain_material()
	var c := key_of(spawn)
	var t0 := Time.get_ticks_msec()
	for dx in range(-PRELOAD, PRELOAD + 1):
		for dz in range(-PRELOAD, PRELOAD + 1):
			load_now(c + Vector2i(dx, dz))
	print("WORLD precarga %d chunks en %d ms (caché: %d, generados: %d, recintos: %d, carreteras: %d)" % [
		chunks.size(), Time.get_ticks_msec() - t0, stats.cached, stats.generated, sites.size(), roads.roads.size()])


static func key_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / SIZE), floori(p.z / SIZE))


## Planifica la región del chunk (hilo principal, con los trabajos parados).
func _prepare(k: Vector2i) -> void:
	var c := SettlementDirector.cell_of((k.x + 0.5) * SIZE, (k.y + 0.5) * SIZE)
	if not roads.needs(c):
		return
	for id in _pending:
		WorkerThreadPool.wait_for_task_completion(_pending[id])
		_done.append(id)
	_pending.clear()
	var t0 := Time.get_ticks_msec()
	roads.ensure(c)
	parking.ensure(c)
	settlements.save_fichas(_save_dir + "/fichas.json")
	print("WORLD región %s planificada en %d ms (vías: %d, glorietas: %d)" % [c, Time.get_ticks_msec() - t0, roads.roads.size(), roads.roundabouts.size()])


## Carga un chunk de inmediato (suelo garantizado bajo el jugador).
func load_now(k: Vector2i) -> void:
	if chunks.has(k):
		return
	_prepare(k)
	if _pending.has(k):
		WorkerThreadPool.wait_for_task_completion(_pending[k])
		_pending.erase(k)
	_done.erase(k)
	var data = _take(k)
	_instantiate(k, data if data != null else _data_for(k))


func _take(k: Vector2i):
	_mutex.lock()
	var d = _ready_data.get(k)
	_ready_data.erase(k)
	_mutex.unlock()
	return d


func _job(k: Vector2i) -> void:
	var d := _data_for(k)
	_mutex.lock()
	_ready_data[k] = d
	_mutex.unlock()


## Lee el chunk de la caché o lo calcula y lo guarda (puede ejecutarse en un hilo).
func _data_for(k: Vector2i) -> Dictionary:
	var file := "%s/c_%d_%d.bin" % [cache_dir, k.x, k.y]
	if FileAccess.file_exists(file):
		var f := FileAccess.open(file, FileAccess.READ)
		if f != null:
			var d = f.get_var()
			if d is Dictionary and d.has("heights"):
				d.from_cache = true
				return d
	var data := _generate(k)
	var out := FileAccess.open(file, FileAccess.WRITE)
	if out != null:
		out.store_var(data)
	return data


func _generate(k: Vector2i) -> Dictionary:
	var ox := k.x * SIZE
	var oz := k.y * SIZE
	var m := N + 2
	var ext := PackedFloat32Array()
	ext.resize(m * m)
	for j in m:
		for i in m:
			ext[j * m + i] = gen.height(ox + (i - 1) * CELL, oz + (j - 1) * CELL)
	var heights := PackedFloat32Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	heights.resize(N * N)
	normals.resize(N * N)
	colors.resize(N * N)
	var low := 1.0e9
	var level := WorldGenerator.SEA_LEVEL
	var water := false
	for j in N:
		for i in N:
			var x := ox + i * CELL
			var z := oz + j * CELL
			var at := (j + 1) * m + i + 1
			var h := ext[at]
			heights[j * N + i] = h
			normals[j * N + i] = Vector3(ext[at - 1] - ext[at + 1], CELL * 2.0, ext[at - m] - ext[at + m]).normalized()
			colors[j * N + i] = gen.ground_color(x, z)
			var lvl := gen.main_water_level(x, z)
			if h < lvl - 0.05:
				water = true
				level = maxf(level, lvl) if h < low else level
				low = minf(low, h)
	if water:
		level = gen.main_water_level(ox + SIZE * 0.5, oz + SIZE * 0.5)
	return {"heights": heights, "normals": normals, "colors": colors, "water": water, "level": level,
		"low": low, "flora": _flora(k), "props": _props.get(k, []), "from_cache": false}


const GRASS := 1100

func _flora(k: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k) + gen.seed_
	var out := {}
	var ox := k.x * SIZE
	var oz := k.y * SIZE
	var samples := {"montana": 300, "llanura": 90, "costa": 55, "desierto": 45, "urbano": 70}
	var centre := gen.biome(ox + SIZE * 0.5, oz + SIZE * 0.5)
	var from_city := Vector2(ox + SIZE * 0.5, oz + SIZE * 0.5).length()
	if from_city < 800.0 and (centre == "llanura" or centre == "urbano"):
		samples[centre] = 190  # arboledas y parques periurbanos
	_fields(k, out, rng)
	for n in int(samples[centre]) + GRASS:
		var x := ox + rng.randf() * SIZE
		var z := oz + rng.randf() * SIZE
		var grass := n >= int(samples[centre])
		if maxf(absf(x), absf(z)) < WorldGenerator.CORE:
			continue
		var h := gen.height(x, z)
		if h < gen.water_level(x, z) + 0.6 or roads.near_road(x, z, 2.5) or hydro.near_water(x, z, 1.5):
			continue
		var blocked := false
		for s in gen.sites:
			if Vector2(x - s.pos.x, z - s.pos.z).length_squared() < s.radius * s.radius:
				blocked = true
				break
		if blocked or settlements.blocked(x, z) or (parking != null and parking.blocked(x, z)):
			continue
		var slope := absf(gen.height(x + 2.0, z) - h) + absf(gen.height(x, z + 2.0) - h)
		if slope > 2.4:
			continue
		var b := gen.biome(x, z)
		var kind := ""
		if grass:
			# matas en corros, con flores sueltas
			var patch := gen.park_noise(x * 3.0, z * 3.0)
			kind = "dry" if b == "desierto" or patch < -0.25 else ("grass" if b != "costa" or h > 1.0 else "")
			if kind == "grass" and patch > 0.3 and rng.randf() < 0.2:
				kind = "flowers"
		else:
			match b:
				"montana":
					kind = "pine" if h < 100.0 else "bush"
				"llanura", "urbano":
					# lejos de la ciudad, árboles sueltos; cerca, en bosquetes
					if from_city < 800.0 and gen.park_noise(x, z) < 0.0 and rng.randf() < 0.8:
						continue
					var roll := rng.randf()
					kind = "oak" if roll < 0.32 else ("olive" if roll < 0.5 else ("poplar" if roll < 0.6 and h < gen.water_level(x, z) + 6.0 else ("pine" if roll < 0.68 else ("cypress" if roll < 0.71 else ("rock" if roll < 0.76 else "bush")))))
				"costa":
					kind = "palm" if h < 3.0 else "bush"
				"desierto":
					kind = "cactus" if rng.randf() < 0.35 else "dry"
		if kind == "":
			continue
		var sc := rng.randf_range(0.75, 1.35)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(x, h - 0.05, z))
		if not out.has(kind):
			out[kind] = []
		out[kind].append(xf)
	return out


## Parcelas de cultivo y detalle del campo: olivares y viñas en hileras, trigales con pacas,
## almendros, praderas de amapolas y lindes de piedra. Cada parcela de 72 m es de un solo tipo.
func _fields(k: Vector2i, out: Dictionary, rng: RandomNumberGenerator) -> void:
	const PLOT := 72.0
	var ox := k.x * SIZE
	var oz := k.y * SIZE
	for px in range(floori(ox / PLOT), floori((ox + SIZE) / PLOT) + 1):
		for pz in range(floori(oz / PLOT), floori((oz + SIZE) / PLOT) + 1):
			var h := absi(hash(Vector3i(px, pz, gen.seed_)))
			var use: String = ["olivar", "vina", "trigo", "amapolas", "almendros", "monte", "monte", "erial"][h % 8]
			if use == "monte":
				continue
			var turn := Basis(Vector3.UP, float((h / 8) % 314) / 100.0)
			var centre := Vector3((px + 0.5) * PLOT, 0, (pz + 0.5) * PLOT)
			var step: Vector2 = {"olivar": Vector2(8, 8), "vina": Vector2(1.6, 4.0), "trigo": Vector2(1.5, 1.5), "amapolas": Vector2(3.2, 3.2), "almendros": Vector2(9, 9), "erial": Vector2(11, 11)}[use]
			var half := PLOT * 0.5 - 5.0
			var x := -half
			while x <= half:
				var z := -half
				while z <= half:
					var at := centre + turn * Vector3(x + (rng.randf() - 0.5) * step.x * 0.18, 0, z + (rng.randf() - 0.5) * step.y * 0.12)
					var kind: String = {"olivar": "olive", "vina": "vine", "trigo": "wheat", "amapolas": "poppy", "almendros": "almond", "erial": "rock"}[use]
					if use == "erial" and rng.randf() < 0.5:
						kind = "bush"
					elif use == "trigo" and rng.randf() < 0.004:
						kind = "haybale"
					_place(out, k, at, kind, turn, rng.randf_range(0.8, 1.15))
					z += step.y
				x += step.x
			if use != "erial" and h % 3 == 0:  # linde de piedra en un lado
				for i in 15:
					_place(out, k, centre + turn * Vector3(PLOT * 0.5 - 3.0, 0, -28.0 + i * 4.0), "wall", turn, 1.0)


func _place(out: Dictionary, k: Vector2i, at: Vector3, kind: String, turn: Basis, scale_: float) -> void:
	# solo lo que cae en este chunk y en campo abierto
	if at.x < k.x * SIZE or at.x >= (k.x + 1) * SIZE or at.z < k.y * SIZE or at.z >= (k.y + 1) * SIZE:
		return
	if maxf(absf(at.x), absf(at.z)) < WorldGenerator.CORE + 20.0:
		return
	var h := gen.height(at.x, at.z)
	var biome := gen.biome(at.x, at.z)
	if (biome != "llanura" and biome != "urbano") or h < gen.water_level(at.x, at.z) + 0.6:
		return
	if roads.near_road(at.x, at.z, 4.0) or hydro.near_water(at.x, at.z, 2.0) or settlements.blocked(at.x, at.z) or (parking != null and parking.blocked(at.x, at.z)):
		return
	for s in gen.sites:
		if Vector2(at.x - s.pos.x, at.z - s.pos.z).length_squared() < s.radius * s.radius:
			return
	if absf(gen.height(at.x + 2.0, at.z) - h) + absf(gen.height(at.x, at.z + 2.0) - h) > 1.6:
		return
	if not out.has(kind):
		out[kind] = []
	out[kind].append(Transform3D(turn.scaled(Vector3.ONE * scale_), Vector3(at.x, h - 0.05, at.z)))


const CITY_PARTS := 14
var _jobs: Array = []    # fases pendientes de crear: una por fotograma, para no dar tirones


func _instantiate(k: Vector2i, d: Dictionary, spread: bool = false) -> void:
	stats["cached" if d.from_cache else "generated"] += 1
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [k.x, k.y]
	add_child(root)
	chunks[k] = root
	var heights: PackedFloat32Array = d.heights
	var verts := PackedVector3Array()
	verts.resize(N * N)
	var ox := k.x * SIZE
	var oz := k.y * SIZE
	for j in N:
		for i in N:
			verts[j * N + i] = Vector3(ox + i * CELL, heights[j * N + i], oz + j * CELL)
	var idx := PackedInt32Array()
	var faces := PackedVector3Array()
	for j in N - 1:
		for i in N - 1:
			var a := j * N + i
			var tri := [a, a + 1, a + N, a + 1, a + N + 1, a + N]
			for f in [0, 3]:  # sin los triángulos que taparían una boca de túnel o parking subterráneo
				if roads.hole(verts[tri[f]], verts[tri[f + 1]], verts[tri[f + 2]]) or (parking != null and parking.hole(verts[tri[f]], verts[tri[f + 1]], verts[tri[f + 2]])):
					continue
				for t in [tri[f], tri[f + 1], tri[f + 2]]:
					idx.append(t)
					faces.append(verts[t])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = d.normals
	arrays[Mesh.ARRAY_COLOR] = d.colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _terrain_mat
	root.add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)
	for kind in d.flora:
		FloraLibrary.scatter(root, String(kind), d.flora[kind])
	if d.water:
		_add_water(root, Rect2(ox, oz, SIZE, SIZE), float(d.low))
	var at := Vector2(ox, oz)
	var jobs: Array = [
		func(): roads.build_chunk(root, at, SIZE),
		func():
			hydro.build_chunk(root, at, SIZE)
			lots.build_chunk(root, at, SIZE)
			if parking != null:
				parking.build_chunk(root, at, SIZE)]
	if spread:
		for part in CITY_PARTS:
			jobs.append(func(): cities.build_chunk(root, at, SIZE, part, CITY_PARTS))
		# recintos: una pieza por fotograma
		for p in d.props:
			jobs.append(func(): PropFactory.build(root, p.duplicate(), interiors))
		for job: Callable in jobs:
			_jobs.append([root, job])
	else:
		for job: Callable in jobs:
			job.call()
		cities.build_chunk(root, at, SIZE)
		for p in d.props:
			PropFactory.build(root, p.duplicate(), interiors)


## Mar y río a su nivel; el embalse solo entre la presa y la cabecera, sin salirse de su vaso.
func _add_water(root: Node3D, area: Rect2, low: float) -> void:
	var parts: Array = []
	var cut := clampf(WorldGenerator.DAM_Z, area.position.y, area.end.y)
	var at_river := absf(area.get_center().x - gen.river_base_x) < 1000.0 and area.end.y > -1600.0
	if not at_river:
		cut = area.position.y
	if cut > area.position.y:  # tramo aguas arriba de la presa
		var rx := gen.river_x(area.position.y + area.size.y * 0.5)
		var x0 := maxf(area.position.x, rx - 135.0)
		var x1 := minf(area.end.x, rx + 135.0)
		var north := Rect2(area.position.x, area.position.y, area.size.x, cut - area.position.y)
		if x1 - x0 > 1.0:
			parts.append([Rect2(x0, north.position.y, x1 - x0, north.size.y), WorldGenerator.RESERVOIR_LEVEL])
			if x0 > north.position.x + 1.0:
				parts.append([Rect2(north.position.x, north.position.y, x0 - north.position.x, north.size.y), WorldGenerator.SEA_LEVEL])
			if north.end.x > x1 + 1.0:
				parts.append([Rect2(x1, north.position.y, north.end.x - x1, north.size.y), WorldGenerator.SEA_LEVEL])
		else:
			parts.append([north, WorldGenerator.SEA_LEVEL])
	if area.end.y > cut:
		parts.append([Rect2(area.position.x, cut, area.size.x, area.end.y - cut), WorldGenerator.SEA_LEVEL])
	for p in parts:
		var r: Rect2 = p[0]
		var level: float = p[1]
		var centre := r.get_center()
		var depth := maxf(1.0, level - (low if level < 0.0 else 9.0))
		root.add_child(WaterZone.create(Vector3(centre.x, level, centre.y), r.size, depth))


func _process(_delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var c := key_of(target.global_position)
	# suelo inmediato alrededor del jugador, pase lo que pase
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if not chunks.has(c + Vector2i(dx, dz)):
				load_now(c + Vector2i(dx, dz))
				return
	# una fase pendiente por fotograma; hasta vaciarlas no se abre otro chunk
	var busy := not _jobs.is_empty()
	if busy:
		var job: Array = _jobs.pop_front()
		if is_instance_valid(job[0]):
			(job[1] as Callable).call()
		# los edificios que haya pedido esa fase van justo después
		while not cities.deferred.is_empty():
			_jobs.push_front(cities.deferred.pop_back())
	# instanciar como mucho un chunk terminado por fotograma
	if not busy and not _done.is_empty():
		var k: Vector2i = _done.pop_back()
		var data = _take(k)
		if data != null and not chunks.has(k):
			_instantiate(k, data, true)
	for k in _pending.keys():
		if WorkerThreadPool.is_task_completed(_pending[k]):
			WorkerThreadPool.wait_for_task_completion(_pending[k])
			_pending.erase(k)
			var data = _take(k)
			if data != null and not chunks.has(k):
				if _jobs.is_empty() and not busy:
					_instantiate(k, data, true)
				else:
					_done.append(k)
					_mutex.lock()
					_ready_data[k] = data
					_mutex.unlock()
			break
	if _pending.size() < 3:
		var best := Vector2i.ZERO
		var best_d := 1.0e9
		for dx in range(-load_r, load_r + 1):
			for dz in range(-load_r, load_r + 1):
				var k := c + Vector2i(dx, dz)
				var d := float(dx * dx + dz * dz)
				if d < best_d and not chunks.has(k) and not _pending.has(k) and not _done.has(k):
					best_d = d
					best = k
		if best_d < 1.0e9:
			_prepare(best)
			_pending[best] = WorkerThreadPool.add_task(_job.bind(best))
	for k in chunks.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > load_r + 1:
			(chunks[k] as Node3D).queue_free()
			chunks.erase(k)


func _exit_tree() -> void:
	for k in _pending:
		WorkerThreadPool.wait_for_task_completion(_pending[k])
	_pending.clear()


## Anti-caída en los 4 ejes: el suelo se crea antes de llegar y ni patrulla ni agente caen al vacío.
func _physics_process(_delta: float) -> void:
	for n in get_tree().get_nodes_in_group("patrol_vehicles"):
		var b := n as Node3D
		var p := b.global_position
		var k := key_of(p)
		if not chunks.has(k):
			load_now(k)
		var floor_y := gen.height(p.x, p.z)
		if p.y < floor_y - 2.5 and not roads.in_tunnel(p):
			b.global_position.y = floor_y + 1.0
			if b is RigidBody3D:
				(b as RigidBody3D).linear_velocity.y = 0.0
	if target != null and is_instance_valid(target):
		var tp := target.global_position
		var tk := key_of(tp)
		if not chunks.has(tk):
			load_now(tk)
		var in_veh := target.get("vehicle") != null
		if not in_veh:
			var tfloor := gen.height(tp.x, tp.z)
			if tp.y < tfloor - 2.8 and not roads.in_tunnel(tp):
				target.global_position.y = tfloor + 0.8
				if target is CharacterBody3D:
					(target as CharacterBody3D).velocity.y = 0.0


func _terrain_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/world/terrain.gdshader")
	for cfg in [["grain", 0.035, 4], ["patches", 0.012, 3]]:
		var noise := FastNoiseLite.new()
		noise.seed = hash(cfg[0])
		noise.frequency = cfg[1]
		noise.fractal_octaves = cfg[2]
		var tex := NoiseTexture2D.new()
		tex.width = 512
		tex.height = 512
		tex.seamless = true
		tex.noise = noise
		tex.generate_mipmaps = true
		m.set_shader_parameter(cfg[0], tex)
	var bump := NoiseTexture2D.new()
	var bn := FastNoiseLite.new()
	bn.frequency = 0.05
	bump.width = 512
	bump.height = 512
	bump.seamless = true
	bump.as_normal_map = true
	bump.bump_strength = 6.0
	bump.noise = bn
	m.set_shader_parameter("bump", bump)
	return m
