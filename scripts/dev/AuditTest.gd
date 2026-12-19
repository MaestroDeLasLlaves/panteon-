extends Node
## Auditoría del mundo infinito: cruces, puentes, túneles, poblaciones, anti-caída, FPS y capturas.
## Se lanza con: -- --autostart cnp --shots out=<carpeta> --audit

var main: Node
var dir := ""
var cam: Camera3D
var chunks: ChunkManager


func run(m: Node, out: String) -> void:
	main = m
	dir = out
	DirAccess.make_dir_recursive_absolute(dir)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(1.5)
	main.weather._next_change = 1.0e9
	main.weather.set_state(0, true)
	chunks = main.world.chunks
	cam = Camera3D.new()
	cam.far = 4000.0
	main.add_child(cam)
	cam.current = true
	if OS.get_cmdline_user_args().has("b2"):
		await _audit_vehicles_b2()
		get_tree().quit()
		return
	_network("origen")
	_audit_roundabouts()
	_audit_urban_relief()
	await _audit_road_events()
	await _audit_parkings()
	if OS.get_cmdline_user_args().has("ports"):
		await _audit_ports_and_pueblos()
		await _audit_parkings()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("quick"):  # solo pueblo, ciudad y puente
		await _sites([["ciudad", chunks.settlements.role_cell("town")], ["pueblo", chunks.settlements.role_cell("village")]])
		await _ferry_test()
		get_tree().quit()
		return
	await _sites()
	await _features()
	await _ferry_test()
	await _far_and_fall()
	_network("final")
	_audit_roundabouts()
	get_tree().quit()


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name_])


func _network(tag: String) -> void:
	var roads := chunks.roads
	var types := {}
	for r in roads.roundabouts:
		types[r.type] = int(types.get(r.type, 0)) + 1
	var bridges := 0
	var tunnels := 0
	var slope := 0.0
	for road in roads.roads:
		var pts: PackedVector3Array = road.pts
		for i in pts.size() - 1:
			if road.bridge[i] == 1:
				bridges += 1
			if road.tunnel[i] == 1:
				tunnels += 1
			var run_ := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
			if run_ > 4.0 and road.level != 2:
				slope = maxf(slope, absf(pts[i + 1].y - pts[i].y) / run_)
	var over := 0
	var cross := 0
	for j in roads.junctions:
		if j.kind == "over":
			over += 1
		elif j.kind == "cross":
			cross += 1
	var bad := roads.violations()
	print("WORLD red %s: vias=%d glorietas=%s cruces=%d pasos_elevados=%d tramos_puente=%d tramos_tunel=%d pendiente_max=%.2f incoherentes=%d %s" % [
		tag, roads.roads.size(), types, cross, over, bridges, tunnels, slope, bad.size(), bad.slice(0, 5)])
	print("WORLD solapes (vías pegadas en paralelo): %d m" % _overlap())


func _audit_roundabouts() -> void:
	var roads := chunks.roads
	var gen := chunks.gen
	var bad_ground := 0
	var bad_join := 0
	var checked_joins := 0
	var max_dy := 0.0
	for r: Dictionary in roads.roundabouts:
		var rp: Vector3 = r.pos
		var outer := RoadNetworkGenerator.outer_radius(r)
		var g := gen.height(rp.x, rp.z)
		var gd := absf(g - (rp.y - 0.24))
		if gd > 0.25:
			bad_ground += 1
			print("WORLD AUDIT glorieta suelo %.2f m en %s type=%s (g=%.2f ry=%.2f)" % [gd, rp, r.type, g, rp.y])
		for road: Dictionary in roads.roads:
			if road.level == RailwayNetworkGenerator.LEVEL:
				continue
			var pts: PackedVector3Array = road.pts
			for end_p in [pts[0], pts[pts.size() - 1]]:
				var d2 := Vector2(end_p.x - rp.x, end_p.z - rp.z).length()
				if absf(d2 - outer) < 4.5:
					checked_joins += 1
					var dy := absf(end_p.y - rp.y)
					max_dy = maxf(max_dy, dy)
					if dy > 0.12:
						bad_join += 1
						print("WORLD AUDIT glorieta desnivel %.2f m en %s (road=%s end=%s size=%d p0=%s pN=%s)" % [dy, rp, road.name, end_p, pts.size(), pts[0], pts[pts.size() - 1]])
	print("WORLD AUDIT glorietas=%d uniones_comprobadas=%d desnivel_max=%.3f m fallos_suelo=%d fallos_union=%d" % [
		roads.roundabouts.size(), checked_joins, max_dy, bad_ground, bad_join])


