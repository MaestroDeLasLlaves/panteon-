extends Node3D
## Punto de entrada: selector de cuerpo (Policía Nacional / Guardia Civil) y arranque de la partida.

var world: WorldBuilder
var player: PlayerOfficer
var patrol: PatrolVehicle
var weather: AtmosphereSystem
var traffic: TrafficAI
var stops: TrafficStopManager
var callouts: CalloutManager
var hud: HUDMain
var mdt: MDTSystem
var docs: DocumentViewer
var _selector: CanvasLayer


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--autostart"):
		start_game(1 if args.has("gc") else 0)
		if args.has("--selftest"):
			_selftest()
		if args.has("--shots"):
			_shots(args)
		if args.has("--wheeltest"):
			_wheeltest()
		if args.has("--flowtest"):
			_flowtest()
		return
	_build_selector()


func _build_selector() -> void:
	_selector = CanvasLayer.new()
	_selector.layer = 50
	add_child(_selector)
	GameState.open_ui()
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.05, 0.09, 0.97)
	_selector.add_child(bg)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_selector.add_child(middle)
	var card := UIKit.panel(Color(0.05, 0.08, 0.13, 0.96), Color(0.0, 0.53, 1.0, 0.5))
	middle.add_child(card)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 18)
	card.add_child(pad)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(620, 0)
	box.add_theme_constant_override("separation", 12)
	pad.add_child(box)
	box.add_child(UIKit.label("SIMULADOR POLICIAL ESPAÑA", 38, Color("#e8f3ff")))
	box.add_child(UIKit.label("Patrulla · Paradas de tráfico · MDT · Avisos 091 / 062", 18, UIKit.MUTED))
	box.add_child(UIKit.label("Elige tu cuerpo:", 20, UIKit.WARN))
	var b1 := UIKit.button("POLICÍA NACIONAL (CNP) — Zeta, sala 091", 22)
	b1.custom_minimum_size = Vector2(0, 62)
	b1.add_theme_stylebox_override("normal", UIKit.style(Color("#0B1E3D"), Color("#0055A4"), 6, 2))
	b1.pressed.connect(func(): start_game(0))
	box.add_child(b1)
	var b2 := UIKit.button("GUARDIA CIVIL (GC) — Patrulla de Tráfico, sala 062", 22)
	b2.custom_minimum_size = Vector2(0, 62)
	b2.add_theme_stylebox_override("normal", UIKit.style(Color("#0F3D24"), Color("#C4D600"), 6, 2))
	b2.pressed.connect(func(): start_game(1))
	box.add_child(b2)
	var b3 := UIKit.button("CREAR / EDITAR PERSONAJE", 20)
	b3.custom_minimum_size = Vector2(0, 48)
	b3.pressed.connect(func(): add_child(CharacterCreator.new()))
	box.add_child(b3)
	var help := UIKit.rich(15)
	help.custom_minimum_size = Vector2(600, 220)
	help.text = "[b]Controles[/b]\nWASD mover · Shift correr · Ratón mirar · V cambiar 1ª/3ª persona\nE abrir/cerrar puerta, capó o maletero · F entrar/salir del coche\nQ luces ELS (0-3) · R tono de sirena · X bocina · L faros · Espacio freno de mano\nG sacar conos/V-16 (maletero abierto) · T recoger · C chaleco reflectante\nF2 editar personaje · F3 calidad gráfica · F4 cambiar el tiempo · Tab tablet MDT · Retroceso cerrar documentos · Esc liberar ratón\n\n[b]Parada de tráfico:[/b] circula detrás de un coche con ELS en modo 2 o 3."
	box.add_child(help)


