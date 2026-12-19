class_name NPCManager
extends Node3D
## Peatones con reserva fija (nunca se destruyen al alejarse: se recolocan). Solo existen cerca del
## jugador; la lógica va por lotes y las animaciones lejanas se congelan.

const HOME_LOOPS := [100.0, 120.0]

var world: WorldBuilder
var player: PlayerOfficer
var stops: TrafficStopManager
var director: SocialDirectorAI
var pool: Array = []        # CharacterModel
var _cursor := 0
var _spawn_t := 0.0
var _think_t := 0.0
var _home: Array = []       # rutas de la ciudad inicial


func setup(w: WorldBuilder, p: PlayerOfficer, s: TrafficStopManager, d: SocialDirectorAI) -> void:
	world = w
	player = p
	stops = s
	director = d
	add_to_group("npc_manager")
	for half: float in HOME_LOOPS:
		var loop := WorldBuilder.rounded_square(half, WorldBuilder.CORNER_R, 6.0)
		loop.append(loop[0])
		for i in loop.size():
			loop[i].y = SidewalkBuilder.H
		_home.append(loop)


func capacity() -> int:
	return GraphicsScaler.value("peds")


## Crear un personaje cuesta más de 100 ms: se hacen todos durante la carga.
func prewarm() -> void:
	while pool.size() < capacity():
		_spawn_one()


# ---------------------------------------------------------------- rutas y sitios
## Recorridos de acera y sitios de estancia publicados por las poblaciones cargadas.
func _routes_near(at: Vector3, radius: float) -> Array:
	var out: Array = []
	for loop: PackedVector3Array in _home + world.chunks.cities.routes_near(at, radius):
		out.append(loop)
	return out


func _place(n: CharacterModel, fresh: bool) -> bool:
	var here := player.global_position
	var seats: Array = world.chunks.cities.spots_near(here, 60.0)
	if not seats.is_empty() and GameState.chance(0.3):
		var s: Dictionary = seats[GameState.rng.randi() % seats.size()]
		var free := pool.all(func(o): return o == n or not is_instance_valid(o) or o.global_position.distance_to(s.pos) > 0.8)
		if free:
			n.global_position = s.pos
			n.rotation.y = s.yaw
			_set_state(n, String(s.action), {})
			return true
	var routes := _routes_near(here, 75.0)
	if routes.is_empty():
		return false
	for attempt in 10:
		var route: PackedVector3Array = routes[GameState.rng.randi() % routes.size()]
		var i := GameState.rng.randi() % maxi(1, route.size() - 1)
		var at := route[i].lerp(route[i + 1], GameState.rng.randf())
		var d := at.distance_to(here)
		# al reciclar, que no aparezcan delante de las narices
		if d < (8.0 if fresh else 30.0) or d > 75.0:
			continue
		# cada uno por su sentido y por su lado de la acera
		var dir_ := 1 if GameState.rng.randf() < 0.5 else -1
		var fwd := ((route[i + 1] - route[i]) * Vector3(1, 0, 1)).normalized()
		n.global_position = at
		n.set_meta("route", route)
		n.set_meta("dir", dir_)
		n.set_meta("lane", GameState.rng.randf_range(-0.55, 0.55))
		n.set_meta("i", i + 1 if dir_ > 0 else i)
		n.rotation.y = atan2(-fwd.x * dir_, -fwd.z * dir_)
		_set_state(n, "walk", {})
		return true
	return false


# ---------------------------------------------------------------- estados
func _play(n: CharacterModel, anim_name: String, speed: float = 1.0) -> void:
	if n.anim == null or not n.anim.has_animation(anim_name):
		return
	n.anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	n.anim.play(anim_name, 0.2, speed)


