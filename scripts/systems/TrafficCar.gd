class_name TrafficCar
extends AnimatableBody3D
## Coche civil/IA: sigue un carril cerrado, respeta semáforos y distancia de seguridad,
## cede el paso a sirenas en modo 3, hace paradas de tráfico y puede huir o actuar de apoyo.

signal stopped
signal arrived

enum State { DRIVING, PULLING, STOPPED, FLEEING, SUPPORT_STOP, WRECK }

const CAR_LENGTH := 4.7
const CAR_MODEL := "res://assets/models/Civilian_Car.glb"
const CAR_MODELS := {
	"sedan": "res://assets/models/Civilian_Car.glb",
	"compact": "res://assets/models/Civilian_Compact.glb",
	"suv": "res://assets/models/Civilian_SUV.glb",
	"van": "res://assets/models/Civilian_Van.glb",
	"truck": "res://assets/models/Civilian_Truck.glb",
	"ambulancia": "res://assets/models/Ambulance_UVI.glb",
	"grua": "res://assets/models/Civilian_Truck.glb",
	"patrulla": "res://assets/models/Patrol_CNP.glb",
	"patrulla_gc": "res://assets/models/Patrol_GC.glb",
	"uip": "res://assets/models/Van_UIP.glb",
	"seprona": "res://assets/models/SUV_Seprona.glb",
	"bomberos": "res://assets/models/Firetruck_BUP.glb",
	"moto": "res://assets/models/Moto_Police.glb",
}
const CIV_VARIANTS := ["compact", "sedan", "suv", "van"]
const PAINTED := ["MAT_Body", "MAT_Door", "MAT_Hood", "MAT_Trunk", "MAT_Stripe"]

var state: int = State.DRIVING
var path: PackedVector3Array = PackedVector3Array()
var idx := 0
var cruise := 11.0
var flee_speed := 24.0
var speed := 0.0
var lane_offset := 0.0
var lane_target := 0.0
var person: Dictionary = {}
var vehicle: Dictionary = {}
var driver_model: Node3D
var support_kind := ""
var support_target := Vector3.ZERO
var wanted_by_callout := ""
var surrender_timer := 0.0
var yielding := false
var _pull_t := 0.0
var _blink_t := 0.0
var _blinkers: Array[MeshInstance3D] = []
var _flash_t := 0.0
var _flashers: Array[OmniLight3D] = []
var _despawn_t := 0.0
var vis: Node3D
var _steer_nodes: Array[Node3D] = []
var _spin_nodes: Array[Node3D] = []
var _prev_speed := 0.0
var _prev_yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _spin := 0.0
var _steer_vis := 0.0
var _overtake_t := 0.0
var _paint: StandardMaterial3D
var _anim: AnimationPlayer
var _model_node: Node3D
var _seat_local := Vector3(-0.43, 0.19, 0.02)
var _wheel_r := 0.36
var _car_len := CAR_LENGTH
var _model_kind := "sedan"
var damage: VehicleDamageSystem
var els: ELSController
# tráfico por carreteras (SmartTrafficDirectorAI)
var road_path := false          # trayecto abierto: al acabar se pide el siguiente tramo
var on_path_end: Callable
var yield_rb := {}              # glorieta por delante: {c, r}
var speed_limit := 50.0
var profile := "normal"         # veloz | semaforo | ebrio | temerario
var kind_slow := 0.0            # velocidad máxima de tractores y vehículos pesados (m/s)
var ran_red := false
var lane_changing := false
var signal_side := 0            # -1 izquierda, 1 derecha
var _left_blinkers: Array[MeshInstance3D] = []
var _weave_t := 0.0
# conductor: sin él el coche no se mueve
var has_driver := true
var crashes := 0
var _crash_t := 0.0        # segundos parado tras un golpe
var _immune_t := 0.0
var _wait_t := 0.0         # paciencia delante de un obstáculo
var _dodge_t := 0.0        # volantazo para esquivar
var _dodge_to := 0.0
var _seat_t := 0.0
var _blind_t := 0.0        # despiste al volante (solo agresivos): así a veces chocan
var _road_events: RoadEventDirector
static var _last_seat := -1   # como mucho un conductor nuevo por fotograma


