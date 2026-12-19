class_name SmartTrafficDirectorAI
extends Node
## Director del tráfico por demanda: reparte coches por las carreteras cercanas según el tipo de vía,
## la zona y la hora; los lleva de un tramo a otro (cruces y glorietas) y da a algunos conductores
## conductas infractoras que el jugador puede ver y denunciar.

const HOUR_SECONDS := 90.0          # una hora del juego
const INFRACTOR_RATE := 0.10
const SPAWN_MIN := 110.0
const SPAWN_MAX := 270.0
const DESPAWN := 340.0
## hora -> intensidad del tráfico (0..1)
const CURVE := [[0.0, 0.18], [5.0, 0.15], [7.0, 0.65], [8.5, 1.0], [10.0, 0.7], [12.5, 0.75], [14.5, 1.0],
	[16.5, 0.65], [19.0, 0.95], [21.0, 0.6], [23.0, 0.3], [24.0, 0.18]]
const URBAN := ["Calle", "Avenida", "Circunval"]

var hour := 8.5
var world: WorldBuilder
var traffic: TrafficAI
var player: Node3D
var patrol: Node3D
var social: SocialDirectorAI
var _spawn_t := 0.0
var _think_t := 0.0
var _watch_t := 0.0
var _say_t := 0.0
var _rng := RandomNumberGenerator.new()


func setup(w: WorldBuilder, t: TrafficAI, p: Node3D, v: Node3D, s: SocialDirectorAI) -> void:
	add_to_group("traffic_director")
	world = w
	traffic = t
	player = p
	patrol = v
	social = s
	_rng.seed = 2024


func factor() -> float:
	for i in range(1, CURVE.size()):
		if hour <= float(CURVE[i][0]):
			return remap(hour, CURVE[i - 1][0], CURVE[i][0], CURVE[i - 1][1], CURVE[i][1])
	return float(CURVE[CURVE.size() - 1][1])


func clock_text() -> String:
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]


func road_cars() -> Array:
	return traffic.cars().filter(func(c): return (c as TrafficCar).road_path)


func _process(delta: float) -> void:
	hour = fmod(hour + delta / HOUR_SECONDS, 24.0)
	_say_t = maxf(0.0, _say_t - delta)
	_spawn_t -= delta
	_think_t -= delta
	_watch_t -= delta
	if _think_t <= 0.0:
		_think_t = 0.2
		_think()
	if _watch_t <= 0.0:
		_watch_t = 0.4
		_watch()
	if _spawn_t <= 0.0:
		_spawn_t = 0.7
		_balance()


# ---------------------------------------------------------------- red viaria
func _roads() -> RoadNetworkGenerator:
	return world.chunks.gen.roads


func _weight(road: Dictionary) -> float:
	var re := get_tree().get_first_node_in_group("road_events") as RoadEventDirector
	if re != null and re.is_road_blocked(road):
		return 0.0
	var level: int = road.level
	if level >= 5 or road.name == "Servicio":
		return 0.0
	if level == 1:
		return 1.0
	if level == 2:
		return 0.7
	if level == 4:
		return 0.05
	for u in URBAN:
		if String(road.name).begins_with(u):
			return 0.85
	return 0.2 if String(road.from) == "" else 0.45  # los accesos sin salida apenas tienen paso


func _limit(road: Dictionary) -> float:
	match int(road.level):
		1: return 120.0
		2: return 60.0
		4: return 30.0
	for u in URBAN:
		if String(road.name).begins_with(u):
			return 50.0
	return 90.0


## Carril derecho de una vía en un sentido, desde el índice `from`.
func _lane(road: Dictionary, forward: bool, from: int = -1) -> PackedVector3Array:
	var src: PackedVector3Array = road.pts
	if not forward:
		src = src.duplicate()
		src.reverse()
		from = -1 if from < 0 else src.size() - 1 - from
	var off := float(road.width) * 0.25
	var out := PackedVector3Array()
	for i in range(maxi(0, from), src.size()):
		var d := (src[mini(i + 1, src.size() - 1)] - src[maxi(i - 1, 0)]) * Vector3(1, 0, 1)
		out.append(src[i] + d.normalized().cross(Vector3.UP) * off + Vector3(0, 0.05, 0))
	return out