func _set_state(n: CharacterModel, state: String, extra: Dictionary) -> void:
	n.set_meta("state", state)
	for k in extra:
		n.set_meta(k, extra[k])
	n.rotation.x = 0.0
	match state:
		"walk":
			_walk_anim(n)
		"sit":
			_play(n, "Sit_Driving")
		"idle", "wait":
			_play(n, "Idle")
			if n.anim != null and n.anim.has_animation("Idle"):
				n.anim.seek(GameState.rng.randf() * n.anim.get_animation("Idle").length, true)
		"fight":
			_play(n, "Handcuff_Action", 1.6)
		"flee":
			_play(n, "Run")
		"surrender", "aside":
			_play(n, "Hands_Up" if state == "surrender" else "Idle")
		"down":
			_play(n, "Idle", 0.0)
			n.rotation.x = -PI * 0.5


## Estilo, ritmo y desfase propios de cada peatón.
func _walk_anim(n: CharacterModel) -> void:
	var person: Dictionary = n.get_meta("person", {})
	var female := String(n.profile.sex) == "Female"
	var style := GaitLibrary.pick(int(person.get("age", 35)), female, GameState.rng)
	var speed := GameState.rng.randf_range(1.0, 1.55)
	if style == "mayor":
		speed *= 0.62
	elif style == "decidido":
		speed *= 1.2
	elif style == "movil" or style == "tranquilo":
		speed *= 0.82
	n.set_meta("speed", speed)
	n.set_meta("pause", 0.0)
	var anim_name := GaitLibrary.ensure(n, style)
	if n.anim == null or not n.anim.has_animation(anim_name):
		return
	var length := n.anim.get_animation(anim_name).length
	n.anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	n.anim.play(anim_name, 0.25, length / GaitLibrary.period(style, speed))
	n.anim.seek(GameState.rng.randf() * length, true)


func command(n: Node3D, state: String, target: Node3D) -> void:
	if n is CharacterModel and pool.has(n) and n.get_meta("state", "") != "down":
		_set_state(n, state, {"target": target})


func nearby(at: Vector3, radius: float) -> Array:
	return pool.filter(func(n): return is_instance_valid(n) and n.get_meta("state", "") != "down" and n.global_position.distance_to(at) < radius)


## Un disparo o un arma a la vista: unos levantan las manos y otros salen corriendo.
func panic(at: Vector3, radius: float) -> void:
	for n: CharacterModel in nearby(at, radius):
		var trait_: String = (n.get_meta("person") as Dictionary).get("trait", "respetuoso")
		var runs: bool = trait_ == "agresivo" or (radius > 20.0 and GameState.chance(0.7))
		_set_state(n, "flee" if runs else "surrender", {"target": player, "calm": 8.0})


func knock_down(n: Node3D) -> void:
	if n is CharacterModel and pool.has(n):
		_set_state(n, "down", {"calm": 45.0})


# ---------------------------------------------------------------- bucle
func _spawn_one() -> void:
	var sex := "M" if GameState.chance(0.55) else "F"
	var person := director.make_citizen(player.global_position, sex)
	var n := CharacterModel.npc(person)
	add_child(n)
	n.set_meta("person", person)
	n.add_to_group("npcs")
	# fuera del grupo "streamable": aquí `visible` significa "colocado"; el recorte por cámara lo hace el motor
	pool.append(n)
	if not _place(n, true):
		n.visible = false
		n.set_meta("state", "idle")


func _held(n: Node3D) -> bool:
	return not stops.subject.is_empty() and stops.subject.get("npc") == n


func _think(n: CharacterModel) -> void:
	var here := player.global_position
	var d := n.global_position.distance_to(here)
	if _held(n) and d > 30.0 and not stops.menu_open:
		stops.subject = {}  # el agente se ha ido sin despedirse
	if (d > 95.0 or not n.visible) and not _held(n):
		if _place(n, false):
			# nueva identidad al reaparecer en otro sitio
			n.set_meta("person", director.make_citizen(n.global_position, (n.get_meta("person") as Dictionary).sex))
			n.visible = true
		else:
			n.visible = false
		return
	n.anim.active = d < 45.0
	var calm: float = n.get_meta("calm", 0.0)
	if calm > 0.0:
		n.set_meta("calm", calm - 0.25 * ceilf(pool.size() / 8.0))
		if calm - 0.25 * ceilf(pool.size() / 8.0) <= 0.0 and n.get_meta("state") in ["surrender", "flee", "down"]:
			_set_state(n, "walk" if n.has_meta("route") else "idle", {})