func build(color: Color, kind: String = "", variant: String = "") -> void:
	collision_layer = 2
	collision_mask = 0
	sync_to_physics = false
	vis = Node3D.new()
	vis.name = "Visual"
	add_child(vis)
	add_to_group("traffic_cars")
	if kind == "patrulla" and GameState.corp == GameState.Corp.GC:
		_model_kind = "patrulla_gc"
	elif kind != "" and CAR_MODELS.has(kind):
		_model_kind = kind
	elif variant != "" and CAR_MODELS.has(variant):
		_model_kind = variant
	else:
		_model_kind = CIV_VARIANTS[absi(GameState.rng.randi()) % CIV_VARIANTS.size()]
	_load_model(_model_kind, kind != "")
	set_body_color(color)
	var motor := EngineAudio.new()
	motor.idle_on = func(): return state != State.WRECK
	add_child(motor)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.05, 1.56 if _model_kind in ["compact", "sedan"] else 2.25, _car_len)
	cs.shape = box
	cs.position = Vector3(0, box.size.y * 0.5 + 0.18, 0)
	add_child(cs)
	damage = VehicleDamageSystem.new()
	add_child(damage)
	damage.setup(self, _model_node)
	if kind != "":
		support_kind = kind
		if _model_node.find_child("Lightbar", true, false) != null:
			els = ELSController.new()
			add_child(els)
			els.setup(self, _model_node, null)
			els.set_mode(3)
		else:
			var lc := Color("#0088ff") if kind == "patrulla" else (Color("#ff8800") if kind == "grua" else Color("#ff3030"))
			for sx in [-0.5, 0.5]:
				var o := OmniLight3D.new()
				o.light_color = lc
				o.omni_range = 14.0
				o.light_energy = 0.0
				o.position = Vector3(sx, 2.2, 0)
				add_child(o)
				_flashers.append(o)


func set_signal_side(side: int) -> void:
	signal_side = side
	for b in _blinkers:
		b.visible = side == 1
	for b in _left_blinkers:
		b.visible = side == -1


## Reemplaza la carrocería por un tipo concreto (`camion`, `autocaravana` o `tractor` rural).
func make_kind(kind: String) -> void:
	match kind:
		"camion", "truck":
			_swap_variant("truck")
			kind_slow = 22.0
			vehicle["make"] = "Iveco"
			vehicle["model"] = "Eurocargo (reparto)"
		"autocaravana", "van":
			_swap_variant("van")
			kind_slow = 23.0 if kind == "autocaravana" else 0.0
			vehicle["make"] = "Fiat"
			vehicle["model"] = "Ducato" + (" autocaravana" if kind == "autocaravana" else " furgón")
		"suv":
			_swap_variant("suv")
			vehicle["make"] = "Toyota"
			vehicle["model"] = "RAV4"
		"compact":
			_swap_variant("compact")
			vehicle["make"] = "SEAT"
			vehicle["model"] = "Ibiza"
		"tractor":
			for child in vis.get_children():
				(child as Node3D).visible = false
			var box := func(size: Vector3, at: Vector3, color: Color):
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = size
				mi.mesh = bm
				mi.position = at
				var m := StandardMaterial3D.new()
				m.albedo_color = color
				m.roughness = 0.55
				mi.material_override = m
				vis.add_child(mi)
			var green := Color("#2f7a34")
			box.call(Vector3(1.0, 0.75, 1.7), Vector3(0, 1.15, -0.9), green)
			box.call(Vector3(1.3, 0.25, 1.4), Vector3(0, 0.9, 0.55), green)
			box.call(Vector3(1.25, 1.05, 1.15), Vector3(0, 2.0, 0.55), Color(0.35, 0.45, 0.5))
			box.call(Vector3(1.4, 0.12, 1.35), Vector3(0, 2.6, 0.55), green)
			box.call(Vector3(0.1, 0.9, 0.1), Vector3(0.35, 1.95, -0.7), Color("#15161a"))
			for w in [[0.85, 0.78, 0.8], [0.45, 0.45, -1.45]]:
				for sx in [-1.0, 1.0]:
					var wheel := MeshInstance3D.new()
					var cm := CylinderMesh.new()
					cm.top_radius = w[0]
					cm.bottom_radius = w[0]
					cm.height = 0.42
					wheel.mesh = cm
					wheel.rotation.z = PI * 0.5
					wheel.position = Vector3(sx * 0.95, w[1], w[2])
					var rubber := StandardMaterial3D.new()
					rubber.albedo_color = Color("#141416")
					rubber.roughness = 0.9
					wheel.material_override = rubber
					vis.add_child(wheel)
			kind_slow = 7.0
			vehicle["make"] = "Agrícola"
			vehicle["model"] = "Tractor"
	if kind_slow > 0.0:
		cruise = minf(cruise, kind_slow)


