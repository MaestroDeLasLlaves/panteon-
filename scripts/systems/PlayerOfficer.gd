class_name PlayerOfficer
extends CharacterBody3D
## Agente jugable: CharacterBody3D con cápsula, 1ª/3ª persona (V), montaje sincronizado en el coche.

const WALK_SPEED := 2.4
const RUN_SPEED := 5.4
const CROUCH_SPEED := 1.3
const JUMP_SPEED := 5.6
const GRAVITY := 20.0
const SWIM_SPEED := 1.5
const SWIM_SPRINT := 2.5
const STEP_HEIGHT := 0.35
## Profundidad (desde los pies) a partir de la cual ya no se hace pie y se nada; flotando quedan a esa altura.
const SWIM_DEPTH := 1.36
const LOOP_ANIMS := ["Idle", "Walk", "Run", "Sit_Driving", "Sit_Handcuffed", "Use_Tablet_Radio", "Hands_Up",
	"Crouch_Idle", "Crouch_Walk", "Aim_Pistol", "Aim_Long", "Ready_Low", "Baton_Ready", "Run_Ready",
	"Walk_Aim_Pistol", "Walk_Aim_Long", "Walk_Ready_Low", "Walk_Baton_Ready",
	"Crouch_Aim_Pistol", "Crouch_Aim_Long", "Crouch_Ready_Low", "Crouch_Baton_Ready", "Swim_Idle", "Swim_Forward"]

var corp := 0
var model: CharacterModel
var anim: AnimationPlayer
var rig: Node3D
var arm: SpringArm3D
var cam: Camera3D
var yaw := 0.0
var pitch := -0.12
var first_person := true
var vehicle: PatrolVehicle = null
var busy := false
var idle_anim := "Idle"
var aim_anim := ""
var aiming := false
var weapons: WeaponSystem
var vest_on := false
var _creator: CharacterCreator
var water: WaterZone = null
var swimming := false
var crouching := false
var skeleton: Skeleton3D
var _cur_anim := ""
var _action_t := 0.0  # accion en curso (recarga, saludo...)
var _air_t := 0.0
var _last_vyaw := 0.0
var _look_idle := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = 4
	collision_mask = 1 | 2
	floor_max_angle = deg_to_rad(45.0)
	floor_snap_length = 0.35
	corp = GameState.corp
	var profile := CharacterModel.load_profile()
	model = CharacterModel.create(profile, String(profile.get("outfit", "uniform")), corp)
	add_child(model)
	_bind_model()
	rig = Node3D.new()
	rig.top_level = true
	add_child(rig)
	arm = SpringArm3D.new()
	arm.collision_mask = 1
	arm.margin = 0.2
	rig.add_child(arm)
	cam = Camera3D.new()
	cam.fov = 75.0
	cam.near = 0.05
	cam.far = 700.0
	arm.add_child(cam)
	cam.current = true
	_apply_view()
	add_child(VehicleInteraction.new())
	weapons = WeaponSystem.new()
	add_child(weapons)
	play_anim("Idle")


func _bind_model() -> void:
	anim = model.anim
	skeleton = model.skeleton
	for a in LOOP_ANIMS:
		if anim.has_animation(a):
			anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	_cur_anim = ""


## Vuelve a montar el agente con el perfil guardado (tras usar el editor de personaje).
func apply_profile(p: Dictionary) -> void:
	if model.apply(p, String(p.get("outfit", "uniform")), corp):
		_bind_model()
		weapons.rebind()
		play_anim("Idle")
	_apply_view()


func open_creator() -> void:
	if _creator != null or vehicle != null or busy:
		return
	_creator = CharacterCreator.new()
	_creator.closed.connect(func(saved: bool):
		_creator = null
		if saved:
			apply_profile(CharacterModel.load_profile()))
	get_tree().current_scene.add_child(_creator)


func play_anim(n: String, spd: float = 1.0) -> void:
	if anim == null or _cur_anim == n or not anim.has_animation(n):
		return
	_cur_anim = n
	anim.play(n, 0.15, spd)


## Reproduce una accion puntual (recargar, saludar, dar el alto). Moverse la cancela si es un gesto.
func play_action(n: String) -> bool:
	if anim == null or vehicle != null or busy or not anim.has_animation(n):
		return false
	_action_t = anim.get_animation(n).length
	_cur_anim = ""
	play_anim(n)
	return true


