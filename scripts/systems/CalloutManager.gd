class_name CalloutManager
extends Node
## Generador dinámico de avisos 091/062: controles preventivos de alcoholemia, vehículos robados con persecución,
## reyertas, accidentes con heridos (balizar + pedir sanitarios) y sospechosos con requisitoria judicial.

signal callout_started(c: Dictionary)
signal callout_finished(c: Dictionary, success: bool)

const TYPES := ["alcoholemia", "robado", "reyerta", "accidente", "requisitoria"]

var world: WorldBuilder
var traffic: TrafficAI
var player: PlayerOfficer
var patrol: PatrolVehicle
var stops: TrafficStopManager

var active: Dictionary = {}
var gps_route := PackedVector3Array()
var _gps_target := Vector3.ZERO
var _gps_t := 0.0
var _timer := 22.0
var _alc_tests := 0
var _nodes: Array = []
var _npcs: Array = []
var _support := {}
var _ambulance_here := false
var _age := 0.0
var _last_type := ""


func setup(w: WorldBuilder, t: TrafficAI, p: PlayerOfficer, v: PatrolVehicle, s: TrafficStopManager) -> void:
	world = w
	traffic = t
	player = p
	patrol = v
	stops = s
	stops.alcohol_test_done.connect(_on_alcohol)
	stops.arrest_made.connect(_on_arrest)
	stops.subject_released.connect(_on_released)


func _process(delta: float) -> void:
	if world == null:
		return
	if active.is_empty():
		_timer -= delta
		if _timer <= 0.0:
			_start(_pick_type())
		return
	_age += delta
	if _age > 5.0 and active.type != "robado" and player.global_position.distance_to(active.pos) > 2500.0:
		_finish(false, "Aviso reasignado a otra unidad: estás demasiado lejos.")
		return
	_update_active(delta)
	_gps_t += delta
	if _gps_t > 2.0 and gps_route.size() > 0:
		_gps_t = 0.0
		_build_route(active.pos if not active.is_empty() else _gps_target)
	if _age > 420.0:
		_finish(false, "Tiempo agotado: el aviso se da por cerrado sin resolver.")


## Fuera de la ciudad de origen los avisos salen donde esté el agente y según la ficha del barrio.
func _far() -> bool:
	return world.chunks != null and maxf(absf(player.global_position.x), absf(player.global_position.z)) > 600.0


func _zone() -> Dictionary:
	return world.chunks.settlements.zone_at(player.global_position)


func _place() -> String:
	return String(_zone().title) if _far() else "la circunvalación"


func _loop(pts: PackedVector3Array) -> PackedVector3Array:
	var out := pts.duplicate()
	for i in range(pts.size() - 2, 0, -1):
		out.append(pts[i])
	return out


func _pick_type() -> String:
	if _far():
		var z := _zone()
		if not (z.data as Dictionary).is_empty():
			var src: Dictionary = z.data.districts[z.district] if z.district != "" else z.data
			var total := 0.0
			for k in TYPES:
				total += float(src.crimes[k])
			var roll := GameState.rng.randf() * total
			for k in TYPES:
				roll -= float(src.crimes[k])
				if roll <= 0.0:
					return k
	var t: String = GameState.pick(TYPES)
	if t == _last_type:
		t = GameState.pick(TYPES)
	_last_type = t
	return t


# ---------------------------------------------------------------- utilidades
func _spawn_point(min_d: float, max_d: float) -> Dictionary:
	if _far():
		var s := world.chunks.roads.sample_near(player.global_position, min_d, max_d)
		if not s.is_empty():
			s.path = _loop(s.road.pts)
			return s
		var a := GameState.rng.randf() * TAU
		var at := player.global_position + Vector3(cos(a), 0, sin(a)) * min_d
		at.y = world.chunks.gen.height(at.x, at.z)
		return {"idx": 0, "pos": at, "fwd": Vector3(0, 0, -1), "right": Vector3.RIGHT, "path": PackedVector3Array([at, at + Vector3(0, 0, -30)])}
	var ring := world.ring_path
	for i in 40:
		var k := GameState.rng.randi() % ring.size()
		var d := ring[k].distance_to(player.global_position)
		if d >= min_d and d <= max_d:
			var nxt := ring[(k + 1) % ring.size()]
			var fwd := (nxt - ring[k]).normalized()
			return {"idx": k, "pos": ring[k], "fwd": fwd, "right": fwd.cross(Vector3.UP), "path": ring}
	var k2 := GameState.rng.randi() % ring.size()
	var f2 := (ring[(k2 + 1) % ring.size()] - ring[k2]).normalized()
	return {"idx": k2, "pos": ring[k2], "fwd": f2, "right": f2.cross(Vector3.UP), "path": ring}


