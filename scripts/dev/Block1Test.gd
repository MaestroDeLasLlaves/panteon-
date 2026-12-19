extends Node
## Pruebas automáticas de geografía, red viaria, accesos, colisiones, clima y rendimiento.
## Se lanza con: -- --autostart cnp --shots out=<carpeta> --b1

var main: Node
var dir := ""
var cam: Camera3D


func run(m: Node, out: String) -> void:
	main = m
	dir = out
	await _wait(1.5)
	main.weather._next_change = 1.0e9
	var chunks: ChunkManager = main.world.chunks
	_check_world(chunks)
	await _walk_tests(chunks)
	await _world_views(chunks)
	await _weather_views(chunks)
	await _performance()
	get_tree().quit()


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name_])


func _check_world(chunks: ChunkManager) -> void:
	var gen := chunks.gen
	var bad := chunks.roads.violations()
	print("WORLD vias=%d uniones=%d incoherentes=%d %s" % [chunks.roads.roads.size(), chunks.roads.junctions.size(), bad.size(), bad.slice(0, 6)])
	var worst := 0.0
	var where := ""
	for pad in chunks.lots.pads:
		var door: Vector3 = Vector3(pad.c.x, 0, pad.c.y) + Basis(Vector3.UP, pad.r) * Vector3(0, 0, float(pad.hz) - 0.4)
		var d: float = absf(gen.height(door.x, door.z) + 0.05 - float(pad.y))
		if d > worst:
			worst = d
			where = pad.id
	print("WORLD puertas=%d peor_desnivel=%.2f m (%s) accesos=%d sin_acceso=%d" % [chunks.lots.pads.size(), worst, where, chunks.lots.paths.size(), chunks.lots.unconnected])
	var rising := 0
	for st in chunks.hydro.streams:
		var pts: PackedVector3Array = st.pts
		for i in pts.size() - 1:
			if pts[i + 1].y > pts[i].y + 0.01:
				rising += 1
		print("WORLD arroyo %d m, de %.1f a %.1f, acaba en %s" % [pts.size() * 8, pts[0].y, pts[pts.size() - 1].y, st.end])
	print("WORLD tramos_que_suben=%d lagos=%d" % [rising, chunks.hydro.lakes.size()])


## Mueve al agente en línea recta y devuelve dónde acaba.
func _walk(from: Vector3, to: Vector3, seconds: float) -> Vector3:
	var p: PlayerOfficer = main.player
	main.world.chunks.load_now(ChunkManager.key_of(from))
	p.global_position = from
	p.velocity = Vector3.ZERO
	await _wait(0.5)
	p.yaw = atan2(-(to.x - from.x), -(to.z - from.z))
	Input.action_press("move_forward")
	var t := 0.0
	while t < seconds and Vector2(p.global_position.x - to.x, p.global_position.z - to.z).length() > 0.4:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		p.yaw = atan2(-(to.x - p.global_position.x), -(to.z - p.global_position.z))
	Input.action_release("move_forward")
	await _wait(0.3)
	return p.global_position


func _walk_report(tag: String, end: Vector3, goal: Vector3) -> void:
	var miss := Vector2(end.x - goal.x, end.z - goal.z).length()
	print("WORLD andar %s: %s (queda a %.1f m, y=%.2f)" % [tag, "OK" if miss < 1.0 else "ENGANCHADO", miss, end.y])