func set_crouch(on: bool) -> void:
	if crouching == on:
		return
	crouching = on
	var cs := $CollisionShape3D as CollisionShape3D
	var cap := cs.shape as CapsuleShape3D
	if cap != null:
		if not cs.has_meta("h"):
			cs.set_meta("h", cap.height)
			cs.set_meta("y", cs.position.y)
		var h: float = cs.get_meta("h")
		cap.height = h * 0.68 if on else h
		cs.position.y = float(cs.get_meta("y")) - (h * 0.16 if on else 0.0)


func set_vest(on: bool) -> void:
	vest_on = on
	model.set_vest(on)


func _apply_view() -> void:
	if vehicle != null:
		arm.spring_length = 0.0 if first_person else 6.8
	else:
		arm.spring_length = 0.0 if first_person else 3.2
	model.visible = true
	# En primera persona se ve el cuerpo (brazos, armas, piernas) pero no la propia cabeza
	if skeleton != null:
		var hb := skeleton.find_bone("Neck")  # cabeza y cuello: que no se vea el corte al mirar abajo
		if hb >= 0:
			skeleton.set_bone_pose_scale(hb, Vector3.ONE * (0.001 if first_person else 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2 and GameState.ui_open == 0:
		open_creator()
		return
	if event is InputEventMouseMotion and GameState.ui_open == 0 and not GameState.manual_free:
		var rel := (event as InputEventMouseMotion).relative
		yaw -= rel.x * 0.0025
		pitch = clampf(pitch - rel.y * 0.0025, -1.25, 1.1)
		_look_idle = 0.0
	if event.is_action_pressed("toggle_view") and GameState.ui_open == 0:
		first_person = not first_person
		_apply_view()
	if GameState.ui_open == 0 and vehicle == null and not busy:
		if swimming:
			return
		if event.is_action_pressed("crouch"):
			set_crouch(not crouching)
		elif event.is_action_pressed("jump") and is_on_floor():
			if crouching:
				set_crouch(false)
			else:
				velocity.y = JUMP_SPEED
				_action_t = 0.0
				_air_t = 0.001
				_cur_anim = ""
				play_anim("Jump")
		elif event.is_action_pressed("salute") and not crouching and not weapons.is_armed():
			play_action("Salute")
		elif event.is_action_pressed("signal_stop") and not crouching and not weapons.is_armed():
			play_action("Signal_Stop")
	if event.is_action_pressed("vest") and GameState.ui_open == 0 and model.outfit == "uniform":
		set_vest(not vest_on)
		GameState.say("Chaleco reflectante: %s" % ("puesto" if vest_on else "quitado"), UIKit.MUTED)


func _physics_process(delta: float) -> void:
	_look_idle += delta
	if weapons != null and model.outfit == "uniform":  # la pistola sale de la funda al empuñarla
		model.set_part("Belt_Pistol", not (weapons.is_armed() and String(weapons.current_weapon().get("id", "")) == "pistol"))
	if vehicle != null:
		_follow_vehicle(delta)
		return
	if busy:
		velocity = Vector3.ZERO
		_update_camera()
		return
	var dir := Vector3.ZERO
	var sprint := false
	if GameState.ui_open == 0 and not busy:
		var inp := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if inp.length() > 0.1:
			dir = (Basis(Vector3.UP, yaw) * Vector3(inp.x, 0, inp.y)).normalized()
		sprint = Input.is_action_pressed("sprint")
	if sprint and dir.length() > 0.1 and crouching:
		set_crouch(false)
	var depth := 0.0 if water == null else water.surface_y - global_position.y
	_keep_on_ground()
	_update_water(depth)
	if swimming:
		_swim(delta, dir, sprint)
		return
	var spd := (RUN_SPEED if sprint else WALK_SPEED) * (0.5 if aiming else 1.0)
	if crouching:
		spd = CROUCH_SPEED
	spd *= lerpf(1.0, 0.55, clampf((depth - 0.25) / 0.9, 0.0, 1.0))  # vadeo
	velocity.x = lerpf(velocity.x, dir.x * spd, minf(1.0, delta * 10.0))
	velocity.z = lerpf(velocity.z, dir.z * spd, minf(1.0, delta * 10.0))
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif velocity.y <= 0.0:
		velocity.y = -0.5
		_step_up(dir)
	move_and_slide()
	_action_t = maxf(0.0, _action_t - delta)
	if not busy:
		_animate(delta, dir, sprint)
	_update_camera()


## Red de seguridad: nunca caer por debajo del terreno.
func _keep_on_ground() -> void:
	var world := get_tree().get_first_node_in_group("world") as WorldBuilder
	if world == null or world.chunks == null:
		return
	var floor_y := world.chunks.gen.height(global_position.x, global_position.z)
	if global_position.y < floor_y - 2.5 and not world.chunks.roads.in_tunnel(global_position):
		global_position.y = floor_y + 0.5
		velocity.y = 0.0


## Sube bordillos y escalones de hasta STEP_HEIGHT sin necesidad de saltar.
func _step_up(dir: Vector3) -> void:
	if dir.length() < 0.1:
		return
	var motion := dir.normalized() * 0.2
	var hit := KinematicCollision3D.new()
	# se sondea un poco por encima del suelo para que el propio apoyo no cuente como obstáculo
	if not test_move(global_transform.translated(Vector3(0, 0.03, 0)), motion, hit) or hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
		return
	var up := Vector3(0, STEP_HEIGHT, 0)
	var raised := global_transform.translated(up)
	if test_move(global_transform, up) or test_move(raised, motion):
		return
	var down := KinematicCollision3D.new()
	if test_move(raised.translated(motion), -up, down) and down.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
		var rise := STEP_HEIGHT + down.get_travel().y
		if rise > 0.02:
			global_position += Vector3(0, rise + 0.01, 0) + motion * 0.6

func _update_water(depth: float) -> void:
	var limit := SWIM_DEPTH * float(model.profile.height)
	var want := swimming
	if water == null or depth < limit - 0.12:
		want = false
	elif depth >= limit:
		want = true
	if want != swimming:
		swimming = want
		_cur_anim = ""
		_action_t = 0.0
		_air_t = 0.0
		if swimming:
			set_crouch(false)
			velocity.y *= 0.2
			if weapons != null:
				weapons.holster(true)
	if water != null:
		var moving := Vector2(velocity.x, velocity.z).length() > 0.4
		water.splash(global_position, depth > 0.15 and moving)


## Flotación: el agente se mantiene con los hombros al nivel del agua.
func _swim(delta: float, dir: Vector3, sprint: bool) -> void:
	var spd := SWIM_SPRINT if sprint else SWIM_SPEED
	velocity.x = lerpf(velocity.x, dir.x * spd, minf(1.0, delta * 4.0))
	velocity.z = lerpf(velocity.z, dir.z * spd, minf(1.0, delta * 4.0))
	var target := water.surface_y - SWIM_DEPTH * float(model.profile.height) - 0.03
	velocity.y = lerpf(velocity.y, clampf((target - global_position.y) * 4.0, -1.5, 1.5), minf(1.0, delta * 8.0))
	move_and_slide()
	var moving := dir.length() > 0.1
	if moving:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 8.0))
	elif first_person:
		model.rotation.y = lerp_angle(model.rotation.y, yaw, minf(1.0, delta * 8.0))
	play_anim("Swim_Forward" if moving else "Swim_Idle")
	_update_camera()