func _audit_urban_relief() -> void:
	var gen := chunks.gen
	for role in ["village", "town", "metro"]:
		var d: Dictionary = chunks.settlements.info(chunks.settlements.role_cell(role))
		if d.radius <= 0.0:
			continue
		var plan := ProceduralArchitectAI.layout(d)
		var lo := 1.0e9
		var hi := -1.0e9
		var parks := 0
		for b: Dictionary in plan.blocks:
			var hy := gen.height(b.mid.x, b.mid.y)
			lo = minf(lo, hy)
			hi = maxf(hi, hy)
			if bool(b.get("park", false)):
				parks += 1
		print("WORLD AUDIT relieve %s (%s): bloques=%d parques=%d huecos=%d cota_min=%.2f cota_max=%.2f desnivel=%.2f m" % [
			role, d.name, plan.blocks.size(), parks, plan.gaps.size(), lo, hi, hi - lo])


## Metros de calzada que corren encima de otra a la misma cota (lejos de glorietas y uniones).
func _overlap() -> int:
	var roads := chunks.roads
	var total := 0
	var seen := 0
	for id in roads.roads.size():
		var road: Dictionary = roads.roads[id]
		var pts: PackedVector3Array = road.pts
		for i in range(3, pts.size() - 4):
			var a := pts[i]
			var dir_a := (pts[i + 1] - a).normalized()
			for s in roads._hash.get(Vector2i(floori(a.x / 64.0), floori(a.z / 64.0)), []):
				if s[6] <= id or absf(s[0].y - a.y) > 2.0 or absf((s[1] - s[0]).normalized().dot(dir_a)) < 0.9:
					continue
				var q := Geometry2D.get_closest_point_to_segment(Vector2(a.x, a.z), Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z))
				if q.distance_to(Vector2(a.x, a.z)) < 2.5 and not roads._near_node(a):
					total += 8
					if seen < 4:
						seen += 1
						print("WORLD solape %s sobre %s en %s" % [road.name, roads.roads[s[6]].name, a])
					break
	return total


## Lleva al agente a un sitio y espera a que carguen los chunks.
func _go(at: Vector3) -> void:
	var p: PlayerOfficer = main.player
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			chunks.load_now(ChunkManager.key_of(at) + Vector2i(dx, dz))
	var y := chunks.gen.height(at.x, at.z)
	p.global_position = Vector3(at.x, maxf(y, 0.0) + 1.0, at.z)
	p.velocity = Vector3.ZERO
	var t := 0.0
	var c := ChunkManager.key_of(at)
	while t < 25.0:
		await _wait(0.5)
		t += 0.5
		var missing := 0
		for dx in range(-chunks.load_r, chunks.load_r + 1):
			for dz in range(-chunks.load_r, chunks.load_r + 1):
				if not chunks.chunks.has(c + Vector2i(dx, dz)):
					missing += 1
		if missing == 0 and chunks._jobs.is_empty():
			break