func _spawn_npc(pos: Vector3, anim: String, person: Dictionary) -> Node3D:
	var n: Node3D = CharacterModel.npc(person)
	world.add_child(n)
	n.add_to_group("streamable")
	n.add_to_group("npcs")
	n.global_position = pos
	n.set_meta("person", person)
	_play(n, anim)
	_npcs.append(n)
	_nodes.append(n)
	return n


func _play(n: Node3D, a: String) -> void:
	var f := n.find_children("*", "AnimationPlayer", true, false)
	if f.size() == 0:
		return
	var ap := f[0] as AnimationPlayer
	for l in ["Idle", "Hands_Up", "Handcuff_Action", "Walk", "Sit_Handcuffed"]:
		if ap.has_animation(l):
			ap.get_animation(l).loop_mode = Animation.LOOP_LINEAR
	if ap.has_animation(a):
		ap.play(a)


func _face(n: Node3D, target: Vector3) -> void:
	var d := target - n.global_position
	n.rotation.y = atan2(-d.x, -d.z)


func _begin(title: String, desc: String, objective: String, pos: Vector3, type: String) -> void:
	active = {"type": type, "title": title, "desc": desc, "objective": objective, "pos": pos, "done": false}
	_age = 0.0
	_alc_tests = 0
	_ambulance_here = false
	var disp: String = GameState.CORP_DISPATCH[GameState.corp]
	GameState.say("%s: %s. %s" % [disp, title, desc], UIKit.WARN)
	set_gps(pos)
	callout_started.emit(active)


func set_gps(target: Vector3) -> void:
	_gps_target = target
	_build_route(target)


func _build_route(target: Vector3) -> void:
	var ring := world.ring_path
	var pp := player.global_position
	if _far():
		gps_route = PackedVector3Array([pp, target])
		return
	var a := _nearest_idx(ring, pp)
	var b := _nearest_idx(ring, target)
	var route := PackedVector3Array([Vector3(pp.x, 0.3, pp.z)])
	var n := ring.size()
	var fwd_steps := (b - a + n) % n
	var step := 1 if fwd_steps <= n - fwd_steps else -1
	var count := fwd_steps if step == 1 else n - fwd_steps
	var i := a
	for _k in count + 1:
		route.append(Vector3(ring[i].x, 0.3, ring[i].z))
		i = (i + step + n) % n
	route.append(Vector3(target.x, 0.3, target.z))
	gps_route = route


func _nearest_idx(arr: PackedVector3Array, p: Vector3) -> int:
	var best := 0
	var bd := 1e9
	for i in arr.size():
		var d := arr[i].distance_squared_to(p)
		if d < bd:
			bd = d
			best = i
	return best