var _step_t := 0.0


## Elige la animacion segun aire / agachado / arma / movimiento.
func _animate(delta: float, dir: Vector3, sprint: bool) -> void:
	var moving := dir.length() > 0.1
	# orientacion del cuerpo: con arma o en primera persona mira donde la camara
	if first_person or aiming:
		model.rotation.y = lerp_angle(model.rotation.y, yaw, minf(1.0, delta * 18.0))
	elif moving:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 12.0))
	if _air_t > 0.0:
		_air_t += delta
		if is_on_floor() and _air_t > 0.15:
			_air_t = 0.0
			_action_t = 0.0 if moving else 0.22
			_cur_anim = ""
			play_anim("Land")
		return
	if _action_t > 0.0:
		if moving and (_cur_anim == "Salute" or _cur_anim == "Signal_Stop" or _cur_anim == "Land"):
			_action_t = 0.0
		else:
			return
	var armed := weapons != null and weapons.is_armed()
	var pose := aim_anim if aiming and aim_anim != "" else idle_anim
	var target := pose
	if crouching:
		if armed:
			target = "Crouch_" + pose
		else:
			target = "Crouch_Walk" if moving else "Crouch_Idle"
	elif moving:
		if not armed:
			target = "Run" if sprint else GaitLibrary.ensure(model, "decidido")
		elif sprint:
			target = "Run_Ready"
		else:
			target = "Walk_" + pose
	play_anim(target, 1.0 / GaitLibrary.period("decidido", 2.0) if target.begins_with("gait/") else 1.0)
	if moving and is_on_floor():
		_step_t -= delta
		if _step_t <= 0.0:
			_step_t = 0.55 if crouching else (0.3 if sprint else GaitLibrary.period("decidido", 2.0) * 0.5)
			AudioBank.footstep(self, -16.0 if crouching else (-5.0 if sprint else -9.0))
	else:
		_step_t = 0.05