func start_game(c: int) -> void:
	GameState.corp = c
	GameState.generate_world_seed()
	ProceduralArchitectAI.clear_cache()
	if _selector != null:
		_selector.queue_free()
		_selector = null
		GameState.close_ui()
	var scaler := GraphicsScaler.new()
	world = (load("res://scenes/world/Mapa_Pruebas.tscn") as PackedScene).instantiate() as WorldBuilder
	add_child(world)
	var pscene := "res://scenes/vehicles/Patrol_GC.tscn" if c == 1 else "res://scenes/vehicles/Patrol_CNP.tscn"
	patrol = (load(pscene) as PackedScene).instantiate() as PatrolVehicle
	patrol.position = world.spawn_pos
	add_child(patrol)
	player = (load("res://scenes/characters/PlayerOfficer.tscn") as PackedScene).instantiate() as PlayerOfficer
	player.position = world.spawn_pos + Vector3(-2.6, 0.2, 2.4)
	player.yaw = -PI * 0.5
	add_child(player)
	world.chunks.target = player
	world.chunks.interiors.player = player
	traffic = TrafficAI.new()
	add_child(traffic)
	traffic.setup(world, world.ring_path, world.round_path)
	weather = AtmosphereSystem.new()
	add_child(weather)
	weather.setup(world, player, patrol)
	var visual := VisualOverhaul.new()
	add_child(visual)
	visual.setup(world, player)
	var puddles := PuddleSystem.new()
	add_child(puddles)
	puddles.setup(world, player, patrol)
	add_child(scaler)
	stops = TrafficStopManager.new()
	add_child(stops)
	stops.setup(player, patrol, traffic, world, world.station_pos)
	callouts = CalloutManager.new()
	add_child(callouts)
	callouts.setup(world, traffic, player, patrol, stops)
	hud = (load("res://scenes/ui/HUD_Main.tscn") as PackedScene).instantiate() as HUDMain
	add_child(hud)
	hud.setup(player, patrol, world, callouts)
	mdt = MDTSystem.new()
	add_child(mdt)
	mdt.setup(callouts, stops, player)
	var zones := ZoneSystem.new()
	add_child(zones)
	zones.setup(world, player, patrol)
	var social := SocialDirectorAI.new()
	var peds := NPCManager.new()
	add_child(peds)
	add_child(social)
	peds.setup(world, player, stops, social)
	social.setup(world, peds, callouts)
	peds.prewarm()
	var director := SmartTrafficDirectorAI.new()
	add_child(director)
	director.setup(world, traffic, player, patrol, social)
	var road_events := RoadEventDirector.new()
	add_child(road_events)
	road_events.setup(world, player, stops, traffic)
	var trains := TrainController.new()
	add_child(trains)
	trains.setup(world, player)
	docs = DocumentViewer.new()
	add_child(docs)
	GameState.refresh_mouse()
	GameState.say("Bienvenido, agente. Tu patrulla está aparcada frente %s. [F] para subir." % ("al cuartel" if c == 1 else "a la comisaría"), UIKit.OK)


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


func _cabin_shots(dir: String) -> void:
	await get_tree().create_timer(2.0).timeout
	player.first_person = false
	player._apply_view()
	player.global_position = patrol.global_transform * Vector3(-2.2, 0.2, 1.8)
	player.yaw = patrol.global_rotation.y - PI * 0.5
	player.pitch = -0.15
	player.try_enter(patrol)
	for i in 6:
		await get_tree().create_timer(0.7 if i < 5 else 1.5).timeout
		await _shot(dir + "/e%d.png" % i)
	print("ENTER vehicle=%s busy=%s" % [player.vehicle != null, player.busy])
	player.try_exit()
	for i in 4:
		await get_tree().create_timer(0.9).timeout
		await _shot(dir + "/x%d.png" % i)
	await get_tree().create_timer(1.5).timeout
	print("EXIT vehicle=%s busy=%s pos=%s" % [player.vehicle != null, player.busy, player.global_position])
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.current = true
	add_child(cam)
	player.visible = false
	patrol.set_part_open("Door_FL", true)
	patrol.set_part_open("Door_FR", true)
	var views := [
		["c1_side_in", Vector3(-3.0, 2.2, 0.8), Vector3(0, 0.8, 0.3)],
		["c2_top", Vector3(0.0, 4.2, 1.4), Vector3(0, 0.6, 0.2)],
		["c3_front_in", Vector3(0.0, 1.3, 2.0), Vector3(0, 0.8, -0.6)],
		["c4_rear_in", Vector3(0.0, 1.35, -0.2), Vector3(0, 0.8, 1.6)],
		["c5_driver_eye", Vector3(-0.40, 1.30, 0.10), Vector3(-0.40, 0.9, -1.0)],
	]
	await get_tree().create_timer(1.2).timeout
	for v in views:
		cam.global_transform = Transform3D(Basis(), patrol.global_transform * (v[1] as Vector3))
		cam.look_at(patrol.global_transform * (v[2] as Vector3), Vector3.UP)
		await get_tree().create_timer(0.3).timeout
		await _shot(dir + "/" + v[0] + ".png")
	get_tree().quit()