func _look(from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true


func _measure(tag: String) -> void:
	await _wait(2.0)
	print("WORLD FPS %s: %d · draw calls %d · objetos %d · caídas=%s" % [tag, Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		main.player.global_position.y < chunks.gen.height(main.player.global_position.x, main.player.global_position.z) - 2.0])


func _sites(list: Array = []) -> void:
	if list.is_empty():
		var sd := chunks.settlements
		list = [["metro", sd.role_cell("metro")], ["ciudad", sd.role_cell("town")], ["pueblo", sd.role_cell("village")], ["isla", sd.role_cell("remote")], ["aislado", sd.role_cell("isolated")]]
	for spec in list:
		var d: Dictionary = chunks.settlements.info(spec[1])
		var p: Vector3 = d.pos
		if spec[0] == "aislado":
			p += Vector3(34, 0, 34)
		print("WORLD %s: %s (%s) pob=%d pos=%s | %s" % [spec[0], d.name, d.type, d.population, p, d.history])
		var r := maxf(float(d.radius), 60.0)
		await _go(p + Vector3(12, 0, 30))
		var cam_d := minf(r * 0.65, 170.0)
		var up := clampf(r * 0.42, 42.0, 135.0)
		_look(p + Vector3(-cam_d * 0.85, up, cam_d * 1.15), p + Vector3(0, 2.0, 0))
		await _measure(spec[0] + " aérea")
		await _shot("a_%s" % spec[0])
		var sx := p.x + 5.0
		var sz := p.z + r * 0.55
		var sy := chunks.gen.surface_height(sx, sz)
		var street := Vector3(sx, sy + 2.2, sz)
		_look(street, Vector3(p.x, chunks.gen.height(p.x, p.z) + (6.0 if d.type == "metro" else 2.5), p.z - 20.0))
		await _wait(0.6)
		await _shot("s_%s" % spec[0])


func _features() -> void:
	var roads := chunks.roads
	var found := {}
	for r in roads.roundabouts:
		if not found.has(r.type) and Vector2(r.pos.x, r.pos.z).length() > 600.0:
			found[r.type] = r.pos
	for k in ["multi", "turbo", "monumental"]:
		if found.has(k):
			var p: Vector3 = found[k]
			await _go(p + Vector3(40, 0, 40))
			_look(p + Vector3(28, 48, 34), p)
			await _wait(0.8)
			await _shot("g_" + k)
	for j in roads.junctions:
		if j.kind == "over" and Vector2(j.pos.x, j.pos.z).length() > 500.0:
			var p: Vector3 = j.pos
			await _go(p + Vector3(40, 0, 40))
			_look(p + Vector3(60, 34, 60), p)
			await _wait(0.8)
			await _shot("f_paso_elevado")
			break
	for tag in ["tunnel", "bridge"]:
		var best: Dictionary = {}
		var best_i := 0
		var best_len := 0
		for road in roads.roads:
			var arr: PackedByteArray = road[tag]
			var run_ := 0
			for i in arr.size():
				run_ = run_ + 1 if arr[i] == 1 else 0
				if run_ > best_len:
					best_len = run_
					best = road
					best_i = i - run_ + 1
		if best.is_empty():
			print("WORLD %s: ninguno en la zona planificada" % tag)
			continue
		var pts: PackedVector3Array = best.pts
		var a := pts[maxi(0, best_i - 4)]
		var b := pts[mini(pts.size() - 1, best_i + 3)]
		print("WORLD %s: %d m en %s (%s)" % [tag, best_len * 8, pts[best_i], best.name])
		await _go(a)
		if tag == "tunnel":
			_look(a + Vector3(0, 3.0, 0), b + Vector3(0, 2.0, 0))
			await _wait(0.8)
			await _shot("f_tunel_boca")
			var m := pts[best_i + best_len / 2]
			await _go(m)
			_look(m + Vector3(0, 2.5, 0), pts[mini(pts.size() - 1, best_i + best_len / 2 + 3)] + Vector3(0, 2.0, 0))
			await _measure("túnel")
			await _shot("f_tunel_dentro")
		else:
			var mid := pts[best_i + best_len / 2]
			var side := (b - a).normalized().cross(Vector3.UP)
			await _go(mid)
			_look(mid + side * 70.0 + Vector3(0, 22, 0), mid)
			await _wait(0.8)
			await _shot("f_puente")


## Ida y vuelta en ferry entre el puerto de origen y la isla remota.
func _ferry_test() -> void:
	var port := Vector3.ZERO
	for s in chunks.gen.sites:
		if s.type == "puerto_deportivo":
			port = s.pos
	var island: Dictionary = chunks.settlements.info(chunks.settlements.role_cell("remote"))
	cam.current = false
	await _go(port + Vector3(0, 0, -4))
	for leg in ["ida", "vuelta"]:
		await _wait(0.6)
		await get_tree().process_frame  # que la pulsación la vea este mismo fotograma
		Input.action_press("interact")
		await _wait(0.1)
		Input.action_release("interact")
		await _wait(4.0)
		var p: Vector3 = main.player.global_position
		var target: Vector3 = island.pos if leg == "ida" else port
		print("WORLD ferry %s: agente en %s, a %.0f m del destino, altura %.2f" % [leg, p, Vector2(p.x - target.x, p.z - target.z).length(), p.y])
		await _shot("v_ferry_" + leg)

func _far_and_fall() -> void:
	var patrol: PatrolVehicle = main.patrol
	for at in [Vector3(25000, 0, 0), Vector3(-25000, 0, 0), Vector3(0, 0, 25000), Vector3(0, 0, -25000), Vector3(60000, 0, 60000), Vector3(-60000, 0, -60000)]:
		# la patrulla aparece sobre terreno sin cargar: no debe caer al vacío
		var y := chunks.gen.height(at.x, at.z)
		patrol.linear_velocity = Vector3.ZERO
		patrol.global_position = Vector3(at.x, y + 1.5, at.z)
		await _go(at + Vector3(5, 0, 5))
		await _wait(2.0)
		var floor_ := chunks.gen.height(patrol.global_position.x, patrol.global_position.z)
		print("WORLD lejos %s bioma=%s: patrulla a %.2f m del suelo, agente a %.2f m, chunks=%d" % [
			at, chunks.gen.biome(at.x, at.z), patrol.global_position.y - floor_,
			main.player.global_position.y - chunks.gen.height(main.player.global_position.x, main.player.global_position.z), chunks.chunks.size()])
		_look(Vector3(at.x - 90, maxf(y, 0.0) + 60, at.z + 90), Vector3(at.x, maxf(y, 0.0), at.z))
		await _wait(0.8)
		await _shot("w_%d" % int(absf(at.x) + absf(at.z)))


func _audit_road_events() -> void:
	var roads := chunks.roads
	var unterminated := 0
	for rid in roads.roads.size():
		var road: Dictionary = roads.roads[rid]
		if int(road.level) == RailwayNetworkGenerator.LEVEL or int(road.level) == 2 or road.name == "Servicio":
			continue
		var pts: PackedVector3Array = road.pts
		var br: PackedByteArray = road.bridge
		var tn: PackedByteArray = road.tunnel
		for end_i in [0, pts.size() - 1]:
			if br[end_i] == 1 or tn[end_i] == 1:
				continue
			if end_i == 0 and String(road.name).begins_with("Avenida"):
				continue
			if end_i == pts.size() - 1 and bool(road.get("site_end", false)):
				continue
			var p := pts[end_i]
			if maxf(absf(p.x), absf(p.z)) < RoadNetworkGenerator.RING - 4.0:
				continue
			var wl := chunks.gen.water_level(p.x, p.z)
			if p.y < wl + 0.65:
				continue
			if not roads._rb_at_flat(p, 10.5).is_empty():
				continue
			var linked := false
			var reach: float = float(road.width) * 0.5 + 10.5
			for s in roads._hash.get(Vector2i(floori(p.x / RoadNetworkGenerator.CELL), floori(p.z / RoadNetworkGenerator.CELL)), []):
				if int(s[6]) == rid or int(s[4]) == RailwayNetworkGenerator.LEVEL:
					continue
				var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z))
				if q.distance_to(Vector2(p.x, p.z)) <= float(s[2]) + reach:
					linked = true
					break
			if not linked:
				unterminated += 1
	var culdesacs := 0
	var cul_sample := Vector3.ZERO
	for r: Dictionary in roads.roundabouts:
		if String(r.type) == "culdesac":
			culdesacs += 1
			if cul_sample == Vector3.ZERO:
				cul_sample = r.pos
	print("WORLD AUDIT extremos_sin_remate=%d culdesacs=%d" % [unterminated, culdesacs])
	var re := get_tree().get_first_node_in_group("road_events") as RoadEventDirector
	if re != null:
		var by_kind := {}
		var picks := {}
		for ev: Dictionary in re.events:
			var k := String(ev.kind)
			by_kind[k] = int(by_kind.get(k, 0)) + 1
			if not picks.has(k):
				picks[k] = ev
		print("WORLD AUDIT eventos_viales=%s" % [by_kind])
		for k in ["accident", "roadworks", "unfinished_road", "building_site"]:
			if picks.has(k):
				var ev: Dictionary = picks[k]
				var ep: Vector3 = ev.pos
				var fwd: Vector3 = ev.fwd
				var side: Vector3 = ev.right
				await _go(ep + side * 6.0)
				await _wait(1.8)
				var look_from := ep - fwd * 18.0 + side * 8.0 + Vector3(0, 7.5 if k == "building_site" else 4.8, 0)
				if k == "building_site":
					look_from = ep + Vector3(-22.0, 14.0, 22.0)
				_look(look_from, ep + Vector3(0, 2.0, 0))
				await _measure("evento_" + k)
				await _shot("ev_" + k)
	if cul_sample != Vector3.ZERO:
		await _go(cul_sample + Vector3(8, 0, 8))
		_look(cul_sample + Vector3(-16, 9.5, 16), cul_sample)
		await _measure("culdesac")
		await _shot("ev_culdesac")