func _swap_variant(v_key: String) -> void:
	if _model_kind == v_key or not CAR_MODELS.has(v_key):
		return
	_model_kind = v_key
	var col := _paint.albedo_color if _paint != null else Color.WHITE
	for c in vis.get_children():
		c.queue_free()
	_spin_nodes.clear()
	_steer_nodes.clear()
	_blinkers.clear()
	_left_blinkers.clear()
	_load_model(v_key, false)
	set_body_color(col)
	if damage != null:
		damage.setup(self, _model_node)


func set_body_color(color: Color) -> void:
	if _paint != null and not (_model_kind in ["ambulancia", "patrulla", "patrulla_gc", "uip", "seprona", "bomberos"]):
		_paint.albedo_color = color


func _load_model(v_key: String, emergency_livery: bool) -> void:
	var mpath: String = CAR_MODELS.get(v_key, CAR_MODEL)
	_model_node = (load(mpath) as PackedScene).instantiate() as Node3D
	vis.add_child(_model_node)
	_paint = StandardMaterial3D.new()
	_paint.roughness = 0.20
	_paint.metallic = 0.42
	_paint.clearcoat_enabled = true
	_paint.clearcoat_roughness = 0.06
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.35, 0.48, 0.60, 0.34)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.04
	var seat_m := _model_node.find_child("Seat_driver", true, false) as Node3D
	_seat_local = seat_m.position if seat_m != null else Vector3(-0.43, 0.20, 0.02)
	var min_z := 9.0
	var max_z := -9.0
	for n in _model_node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var bb := mi.get_aabb()
		min_z = minf(min_z, mi.position.z + bb.position.z)
		max_z = maxf(max_z, mi.position.z + bb.end.z)
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mat == null:
				continue
			var nm := String(mat.resource_name)
			if nm.to_lower().contains("tire"):
				var tr := StandardMaterial3D.new()
				tr.resource_name = nm
				tr.albedo_color = Color(0.03, 0.032, 0.036)
				tr.roughness = 0.94
				tr.metallic = 0.0
				tr.metallic_specular = 0.10
				mi.set_surface_override_material(s, tr)
			elif nm.to_lower().contains("glass") or nm.to_lower().contains("windshield"):
				var gl := glass.duplicate() as StandardMaterial3D
				gl.resource_name = nm
				mi.set_surface_override_material(s, gl)
			elif not emergency_livery and nm in ["MAT_Body", "MAT_Door", "MAT_Hood", "MAT_Trunk"]:
				mi.set_surface_override_material(s, _paint)
	_car_len = clampf(max_z - min_z, 3.8, 7.4) if max_z > min_z else CAR_LENGTH
	var found := _model_node.find_children("*", "AnimationPlayer", true, false)
	if found.size() > 0:
		_anim = found[0] as AnimationPlayer
	for key in ["FL", "FR", "RL", "RR"]:
		var wheel := _model_node.find_child("Wheel_" + key, true, false) as Node3D
		if wheel == null:
			continue
		if key == "FL":
			_wheel_r = clampf(wheel.position.y, 0.30, 0.55)
		var steer := Node3D.new()
		vis.add_child(steer)
		steer.position = wheel.position
		var spin := Node3D.new()
		steer.add_child(spin)
		var at := Transform3D(wheel.basis, Vector3.ZERO)
		wheel.owner = null
		wheel.get_parent().remove_child(wheel)
		spin.add_child(wheel)
		wheel.transform = at
		_spin_nodes.append(spin)
		if key.begins_with("F"):
			_steer_nodes.append(steer)
	var amber := StandardMaterial3D.new()
	amber.albedo_color = Color("#ff9900")
	amber.emission_enabled = true
	amber.emission = Color("#ff9900")
	amber.emission_energy_multiplier = 4.0
	for sz in [-_car_len * 0.48, _car_len * 0.48]:
		var b := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.12, 0.10, 0.12)
		b.mesh = bb
		b.position = Vector3(0.92, _wheel_r + 0.35, sz)
		b.material_override = amber
		b.visible = false
		vis.add_child(b)
		_blinkers.append(b)
		var lb := b.duplicate() as MeshInstance3D
		lb.position.x = -0.92
		vis.add_child(lb)
		_left_blinkers.append(lb)


func set_path(pts: PackedVector3Array, start_idx: int) -> void:
	path = pts
	idx = start_idx % pts.size()
	var nxt := pts[idx]
	var prev := pts[(idx - 1 + pts.size()) % pts.size()]
	global_position = prev
	var d := nxt - prev
	rotation.y = atan2(-d.x, -d.z)