func _process(delta: float) -> void:
	if world == null or player == null:
		return
	pool = pool.filter(func(n): return is_instance_valid(n) and n.get_parent() == self)
	_spawn_t -= delta
	if _spawn_t <= 0.0 and pool.size() < capacity():
		_spawn_t = 0.35  # uno cada poco para no dar tirones
		if not _routes_near(player.global_position, 75.0).is_empty():
			_spawn_one()
	_think_t -= delta
	if _think_t <= 0.0 and not pool.is_empty():
		_think_t = 0.25
		for k in mini(8, pool.size()):
			_cursor = (_cursor + 1) % pool.size()
			_think(pool[_cursor])
	_move(delta)
	_contact()


func _move(delta: float) -> void:
	for n: CharacterModel in pool:
		if not n.visible:
			continue
		if _held(n):
			if n.get_meta("state") != "aside":
				_set_state(n, "aside", {})
			var to_me := player.global_position - n.global_position
			n.rotation.y = atan2(-to_me.x, -to_me.z)
			continue
		var state: String = n.get_meta("state")
		if state == "walk":
			var route: PackedVector3Array = n.get_meta("route")
			var pause: float = n.get_meta("pause", 0.0)
			if pause > 0.0:  # parado un rato: mira el escaparate, el móvil...
				n.set_meta("pause", pause - delta)
				if pause - delta <= 0.0:
					_walk_anim(n)
				continue
			if GameState.rng.randf() < delta * 0.025:
				n.set_meta("pause", GameState.rng.randf_range(1.5, 6.0))
				_play(n, "Idle")
				continue
			var dir_: int = n.get_meta("dir", 1)
			var i: int = posmod(n.get_meta("i"), route.size())
			var before: Vector3 = route[posmod(i - dir_, route.size())]
			var side := ((route[i] - before) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
			var to := route[i] + side * float(n.get_meta("lane", 0.0)) - n.global_position
			var flat := Vector2(to.x, to.z).length()
			if flat < 0.3:
				n.set_meta("i", posmod(i + dir_, route.size()))
				continue
			if n.global_position.distance_squared_to(player.global_position) < 1.0:
				continue  # no atropella al agente
			var move := minf(flat, float(n.get_meta("speed", 1.25)) * delta)
			n.global_position += to.normalized() * move
			# pisadas solo de quien se tiene al lado
			if n.global_position.distance_squared_to(player.global_position) < 144.0:
				var gone: float = n.get_meta("stepped", 0.0) + move
				if gone > 0.7:
					gone = 0.0
					AudioBank.footstep(n, -14.0)
				n.set_meta("stepped", gone)
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 6.0))
		elif state == "flee":
			var away := (n.global_position - player.global_position) * Vector3(1, 0, 1)
			n.global_position += away.normalized() * 3.6 * delta
			n.global_position.y = world.chunks.gen.height(n.global_position.x, n.global_position.z) + 0.05
			n.rotation.y = atan2(-away.x, -away.z)


func _contact() -> void:
	if player.vehicle != null or GameState.ui_open != 0 or stops.contact_active:
		return
	for n: CharacterModel in pool:
		if not n.visible or n.global_position.distance_to(player.global_position) > 2.2 or _held(n):
			continue
		var person: Dictionary = n.get_meta("person")
		var armed := player.weapons != null and player.weapons.is_armed()
		if armed:
			return
		GameState.set_prompt("[E] Identificar a %s" % person.name)
		if Input.is_action_just_pressed("interact"):
			director.greet(person)
			stops.open_ped_menu(person, n, {"ped": true})
		return