## Siguiente tramo al final del carril: {pts, road, forward, turn, roundabout}.
func _next_leg(car: TrafficCar) -> Dictionary:
	var gen_roads := _roads()
	var leg: Dictionary = car.get_meta("leg")
	var road: Dictionary = leg.road
	var src: PackedVector3Array = road.pts
	var end: Vector3 = src[src.size() - 1] if leg.forward else src[0]
	var heading := Vector3.ZERO
	var n := car.path.size()
	if n >= 2:
		heading = ((car.path[n - 1] - car.path[n - 2]) * Vector3(1, 0, 1)).normalized()

	for r: Dictionary in gen_roads.roundabouts:
		var reach := float(r.radius) + 18.0
		if Vector2(end.x - r.pos.x, end.z - r.pos.z).length() < reach:
			var exits: Array = []
			for other: Dictionary in gen_roads.roads:
				if _weight(other) <= 0.0 or not (other.rect as Rect2).grow(reach).has_point(Vector2(r.pos.x, r.pos.z)):
					continue
				var p: PackedVector3Array = other.pts
				for fw in [true, false]:
					var a: Vector3 = p[0] if fw else p[p.size() - 1]
					if Vector2(a.x - r.pos.x, a.z - r.pos.z).length() < reach and not (other == road and fw != leg.forward):
						exits.append({"road": other, "forward": fw, "from": -1, "w": _weight(other)})
			if not exits.is_empty():
				var pick: Dictionary = _weighted(exits)
				var lane := _lane(pick.road, pick.forward)
				return _through_roundabout(r, end, lane, pick)

	var options: Array = []
	var seen := {road: true}
	for seg in gen_roads._hash.get(Vector2i(floori(end.x / RoadNetworkGenerator.CELL), floori(end.z / RoadNetworkGenerator.CELL)), []):
		var other: Dictionary = gen_roads.roads[seg[6]]
		if seen.has(other) or _weight(other) <= 0.0:
			continue
		var a: Vector3 = seg[0]
		if Vector2(a.x - end.x, a.z - end.z).length() > 18.0 or absf(a.y - end.y) > 2.5:
			continue
		seen[other] = true
		var p: PackedVector3Array = other.pts
		var k := 0
		var best := 1.0e9
		for i in p.size():
			var d := p[i].distance_squared_to(end)
			if d < best:
				best = d
				k = i
		for fw in [true, false]:
			var ahead := (p.size() - 1 - k) if fw else k
			if ahead < 4:
				continue
			var dir := ((p[k + (3 if fw else -3)] - p[k]) * Vector3(1, 0, 1)).normalized()
			if dir.dot(heading) > -0.75:  # nada de giros en U en un cruce
				options.append({"road": other, "forward": fw, "from": k, "w": _weight(other), "dir": dir})
	if not options.is_empty():
		var pick: Dictionary = _weighted(options)
		var turn := signf(heading.cross(pick.dir).y) if heading.angle_to(pick.dir) > 0.55 else 0.0
		return {"pts": _lane(pick.road, pick.forward, pick.from), "road": pick.road, "forward": pick.forward,
			"turn": -int(turn), "roundabout": {}}
	# fondo de saco: media vuelta
	return {"pts": _lane(road, not leg.forward), "road": road, "forward": not leg.forward, "turn": -1, "roundabout": {}}


## Entra en la glorieta, la recorre en sentido antihorario y sale por el carril elegido.
func _through_roundabout(r: Dictionary, end: Vector3, lane: PackedVector3Array, pick: Dictionary) -> Dictionary:
	var c: Vector3 = r.pos
	var radius := float(r.radius) + 1.0
	var a0 := atan2(end.z - c.z, end.x - c.x) - 0.35
	var a1 := atan2(lane[0].z - c.z, lane[0].x - c.x) + 0.35
	var sweep := fposmod(a0 - a1, TAU)
	var pts := PackedVector3Array()
	var steps := maxi(2, int(sweep * radius / 5.0))
	for i in steps + 1:
		var a := a0 - sweep * float(i) / steps
		pts.append(Vector3(c.x + cos(a) * radius, c.y + 0.09, c.z + sin(a) * radius))
	pts.append_array(lane)
	return {"pts": pts, "road": pick.road, "forward": pick.forward, "turn": 1, "roundabout": {"c": c, "r": radius}}