func ensure_driver() -> void:
	has_driver = true
	if driver_model != null or person.is_empty():
		return
	# se reutiliza uno de la reserva (crearlos sobre la marcha da tirones)
	var holder := get_tree().get_first_node_in_group("driver_pool")
	var sex := str(person.get("sex", ""))
	if holder != null:
		for spare in holder.get_children():
			if str(spare.get_meta("sex", "")) == sex:   # que case con el DNI
				driver_model = spare
				holder.remove_child(spare)
				break
	if driver_model == null:
		driver_model = CharacterModel.npc(person)
		driver_model.set_meta("sex", sex)
	add_child(driver_model)
	driver_model.visible = true
	driver_model.process_mode = Node.PROCESS_MODE_INHERIT
	driver_model.rotation = Vector3.ZERO
	driver_model.position = _seat_local
	var found := driver_model.find_children("*", "AnimationPlayer", true, false)
	if found.size() > 0:
		var ap := found[0] as AnimationPlayer
		for a in ["Sit_Driving", "Idle", "Hands_Up", "Sit_Handcuffed", "Walk"]:
			if ap.has_animation(a):
				ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		ap.play("Sit_Driving")


func begin_pull_over() -> void:
	if state != State.DRIVING:
		return
	state = State.PULLING
	_pull_t = 0.0
	ensure_driver()
	set_signal_side(1)


func release() -> void:
	state = State.DRIVING
	lane_target = 0.0
	if _anim != null:
		_anim.stop()
		if _anim.has_animation("Close_Door_FL"):
			_anim.play("Close_Door_FL")
	set_signal_side(0)
	cruise = maxf(cruise, 9.0)


func flee(spd: float = 22.0) -> void:
	state = State.FLEEING
	flee_speed = spd
	ensure_driver()


func driver_exit() -> Node3D:
	ensure_driver()
	if _anim != null and _anim.has_animation("Open_Door_FL"):
		_anim.play("Open_Door_FL")
	var m := driver_model
	driver_model = null
	has_driver = false
	m.reparent(get_parent(), true)
	var out := global_transform * Vector3(-2.27, 0.0, 0.43)
	m.global_position = Vector3(out.x, global_position.y, out.z)
	m.rotation = Vector3(0, rotation.y + PI * 0.5, 0)
	var found := m.find_children("*", "AnimationPlayer", true, false)
	if found.size() > 0:
		(found[0] as AnimationPlayer).play("Idle")
	return m


func _physics_process(delta: float) -> void:
	if path.size() < 2:
		return
	if _flashers.size() == 2 and (state == State.SUPPORT_STOP or support_kind != ""):
		_flash_t += delta
		var alt := fmod(_flash_t * 5.0, 2.0) < 1.0
		_flashers[0].light_energy = 5.0 if alt else 0.0
		_flashers[1].light_energy = 0.0 if alt else 5.0
	if signal_side != 0 and _blinkers.size() > 0:
		_blink_t += delta
		var on := fmod(_blink_t * 2.5, 2.0) < 1.0
		(_blinkers[0].material_override as StandardMaterial3D).emission_energy_multiplier = 4.0 if on else 0.0
	_visual_motion(delta)
	_seat_driver(delta)
	_immune_t = maxf(0.0, _immune_t - delta)
	if state != State.WRECK and not has_driver:
		speed = 0.0   # nadie al volante
		return
	if _crash_t > 0.0:
		_crash_t -= delta
		speed = 0.0
		_hazards(_crash_t > 0.0)
		return
	match state:
		State.DRIVING, State.FLEEING:
			_drive(delta, false)
		State.PULLING:
			_pull(delta)
		State.STOPPED, State.SUPPORT_STOP:
			speed = 0.0
			if state == State.SUPPORT_STOP:
				_despawn_t += delta
				if _despawn_t > 80.0:
					queue_free()
		State.WRECK:
			speed = 0.0
	if state == State.DRIVING and support_kind != "" and support_target != Vector3.ZERO:
		if global_position.distance_to(support_target) < 14.0:
			state = State.PULLING
			_pull_t = 0.0
			set_signal_side(1)