func _update_camera() -> void:
	var eye_back := 0.0
	var h := 1.5
	if first_person:
		h = 1.575 if aiming else 1.65
		if aiming and weapons != null and String(weapons.current_weapon().get("id", "")) in ["smg", "shotgun"]:
			h = 1.66
			eye_back = 0.19  # armas largas: la cara queda tras la culata, no encima de las manos
	if crouching:
		h = 1.05 if first_person else 1.1
	if swimming:
		h = 1.62 if first_person else 1.9
	h *= float(model.profile.height)
	cam.fov = lerpf(cam.fov, 60.0 if aiming else 75.0, 0.2)
	var fwd := Basis(Vector3.UP, yaw) * Vector3(0, 0, -1)
	rig.global_position = global_position + Vector3(0, h, 0) + (fwd * (0.03 - eye_back) if first_person else Vector3.ZERO)
	if swimming and first_person and skeleton != null:  # los ojos van donde está la cabeza
		var neck := skeleton.find_bone("Neck")
		var at := skeleton.global_transform * skeleton.get_bone_global_pose(neck).origin
		rig.global_position = Vector3(at.x, maxf(at.y + 0.17, water.surface_y + 0.12), at.z) + fwd * 0.2
	rig.rotation = Vector3(0, yaw, 0)
	arm.rotation = Vector3(pitch, 0, 0)


func _follow_vehicle(delta: float) -> void:
	velocity = Vector3.ZERO
	var seat := vehicle.seat_node("driver")
	global_position = seat.global_position
	var vyaw := vehicle.global_rotation.y
	var dy := angle_difference(_last_vyaw, vyaw)
	_last_vyaw = vyaw
	if first_person:
		yaw += dy
	elif _look_idle > 1.5 and vehicle.speed_kmh() > 8.0:
		yaw = lerp_angle(yaw, vyaw, minf(1.0, delta * 1.6))
	if first_person:
		var eye_h := 1.25 * float(model.profile.height)
		rig.global_position = vehicle.global_transform * (seat.position + Vector3(0.0, eye_h, -0.05))
	else:
		rig.global_position = vehicle.global_position + Vector3(0, 2.05 if vehicle.seat_node("driver").position.y > 0.38 else 1.72, 0)
	rig.rotation = Vector3(0, yaw, 0)
	arm.rotation = Vector3(pitch, 0, 0)


func nearest_patrol(max_d: float = 4.5) -> PatrolVehicle:
	var best: PatrolVehicle = null
	var bd := max_d
	for v in get_tree().get_nodes_in_group("patrol_vehicles"):
		var pv := v as PatrolVehicle
		var d := pv.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = pv
	return best


## Puntos de acercamiento a la puerta del conductor, en coordenadas locales del coche.
const DOOR_FAR := Vector3(-2.0, 0.0, 0.81)
const DOOR_NEAR := Vector3(-1.40, 0.0, 0.13)
const DOOR_SILL := Vector3(-0.93, 0.13, 0.055)
const SEAT_DRIVER := Vector3(-0.432, 0.184, 0.0)


func _yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


## Desplaza al agente entre dos puntos locales del coche durante `dur` segundos y orienta el modelo.
func _glide(v: PatrolVehicle, a: Vector3, b: Vector3, dur: float, face_to: Vector3 = Vector3.ZERO, use_face := false) -> void:
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var lp := a.lerp(b, t)
		var wp := v.global_transform * lp
		global_position = wp
		var target := v.global_transform * (face_to if use_face else b)
		var cur := global_position
		if cur.distance_to(target) > 0.05:
			model.rotation.y = lerp_angle(model.rotation.y, _yaw_to(cur, target), 0.2), 0.0, 1.0, dur)
	await tw.finished