func _weighted(list: Array) -> Dictionary:
	var total := 0.0
	for o in list:
		total += float(o.w)
	var x := _rng.randf() * total
	for o in list:
		x -= float(o.w)
		if x <= 0.0:
			return o
	return list[list.size() - 1]


# ---------------------------------------------------------------- población
func _balance() -> void:
	var cars := road_cars()
	for c in cars:
		var car := c as TrafficCar
		if car.state == TrafficCar.State.DRIVING and car.global_position.distance_to(player.global_position) > DESPAWN:
			car.remove_from_group("traffic_cars")
			car.queue_free()
	_city_density()
	var spots := _spots()
	if spots.is_empty():
		return
	var sum := 0.0
	for s in spots:
		sum += float(s.w)
	# los coches de la circunvalación que ya rodean al jugador cuentan contra el cupo
	var busy := 0
	for c in traffic.cars():
		if not (c as TrafficCar).road_path and (c as Node3D).global_position.distance_to(player.global_position) < 250.0:
			busy += 1
	var budget := maxi(3, int(GraphicsScaler.value("traffic_ring")) + 3 - busy / 2 - (3 if busy > 6 else 0))
	var want := int(round(budget * factor() * clampf(sum / 8.0, 0.2, 1.0)))
	if cars.size() >= want:
		return
	var spot: Dictionary = _weighted(spots)
	for c in traffic.cars():
		if (c as Node3D).global_position.distance_to(spot.pos) < 28.0:
			return
	spawn_on(spot.road, spot.forward, spot.idx)


func _spots() -> Array:
	var out: Array = []
	var at := player.global_position
	for road: Dictionary in _roads().roads:
		var w := _weight(road)
		if w <= 0.0 or not (road.rect as Rect2).grow(SPAWN_MAX).has_point(Vector2(at.x, at.z)):
			continue
		var pts: PackedVector3Array = road.pts
		for i in range(3, pts.size() - 6, 5):
			var d := Vector2(pts[i].x - at.x, pts[i].z - at.z).length()
			if d > SPAWN_MIN and d < SPAWN_MAX and road.tunnel[i] == 0:
				out.append({"road": road, "idx": i, "pos": pts[i], "w": w, "forward": _rng.randf() < 0.5})
	return out


func spawn_on(road: Dictionary, forward: bool, idx: int) -> TrafficCar:
	var lane := _lane(road, forward, idx)
	if lane.size() < 4:
		return null
	var limit := _limit(road)
	var car := traffic.spawn_car(lane, 1, limit / 3.6 * _rng.randf_range(0.78, 0.98))
	car.road_path = true
	car.on_path_end = _advance
	car.speed_limit = limit
	car.speed = car.cruise * 0.8
	car.set_meta("leg", {"road": road, "forward": forward})
	_dress(car, road, lane[0])
	_profile(car)
	return car


func _advance(car: TrafficCar) -> void:
	var leg: Dictionary = car.get_meta("next") if car.has_meta("next") else _next_leg(car)
	car.remove_meta("next")
	car.set_meta("leg", {"road": leg.road, "forward": leg.forward})
	car.path = leg.pts
	car.idx = mini(1, car.path.size() - 1)
	car.yield_rb = leg.roundabout
	car.speed_limit = _limit(leg.road)
	car.cruise = minf(car.speed_limit / 3.6 * float(car.get_meta("pace", 0.9)), 30.0)
	if car.kind_slow > 0.0:
		car.cruise = minf(car.cruise, car.kind_slow)
	car.set_signal_side(0)


## Intermitentes antes de girar y decisión anticipada del siguiente tramo.
func _think() -> void:
	var re := get_tree().get_first_node_in_group("road_events") as RoadEventDirector
	for c in traffic.cars():
		var car := c as TrafficCar
		if not car.has_meta("profiled"):
			_profile(car)
		if not car.road_path or not car.has_meta("leg") or car.state != TrafficCar.State.DRIVING:
			continue
		if re != null:
			var leg_cur: Dictionary = car.get_meta("leg")
			var fwd := -car.global_transform.basis.z
			for h: Dictionary in re.hazards_near(car.global_position, 28.0):
				if int(h.blocked_lane) == 0:
					var rel := (h.pos as Vector3) - car.global_position
					if rel.dot(fwd) > 4.0 and rel.dot(fwd) < 26.0:
						car.path = _lane(leg_cur.road, not leg_cur.forward)
						car.idx = clampi(car.path.size() - car.idx, 1, car.path.size() - 1)
						car.set_meta("leg", {"road": leg_cur.road, "forward": not leg_cur.forward})
						car.remove_meta("next")
						break
		if car.has_meta("next"):
			continue
		if car.path.size() - car.idx <= 5:
			var leg := _next_leg(car)
			car.set_meta("next", leg)
			car.yield_rb = leg.roundabout
			car.set_signal_side(int(leg.turn))