func _siren_behind() -> bool:
	var fwd := -global_transform.basis.z
	for v in get_tree().get_nodes_in_group("patrol_vehicles"):
		var pv := v as PatrolVehicle
		if pv.els == null or pv.els.mode < 3:
			continue
		var rel := global_position - pv.global_position
		if rel.length() < 70.0 and rel.dot(-pv.global_transform.basis.z) > 0.0 and fwd.dot(-pv.global_transform.basis.z) > 0.3:
			return true
	return false


func _obstacle_limit(fwd: Vector3) -> float:
	var lim := 99.0
	var right := fwd.cross(Vector3.UP)
	for c in get_tree().get_nodes_in_group("traffic_cars"):
		if c == self:
			continue
		var rel := (c as Node3D).global_position - global_position
		var ahead := rel.dot(fwd)
		if ahead > 0.5 and ahead < maxf(18.0, speed * 1.8) and absf(rel.dot(right)) < 2.3:
			var margin := 0.6 if _bold() else 1.5
			# velocidad desde la que aún llega a frenar (los atrevidos apuran más y a veces se comen al de delante)
			var other := c as TrafficCar
			var lead := maxf(0.0, other.speed * fwd.dot(-other.global_transform.basis.z))
			if not other.has_driver or other._crash_t > 0.0 or other.state == State.WRECK:
				margin = 4.5   # deja hueco para poder rodearlo
			var room := sqrt(2.0 * (11.0 if _bold() else 3.8) * maxf(0.0, ahead - CAR_LENGTH - margin)) + lead * 0.85
			if support_kind != "" and (c as TrafficCar).speed < 0.6:
				_overtake_t = 2.5  # un vehículo de apoyo rodea a los que están parados
			if _overtake_t > 0.0 and (ahead > 6.0 or absf(rel.dot(right)) > 0.9):
				room = maxf(room, 3.0)   # ya ha decidido rodearlo: tiene que poder avanzar para abrirse
			lim = minf(lim, room)
	for v in get_tree().get_nodes_in_group("patrol_vehicles"):
		var rel2 := (v as Node3D).global_position - global_position
		var ahead2 := rel2.dot(fwd)
		if ahead2 > 0.5 and ahead2 < 16.0 and absf(rel2.dot(right)) < 2.3:
			var room2 := maxf(0.0, (ahead2 - CAR_LENGTH - 1.0) * 1.2)
			if (_overtake_t > 0.0 or _dodge_t > 0.0) and ahead2 > 3.5:
				room2 = maxf(room2, 3.5)
			lim = minf(lim, room2)
	if state != State.FLEEING:
		for tl in get_tree().get_nodes_in_group("traffic_lights"):
			var light := tl as TrafficLight
			if light.is_red() and light.controls(fwd):
				if profile == "semaforo":
					if speed > 3.0 and (light.stop_pos - global_position).length() < 3.0:
						ran_red = true
					continue
				var d := (light.stop_pos - global_position).dot(fwd)
				if d > -1.0 and d < 24.0 and (light.stop_pos - global_position).length() < 26.0:
					lim = minf(lim, maxf(0.0, (d - 2.0) * 0.9))
	# pasos a nivel cerrados
	for rc in get_tree().get_nodes_in_group("rail_crossings"):
		if not rc.closed:
			continue
		var rel3: Vector3 = rc.global_position - global_position
		var d3 := rel3.dot(fwd)
		if d3 > 6.0 and d3 < 45.0 and absf(rel3.dot(right)) < 6.0:
			lim = minf(lim, maxf(0.0, (d3 - 9.0) * 0.8))
	# peatones en la calzada
	if state != State.FLEEING and profile != "ebrio":
		for n in get_tree().get_nodes_in_group("npcs") + get_tree().get_nodes_in_group("player"):
			var rel4: Vector3 = (n as Node3D).global_position - global_position
			var d4 := rel4.dot(fwd)
			if d4 > 1.0 and d4 < 14.0 and absf(rel4.dot(right)) < 1.6 and (n as Node3D).visible:
				lim = minf(lim, maxf(0.0, (d4 - 4.5) * 1.1))
	# ceda el paso al entrar en una glorieta
	if not yield_rb.is_empty() and state == State.DRIVING:
		var mine := Vector2(global_position.x - yield_rb.c.x, global_position.z - yield_rb.c.z).length() - float(yield_rb.r)
		if mine > 2.0 and mine < 12.0:
			for c in get_tree().get_nodes_in_group("traffic_cars"):
				var o := c as TrafficCar
				if o != self and o.speed > 0.5 and Vector2(o.global_position.x - yield_rb.c.x, o.global_position.z - yield_rb.c.z).length() < float(yield_rb.r) + 1.8 and o.global_position.distance_to(global_position) < 20.0:
					lim = 0.0
	# eventos viales (accidentes, obras, calles cortadas): reducir velocidad o detenerse
	if _road_events == null:
		_road_events = get_tree().get_first_node_in_group("road_events") as RoadEventDirector
	if _road_events != null:
		for h: Dictionary in _road_events.hazards_near(global_position, 42.0):
			var relh: Vector3 = (h.pos as Vector3) - global_position
			var dh := relh.dot(fwd)
			if dh <= 0.0 or dh > 36.0:
				continue
			if int(h.blocked_lane) == 0:
				if absf(relh.dot(right)) < float(h.half_w) + 2.5:
					lim = minf(lim, maxf(0.0, (dh - 6.5) * 0.9))
			elif absf(relh.dot(right)) < 4.5:
				lim = minf(lim, float(h.speed_cap) if _dodge_t <= 0.0 else float(h.speed_cap) * 1.15)
	return lim