func _shots(args: PackedStringArray) -> void:
	var dir := "."
	for a in args:
		if a.begins_with("out="):
			dir = a.substr(4)
	if args.has("--world"):
		await _world_shots(dir)
		return
	if args.has("--swimfp"):
		player.first_person = true
		player._apply_view()
		player.global_position = Vector3(-33.0, 0.2, 66.0)
		player.yaw = PI * 0.5
		player.pitch = -0.25
		await get_tree().create_timer(1.5).timeout
		await _shot(dir + "/s_float.png")
		Input.action_press("move_forward")
		await get_tree().create_timer(0.8).timeout
		await _shot(dir + "/s_swim.png")
		Input.action_release("move_forward")
		# subir un escalon de 0,3 m sin saltar (plataforma aislada en el aire)
		for spec in [[Vector3(10, 0.4, 16), Vector3(-60, 29.8, 100)], [Vector3(3, 0.3, 3), Vector3(-60, 30.15, 96)]]:
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = spec[0]
			cs.shape = box
			body.add_child(cs)
			add_child(body)
			body.global_position = spec[1]
		player.global_position = Vector3(-60, 30.05, 100)
		player.velocity = Vector3.ZERO
		player.yaw = 0.0
		await get_tree().create_timer(0.8).timeout
		print("WATER step start %s floor=%s swim=%s busy=%s" % [player.global_position, player.is_on_floor(), player.swimming, player.busy])
		Input.action_press("move_forward")
		await get_tree().create_timer(1.6).timeout
		Input.action_release("move_forward")
		var hits := []
		for i in player.get_slide_collision_count():
			var c := player.get_slide_collision(i)
			hits.append([(c.get_collider() as Node).name, c.get_normal()])
		print("WATER step y=%.2f z=%.2f (esperado y=30.30) hits=%s" % [player.global_position.y, player.global_position.z, hits])
		get_tree().quit()
		return
	if args.has("--audit"):
		var audit: Node = load("res://scripts/dev/AuditTest.gd").new()
		add_child(audit)
		audit.run(self, dir)
		return
	if args.has("--vida"):
		var vida: Node = load("res://scripts/dev/VidaTest.gd").new()
		add_child(vida)
		vida.run(self, dir)
		return
	if args.has("--vis"):
		var vis: Node = load("res://scripts/dev/VisualTest.gd").new()
		add_child(vis)
		vis.run(self, dir)
		return
	if args.has("--b1"):
		var test: Node = load("res://scripts/dev/Block1Test.gd").new()
		add_child(test)
		test.run(self, dir)
		return
	if args.has("--drive"):
		await _drive_test(dir)
		return
	if args.has("--chars"):
		await _char_shots(dir)
		return
	if args.has("--fp"):
		await get_tree().create_timer(1.5).timeout
		if args.has("female"):
			var fp := CharacterModel.default_profile("Female")
			fp.cap = true
			player.apply_profile(fp)
			await get_tree().create_timer(0.3).timeout
		player.first_person = true
		player._apply_view()
		player.global_position = Vector3(-30, 0.2, 60)
		player.yaw = 0.0
		var ws2 := player.weapons
		for step in [["f0_idle", -1, false, -0.55], ["f1_pistol", 0, true, -0.08], ["f2_smg", 3, true, -0.08], ["f3_shotgun_ready", 4, false, -0.45], ["f4_baton", 2, false, -0.15], ["f5_taser", 1, true, -0.08]]:
			ws2.holster(true)
			if int(step[1]) >= 0:
				ws2.draw(int(step[1]))
			ws2.aiming = bool(step[2])
			player.pitch = float(step[3])
			await get_tree().create_timer(0.8).timeout
			await _shot(dir + "/%s.png" % step[0])
		ws2.holster(true)
		player.pitch = -0.1
		player.first_person = false
		player._apply_view()
		player.global_position = patrol.global_transform * Vector3(-2.2, 0.2, 1.8)
		player.try_enter(patrol)
		await get_tree().create_timer(6.0).timeout
		player.first_person = true
		player._apply_view()
		player.pitch = -0.3
		player.yaw = patrol.global_rotation.y
		await get_tree().create_timer(0.6).timeout
		await _shot(dir + "/f8_drive.png")
		player.try_exit()
		await get_tree().create_timer(4.0).timeout
		player.pitch = -0.1
		player.first_person = false
		player._apply_view()
		player.global_position = Vector3(-30, 0.2, 60)
		player.set_crouch(true)
		await get_tree().create_timer(0.8).timeout
		await _shot(dir + "/f6_crouch.png")
		player.set_crouch(false)
		player.velocity.y = player.JUMP_SPEED
		player._air_t = 0.001
		player._cur_anim = ""
		player.play_anim("Jump")
		await get_tree().create_timer(0.25).timeout
		await _shot(dir + "/f7_jump.png")
		get_tree().quit()
		return
	if args.has("--arms"):
		await get_tree().create_timer(1.5).timeout
		var cam := Camera3D.new()
		cam.fov = 50.0
		add_child(cam)
		cam.current = true
		player.first_person = false
		player._apply_view()
		player.global_position = Vector3(-60, 0.2, 100)
		player.model.rotation.y = 0.0
		player.yaw = 0.0
		var ws := player.weapons
		var views := [["front", Vector3(0.9, 1.35, -2.6)], ["side", Vector3(2.6, 1.3, 0.0)]]
		for i in 5:
			ws.draw(i)
			ws.aiming = true
			await get_tree().create_timer(0.8).timeout
			for v in views:
				cam.global_position = player.global_position + (v[1] as Vector3)
				cam.look_at(player.global_position + Vector3(0, 1.25, -0.3), Vector3.UP)
				await get_tree().create_timer(0.15).timeout
				await _shot("%s/a%d_%s.png" % [dir, i, v[0]])
			ws.draw(i)
		get_tree().quit()
		return
	if args.has("--weapons"):
		await get_tree().create_timer(1.5).timeout
		var cam := Camera3D.new()
		cam.fov = 40.0
		add_child(cam)
		cam.current = true
		player.visible = false
		var names := ["Pistol_HK_USP", "Taser_X26", "Baton_Extensible", "SMG_HK_MP5", "Shotgun_Pump_12", "Radio_Motorola", "Handcuffs_Steel"]
		var base := Vector3(0, 30, 0)
		var holder := Node3D.new()
		holder.position = base
		add_child(holder)
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-35, 30, 0)
		holder.add_child(light)
		var wi := 0
		for n in names:
			var m := (load("res://assets/models/weapons/%s.glb" % n) as PackedScene).instantiate() as Node3D
			holder.add_child(m)
			m.rotation.y = PI * 0.5   # cañón hacia la izquierda de la imagen
			m.position = Vector3(0, -float(wi) * 0.34 + 0.9, 0)
			wi += 1
		cam.global_position = base + Vector3(0, 0, 3.4)
		cam.look_at(base + Vector3(0, -0.1, 0), Vector3.UP)
		await get_tree().create_timer(0.5).timeout
		await _shot(dir + "/g1_weapons.png")
		get_tree().quit()
		return
	if args.has("--streets"):
		await get_tree().create_timer(2.0).timeout
		var cam := Camera3D.new()
		cam.fov = 70.0
		cam.far = 900.0
		add_child(cam)
		cam.current = true
		player.visible = false
		var views := [
			["w1_roundabout", Vector3(30, 22, 36), Vector3(0, 0, 0)],
			["w2_arm_east", Vector3(40, 3.2, 7), Vector3(80, 0, -2)],
			["w3_ring_corner", Vector3(70, 14, -60), Vector3(110, 0, -105)],
			["w4_ring_east", Vector3(122, 2.2, 40), Vector3(116, 0.5, -10)],
			["w5_junction", Vector3(80, 10, 18), Vector3(105, 0, 0)],
			["w6_station", Vector3(-4, 4, 60), Vector3(-26, 2, 46)],
			["w7_arm_south", Vector3(6, 2.2, 36), Vector3(-1, 0.5, 90)],
		]
		for v in views:
			cam.global_position = v[1]
			cam.look_at(v[2], Vector3.UP)
			await get_tree().create_timer(0.5).timeout
			await _shot(dir + "/" + v[0] + ".png")
		get_tree().quit()
		return
	if args.has("--cabin"):
		_cabin_shots(dir)
		return
	await get_tree().create_timer(2.5).timeout
	player.first_person = false
	player._apply_view()
	player.yaw = -PI * 0.5 - 0.5
	player.pitch = -0.2
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/s1_third_person.png")
	patrol.els.set_mode(3)
	patrol.set_part_open("Door_FL", true)
	patrol.set_part_open("Trunk", true)
	await get_tree().create_timer(1.6).timeout
	await _shot(dir + "/s2_doors_els.png")
	player.first_person = true
	player._apply_view()
	player.yaw = -PI * 0.5
	player.pitch = 0.0
	await get_tree().create_timer(0.4).timeout
	await _shot(dir + "/s3_first_person.png")
	player.try_enter(patrol)
	await get_tree().create_timer(2.0).timeout
	player.first_person = false
	player._apply_view()
	Input.action_press("move_forward")
	await get_tree().create_timer(5.0).timeout
	await _shot(dir + "/s4_driving.png")
	Input.action_release("move_forward")
	player.first_person = true
	player._apply_view()
	await get_tree().create_timer(0.5).timeout
	await _shot(dir + "/s5_cockpit.png")
	get_tree().quit()


