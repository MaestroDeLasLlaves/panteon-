class_name TrafficStopManager
extends CanvasLayer
## Paradas de tráfico completas: al activar el puente de luces detrás de un coche IA se detiene en el arcén
## derecho; menú contextual junto a la ventanilla con documentación, alcoholemia, drogas, cacheo, maletero,
## multas (Reglamento General de Circulación) y detención con escolta animada al asiento trasero.

signal arrest_made(subject: Dictionary)
signal alcohol_test_done(world_pos: Vector3)
signal subject_released(subject: Dictionary)

var player: PlayerOfficer
var patrol: PatrolVehicle
var traffic: TrafficAI
var world: Node3D
var station_pos := Vector3.ZERO

var contact_active := false
var subject: Dictionary = {}
var target: TrafficCar = null
var menu_open := false

var _lock_t := 0.0
var _cooldown := 0.0
var _chase_t := 0.0
var _lost_t := 0.0
var _root: Control
var _title: Label
var _actions: VBoxContainer
var _result: RichTextLabel
var _busy := false


func _ready() -> void:
	add_to_group("traffic_stop_manager")
	layer = 20
	_build_ui()
	_root.visible = false


func setup(p: PlayerOfficer, v: PatrolVehicle, t: TrafficAI, w: Node3D, station: Vector3) -> void:
	player = p
	patrol = v
	traffic = t
	world = w
	station_pos = station


# ---------------------------------------------------------------- interfaz
func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var pan := UIKit.panel(Color(0.04, 0.06, 0.09, 0.93))
	pan.position = Vector2(40, 90)
	pan.custom_minimum_size = Vector2(900, 540)
	_root.add_child(pan)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	pan.add_child(hb)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(380, 0)
	hb.add_child(left)
	_title = UIKit.label("", 18, UIKit.WARN)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_title)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(sc)
	_actions = VBoxContainer.new()
	_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actions.add_theme_constant_override("separation", 5)
	sc.add_child(_actions)
	_result = UIKit.rich(16)
	_result.custom_minimum_size = Vector2(470, 480)
	_result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(_result)


func _clear_actions() -> void:
	for c in _actions.get_children():
		c.queue_free()


func _add_btn(text: String, cb: Callable, color: Color = UIKit.TEXT) -> void:
	var b := UIKit.button(text, 16)
	b.add_theme_color_override("font_color", color)
	b.pressed.connect(cb)
	_actions.add_child(b)


func _show_main_menu() -> void:
	_clear_actions()
	var is_car: bool = subject.get("kind", "car") == "car"
	var out := subject.get("npc") != null
	var p: Dictionary = subject.person
	_title.text = "%s — %s" % [("Conductor" if is_car else "Ciudadano"), p.name]
	_add_btn("Solicitar DNI", func(): _do("dni"))
	if is_car:
		_add_btn("Solicitar Permiso de Conducir", func(): _do("permiso"))
		_add_btn("Solicitar Permiso de Circulación e ITV", func(): _do("circulacion"))
		_add_btn("Solicitar seguro obligatorio", func(): _do("seguro"))
		_add_btn("Prueba de alcoholemia", func(): _do("alcohol"))
		_add_btn("Test de drogas", func(): _do("drogas"))
		if not out:
			_add_btn("Ordenar bajar del coche", func(): _do("bajar"))
		_add_btn("Registrar maletero", func(): _do("maletero"))
	if out or not is_car:
		_add_btn("Cachear", func(): _do("cachear"))
	_add_btn("Multar", func(): _show_fines(), UIKit.WARN)
	_add_btn("Detener (engrilletar y escoltar)", func(): _do("detener"), UIKit.BAD)
	_add_btn("Dejar marchar / Cerrar", func(): _do("dejar"), UIKit.OK)


func _show_fines() -> void:
	_clear_actions()
	_title.text = "Denuncia — Reglamento General de Circulación"
	for f in GameState.FINES:
		var fine: Dictionary = f
		_add_btn("%s  (%d €, %d pts)" % [fine.name, fine.amount, fine.points], func(): _apply_fine(fine))
	_add_btn("« Volver", func(): _show_main_menu())


func _apply_fine(fine: Dictionary) -> void:
	var msg := GameState.apply_fine(subject.person, fine)
	_result.text = "[b][color=#ffc040]DENUNCIA[/color][/b]\n%s\n\nImporte total recaudado: %d €" % [msg, GameState.fines_total]
	_show_main_menu()