func _bold() -> bool:
	return profile == "temerario" or profile == "agresivo"


## Pone o quita al conductor visible según la distancia (el coche lo tiene siempre, salvo que baje).
func _seat_driver(delta: float) -> void:
	_seat_t -= delta
	if _seat_t > 0.0:
		return
	_seat_t = 0.4 + float(get_instance_id() % 7) * 0.03
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var dist := global_position.distance_to(camera.global_position)
	var near := dist < 55.0
	if dist > 75.0 and driver_model != null and state == State.DRIVING:   # vuelve a la reserva
		var holder := get_tree().get_first_node_in_group("driver_pool")
		if holder != null:
			driver_model.reparent(holder, false)
			driver_model = null
		return
	if near and driver_model == null and has_driver and not person.is_empty():
		if _last_seat == Engine.get_physics_frames():
			_seat_t = 0.05
			return
		_last_seat = Engine.get_physics_frames()
		ensure_driver()
		for mi in driver_model.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if driver_model != null:
		driver_model.visible = near
		driver_model.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED


## true si el carril desplazado `off` metros está libre (sin nadie viniendo ni parado).
func _lane_free(off: float) -> bool:
	var fwd := -global_transform.basis.z
	var right := fwd.cross(Vector3.UP)
	var from := global_position + right * off
	for o: Node3D in get_tree().get_nodes_in_group("traffic_cars") + get_tree().get_nodes_in_group("patrol_vehicles"):
		if o == self:
			continue
		var rel := o.global_position - from
		var ahead := rel.dot(fwd)
		if ahead > -6.0 and ahead < 28.0 and absf(rel.dot(right)) < 2.1:
			return false
	return true


## Obstáculos: volantazo ante un coche que se le echa encima y adelantamiento de lo que está parado.
func _avoid(delta: float, fwd: Vector3) -> void:
	_dodge_t = maxf(0.0, _dodge_t - delta)
	var right := fwd.cross(Vector3.UP)
	var blocked := false
	for v in get_tree().get_nodes_in_group("patrol_vehicles"):
		var pv := v as PatrolVehicle
		var rel := pv.global_position - global_position
		var ahead := rel.dot(fwd)
		var side := rel.dot(right) - lane_offset * 0.0
		if ahead <= 0.0 or ahead > 20.0 or absf(side) > 2.8:
			continue
		if pv.linear_velocity.length() > 2.0:
			if _immune_t <= 0.0:
				_dodge_t = 1.4
				_dodge_to = -2.8 if side >= 0.0 else 2.4
		elif absf(side) < 2.3:
			blocked = true
	for c in get_tree().get_nodes_in_group("traffic_cars"):
		var o := c as TrafficCar
		if o == self:
			continue
		var rel2 := o.global_position - global_position
		var ahead2 := rel2.dot(fwd)
		if ahead2 < 0.5 or ahead2 > 20.0 or absf(rel2.dot(right)) > 2.3:
			continue
		var stuck: bool = not o.has_driver or o._crash_t > 0.0 or o.state in [State.STOPPED, State.SUPPORT_STOP, State.WRECK]
		if stuck or (_bold() and o.speed < cruise * 0.6):
			blocked = true
	_wait_t = _wait_t + delta if blocked else 0.0
	if _wait_t > (0.4 if _bold() else 2.0) and _overtake_t <= 0.0 and _lane_free(-3.6):
		_overtake_t = 4.5
		_wait_t = 0.0
	if _road_events == null:
		_road_events = get_tree().get_first_node_in_group("road_events") as RoadEventDirector
	if _road_events != null and _dodge_t <= 0.0:
		for h: Dictionary in _road_events.hazards_near(global_position, 36.0):
			if int(h.blocked_lane) != 0:
				var relh: Vector3 = (h.pos as Vector3) - global_position
				var dh := relh.dot(fwd)
				var side_h := relh.dot(right)
				if dh > 1.5 and dh < 32.0 and absf(side_h) < 3.6:
					var shift := -3.3 if side_h >= -0.4 else 2.6
					if _lane_free(shift):
						_dodge_t = 1.6
						_dodge_to = shift
						set_signal_side(-1 if shift < 0.0 else 1)
					break