func _wheel_report(tag: String) -> void:
	var s := "WHEEL %s kmh=%.1f z=%.1f body_y=%.3f pitch=%.1f roll=%.1f |" % [tag, patrol.speed_kmh(), patrol.global_position.z, patrol.global_position.y, rad_to_deg(patrol.global_rotation.x), rad_to_deg(patrol.global_rotation.z)]
	for k in ["FL", "FR", "RL", "RR"]:
		var vw := patrol.get_node("VW_" + k) as VehicleWheel3D
		var low := 1e9
		for m in vw.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var bb: AABB = mi.global_transform * mi.get_aabb()
			low = minf(low, bb.position.y)
		s += " %s[y=%.2f bottom=%.2f contact=%s susp=%.2f rpm=%.0f]" % [k, vw.global_position.y, low, vw.is_in_contact(), vw.get_skidinfo(), vw.get_rpm()]
	print(s)


func _wheeltest() -> void:
	await get_tree().create_timer(3.0).timeout
	_wheel_report("rest")
	player.try_enter(patrol)
	await get_tree().create_timer(5.0).timeout
	Input.action_press("move_forward")
	await get_tree().create_timer(3.0).timeout
	_wheel_report("accel")
	Input.action_press("move_left")
	await get_tree().create_timer(1.5).timeout
	_wheel_report("turn")
	Input.action_release("move_left")
	Input.action_release("move_forward")
	Input.action_press("move_back")
	await get_tree().create_timer(1.5).timeout
	_wheel_report("brake")
	get_tree().quit()