func _open_menu() -> void:
	if menu_open:
		return
	menu_open = true
	_root.visible = true
	GameState.open_ui()
	_result.text = "[b]Parada en curso[/b]\nElige una acción en el menú. Cada resultado se muestra aquí.\n\nConsejo: cotejar los datos de la tarjeta con el MDT (Tab)."
	_show_main_menu()


func _close_menu() -> void:
	if not menu_open:
		return
	menu_open = false
	_root.visible = false
	GameState.close_ui()


# ---------------------------------------------------------------- lógica de parada
func start_stop_on(car: TrafficCar) -> void:
	target = car
	_cooldown = 0.0
	car.begin_pull_over()
	if not car.stopped.is_connected(_on_stopped):
		car.stopped.connect(_on_stopped.bind(car))
	GameState.say("Ordenando detenerse al vehículo %s (%s %s)" % [car.vehicle.plate, car.vehicle.make, car.vehicle.model], UIKit.WARN)


func _on_stopped(car: TrafficCar) -> void:
	subject = {"kind": "car", "car": car, "person": car.person, "vehicle": car.vehicle, "npc": null}
	var why := "" if not car.vehicle.has("infraccion") else " Motivo observado: %s." % car.vehicle.infraccion
	GameState.say("Vehículo detenido en el arcén. Acércate a la ventanilla del conductor." + why, UIKit.OK)


func open_ped_menu(person: Dictionary, npc: Node3D, extra: Dictionary = {}) -> void:
	subject = {"kind": "ped", "person": person, "npc": npc, "car": null, "vehicle": {}}
	for k in extra:
		subject[k] = extra[k]
	_open_menu()


func _window_pos() -> Vector3:
	if subject.get("npc") != null:
		return (subject.npc as Node3D).global_position
	var car := subject.get("car") as TrafficCar
	if car == null or not is_instance_valid(car):
		return Vector3(1e6, 0, 1e6)
	return car.global_transform * Vector3(-1.85, 0, 0.22)


func _process(delta: float) -> void:
	if player == null or patrol == null:
		return
	_cooldown += delta
	_auto_target(delta)
	_track_fleeing(delta)
	_check_dropoff()
	var can_talk := false
	if not subject.is_empty() and not menu_open and not _busy and player.vehicle == null:
		var near_target: bool = subject.get("kind", "car") == "ped" or (is_instance_valid(subject.get("car")) and (subject.car as TrafficCar).state == TrafficCar.State.STOPPED)
		can_talk = near_target and player.global_position.distance_to(_window_pos()) < 2.8
	contact_active = can_talk or menu_open
	if can_talk:
		GameState.set_prompt("[E] Hablar con %s" % subject.person.name)
		if Input.is_action_just_pressed("interact") and GameState.ui_open == 0:
			_open_menu()
	if menu_open and Input.is_action_just_pressed("release_mouse"):
		_close_menu()


func _auto_target(delta: float) -> void:
	if target != null and (not is_instance_valid(target) or target.state == TrafficCar.State.DRIVING):
		target = null
	if target != null or player.vehicle == null or patrol.els == null or _cooldown < 6.0 or _busy:
		_lock_t = 0.0
		return
	if patrol.els.mode < 2:
		_lock_t = 0.0
		return
	var cand := traffic.candidate_ahead(patrol.global_position, -patrol.global_transform.basis.z, 38.0)
	if cand == null:
		_lock_t = 0.0
		return
	_lock_t += delta
	if _lock_t > 1.6:
		_lock_t = 0.0
		start_stop_on(cand)


func _track_fleeing(delta: float) -> void:
	for c in get_tree().get_nodes_in_group("traffic_cars"):
		var car := c as TrafficCar
		if car.state != TrafficCar.State.FLEEING:
			continue
		var d := car.global_position.distance_to(patrol.global_position)
		var siren := patrol.els != null and patrol.els.mode >= 2
		if d < 16.0 and siren and player.vehicle != null:
			car.surrender_timer += delta
			if car.surrender_timer > 4.0:
				car.state = TrafficCar.State.STOPPED
				car.speed = 0.0
				car.surrender_timer = 0.0
				subject = {"kind": "car", "car": car, "person": car.person, "vehicle": car.vehicle, "npc": null}
				GameState.say("El sospechoso se rinde y detiene el vehículo. ¡Aproxímate con cuidado!", UIKit.OK)
		else:
			car.surrender_timer = maxf(0.0, car.surrender_timer - delta)
		if d > 170.0:
			_lost_t += delta
			if _lost_t > 12.0:
				_lost_t = 0.0
				GameState.say("Se ha perdido el vehículo en fuga.", UIKit.BAD)
				car.queue_free()
		else:
			_lost_t = 0.0


