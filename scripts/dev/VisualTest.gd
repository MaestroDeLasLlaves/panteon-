extends Node
## Capturas y FPS de la evolución visual (--vis). Vistas por grupos: vis=charcos,agua,ciudad,calle

var main: Node
var dir := ""
var cam: Camera3D
var chunks: ChunkManager


func run(m: Node, out: String) -> void:
	main = m
	dir = out
	var groups := "charcos,agua,ciudad"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vis="):
			groups = a.substr(4)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(1.5)
	main.weather._next_change = 1.0e9
	chunks = main.world.chunks
	cam = Camera3D.new()
	cam.far = 4000.0
	cam.fov = 70.0
	main.add_child(cam)
	cam.current = true
	for g in groups.split(","):
		await call("_" + g)
	get_tree().quit()


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _weather(state: int, depth: float = -1.0) -> void:
	main.weather.set_state(state, true)
	if depth >= 0.0:
		main.weather.puddle = depth
		main.weather._apply()


func _go(at: Vector3) -> void:
	var p: PlayerOfficer = main.player
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			chunks.load_now(ChunkManager.key_of(at) + Vector2i(dx, dz))
	p.global_position = Vector3(at.x, maxf(chunks.gen.height(at.x, at.z), 0.0) + 1.0, at.z)
	p.velocity = Vector3.ZERO
	await _wait(2.5)