func try_enter(v: PatrolVehicle) -> void:
	if busy or vehicle != null:
		return
	set_crouch(false)
	_action_t = 0.0
	_air_t = 0.0
	busy = true
	velocity = Vector3.ZERO
	($CollisionShape3D as CollisionShape3D).disabled = true
	v.in_brake = 40.0
	var door_far := v.door_far_local()
	var door_near := v.door_near_local()
	var door_sill := v.door_sill_local()
	var seat_drv := v.seat_node("driver").position
	# 1) caminar hasta la puerta
	var far_w := v.global_transform * door_far
	var start := global_position
	var start_l := v.to_local(start)
	start_l.y = 0.0
	_cur_anim = ""
	play_anim("Walk")
	await _glide(v, start_l, door_far, clampf(start.distance_to(far_w) / 2.4, 0.15, 2.0), door_near, true)
	await _glide(v, door_far, door_near, 0.45, Vector3(door_sill.x, 0.0, door_sill.z), true)
	if not v.is_motorcycle:
		# 2) abrir la puerta del conductor
		_cur_anim = ""
		play_anim("Idle")
		model.rotation.y = v.global_rotation.y - PI * 0.5
		v.set_part_open("Door_FL", true)
		await get_tree().create_timer(0.65).timeout
	# 3) subir: animación de entrada + traslado hasta el asiento calibrado
	_cur_anim = ""
	play_anim("Enter_Car_Driver")
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var lp := door_near.lerp(door_sill, clampf(t * 2.0, 0.0, 1.0)) if t < 0.5 else door_sill.lerp(seat_drv, (t - 0.5) * 2.0)
		global_position = v.global_transform * lp
		model.rotation.y = lerp_angle(model.rotation.y, v.global_rotation.y, 0.12), 0.0, 1.0, 0.65 if v.is_motorcycle else 1.2)
	await tw.finished
	vehicle = v
	v.occupied = true
	v.human_driven = true
	v.in_brake = 0.0
	v.occupants["driver"] = self
	model.reparent(v.seat_node("driver"), false)
	model.transform = Transform3D.IDENTITY
	_cur_anim = ""
	play_anim("Sit_Driving")
	_last_vyaw = v.global_rotation.y
	yaw = _last_vyaw
	_apply_view()
	if not v.is_motorcycle:
		await get_tree().create_timer(0.35).timeout
		v.set_part_open("Door_FL", false)
	busy = false
	GameState.say("Al volante. [Q] luces/ELS  [R] sirena  [X] bocina  [Espacio] freno de mano  [F] salir", UIKit.MUTED)


func try_exit() -> void:
	if busy or vehicle == null:
		return
	busy = true
	var v := vehicle
	var door_near := v.door_near_local()
	var door_sill := v.door_sill_local()
	var seat_drv := v.seat_node("driver").position
	v.human_driven = false
	v.in_throttle = 0.0
	v.in_steer = 0.0
	v.in_brake = 40.0
	if not v.is_motorcycle:
		v.set_part_open("Door_FL", true)
		await get_tree().create_timer(0.55).timeout
	model.reparent(self, false)
	model.transform = Transform3D.IDENTITY
	global_position = v.global_transform * seat_drv
	model.rotation.y = v.global_rotation.y
	vehicle = null
	v.occupants.erase("driver")
	_apply_view()
	_cur_anim = ""
	play_anim("Exit_Car_Driver")
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var lp := seat_drv.lerp(door_sill, clampf(t * 2.0, 0.0, 1.0)) if t < 0.5 else door_sill.lerp(door_near, (t - 0.5) * 2.0)
		global_position = v.global_transform * lp
		model.rotation.y = lerp_angle(model.rotation.y, v.global_rotation.y + PI * 0.5, 0.12), 0.0, 1.0, 0.65 if v.is_motorcycle else 1.2)
	await tw.finished
	global_position = Vector3(global_position.x, maxf(global_position.y, 0.05), global_position.z)
	($CollisionShape3D as CollisionShape3D).disabled = false
	v.occupied = false
	v.in_brake = 0.0
	_cur_anim = ""
	play_anim("Idle")
	busy = false
	if not v.is_motorcycle:
		await get_tree().create_timer(1.1).timeout
		if vehicle == null:
			v.set_part_open("Door_FL", false)