func _audit_ports_and_pueblos() -> void:
	for s: Dictionary in chunks.gen.sites:
		if s.type in ["puerto_deportivo", "puerto_comercial", "astillero", "paseo", "pueblo_montana", "pueblo_agricola"]:
			var p: Vector3 = s.pos
			await _go(p + Vector3(0, 0, -25))
			_look(p + Vector3(-80, 62, -95), p)
			await _wait(0.8)
			await _shot("site_%s_north" % s.id)
			_look(p + Vector3(70, 48, 85), p)
			await _wait(0.5)
			await _shot("site_%s_south" % s.id)
	var vd: Dictionary = chunks.settlements.info(chunks.settlements.role_cell("village"))
	var vp: Vector3 = vd.pos
	await _go(vp)
	_look(vp + Vector3(-110, 85, 110), vp)
	await _wait(0.8)
	await _shot("site_village_top")
	for r: Dictionary in chunks.roads.roads:
		if String(r.name).contains("Puerto") or String(r.name).contains("Valdepiedra") or String(r.name).contains("Villanueva") or String(r.name).contains("Salida") or String(r.name).contains("Ronda de " + String(vd.name)):
			var pts: PackedVector3Array = r.pts
			print("PORT_PUEBLO_ROAD %s (lvl=%d): n=%d p0=%s pEnd=%s br0=%d brEnd=%d" % [
				r.name, r.level, pts.size(), pts[0], pts[pts.size() - 1], r.bridge[0], r.bridge[pts.size() - 1]])