func _flowtest() -> void:
	var out := func(msg: String): print("FLOW ", msg)
	await get_tree().create_timer(1.5).timeout
	# 1) parada de tráfico completa sobre un coche IA
	for c in traffic.cars():
		out.call("  car %s pos=%s parent=%s spd=%.1f" % [c.name, (c as Node3D).global_position, c.get_parent().name, c.speed])
	var car := traffic.cars()[0] as TrafficCar
	car.person.requisitoria = ""
	out.call("car0 pos=%s idx=%d path=%d cruise=%.1f state=%d" % [car.global_position, car.idx, car.path.size(), car.cruise, car.state])
	stops.start_stop_on(car)
	for i in 4:
		await get_tree().create_timer(3.5).timeout
		out.call("  t=%d pos=%s speed=%.1f lane=%.2f state=%d" % [i, car.global_position, car.speed, car.lane_offset, car.state])
	out.call("car state=%d (2=STOPPED) subject=%s" % [car.state, not stops.subject.is_empty()])
	player.global_position = car.global_transform * Vector3(-2.0, 0.1, 0.2)
	await get_tree().create_timer(0.5).timeout
	out.call("contact=%s prompt=%s dist=%.2f win=%s player=%s pv=%s busy=%s" % [stops.contact_active, GameState.current_prompt, player.global_position.distance_to(stops._window_pos()), stops._window_pos(), player.global_position, player.vehicle, stops._busy])
	stops._open_menu()
	for a in ["dni", "permiso", "circulacion", "seguro", "alcohol", "drogas", "bajar", "cachear", "maletero"]:
		stops._do(a)
		out.call("action %s -> %s" % [a, stops._result.text.replace("\n", " | ").substr(0, 90)])
	out.call("npc_out=%s" % [stops.subject.get("npc") != null])
	stops._apply_fine(GameState.FINES[0])
	out.call("fines_total=%d points_left=%d" % [GameState.fines_total, stops.subject.person.points])
	patrol.global_position = player.global_position + Vector3(0, 0.3, 4.0)
	stops._arrest()
	await get_tree().create_timer(8.0).timeout
	out.call("arrests=%d rear_right=%s" % [GameState.arrests, patrol.occupants.get("rear_right") != null])
	# 2) entrega en comisaría
	patrol.global_position = world.station_pos + Vector3(10, 0.3, 0)
	patrol.linear_velocity = Vector3.ZERO
	await get_tree().create_timer(1.5).timeout
	out.call("after dropoff rear_right=%s score=%d" % [patrol.occupants.get("rear_right") != null, GameState.score])
	# 3) persecución: coche robado
	callouts._start("robado")
	await get_tree().create_timer(1.0).timeout
	var thief := callouts.active.car as TrafficCar
	patrol.global_position = thief.global_position + Vector3(0, 0.3, 8.0)
	patrol.global_rotation = thief.global_rotation
	patrol.els.set_mode(3)
	player.vehicle = patrol
	await get_tree().create_timer(6.0).timeout
	out.call("thief state=%d (3=FLEEING,2=STOPPED)" % thief.state)
	# 4) accidente: balizado + ambulancia
	player.vehicle = null
	callouts._finish(false, "test")
	callouts._start("accidente")
	var pos: Vector3 = callouts.active.pos
	for i in 2:
		var it := VehicleInteraction.make_item("cones")
		it.position = pos + Vector3(i * 2, 0, 3)
		add_child(it)
	callouts.request_support("ambulancia", pos)
	for s in 16:
		await get_tree().create_timer(5.0).timeout
		var amb = callouts._support.get("ambulancia")
		if amb != null and is_instance_valid(amb):
			out.call("amb t=%d pos=%s spd=%.1f dist=%.1f state=%d" % [(s + 1) * 5, amb.global_position, amb.speed, amb.global_position.distance_to(amb.support_target), amb.state])
		if String(callouts.active.get("objective", "")).contains("en el lugar"):
			break
	out.call("accident objective: " + String(callouts.active.get("objective", "none")))
	get_tree().quit()


