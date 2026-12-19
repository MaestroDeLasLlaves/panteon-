class_name TrafficAI
extends Node
## Tráfico y civiles IA: circulación por carriles (anillo exterior + rotonda central),
## semáforos, distancia de seguridad y cesión de paso a sirenas (modo 3).

var ring_path: PackedVector3Array
var round_path: PackedVector3Array
var ring_back: PackedVector3Array   # carril interior del anillo, en sentido contrario
var world: Node3D
var target_ring := 9
var target_round := 4
var _check_t := 0.0


## Ajusta la densidad al preset gráfico (solo ocurre al cambiarlo).
func set_density(ring: int, rnd: int) -> void:
	var have := {true: 0, false: 0}
	for c in cars():
		var car := c as TrafficCar
		if car.road_path or car.support_kind != "" or car.state != TrafficCar.State.DRIVING:
			continue
		var is_ring := car.path == ring_path or car.path == ring_back
		have[is_ring] += 1
		if have[is_ring] > (ring if is_ring else rnd):
			have[is_ring] -= 1
			car.remove_from_group("traffic_cars")
			car.queue_free()
	for i in ring - have[true]:
		var lane := ring_path if i % 2 == 0 else ring_back
		spawn_car(lane, int(float(i) / maxi(1, ring - have[true]) * lane.size()) + 3, GameState.rng.randf_range(9.0, 13.0))
	for i in rnd - have[false]:
		spawn_car(round_path, int(float(i) / maxi(1, rnd - have[false]) * round_path.size()) + 2, GameState.rng.randf_range(5.5, 7.5))
	target_ring = ring
	target_round = rnd


func setup(w: Node3D, ring: PackedVector3Array, rnd: PackedVector3Array) -> void:
	add_to_group("traffic")
	target_ring = GraphicsScaler.value("traffic_ring")
	target_round = GraphicsScaler.value("traffic_round")
	world = w
	var holder := Node3D.new()   # conductores de reserva, ya creados
	holder.visible = false
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	holder.add_to_group("driver_pool")
	add_child(holder)
	for i in 14:
		var sex := "M" if i % 5 < 3 else "F"
		var model := CharacterModel.npc({"sex": sex})
		model.set_meta("sex", sex)
		holder.add_child(model)
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_path = ring
	round_path = rnd
	ring_back = WorldBuilder.rounded_square(WorldBuilder.HALF - WorldBuilder.LANE_OFF, WorldBuilder.CORNER_R - WorldBuilder.LANE_OFF, 6.0)
	ring_back.reverse()
	for i in target_ring:
		var lane := ring_path if i % 2 == 0 else ring_back
		spawn_car(lane, int(float(i) / target_ring * lane.size()), GameState.rng.randf_range(9.0, 13.0))
	for i in target_round:
		spawn_car(round_path, int(float(i) / target_round * round_path.size()), GameState.rng.randf_range(5.5, 7.5))


func spawn_car(path: PackedVector3Array, start: int, cruise: float, kind: String = "") -> TrafficCar:
	var owner_p := GameState.make_person()
	var v := GameState.make_vehicle(owner_p)
	var car := TrafficCar.new()
	car.name = "Car_" + String(v.plate).replace(" ", "")
	car.build(v.color as Color, kind)
	car.person = owner_p
	car.vehicle = v
	car.cruise = cruise
	world.add_child(car)
	if kind == "" and GameState.rng.randf() < 0.18:
		car.profile = "agresivo"
	car.set_path(path, start)
	return car


func cars() -> Array:
	return get_tree().get_nodes_in_group("traffic_cars")


func candidate_ahead(origin: Vector3, forward: Vector3, max_d: float = 38.0) -> TrafficCar:
	var best: TrafficCar = null
	var bd := max_d
	var right := forward.cross(Vector3.UP)
	for c in cars():
		var car := c as TrafficCar
		if car.state != TrafficCar.State.DRIVING or car.support_kind != "":
			continue
		var rel := car.global_position - origin
		var ahead := rel.dot(forward)
		if ahead < 4.0 or ahead > bd or absf(rel.dot(right)) > 7.0:
			continue
		if (-car.global_transform.basis.z).dot(forward) < 0.4:
			continue
		bd = ahead
		best = car
	return best


func spawn_far_from(pos: Vector3, min_d: float) -> TrafficCar:
	for i in 12:
		var k := GameState.rng.randi() % ring_path.size()
		if ring_path[k].distance_to(pos) > min_d:
			return spawn_car(ring_path, k, GameState.rng.randf_range(9.0, 13.0))
	return null


func _process(delta: float) -> void:
	_check_t += delta
	if _check_t < 3.0:
		return
	_check_t = 0.0
	var normal := 0
	for c in cars():
		var car := c as TrafficCar
		if not car.road_path and car.support_kind == "" and car.state != TrafficCar.State.WRECK:
			normal += 1
	if normal < target_ring + target_round - 2:
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		spawn_far_from(pl.global_position if pl != null else Vector3.ZERO, 90.0)