func _audit_parkings() -> void:
	var pk: ParkingDirector = chunks.parking
	if pk == null:
		print("WORLD AUDIT parkings=NONE")
		return
	var by_kind := {}
	var bad_links := 0
	var picks := {}
	for lot: Dictionary in pk.lots:
		var k := String(lot.kind)
		by_kind[k] = int(by_kind.get(k, 0)) + 1
		if not picks.has(k):
			picks[k] = lot
		if Vector2(float(lot.gate.x) - float(lot.road_link.x), float(lot.gate.z) - float(lot.road_link.z)).length() > 85.0:
			bad_links += 1
	print("WORLD AUDIT parkings=%s total=%d bad_links=%d" % [by_kind, pk.lots.size(), bad_links])
	for k in ["open", "closed", "multistorey", "underground"]:
		if picks.has(k):
			var lot: Dictionary = picks[k]
			var lp: Vector3 = lot.pos
			var gp: Vector3 = lot.gate
			var ap := (gp - lp).normalized()
			if ap == Vector3.ZERO:
				ap = Vector3.BACK
			var side := ap.cross(Vector3.UP)
			await _go(lp + ap * (float(lot.d) * 0.5 + 10.0))
			await _wait(1.0)
			var cam_from := gp + ap * 24.0 + side * 14.0 + Vector3(0, 14.0 if k == "multistorey" else 10.0, 0)
			_look(cam_from, lp + Vector3(0, 2.5 if k == "multistorey" else 0.5, 0))
			await _measure("parking_" + k)
			await _shot("pk_" + k)
			if k == "underground":
				# Comprobar que el hueco de la rampa está abierto en la física (raycast por encima de la boca cae a cota < lot.y - 0.5)
				var hole_c := lp + Vector3(float(lot.fwd.x), 0.0, float(lot.fwd.y)) * (float(lot.d) * 0.25)
				var space := (main as Node3D).get_world_3d().direct_space_state
				var q := PhysicsRayQueryParameters3D.create(Vector3(hole_c.x, lp.y + 8.0, hole_c.z), Vector3(hole_c.x, lp.y - 10.0, hole_c.z))
				var res: Dictionary = space.intersect_ray(q)
				var ry := (res.position as Vector3).y if not res.is_empty() else -999.0
				print("WORLD AUDIT underground_hole_ray=%s (surface=%.2f hit_y=%.2f)" % [res.is_empty() or ry < lp.y - 0.3, lp.y, ry])