func _selftest() -> void:
	var out := func(msg: String): print("SELFTEST ", msg)
	await get_tree().create_timer(2.0).timeout
	out.call("cars=%d lights=%d patrol_y=%.2f" % [get_tree().get_nodes_in_group("traffic_cars").size(), get_tree().get_nodes_in_group("traffic_lights").size(), patrol.global_position.y])
	player.try_enter(patrol)
	await get_tree().create_timer(6.0).timeout
	out.call("entered=%s human_driven=%s" % [player.vehicle != null, patrol.human_driven])
	Input.action_press("move_forward")
	patrol.els.set_mode(3)
	await get_tree().create_timer(6.0).timeout
	out.call("speed=%.1f km/h pos=%s siren=%s" % [patrol.speed_kmh(), patrol.global_position, patrol.siren.siren_on])
	Input.action_release("move_forward")
	for t in CalloutManager.TYPES:
		if not callouts.active.is_empty():
			callouts._finish(false, "test")
		callouts._start(t)
		await get_tree().create_timer(1.0).timeout
		out.call("callout %s -> %s | gps=%d pts" % [t, callouts.active.get("title", "NONE"), callouts.gps_route.size()])
	out.call("support: " + callouts.request_support("ambulancia", patrol.global_position))
	var cand := traffic.cars()[0] as TrafficCar
	stops.start_stop_on(cand)
	await get_tree().create_timer(12.0).timeout
	out.call("stop state=%d speed=%.2f subject=%s" % [cand.state, cand.speed, not stops.subject.is_empty()])
	player.try_exit()
	await get_tree().create_timer(5.0).timeout
	out.call("exited=%s" % [player.vehicle == null])
	get_tree().quit()