# ---------------------------------------------------------------- inicio de cada tipo de aviso
func _start(type: String) -> void:
	var sp := _spawn_point(80.0, 230.0)
	var pos: Vector3 = sp.pos + sp.right * 3.0
	match type:
		"alcoholemia":
			_begin("Control preventivo de alcoholemia", "Dispositivo en %s. Detén vehículos y sopla a 2 conductores." % _place(),
				"Realizar 2 pruebas de alcoholemia (ELS en modo 2 o 3 detrás de un coche).", pos, type)
			for i in 4:
				var c := UIKitCone.make()
				world.add_child(c)
				c.global_position = sp.pos + sp.right * 5.2 - sp.fwd * (i * 3.0)
				_nodes.append(c)
			if _far():  # fuera de la ciudad no hay tráfico: lo trae el dispositivo
				for i in 3:
					var passing := traffic.spawn_car(sp.path, (int(sp.idx) + 6 + i * 9) % (sp.path as PackedVector3Array).size(), 9.0)
					_nodes.append(passing)
		"robado":
			var owner_p := GameState.make_person({"requisitoria": "Orden de detención por robo con violencia", "nervous": true})
			var v := GameState.make_vehicle(owner_p, {"stolen": true})
			var car := TrafficCar.new()
			car.build(v.color as Color)
			car.person = owner_p
			car.vehicle = v
			car.cruise = 12.0
			world.add_child(car)
			car.set_path(sp.path, sp.idx)
			car.flee(21.0)
			car.wanted_by_callout = "robado"
			_nodes.append(car)
			_begin("Vehículo robado en fuga", "Matrícula %s (%s %s). Circula a gran velocidad por %s." % [v.plate, v.make, v.model, _place()],
				"Alcanza al vehículo con el ELS activo (modo 2 o 3) para que se detenga y detén al conductor.", car.global_position, type)
			active.car = car
			GameState.vehicles[v.plate] = v
		"reyerta":
			var pa := GameState.make_person()
			var pb := GameState.make_person()
			var n1 := _spawn_npc(pos, "Handcuff_Action", pa)
			var n2 := _spawn_npc(pos + sp.fwd * 1.0 + sp.right * 0.5, "Handcuff_Action", pb)
			_face(n1, n2.global_position)
			_face(n2, n1.global_position)
			_begin("Reyerta en vía pública", "Dos personas se pelean en %s." % _place(),
				"Acércate, identifica a los implicados y detén o denuncia a uno de ellos.", pos, type)
		"accidente":
			var car1 := _spawn_wreck(pos + sp.fwd * 0.0, sp.fwd, 12.0)
			var car2 := _spawn_wreck(pos + sp.fwd * 6.0 - sp.right * 1.5, sp.fwd, -25.0)
			var pw := GameState.make_person()
			var inj := _spawn_npc(pos + sp.right * 3.0 + sp.fwd * 2.0, "Idle", pw)
			inj.rotation_degrees = Vector3(-90, 0, 0)
			inj.position.y = 0.25
			inj.set_meta("injured", true)
			_nodes.append(car1)
			_nodes.append(car2)
			_begin("Accidente de tráfico con heridos", "Colisión entre dos turismos, una persona herida.",
				"Balizar la zona (2 conos/V-16 a menos de 30 m), pedir ambulancia en el MDT (Sala) y atender al herido.", pos, type)
		"requisitoria":
			var pr := GameState.make_person({"requisitoria": GameState.pick(GameState.REQUISITORIAS), "nervous": true, "carries_documents": true})
			var npc := _spawn_npc(pos, "Idle", pr)
			_face(npc, sp.pos)
			_begin("Sospechoso con requisitoria judicial", "Se busca a %s. Visto en %s." % [pr.name, _place()],
				"Localízalo, verifica su identidad (DNI/MDT) y procede a su detención.", pos, type)


func _spawn_wreck(pos: Vector3, fwd: Vector3, yaw_off: float) -> TrafficCar:
	var car := TrafficCar.new()
	car.build(GameState.pick(GameState.CAR_COLORS)[1] as Color)
	world.add_child(car)
	car.path = PackedVector3Array([pos, pos + fwd])
	car.global_position = pos
	car.rotation = Vector3(0.0, atan2(-fwd.x, -fwd.z) + deg_to_rad(yaw_off), deg_to_rad(4.0))
	car.state = TrafficCar.State.WRECK
	var hit_dir := Vector3(sin(deg_to_rad(yaw_off)), -0.1, cos(deg_to_rad(yaw_off))).normalized()
	car.apply_wreck_damage(pos + (-car.global_transform.basis.z) * 1.9, -hit_dir, 14.5)
	return car


# ---------------------------------------------------------------- seguimiento
func _update_active(delta: float) -> void:
	var t: String = active.type
	var pp := player.global_position
	if t == "robado":
		var car = active.get("car")
		if car == null or not is_instance_valid(car):
			_finish(false, "El sospechoso ha escapado.")
			return
		active.pos = (car as Node3D).global_position
		return
	var prompt_done := false
	for n in _npcs:
		if not is_instance_valid(n):
			continue
		var d := (n as Node3D).global_position.distance_to(pp)
		if t == "reyerta" and d < 8.0 and not n.has_meta("calm"):
			for m in _npcs:
				if is_instance_valid(m):
					(m as Node3D).set_meta("calm", true)
					_play(m, "Hands_Up")
		if d < 2.6 and player.vehicle == null and not stops.contact_active and not stops.menu_open:
			if n.get_meta("injured", false):
				if _ready_for_injured():
					GameState.set_prompt("[E] Atender al herido")
					prompt_done = true
					if Input.is_action_just_pressed("interact") and GameState.ui_open == 0:
						_finish(true, "Herido atendido. Los sanitarios lo trasladan al hospital.")
						return
				else:
					GameState.set_prompt("Antes: balizar y pedir ambulancia (MDT → Sala)")
					prompt_done = true
			else:
				GameState.set_prompt("[E] Identificar a %s" % (n.get_meta("person") as Dictionary).name)
				prompt_done = true
				if Input.is_action_just_pressed("interact") and GameState.ui_open == 0:
					stops.open_ped_menu(n.get_meta("person"), n, {"callout": t})
	if t == "accidente":
		var placed := 0
		for it in get_tree().get_nodes_in_group("placed_equipment"):
			if (it as Node3D).global_position.distance_to(active.pos) < 30.0:
				placed += 1
		active.objective = "Balizado: %d/2 · Ambulancia: %s · Luego atiende al herido." % [placed, "en el lugar" if _ambulance_here else "pendiente"]
	if t == "alcoholemia":
		active.objective = "Pruebas de alcoholemia realizadas: %d/2" % _alc_tests