func _check_dropoff() -> void:
	if patrol.occupants.get("rear_right") == null and patrol.occupants.get("rear_left") == null:
		return
	if patrol.global_position.distance_to(station_pos) > 22.0 or patrol.speed_kmh() > 6.0:
		return
	var n := 0
	for s in ["rear_right", "rear_left"]:
		var o = patrol.occupants.get(s)
		if o != null and is_instance_valid(o):
			(o as Node3D).queue_free()
			n += 1
		patrol.occupants.erase(s)
	if n > 0:
		GameState.say("%d detenido(s) entregado(s) en dependencias. +%d puntos de servicio." % [n, n * 150], UIKit.OK)
		GameState.add_score(n * 150)


# ---------------------------------------------------------------- acciones
func _anim_of(n: Node3D) -> AnimationPlayer:
	var f := n.find_children("*", "AnimationPlayer", true, false)
	return f[0] as AnimationPlayer if f.size() > 0 else null


func _play(n: Node3D, a: String) -> void:
	var ap := _anim_of(n)
	if ap != null and ap.has_animation(a):
		for l in ["Idle", "Walk", "Sit_Handcuffed", "Hands_Up"]:
			if ap.has_animation(l):
				ap.get_animation(l).loop_mode = Animation.LOOP_LINEAR
		ap.play(a, 0.15)


func _do(action: String) -> void:
	var p: Dictionary = subject.person
	var v: Dictionary = subject.get("vehicle", {})
	var car := subject.get("car") as TrafficCar
	match action:
		"dni":
			if not p.carries_documents:
				_result.text = "[b]DNI[/b]\n%s dice que no lleva la documentación encima. Puedes denunciar (No portar la documentación) y comprobar su identidad por el MDT con el nombre." % p.name
			else:
				GameState.show_document("dni", p)
				_result.text = "[b]DNI mostrado[/b]\nCompara la tarjeta con el MDT (Tab → Módulo DNI). Presta atención a diferencias en fecha de nacimiento o letra."
			_maybe_flee(p, car)
		"permiso":
			if not p.carries_documents:
				_result.text = "No presenta el permiso de conducir."
			else:
				GameState.show_document("permiso", p)
				_result.text = "[b]Permiso de conducir (clase B)[/b]\nComprueba vigencia y puntos en el MDT."
		"circulacion":
			GameState.show_document("circulacion", {"vehicle": v, "person": p})
			_result.text = "[b]Permiso de circulación e ITV[/b]\nITV: %s hasta %s." % ["[color=#60e080]vigente[/color]" if v.itv_ok else "[color=#ff5040]CADUCADA[/color]", v.itv_until]
		"seguro":
			GameState.show_document("seguro", {"vehicle": v, "person": p})
			_result.text = "[b]Seguro obligatorio[/b]\nVigencia: %s." % ("[color=#60e080]en vigor[/color]" if v.insurance_ok else "[color=#ff5040]SIN COBERTURA[/color]")
		"alcohol":
			var val: float = p.alcohol
			var verdict := "[color=#60e080]NEGATIVO[/color]"
			if val > 0.50:
				verdict = "[color=#ff5040]POSITIVO — delito contra la seguridad vial (>0,60 mg/L en aire = delito)[/color]" if val > 0.60 else "[color=#ff5040]POSITIVO — infracción muy grave[/color]"
			elif val >= 0.25:
				verdict = "[color=#ffc040]POSITIVO — infracción grave[/color]"
			_result.text = "[b]Prueba de alcoholemia[/b]\nAire espirado: [b]%.2f mg/L[/b]\n%s" % [val, verdict]
			alcohol_test_done.emit(player.global_position)
		"drogas":
			_result.text = "[b]Test salival de drogas[/b]\n%s" % ("[color=#ff5040]POSITIVO (THC/cocaína)[/color]" if p.drugs else "[color=#60e080]NEGATIVO[/color]")
		"bajar":
			if car != null and subject.get("npc") == null:
				subject.npc = car.driver_exit()
				_play(subject.npc, "Idle")
				_result.text = "El conductor desciende del vehículo y se queda a tu lado. Ya puedes cachearlo o detenerlo."
				_show_main_menu()
		"cachear":
			var items := ", ".join(p.frisk)
			var flag := ""
			if p.requisitoria != "":
				flag = "\n[color=#ff5040]Nerviosismo extremo. Consulta el MDT: tiene requisitoria.[/color]"
			_result.text = "[b]Cacheo[/b]\nEncuentras: %s.%s" % [items, flag]
		"maletero":
			var items2 := ", ".join(v.get("trunk_items", ["vacío"]))
			var warn := ""
			if items2.contains("navaja") or items2.contains("Sustancia"):
				warn = "\n[color=#ff5040]Objeto ilícito intervenido: procede a detención o denuncia.[/color]"
			if v.get("stolen", false):
				warn += "\n[color=#ff5040]El MDT indica que el vehículo consta como ROBADO.[/color]"
			_result.text = "[b]Registro del maletero[/b]\nContenido: %s.%s" % [items2, warn]
		"detener":
			_arrest()
		"dejar":
			_release()