func _audit_vehicles_b2() -> void:
	main.player.visible = true
	main.player.first_person = false
	main.player._apply_view()
	main.weather._next_change = 1.0e9
	main.weather.set_state(0, true)
	for c in get_tree().get_nodes_in_group("traffic_cars"):
		c.queue_free()

	var stage := Node3D.new()
	stage.name = "B2_PreviewStage"
	main.add_child(stage)
	var base := Vector3(-40.0, 0.035, 110.0)
	var emerg_scenes := [
		["Moto_Police", "res://scenes/vehicles/Moto_Police.tscn"],
		["Patrol_CNP", "res://scenes/vehicles/Patrol_CNP.tscn"],
		["Patrol_GC", "res://scenes/vehicles/Patrol_GC.tscn"],
		["SUV_Seprona", "res://scenes/vehicles/SUV_Seprona.tscn"],
		["Ambulance_UVI", "res://scenes/vehicles/Ambulance_UVI.tscn"],
		["Van_UIP", "res://scenes/vehicles/Van_UIP.tscn"],
		["Firetruck_BUP", "res://scenes/vehicles/Firetruck_BUP.tscn"],
	]
	var emerg_nodes := {}
	for i in emerg_scenes.size():
		var sc := load(emerg_scenes[i][1]) as PackedScene
		var pv := sc.instantiate() as PatrolVehicle
		pv.position = base + Vector3(i * 3.8, 0.05, 0.0)
		pv.rotation.y = PI * 0.18
		stage.add_child(pv)
		pv.lights_on = false
		pv.toggle_lights()
		if pv.els != null:
			pv.els.set_mode(1)
		emerg_nodes[emerg_scenes[i][0]] = pv
	await _wait(1.6)
	var stand_npc := CharacterModel.new()
	stand_npc.apply(CharacterModel.default_profile("Male"), "uniform", 0)
	stand_npc.position = base + Vector3(2.2, 0.0, -2.1)
	stand_npc.rotation.y = PI * 0.82
	stage.add_child(stand_npc)
	# Espera a que desaparezca el aviso inicial para encuadre limpio y vista frontal 3/4 sin obstáculos!
	await _wait(1.8)
	_look(base + Vector3(-5.5, 3.3, -9.2), base + Vector3(11.4, 1.0, 0.0))
	await _wait(0.6)
	await _shot("b2_emerg_lineup")

	# 2) Flota civil completa vista frontal 3/4 sobre el asfalto (sin marquesinas delante)
	var civ_base := Vector3(22.0, 0.035, 110.0)
	var civ_kinds := ["compact", "sedan", "suv", "van", "truck"]
	var civ_cols := [Color("#b3262b"), Color("#8e949d"), Color("#2c4f9e"), Color("#eceef0"), Color("#34445a")]
	for i in civ_kinds.size():
		var tc := TrafficCar.new()
		tc.build(civ_cols[i], "", civ_kinds[i])
		tc.position = civ_base + Vector3(i * 3.8, 0.0, 0.0)
		tc.rotation.y = PI * 0.18
		tc.state = TrafficCar.State.STOPPED
		tc.has_driver = true
		tc.person = GameState.make_person({"sex": "M"})
		stage.add_child(tc)
		tc.ensure_driver()
	await _wait(0.6)
	_look(civ_base + Vector3(-4.8, 3.1, -8.5), civ_base + Vector3(7.6, 0.9, 0.0))
	await _wait(0.5)
	await _shot("b2_civ_lineup")

	# 3) Patrol_CNP primer plano con piloto sentado, puerta izquierda abierta, capó abierto y compañero uniformado
	var patrol_hero := emerg_nodes["Patrol_CNP"] as PatrolVehicle
	if patrol_hero.els != null:
		patrol_hero.els.set_mode(0)
	main.player.global_position = patrol_hero.global_transform * Vector3(-2.0, 0.1, 0.5)
	await main.player.try_enter(patrol_hero)
	patrol_hero.set_part_open("Door_FR", true)
	patrol_hero.set_part_open("Hood", true)
	patrol_hero.set_part_open("Trunk", true)
	var sp := patrol_hero.global_transform * Vector3(-1.95, 0.0, -0.55)
	sp.y = 0.032
	stand_npc.global_position = sp
	stand_npc.global_rotation = Vector3(0.0, patrol_hero.global_rotation.y - 2.35, 0.0)
	await _wait(0.9)
	_look(patrol_hero.global_transform * Vector3(-2.9, 1.48, -3.1), patrol_hero.global_transform * Vector3(0.0, 0.90, -0.1))
	await _wait(0.4)
	await _shot("b2_patrol_seated_open")

	_look(patrol_hero.global_transform * Vector3(1.18, 1.38, -0.35), patrol_hero.global_transform * Vector3(-0.35, 0.96, -0.42))
	await _wait(0.4)
	await _shot("b2_interior_cockpit")
	await main.player.try_exit()
	await _wait(0.5)

	# 4) Moto policial con motorista sentado encima
	var moto := emerg_nodes["Moto_Police"] as PatrolVehicle
	if moto.els != null:
		moto.els.set_mode(0)
	main.player.global_position = moto.global_transform * Vector3(-1.3, 0.1, 0.0)
	await main.player.try_enter(moto)
	await _wait(0.5)
	_look(moto.global_transform * Vector3(-2.0, 1.32, -1.9), moto.global_transform * Vector3(0.0, 0.86, 0.0))
	await _wait(0.4)
	await _shot("b2_moto_rider")
	await main.player.try_exit()
	await _wait(0.4)

	# 5) Ambulancia UVI abierta por detrás mostrando camilla, monitor ECG y botella O2
	var amb := emerg_nodes["Ambulance_UVI"] as PatrolVehicle
	if amb.els != null:
		amb.els.set_mode(0)
	amb.set_part_open("Trunk", true)
	await _wait(0.9)
	_look(amb.global_transform * Vector3(-0.52, 1.50, 4.95), amb.global_transform * Vector3(-0.08, 1.12, 0.35))
	await _wait(0.4)
	await _shot("b2_ambulance_interior")

	# 6) Test real de deformación por colisiones
	var dmg_car := emerg_nodes["Patrol_GC"] as PatrolVehicle
	if dmg_car.els != null:
		dmg_car.els.set_mode(0)
	dmg_car.lights_on = false
	dmg_car.toggle_lights()
	var hit_fl := dmg_car.global_transform * Vector3(-0.68, 0.68, -2.30)
	var hit_dir := dmg_car.global_transform.basis.z
	dmg_car.apply_impact(hit_fl, hit_dir, 14.0)
	await _wait(0.25)
	dmg_car.apply_impact(hit_fl + Vector3(0.1, 0.2, 0.0), hit_dir, 19.5)
	await _wait(1.0)
	var dsum := dmg_car.damage.summary()
	print("B2_DAMAGE_AUDIT summary=%s lights_energy=[%.1f, %.1f]" % [dsum, dmg_car._head_lights[0].light_energy, dmg_car._head_lights[1].light_energy])
	_look(dmg_car.global_transform * Vector3(-2.6, 1.45, -3.6), dmg_car.global_transform * Vector3(-0.15, 0.68, -1.6))
	await _wait(0.6)
	await _shot("b2_vehicle_damage")

	# 7) Parking de varias plantas en San Lorenzo (con coches curvos Parked_0..3.glb)
	for l in chunks.parking.lots:
		if String(l.kind) == "multistorey":
			var lp: Vector3 = l.pos
			await _go(lp + Vector3(20.0, 0.0, 22.0))
			_look(lp + Vector3(22.0, 14.5, 24.0), lp + Vector3(0.0, 3.0, 0.0))
			await _wait(0.8)
			await _shot("b2_parked_multistorey")
			break
	stage.queue_free()