func _char_shots(dir: String) -> void:
	await get_tree().create_timer(1.5).timeout
	var cc := CharacterCreator.new()
	add_child(cc)
	for step in [["k1_body", 0, "Male"], ["k2_face", 1, "Male"], ["k3_hair", 2, "Female"], ["k4_marks", 3, "Female"], ["k5_clothes", 4, "Female"]]:
		cc._set_sex(step[2])
		await get_tree().process_frame
		cc._tabs.current_tab = step[1]
		await get_tree().create_timer(1.6).timeout
		await _shot(dir + "/%s.png" % step[0])
	cc.profile.outfit = "swim"
	cc.profile.morphs = {"Chest_Size": 1.0, "Glutes_Size": 1.0, "Hips": 0.7, "Waist": -0.6}
	cc.profile.overlays = {"tattoo_arms": true, "tattoo_torso": true, "freckles": true}
	cc._refresh_model()
	cc._tabs.current_tab = 0
	cc._turn = PI
	await get_tree().create_timer(1.6).timeout
	await _shot(dir + "/k6_back.png")
	# retratos: peinados, barbas y gorra en primer plano
	var looks := [["h1_fade", "Male", "fade", "stubble", false], ["h2_full", "Male", "textured", "full", false], ["h3_cap", "Male", "part", "goatee", true],
		["h4_curly", "Male", "curly", "mustache", false], ["h5_bob", "Female", "bob_long", "none", false], ["h6_pony", "Female", "ponytail", "none", false],
		["h7_bun", "Female", "bun", "none", true], ["h8_shaved", "Male", "shaved", "none", false]]
	for l in looks:
		cc._set_sex(l[1])
		cc.profile.outfit = "uniform"
		cc.profile.hair = l[2]
		cc.profile.beard = l[3]
		cc.profile.cap = l[4]
		cc._refresh_model()
		cc._tabs.current_tab = 1
		cc._turn = 0.0 if String(l[0]) in ["h1_fade", "h5_bob", "h3_cap"] else 0.75
		cc._focus("face")
		await get_tree().create_timer(1.3).timeout
		await _shot(dir + "/%s.png" % l[0])
	var outfits := [["o1_hoodie", "Male", "hoodie", "jeans", "plain"], ["o2_shirt", "Male", "shirt", "shorts", "checks"],
		["o3_dress", "Female", "dress", "jeans", "plain"], ["o4_skirt", "Female", "tee", "skirt", "stripes"], ["o5_jacket", "Female", "jacket", "chinos", "camo"]]
	for o in outfits:
		cc._set_sex(o[1])
		cc.profile.outfit = "civil"
		cc.profile.top = o[2]
		cc.profile.bottom = o[3]
		cc.profile.pattern = o[4]
		cc.profile.shoe = "sneakers"
		cc._refresh_model()
		cc._tabs.current_tab = 4
		cc._turn = 0.45
		cc._focus("body")
		await get_tree().create_timer(1.4).timeout
		await _shot(dir + "/%s.png" % o[0])
	cc._close(false)
	await get_tree().process_frame
	# civiles
	var cam := Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	for i in 6:
		var n := CharacterModel.npc({"sex": "F" if i % 2 == 0 else "M"})
		add_child(n)
		n.global_position = Vector3(-60.0 + i * 0.85, 0.02, 100.0)
		n.rotation.y = 0.0
		n.anim.play("Idle")
	cam.position = Vector3(-57.9, 1.5, 95.2)
	cam.look_at(Vector3(-57.9, 0.95, 100.0))
	cam.current = true
	await get_tree().create_timer(0.8).timeout
	await _shot(dir + "/n1_civils.png")
	# piscina: vadeo y nado
	player.first_person = false
	player._apply_view()
	for step in [["p1_wade", Vector3(-26.8, 1.0, 66.0), ""], ["p2_float", Vector3(-35.0, 0.3, 66.0), ""], ["p3_swim", Vector3(-33.0, 0.2, 66.0), "move_left"]]:
		player.global_position = step[1]
		player.velocity = Vector3.ZERO
		player.yaw = 0.0
		if step[2] != "":
			Input.action_press(step[2])
		await get_tree().create_timer(1.1).timeout
		cam.position = player.global_position + Vector3(1.2, 2.6, 3.0)
		cam.look_at(player.global_position + Vector3(0, 1.0, 0))
		cam.current = true
		await get_tree().process_frame
		await _shot(dir + "/%s.png" % step[0])
		print("WATER %s swim=%s anim=%s y=%.2f" % [step[0], player.swimming, player._cur_anim, player.global_position.y])
		if step[2] != "":
			Input.action_release(step[2])
	get_tree().quit()