func _maybe_flee(p: Dictionary, car: TrafficCar) -> void:
	if car == null or p.requisitoria == "" or subject.get("npc") != null:
		return
	if GameState.chance(0.45):
		_close_menu()
		GameState.say("¡El conductor acelera y huye! Persíguelo con el ELS en modo 2 o 3.", UIKit.BAD)
		car.flee(23.0)
		car.release()
		car.state = TrafficCar.State.FLEEING
		subject = {}


func _release() -> void:
	var s := subject
	_close_menu()
	var car := s.get("car") as TrafficCar
	if s.get("npc") != null and is_instance_valid(s.npc) and not (s.npc.get_parent() is NPCManager):
		(s.npc as Node3D).queue_free()  # los peatones de la reserva siguen su camino
	if car != null and is_instance_valid(car):
		car.ensure_driver()
		car.release()
	subject_released.emit(s)
	subject = {}
	target = null
	_cooldown = 0.0
	GameState.say("Puedes continuar. Parada finalizada.", UIKit.MUTED)


func _arrest() -> void:
	if _busy:
		return
	if patrol.global_position.distance_to(player.global_position) > 28.0:
		_result.text = "[color=#ffc040]Acerca tu patrulla (máx. 28 m) para trasladar al detenido.[/color]"
		return
	var seat := ""
	if patrol.occupants.get("rear_right") == null:
		seat = "rear_right"
	elif patrol.occupants.get("rear_left") == null:
		seat = "rear_left"
	else:
		_result.text = "[color=#ffc040]La patrulla está llena. Entrega a los detenidos en dependencias.[/color]"
		return
	_busy = true
	var s := subject
	var car := s.get("car") as TrafficCar
	if s.get("npc") == null and car != null:
		s.npc = car.driver_exit()
	var npc := s.npc as Node3D
	_close_menu()
	player.busy = true
	_play(npc, "Hands_Up")
	player.play_anim("Handcuff_Action")
	GameState.say("Engrilletando a %s..." % s.person.name, UIKit.WARN)
	await get_tree().create_timer(2.6).timeout
	player.busy = false
	player._cur_anim = ""
	player.play_anim("Idle")
	var right := seat == "rear_right"
	var door := "Door_RR" if right else "Door_RL"
	patrol.set_part_open(door, true)
	var door_pos := patrol.global_transform * Vector3(1.57 if right else -1.57, 0.0, 0.97)
	_play(npc, "Walk")
	var dir := door_pos - npc.global_position
	npc.rotation.y = atan2(-dir.x, -dir.z)
	var tw := create_tween()
	tw.tween_property(npc, "global_position", Vector3(door_pos.x, player.global_position.y, door_pos.z), 1.8)
	await tw.finished
	npc.reparent(patrol.seat_node(seat), false)
	npc.transform = Transform3D.IDENTITY
	_play(npc, "Sit_Handcuffed")
	patrol.occupants[seat] = npc
	await get_tree().create_timer(0.6).timeout
	patrol.set_part_open(door, false)
	GameState.register_arrest(100)
	GameState.say("%s detenido y trasladado al asiento trasero." % s.person.name, UIKit.OK)
	if car != null and is_instance_valid(car):
		car.driver_model = null
		car.has_driver = false
		car.person = {}
	arrest_made.emit(s)
	subject = {}
	target = null
	_cooldown = 0.0
	_busy = false