## Vista desde `from` mirando a `to`; imprime FPS y deja la captura.
func _view(name_: String, from: Vector3, to: Vector3, settle: float = 1.5) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	await _wait(settle)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name_])
	print("WORLD vista %s FPS=%d draw_calls=%d" % [name_, Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


func _charcos() -> void:
	_weather(4, 0.9)
	await _go(Vector3(-13, 0, 50))
	await _view("p1_calle_lluvia", Vector3(-99, 2.2, 45), Vector3(-108, 0, 10))
	await _view("p2_asfalto_cerca", Vector3(-108, 1.1, 30), Vector3(-111, 0, 24))
	await _view("p3_acera_cerca", Vector3(-99.5, 1.3, 24), Vector3(-98, 0, 20))
	var road: Dictionary = {}
	for r in chunks.roads.roads:
		if r.level == 4 and (r.pts as PackedVector3Array).size() > 20:
			var q: Vector3 = r.pts[r.pts.size() / 2]
			if road.is_empty() or q.length() < (road.pts[road.pts.size() / 2] as Vector3).length():
				road = r
	if not road.is_empty():
		var i: int = road.pts.size() / 2
		var a: Vector3 = road.pts[i]
		var b: Vector3 = road.pts[i + 4]
		await _go(a)
		var fwd := (b - a).normalized()
		await _view("p4_barro", a - fwd * 5.0 + Vector3(0, 2.0, 0), a + fwd * 5.0)
	_weather(0, 0.55)
	await _go(Vector3(-13, 0, 50))
	await _view("p5_escampa", Vector3(-99, 2.2, 45), Vector3(-108, 0, 10))
	_weather(0, 0.0)


func _agua() -> void:
	_weather(0, 0.0)
	var lake: Dictionary = {}
	for l in chunks.hydro.lakes:
		if lake.is_empty() or (l.pos as Vector3).length() < (lake.pos as Vector3).length():
			lake = l
	var c: Vector3 = lake.pos
	var r: float = lake.radius
	await _go(c + Vector3(r + 6.0, 0, 0))
	await _view("a1_lago_rasante", c + Vector3(r * 0.9, 2.2, r * 0.2), c + Vector3(-r, 0, 0))
	await _view("a2_lago_alto", c + Vector3(r * 0.5, 22.0, r * 0.7), c)
	await _view("a3_lago_orilla", c + Vector3(r + 3.0, 3.0, 3.0), c + Vector3(r * 0.55, -1.0, 0))
	await _go(Vector3(-33, 0, 66))
	await _view("a4_piscina", Vector3(-20, 4.0, 74), Vector3(-34, 0, 62))


func _ciudad() -> void:
	_weather(0, 0.0)
	var sd := chunks.settlements
	for spec in [["pueblo", sd.role_cell("village")], ["ciudad", sd.role_cell("town")], ["metropoli", sd.role_cell("metro")]]:
		var info: Dictionary = chunks.settlements.info(spec[1])
		var p: Vector3 = info.pos
		var dist: float = minf(float(info.radius) * 0.7, 170.0)
		await _go(p + Vector3(30, 0, 30))
		for k in 3:
			await _wait(0.6)
		await _view("c_%s_aerea" % spec[0], p + Vector3(dist, dist * 0.85, dist), p)
		await _view("c_%s_calle" % spec[0], p + Vector3(3.0, 2.0, dist * 0.5), p + Vector3(8.0, 5.0, -10.0))
		await _view("c_%s_plaza" % spec[0], p + Vector3(16.0, 7.0, 20.0), p + Vector3(-8.0, 3.0, -12.0))

## Fachadas de cerca, esquinas, terrazas y el portal de un bloque practicable.
func _calle() -> void:
	_weather(0, 0.0)
	var info: Dictionary = chunks.settlements.info(chunks.settlements.role_cell("town"))
	var p: Vector3 = info.pos
	await _go(p + Vector3(60, 0, 60))
	await _wait(1.5)
	var plan := ProceduralArchitectAI.layout(info)
	var best: Dictionary = {}
	for b in plan.blocks:
		var key := chunks.settlements.district_key(info, b.mid.x - p.x, b.mid.y - p.z)
		if key == "residencial" and (best.is_empty() or (b.mid as Vector2).distance_to(Vector2(p.x, p.z)) < (best.mid as Vector2).distance_to(Vector2(p.x, p.z))):
			best = b
	await _go(Vector3(best.mid.x, 0, best.mid.y))
	var at := func(u: float, v: float, h: float) -> Vector3:
		var q := ProceduralArchitectAI.point(plan, best, u, v)
		return Vector3(q.x, chunks.gen.surface_height(q.x, q.y) + h, q.y)
	await _view("f1_esquina", at.call(-0.12, 1.14, 2.6), at.call(0.25, 0.75, 5.0))
	await _view("f2_acera", at.call(0.05, 0.985, 1.7), at.call(0.7, 0.95, 3.0))
	await _view("f3_frente", at.call(0.5, 1.2, 4.0), at.call(0.5, 0.8, 6.0))
	for b: Building in chunks.interiors.buildings.values():
		if b.kind == "block":
			var front := b.global_transform * Vector3(2.5, 2.0, b.dims.z * 0.5 + 9.0)
			await _go(b.global_position + Vector3(0, 0, 3))
			await _view("f4_portal", front, b.global_position + Vector3(0, 4.0, 0))
			b.set_window(0, false, true)
			b.shatter(0)
			b.set_window(1, true, false)
			await _view("f4b_ventana_rota", front, b.global_position + Vector3(0, 2.5, 0), 0.4)
			print("WORLD ventanas rotas=%s abiertas=%s hojas_separadas=%s" % [b.windows[0].broken, b.windows[1].open, b._glass_merged.is_empty()])
			b.set_door(true)
			chunks.interiors.load_interior(b)
			await _view("f5_dentro", b.to_global(Vector3(0.4, 1.7, b.dims.z * 0.5 - 0.6)), b.to_global(Vector3(-b.dims.x * 0.4, 1.6, -1.0)))
			# subir la escalera andando
			var pl: PlayerOfficer = main.player
			var x := -b.dims.x * 0.5 + 0.22 + 0.8
			pl.global_position = b.to_global(Vector3(x, 0.15, -b.dims.z * 0.5 + 0.9))
			pl.yaw = b.global_rotation.y + PI
			pl.pitch = 0.0
			await _wait(0.5)
			Input.action_press("move_forward")
			await _wait(5.0)
			Input.action_release("move_forward")
			await _wait(0.4)
			print("WORLD escalera altura_alcanzada=%.2f (planta 1 = 3.10)" % (pl.global_position.y - b.global_position.y))
			break

## Ciudad inicial, balcones y terrazas con gente.
func _extra() -> void:
	_weather(0, 0.0)
	await _go(Vector3(-13, 0, 50))
	await _view("g1_inicio_aerea", Vector3(-150, 75, 120), Vector3(-20, 0, 0))
	await _view("g2_inicio_chaflan", Vector3(8, 3.0, 12), Vector3(34, 7, 34))
	await _view("g3_comisaria", Vector3(-4, 4.0, 62), Vector3(-32, 4, 46))
	var info: Dictionary = chunks.settlements.info(chunks.settlements.role_cell("town"))
	await _go(info.pos + Vector3(40, 0, 40))
	await _wait(14.0)  # que los peatones ocupen las sillas
	var spots := chunks.cities.spots_near(main.player.global_position, 90.0)
	var seat: Dictionary = {}
	for s in spots:
		if s.action == "sit":
			for n in get_tree().get_nodes_in_group("npcs"):
				if (n as Node3D).global_position.distance_to(s.pos) < 0.3:
					seat = s
	if seat.is_empty():
		for s in spots:
			if s.action == "sit":
				seat = s
				break
	print("WORLD sitios=%d peatones_sentados=%d" % [spots.size(), get_tree().get_nodes_in_group("npcs").filter(func(n): return n.get_meta("state", "") == "sit").size()])
	if not seat.is_empty():
		var p: Vector3 = seat.pos
		await _view("g4_terraza", p + Vector3(3.5, 1.9, 2.5), p + Vector3(0, 0.7, 0))
		await _view("g5_terraza_lado", p + Vector3(-2.0, 1.3, 2.6), p + Vector3(0, 0.8, 0))

## FPS por preset (sin vsync) en la ciudad inicial y en el centro de una ciudad generada.
func _fps() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var scaler := get_tree().get_first_node_in_group("gfx") as GraphicsScaler
	var info: Dictionary = chunks.settlements.info(chunks.settlements.role_cell("town"))
	for place in [["inicio", Vector3(20, 0, 112)], ["ciudad", info.pos + Vector3(34, 0, 34)]]:
		await _go(place[1])
		var at: Vector3 = main.player.global_position
		for l in 4:
			scaler.set_level(l, false)
			_weather(0, 0.0)
			main.player.global_position = at
			main.player.yaw = PI * 0.25
			main.player.pitch = -0.05
			cam.global_position = at + Vector3(0, 1.7, 0)
			cam.look_at(cam.global_position + Vector3(-1, -0.04, -1), Vector3.UP)
			await _wait(10.0)
			var times: Array = []
			var last := Time.get_ticks_usec()
			var t0 := last
			while last - t0 < 5000000:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				times.append((now - last) / 1000.0)
				last = now
			times.sort()
			print("WORLD fps %s %s: media=%.0f p99=%.1f ms dibujos=%d vram=%d MB" % [place[0], GraphicsScaler.NAMES[l], times.size() / ((last - t0) / 1.0e6),
				times[int(times.size() * 0.99)], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)])
			await main._shot(dir + "/p_%s_%d.png" % [place[0], l])

## Diagnóstico: cuánto cuesta cada cosa en la ciudad generada con el preset Portátil.
func _coste() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	(get_tree().get_first_node_in_group("gfx") as GraphicsScaler).set_level(0, false)
	_weather(0, 0.0)
	var info: Dictionary = chunks.settlements.info(chunks.settlements.role_cell("town"))
	await _go(info.pos + Vector3(34, 0, 34))
	var at: Vector3 = main.player.global_position
	cam.global_position = at + Vector3(0, 1.7, 0)
	cam.look_at(cam.global_position + Vector3(-1, -0.04, -1), Vector3.UP)
	await _wait(12.0)
	var count := func(nodes: Array) -> int:
		var total := 0
		for n: Node in nodes:
			total += n.find_children("*", "MeshInstance3D", true, false).size()
		return total
	var buildings: Array = chunks.interiors.buildings.values()
	var peds: Array = get_tree().get_nodes_in_group("npcs")
	var cars: Array = get_tree().get_nodes_in_group("traffic_cars")
	var cities: Array = get_tree().get_nodes_in_group("city_chunk")
	print("WORLD coste mallas: practicables=%d en %d edificios | peatones=%d en %d | coches=%d en %d | manzanas=%d en %d | total=%d" % [count.call(buildings), buildings.size(),
		count.call(peds), peds.size(), count.call(cars), cars.size(), count.call(cities), cities.size(), count.call([main])])
	var measure := func(label: String):
		await _wait(1.0)
		var n := 0
		var t0 := Time.get_ticks_usec()
		while Time.get_ticks_usec() - t0 < 3000000:
			await get_tree().process_frame
			n += 1
		print("WORLD coste %s: fps=%.0f dibujos=%d proceso=%.1f ms fisica=%.1f ms" % [label, n / ((Time.get_ticks_usec() - t0) / 1.0e6), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	await measure.call("todo")
	for pair in [["sin practicables", buildings], ["sin peatones", peds], ["sin coches", cars], ["sin manzanas", cities]]:
		for n: Node3D in pair[1]:
			n.visible = false
		await measure.call(pair[0])