## Golpes entre coches: si se cruzan con fuerza se paran con los cuatro intermitentes y luego siguen.
func _check_crash() -> void:
	if _immune_t > 0.0 or speed < 1.0:
		return
	var fwd := -global_transform.basis.z
	var right := fwd.cross(Vector3.UP)
	for o: Node3D in get_tree().get_nodes_in_group("traffic_cars") + get_tree().get_nodes_in_group("patrol_vehicles"):
		if o == self:
			continue
		var rel := o.global_position - global_position
		if absf(rel.y) > 2.0 or absf(rel.dot(fwd)) > 4.4 or absf(rel.dot(right)) > 1.85:
			continue
		var other_v: Vector3 = (o as PatrolVehicle).linear_velocity if o is PatrolVehicle else -o.global_transform.basis.z * (o as TrafficCar).speed
		var impact := (fwd * speed - other_v).length()
		if impact < 5.0:
			continue
		crash(impact, (global_position + o.global_position) * 0.5, -fwd)
		if o is TrafficCar:
			(o as TrafficCar).crash(impact, (global_position + o.global_position) * 0.5, fwd)
		elif o is PatrolVehicle:
			(o as PatrolVehicle).apply_impact((global_position + o.global_position) * 0.5, fwd, impact)
		return


func apply_wreck_damage(world_pos: Vector3, world_dir: Vector3, impulse: float) -> void:
	if damage != null:
		damage.apply_impact(world_pos, world_dir, impulse)


func crash(impact: float, hit_world: Vector3 = Vector3.INF, hit_dir: Vector3 = Vector3.ZERO) -> void:
	if _immune_t > 0.0:
		return
	if hit_world != Vector3.INF:
		apply_wreck_damage(hit_world, hit_dir, impact)
	if state == State.WRECK:
		return
	if hit_world == Vector3.INF:
		apply_wreck_damage(global_transform * Vector3(0.0, 0.72, -_car_len * 0.45), global_transform.basis.z, impact)
	crashes += 1
	speed = 0.0
	_crash_t = clampf(impact * 0.45, 2.5, 9.0)
	_immune_t = _crash_t + 6.0
	_hazards(true)
	var thud := AudioStreamPlayer3D.new()
	thud.stream = _thud()
	thud.volume_db = clampf(impact - 8.0, -6.0, 8.0)
	thud.max_distance = 90.0
	add_child(thud)
	thud.finished.connect(thud.queue_free)
	thud.play()


func _hazards(on: bool) -> void:
	var lit := on and fmod(_crash_t * 2.5, 2.0) < 1.2
	for b in _blinkers + _left_blinkers:
		b.visible = lit
	if not on:
		set_signal_side(0)


static var _thud_stream: AudioStreamWAV
static func _thud() -> AudioStreamWAV:   # golpe de chapa sintetizado
	if _thud_stream != null:
		return _thud_stream
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var data := PackedByteArray()
	data.resize(22050)
	var low := 0.0
	for i in 11025:
		var t := i / 22050.0
		low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.18)
		var v := (low * 1.6 + sin(t * TAU * 68.0) * 0.8 + rng.randf_range(-0.25, 0.25) * exp(-t * 30.0)) * exp(-t * 11.0)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	_thud_stream = AudioStreamWAV.new()
	_thud_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_thud_stream.mix_rate = 22050
	_thud_stream.data = data
	return _thud_stream