func _city_density() -> void:
	var f := clampf(factor() * 1.05, 0.3, 1.0)
	var ring := int(round(int(GraphicsScaler.value("traffic_ring")) * f))
	var rnd := int(round(int(GraphicsScaler.value("traffic_round")) * f))
	if absi(ring - traffic.target_ring) >= 2 or absi(rnd - traffic.target_round) >= 2:
		traffic.set_density(ring, rnd)


## Tipo de vehículo según la zona: tractores en campo, furgonetas/SUV/compactos en ciudad y camiones en puertos.
func _dress(car: TrafficCar, road: Dictionary, at: Vector3) -> void:
	var near := {}
	for s in world.chunks.gen.sites:
		if Vector2(s.pos.x - at.x, s.pos.z - at.z).length() < 420.0:
			near[s.type] = true
	var roll := _rng.randf()
	var farm: bool = int(road.level) == 4 or near.has("pueblo_agricola") or near.has("cooperativa") or near.has("granja")
	var port: bool = near.has("puerto_comercial") or near.has("poligono")
	var coast: bool = at.z > world.chunks.gen.coast_z(at.x) - 320.0
	if farm and int(road.level) >= 3 and roll < 0.28:
		car.make_kind("tractor")
	elif port and roll < 0.36:
		car.make_kind("camion")
	elif coast and roll < 0.24:
		car.make_kind("autocaravana")
	elif int(road.level) == 1 and roll < 0.16:
		car.make_kind("camion")
	elif roll < 0.14:
		car.make_kind("van")
	elif roll < 0.40:
		car.make_kind("suv")
	elif roll < 0.70:
		car.make_kind("compact")


func _profile(car: TrafficCar) -> void:
	car.set_meta("profiled", true)
	car.set_meta("pace", _rng.randf_range(0.8, 0.98))
	if car.support_kind != "" or car.kind_slow > 0.0:
		return
	var crime := float(social.zone_profile(car.global_position).crime) if social != null else 20.0
	if _rng.randf() >= INFRACTOR_RATE * (0.6 + crime / 50.0):
		return
	var x := _rng.randf()
	car.profile = "veloz" if x < 0.4 else ("semaforo" if x < 0.6 else ("ebrio" if x < 0.8 else "temerario"))
	match car.profile:
		"veloz":
			car.set_meta("pace", _rng.randf_range(1.3, 1.55))
			car.cruise *= 1.55
		"ebrio":
			car.person["alcohol"] = snappedf(_rng.randf_range(0.55, 1.05), 0.01)
			car.cruise *= 0.85
		"temerario":
			car.cruise *= 1.2


# ---------------------------------------------------------------- infracciones a la vista
func _watch() -> void:
	if _say_t > 0.0:
		return
	for c in traffic.cars():
		var car := c as TrafficCar
		if car.state != TrafficCar.State.DRIVING or car.vehicle.has("infraccion"):
			continue
		if minf(car.global_position.distance_to(patrol.global_position), car.global_position.distance_to(player.global_position)) > 60.0:
			continue
		var what := ""
		if car.ran_red:
			what = "se ha saltado un semáforo en rojo"
		elif car.speed * 3.6 > car.speed_limit + 12.0:
			what = "va a %d km/h en una vía de %d" % [int(car.speed * 3.6), int(car.speed_limit)]
		elif car.profile == "ebrio" and car.speed > 3.0:
			what = "circula haciendo eses"
		elif car.profile == "temerario" and car.lane_changing:
			what = "cambia de carril de golpe sin señalizar"
		if what != "":
			car.vehicle["infraccion"] = what
			_say_t = 9.0
			GameState.say("Infracción a la vista: %s %s." % [car.vehicle.plate, what], UIKit.WARN)
			return