func _world_shots(dir: String) -> void:
	await get_tree().create_timer(1.5).timeout
	var chunks := world.chunks
	var cam := Camera3D.new()
	cam.fov = 65.0
	cam.far = 900.0
	add_child(cam)
	for s in chunks.gen.sites:
		if not s.type in ["puerto_comercial", "puerto_deportivo", "pueblo_montana", "presa", "pueblo_agricola", "poligono", "solar", "eolico", "cantera", "gasolinera"]:
			continue
		if FileAccess.file_exists(dir + "/w_%s.png" % s.type):
			continue
		var p: Vector3 = s.pos
		player.global_position = p + Vector3(0, 3.0, 0)
		player.velocity = Vector3.ZERO
		for i in 30:
			await get_tree().process_frame
		var back := Basis(Vector3.UP, 0.0 if s.coastal or s.type == "presa" else float(s.yaw)) * Vector3(30, 34, float(s.radius) * 1.15)
		if s.coastal:
			back = Vector3(55, 40, 95)
		cam.global_position = p + back
		cam.look_at(p + Vector3(0, 2, 0))
		cam.current = true
		await get_tree().create_timer(2.2).timeout
		await _shot(dir + "/w_%s.png" % s.type)
		print("WORLD shot %s chunks=%d hidden=%d fps=%d" % [s.type, chunks.chunks.size(), chunks.streaming.hidden_chunks, Engine.get_frames_per_second()])
	# recorrido del jugador a pie sobre un recinto y entrada en una casa
	cam.current = false
	player.cam.current = true
	for s in chunks.gen.sites:
		if s.type == "pueblo_agricola":
			player.global_position = s.pos + Vector3(0, 1.0, 0)
	for i in 60:
		await get_tree().process_frame
	var bs: Array = chunks.interiors.buildings.values()
	bs.sort_custom(func(a, b): return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	var house: Building = bs[0]
	player.global_position = house.to_global(house.door_point + Vector3(0, 0.3, 1.3))
	house.door_locked = false
	chunks.interiors._open_door(house)
	player.first_person = false
	player._apply_view()
	player.yaw = house.global_rotation.y
	player.pitch = -0.12
	await get_tree().create_timer(1.5).timeout
	await _shot(dir + "/h_door.png")
	cam.global_position = house.to_global(Vector3(0, 2.6, house.dims.z * 0.5 - 0.5))
	cam.look_at(house.to_global(Vector3(0, 0.6, -house.dims.z * 0.3)))
	cam.fov = 85.0
	cam.current = true
	await get_tree().create_timer(1.0).timeout
	await _shot(dir + "/h_inside.png")
	print("WORLD house=%s interior=%s y=%.2f ground=%.2f" % [house.id, house.interior != null, player.global_position.y, chunks.gen.height(player.global_position.x, player.global_position.z)])
	get_tree().quit()

## Conduce la patrulla por una carretera generada (piloto sencillo) y comprueba suelo y puentes.
func _drive_test(dir: String) -> void:
	await get_tree().create_timer(2.0).timeout
	var chunks := world.chunks
	player.global_position = patrol.global_transform * Vector3(-2.0, 0.2, 0.8)
	player.try_enter(patrol)
	await get_tree().create_timer(6.0).timeout
	var tests := []
	for r in chunks.roads.roads:
		var br: PackedByteArray = r.bridge
		var first := br.find(1)
		if first > 12 and not tests.any(func(x): return x[0] == "puente"):
			tests.append(["puente", r, first - 10])
		if String(r.name) == "Valdepiedra":
			tests.append(["montana", r, int(r.pts.size() * 0.45)])
		if String(r.name) == "A-O":
			tests.append(["autovia", r, 1])
	for test in tests:
		var pts: PackedVector3Array = test[1].pts
		var i: int = test[2]
		var d := pts[i + 1] - pts[i]
		chunks.load_now(ChunkManager.key_of(pts[i]))
		patrol.linear_velocity = Vector3.ZERO
		patrol.angular_velocity = Vector3.ZERO
		patrol.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), pts[i] + Vector3(0, 0.45, 0))
		await get_tree().create_timer(1.0).timeout
		var worst := 0.0
		var t := 0.0
		var shot := false
		Input.action_press("move_forward")
		while t < 9.0:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			var best := i
			for k in range(maxi(0, i - 3), mini(pts.size(), i + 8)):
				if pts[k].distance_squared_to(patrol.global_position) < pts[best].distance_squared_to(patrol.global_position):
					best = k
			i = best
			var aim := pts[mini(pts.size() - 1, i + 2)]
			var local := patrol.to_local(aim)
			Input.action_release("move_left")
			Input.action_release("move_right")
			if local.x < -0.5:
				Input.action_press("move_left")
			elif local.x > 0.5:
				Input.action_press("move_right")
			if patrol.speed_kmh() > 55.0:
				Input.action_release("move_forward")
			else:
				Input.action_press("move_forward")
			var road_y := Geometry3D.get_closest_point_to_segment(patrol.global_position, pts[i], pts[mini(pts.size() - 1, i + 1)]).y
			worst = maxf(worst, absf(patrol.global_position.y - road_y))
			if not shot and t > 4.0:
				shot = true
				await _shot(dir + "/d_%s.png" % test[0])
		Input.action_release("move_forward")
		Input.action_release("move_left")
		Input.action_release("move_right")
		var off := Vector2(patrol.global_position.x - pts[i].x, patrol.global_position.z - pts[i].z).length()
		print("WORLD drive %s idx=%d->%d y=%.2f road=%.2f max_dy=%.2f off=%.1f kmh=%.0f" % [test[0], test[2], i, patrol.global_position.y, pts[i].y, worst, off, patrol.speed_kmh()])
	get_tree().quit()