func _ready_for_injured() -> bool:
	var placed := 0
	for it in get_tree().get_nodes_in_group("placed_equipment"):
		if (it as Node3D).global_position.distance_to(active.pos) < 30.0:
			placed += 1
	return placed >= 2 and _ambulance_here


func _on_alcohol(wpos: Vector3) -> void:
	if active.is_empty() or active.type != "alcoholemia":
		return
	_alc_tests += 1
	if _alc_tests >= 2:
		_finish(true, "Control completado: dos pruebas de alcoholemia realizadas.")


func _on_arrest(s: Dictionary) -> void:
	if active.is_empty():
		return
	var t: String = active.type
	if t == "robado" and s.get("car") == active.get("car"):
		_finish(true, "Conductor del vehículo robado detenido.")
	elif t in ["reyerta", "requisitoria"] and s.get("npc") != null and _npcs.has(s.npc):
		_finish(true, "Intervención resuelta con detención.")
	elif t == "requisitoria":
		_finish(true, "Intervención resuelta con detención.")


func _on_released(s: Dictionary) -> void:
	if active.is_empty():
		return
	if active.type == "reyerta" and s.get("callout", "") == "reyerta" and GameState.fines_total > 0:
		_finish(true, "Reyerta resuelta: partes identificados y denunciados.")


func _finish(success: bool, msg: String) -> void:
	var c := active
	active = {}
	gps_route = PackedVector3Array()
	_timer = GameState.rng.randf_range(60.0, 95.0)
	if success:
		GameState.services_done += 1
		GameState.add_score(250)
		GameState.say("Servicio resuelto: %s (+250)" % msg, UIKit.OK)
	else:
		GameState.say("Aviso cerrado: %s" % msg, UIKit.BAD)
	callout_finished.emit(c, success)
	for n in _nodes:
		if is_instance_valid(n) and not (n is TrafficCar and (n as TrafficCar).state == TrafficCar.State.FLEEING):
			if n is Node3D and (n as Node3D).get_parent() != null:
				_schedule_free(n)
	_nodes.clear()
	_npcs.clear()


func _schedule_free(n: Node) -> void:
	get_tree().create_timer(25.0).timeout.connect(func():
		if is_instance_valid(n):
			n.queue_free())


# ---------------------------------------------------------------- apoyos
func request_support(kind: String, target: Vector3) -> String:
	if _support.has(kind) and is_instance_valid(_support[kind]):
		return "Ya hay una unidad de ese tipo en camino."
	var colors := {"patrulla": Color("#f2f4f8"), "grua": Color("#e0b400"), "ambulancia": Color("#f4f4f4")}
	var ring := world.ring_path
	var start := 0
	if world.chunks != null and maxf(absf(target.x), absf(target.z)) > 600.0:
		var s := world.chunks.roads.sample_near(target, 90.0, 320.0)
		if s.is_empty():
			return "[color=#e0a040]No hay carretera cerca: la unidad no puede llegar hasta aquí.[/color]"
		ring = _loop(s.road.pts)
		start = s.idx
	else:
		var k := _nearest_idx(ring, target)
		start = (k - int(ring.size() * 0.22) + ring.size()) % ring.size()
	var car := traffic.spawn_car(ring, start, 15.0, kind)
	var body_col: Color = colors[kind]
	car.set_body_color(body_col)
	car.support_target = target
	car.arrived.connect(func(): _on_support_arrived(kind, target))
	_support[kind] = car
	var disp: String = GameState.CORP_DISPATCH[GameState.corp]
	var names := {"patrulla": "patrulla de apoyo", "grua": "grúa municipal", "ambulancia": "ambulancia SAMUR/061"}
	GameState.say("%s: %s en camino." % [disp, names[kind]], UIKit.OK)
	return "[color=#60e080]%s: %s en camino a tu ubicación / aviso activo.[/color]" % [disp, names[kind]]


func _on_support_arrived(kind: String, target: Vector3) -> void:
	GameState.say("Unidad de apoyo (%s) en el lugar." % kind, UIKit.OK)
	if kind == "ambulancia" and not active.is_empty() and active.type == "accidente" and active.pos.distance_to(target) < 80.0:
		_ambulance_here = true