func _walk_tests(chunks: ChunkManager) -> void:
	# bordillo del anillo (de la calzada a la acera y vuelta)
	var goal := Vector3(116.5, 0, 40.0)
	_walk_report("subir bordillo", await _walk(Vector3(108, 0.4, 40), goal, 4.0), goal)
	goal = Vector3(108, 0, 40)
	_walk_report("bajar bordillo", await _walk(Vector3(116.5, 0.5, 40), goal, 4.0), goal)
	# entrar en una casa por la puerta
	for s in chunks.gen.sites:
		if s.type != "pueblo_agricola":
			continue
		chunks.load_now(ChunkManager.key_of(s.pos))
		main.player.global_position = s.pos + Vector3(0, 1.0, 0)
		await _wait(1.5)
		var houses: Array = chunks.interiors.buildings.values()
		houses.sort_custom(func(a, b): return a.global_position.distance_to(s.pos) < b.global_position.distance_to(s.pos))
		var ok := 0
		for i in 4:
			var h: Building = houses[i]
			h.door_locked = false
			chunks.interiors._open_door(h)
			await _wait(0.6)
			var out := h.to_global(Vector3(0, 0.3, h.dims.z * 0.5 + 2.2))
			var inside := h.to_global(Vector3(0, 0.2, h.dims.z * 0.5 - 1.3))
			var end := await _walk(out, inside, 4.0)
			if h.contains(end):
				ok += 1
		print("WORLD andar entrar en casas: %d de 4" % ok)
	# pasar de terreno a calzada por el arcén, en varios puntos de carreteras
	var good := 0
	var total := 0
	for road in chunks.roads.roads:
		if road.level != 3 or total >= 6 or String(road.name).begins_with("Calle") or road.name == "Servicio":
			continue
		var pts: PackedVector3Array = road.pts
		var i := int(pts.size() * 0.6)
		if i % 4 == 1:  # ahí va una farola: cruzaríamos contra el poste
			i += 2
		if road.bridge[i] == 1:
			continue
		var side := ((pts[i + 1] - pts[i - 1]) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
		var from := pts[i] + side * (float(road.width) * 0.5 + 4.0)
		from.y = chunks.gen.height(from.x, from.z) + 0.4
		var end := await _walk(from, pts[i], 5.0)
		total += 1
		if Vector2(end.x - pts[i].x, end.z - pts[i].z).length() < 1.0 and absf(end.y - pts[i].y) < 0.5:
			good += 1
		else:
			print("WORLD fallo en %s: punto %s tunel=%d desde y=%.2f, acaba %s (suelo %.2f)" % [road.name, pts[i], road.tunnel[i], from.y, end, chunks.gen.height(end.x, end.z)])
	print("WORLD andar del campo a la calzada: %d de %d" % [good, total])


func _view(at: Vector3, from: Vector3, name_: String) -> void:
	var chunks: ChunkManager = main.world.chunks
	chunks.load_now(ChunkManager.key_of(at))
	main.player.global_position = Vector3(at.x, chunks.gen.height(at.x, at.z) + 1.0, at.z)
	main.player.velocity = Vector3.ZERO
	cam.current = true
	cam.global_position = at + from
	cam.look_at(at)
	await _wait(4.0)
	await _shot(name_)


func _world_views(chunks: ChunkManager) -> void:
	cam = Camera3D.new()
	cam.far = 1400.0
	cam.fov = 65.0
	add_child(cam)
	await _view(Vector3(0, 0, 150), Vector3(170, 110, 190), "v_periurbano")
	var longest = chunks.hydro.streams[0]
	for st in chunks.hydro.streams:
		if st.pts.size() > longest.pts.size():
			longest = st
	var p: Vector3 = longest.pts[int(longest.pts.size() * 0.55)]
	await _view(p, Vector3(35, 30, 45), "v_arroyo")
	if not chunks.hydro.lakes.is_empty():
		await _view(chunks.hydro.lakes[0].pos, Vector3(70, 45, 80), "v_lago")
	for j in chunks.roads.junctions:
		if j.kind == "apron":
			await _view(j.pos, Vector3(20, 28, 30), "v_camino")
			break
	for s in chunks.gen.sites:
		if s.type == "pueblo_montana":
			await _view(s.pos, Vector3(30, 40, 50), "v_pueblo")
			break
	cam.current = false
	main.player.cam.current = true


func _weather_views(chunks: ChunkManager) -> void:
	var p: PlayerOfficer = main.player
	chunks.load_now(ChunkManager.key_of(Vector3(20, 0, 135)))
	p.global_position = Vector3(20, 0.4, 114)
	p.yaw = PI * 0.5
	p.pitch = -0.08
	await _wait(2.0)
	for i in AtmosphereSystem.KEYS.size():
		if AtmosphereSystem.KEYS[i] == "calima":
			p.global_position = Vector3(1100, chunks.gen.height(1100, 100) + 1.0, 100)
			chunks.load_now(ChunkManager.key_of(p.global_position))
			await _wait(3.0)
		main.weather.set_state(i, true)
		await _wait(2.0)
		if AtmosphereSystem.KEYS[i] == "storm":
			main.weather.strike(400.0)
			await _wait(0.06)
		await _shot("t_" + AtmosphereSystem.KEYS[i])
		print("WORLD tiempo %s fps=%d agarre=%.2f" % [AtmosphereSystem.KEYS[i], Engine.get_frames_per_second(),
			(main.patrol.find_children("*", "VehicleWheel3D", false, false)[0] as VehicleWheel3D).wheel_friction_slip])
	main.weather.set_state(0, true)


func _performance() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var p: PlayerOfficer = main.player
	p.global_position = Vector3(20, 0.4, 114)
	p.yaw = PI * 0.5
	p.pitch = -0.08
	var scaler := get_tree().get_first_node_in_group("gfx") as GraphicsScaler
	for l in 4:
		scaler.set_level(l, false)
		main.weather.set_state(0, true)
		await _wait(6.0)
		var frames := Engine.get_process_frames()
		var t0 := Time.get_ticks_usec()
		var proc := 0.0
		var samples := 0
		while Time.get_ticks_usec() - t0 < 4000000:
			await get_tree().process_frame
			proc += Performance.get_monitor(Performance.TIME_PROCESS)
			samples += 1
		var fps := (Engine.get_process_frames() - frames) / ((Time.get_ticks_usec() - t0) / 1.0e6)
		print("WORLD preset %s: fps=%.0f scripts=%.2f ms dibujos=%d vram=%d MB" % [GraphicsScaler.NAMES[l], fps, proc / samples * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)])
		await _shot("p_%d" % l)