func _drive(delta: float, _unused: bool) -> void:
	var fwd := -global_transform.basis.z
	_avoid(delta, fwd)
	var target_speed := flee_speed if state == State.FLEEING else cruise * (1.4 if profile == "agresivo" else 1.0)
	_blind_t = maxf(0.0, _blind_t - delta)
	if profile == "agresivo" and _blind_t <= 0.0 and randf() < delta / 30.0:
		_blind_t = 1.6
	if _blind_t <= 0.0:
		target_speed = minf(target_speed, _obstacle_limit(fwd))
	yielding = state == State.DRIVING and _siren_behind()
	lane_changing = false
	if yielding:
		lane_target = 1.6 if road_path else 2.4
		set_signal_side(1)
		target_speed = minf(target_speed, 4.0)
	elif state == State.DRIVING:
		_overtake_t = maxf(0.0, _overtake_t - delta)
		lane_target = -3.8 if _overtake_t > 0.0 else 0.0
		_weave_t += delta
		if profile == "ebrio":
			lane_target += sin(_weave_t * 1.3) * 1.1
			target_speed *= 0.8 + 0.2 * sin(_weave_t * 0.7)
		elif profile == "temerario" and fmod(_weave_t + float(get_instance_id() % 9), 9.0) < 2.2:
			lane_target = -2.4
			lane_changing = true
		elif _overtake_t > 0.0:
			set_signal_side(-1)
		if _dodge_t > 0.0:
			lane_target = _dodge_to
		if not road_path and (profile == "normal" or profile == "agresivo") and _overtake_t <= 0.0 and signal_side != 0:
			set_signal_side(0)
	_move(delta, target_speed)
	_check_crash()


func _pull(delta: float) -> void:
	_pull_t += delta
	var fwd := -global_transform.basis.z
	var target_speed := minf(cruise, _obstacle_limit(fwd))
	if _pull_t > 1.2:
		lane_target = 2.2 if road_path else 3.1
		target_speed = 0.0
	_move(delta, target_speed, 2.6 if _pull_t > 1.2 else 4.0)
	if _pull_t > 1.2 and speed < 0.15 and absf(lane_offset - lane_target) < 0.25:
		speed = 0.0
		if support_kind != "":
			state = State.SUPPORT_STOP
			arrived.emit()
		else:
			state = State.STOPPED
			stopped.emit()


func _move(delta: float, target_speed: float, decel: float = 9.0) -> void:
	speed = move_toward(speed, target_speed, (4.0 if target_speed > speed else decel) * delta)
	lane_offset = move_toward(lane_offset, lane_target, delta * (4.0 if _dodge_t > 0.0 else (2.4 if _overtake_t > 0.0 or _bold() else 1.3)))
	var fwd := -global_transform.basis.z
	var right := fwd.cross(Vector3.UP)
	var tgt := path[idx] + right * lane_offset
	var d := tgt - global_position
	d.y = 0.0
	if d.length() < 4.0 or (d.length() < 14.0 and d.dot(fwd) < 0.0):
		if road_path and idx >= path.size() - 1:
			if on_path_end.is_valid():
				on_path_end.call(self)
		else:
			idx = (idx + 1) % path.size()
	if d.length() > 0.05:
		var want := atan2(-d.x, -d.z)
		rotation.y = lerp_angle(rotation.y, want, minf(1.0, delta * 3.2))
	global_position += -global_transform.basis.z * speed * delta
	if not path.is_empty():
		global_position.y = move_toward(global_position.y, tgt.y, delta * maxf(2.0, speed * 0.15))


## Suspensión visual: cabeceo al acelerar/frenar, balanceo en curva, ruedas que giran y direccionan.
func _visual_motion(delta: float) -> void:
	if vis == null or delta <= 0.0:
		return
	var accel := (speed - _prev_speed) / delta
	_prev_speed = speed
	var yaw_rate := angle_difference(_prev_yaw, rotation.y) / delta
	_prev_yaw = rotation.y
	var tp := clampf(accel * 0.012, -0.05, 0.035)
	var tr := clampf(-yaw_rate * speed * 0.004, -0.06, 0.06)
	_pitch = lerpf(_pitch, tp, minf(1.0, delta * 5.0))
	_roll = lerpf(_roll, tr, minf(1.0, delta * 5.0))
	if state == State.WRECK:
		return
	vis.rotation = Vector3(_pitch, 0.0, _roll)
	vis.position.y = absf(sin(Time.get_ticks_msec() * 0.011 + float(get_instance_id() % 7))) * 0.006 * clampf(speed / 10.0, 0.0, 1.0)
	_spin += speed * delta / maxf(_wheel_r, 0.28)
	for s in _spin_nodes:
		s.rotation.x = -_spin
	_steer_vis = lerpf(_steer_vis, clampf(yaw_rate * 0.25, -0.5, 0.5), minf(1.0, delta * 8.0))
	for st in _steer_nodes:
		st.rotation.y = _steer_vis