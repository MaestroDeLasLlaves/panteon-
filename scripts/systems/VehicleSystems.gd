class_name PatrolVehicle
extends VehicleBody3D
## Vehículo de emergencias/patrulla jugable: carga .glb (patrullas, UVI, BUP, UIP, Seprona o moto),
## calibra asientos exactos sin clipping, suspensión VehicleWheel3D, colisiones y VehicleDamageSystem.

@export var corp: int = 0
@export var model_path: String = ""
@export var is_motorcycle: bool = false

const MODEL_PATHS := ["res://assets/models/Patrol_CNP.glb", "res://assets/models/Patrol_GC.glb"]
const PARTS := ["Door_FL", "Door_FR", "Door_RL", "Door_RR", "Hood", "Trunk"]
const PART_LABELS := {
	"Door_FL": "puerta delantera izquierda", "Door_FR": "puerta delantera derecha",
	"Door_RL": "puerta trasera izquierda", "Door_RR": "puerta trasera derecha",
	"Hood": "capó", "Trunk": "maletero",
}
const SEAT_POS := {
	"driver": Vector3(-0.43, 0.25, -0.02), "passenger": Vector3(0.43, 0.25, -0.02),
	"rear_left": Vector3(-0.43, 0.22, 0.82), "rear_right": Vector3(0.43, 0.22, 0.82),
}
const ENGINE_FORCE := 2200.0
const BRAKE_FORCE := 125.0
const MAX_STEER := 0.55
const SUSP_TRIM := -0.015
## Calibración de ruedas y suspensión (se ajusta en escenas .tscn).
@export var wheelbase := 2.94
@export var wheel_radius := 0.40
@export var wheel_rest_length := 0.14
@export var suspension_travel := 0.20
@export var suspension_stiffness := 65.0
@export var suspension_max_force := 14000.0
@export var wheel_friction_slip := 3.6
@export var wheel_roll_influence := 0.12
const LAT_ACCEL := 7.8

var model: Node3D
var els: ELSController
var siren: SirenSynth
var anim: AnimationPlayer
var damage: VehicleDamageSystem
var human_driven := false
var occupied := false
var in_throttle := 0.0
var in_steer := 0.0
var in_brake := 0.0
var in_handbrake := false
var lights_on := false
var part_open := {}
var part_nodes := {}
var part_cols := {}
var part_boxes := {}
var part_players := {}
var part_rest_center := {}
var seats := {}
var occupants := {}
var equipment := {"cones": 6, "v16": 1, "vests": 2, "extinguisher": 1, "firstaid": 1}
var _head_lights: Array[SpotLight3D] = []
var _model_bounds := AABB(Vector3(-0.97, 0.0, -2.34), Vector3(1.94, 1.8, 4.68))
var _door_anchor_fl := Vector3(-1.42, 0.0, -0.08)
var _prev_lin_vel := Vector3.ZERO
var _impact_cooldown := 0.0


func _ready() -> void:
	add_to_group("patrol_vehicles")
	collision_layer = 2
	collision_mask = 1 | 2
	contact_monitor = true
	max_contacts_reported = 6
	if is_motorcycle:
		mass = 360.0
		center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = Vector3(0, 0.34, 0)
		axis_lock_angular_z = true
	else:
		mass = 1550.0 if model_path == "" else _estimate_mass(model_path)
		center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = Vector3(0, 0.25, 0)
	linear_damp = 0.05
	angular_damp = 0.65
	var path: String = model_path if model_path != "" else String(MODEL_PATHS[clampi(corp, 0, MODEL_PATHS.size() - 1)])
	var scene := load(path) as PackedScene
	model = scene.instantiate() as Node3D
	add_child(model)
	_model_bounds = _aabb_of(model, self)
	anim = _find_anim()
	_fix_glass()
	_make_part_players()
	_setup_wheels()
	_setup_body_collision()
	_setup_parts()
	_setup_seats()
	_setup_lights()
	siren = SirenSynth.new()
	add_child(siren)
	els = ELSController.new()
	add_child(els)
	els.setup(self, model, siren)
	damage = VehicleDamageSystem.new()
	add_child(damage)
	damage.setup(self, model, _head_lights)
	body_entered.connect(_on_body_entered)
	var motor := EngineAudio.new()
	motor.idle_on = func(): return occupied
	add_child(motor)


func _estimate_mass(p: String) -> float:
	if p.contains("Firetruck"):
		return 4800.0
	if p.contains("Ambulance") or p.contains("UIP") or p.contains("Truck"):
		return 2800.0
	return 1650.0


func _find_anim() -> AnimationPlayer:
	var found := model.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if found.size() > 0 else null


func _fix_glass() -> void:
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mat == null:
				continue
			var nm := String(mat.resource_name)
			if mat is StandardMaterial3D and not nm.to_lower().contains("glass") and not nm.to_lower().contains("windshield") and not nm.to_lower().contains("tire"):
				(mat as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED  # techo/capó con devanado invertido se veían huecos
			if mat is StandardMaterial3D and nm in ["MAT_Body", "MAT_Door", "MAT_Hood", "MAT_Trunk"]:
				var paint := mat as StandardMaterial3D
				paint.roughness = 0.20
				paint.clearcoat_enabled = true
				paint.clearcoat_roughness = 0.06
			if nm.to_lower().contains("tire"):
				var tr := StandardMaterial3D.new()
				tr.resource_name = nm
				tr.albedo_color = Color(0.03, 0.032, 0.036)
				tr.roughness = 0.94
				tr.metallic = 0.0
				tr.metallic_specular = 0.10
				mi.set_surface_override_material(s, tr)
			if nm.to_lower().contains("glass") or nm.to_lower().contains("windshield"):
				var g := StandardMaterial3D.new()
				g.resource_name = nm
				var lamp := nm.to_lower().contains("lamp")
				g.albedo_color = Color(0.86, 0.94, 1.0, 0.22) if lamp else (Color(0.20, 0.30, 0.36, 0.30) if nm.to_lower().contains("windshield") else Color(0.06, 0.10, 0.13, 0.52))
				g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				g.roughness = 0.04
				g.metallic = 0.30
				g.cull_mode = BaseMaterial3D.CULL_BACK
				mi.set_surface_override_material(s, g)


func _make_part_players() -> void:
	if anim == null:
		return
	var root_n := anim.get_node(anim.root_node)
	for p in PARTS:
		var ap := AnimationPlayer.new()
		ap.name = "AP_" + p
		model.add_child(ap)
		ap.root_node = ap.get_path_to(root_n)
		var lib := AnimationLibrary.new()
		for pre in ["Open_", "Close_"]:
			if anim.has_animation(pre + p):
				lib.add_animation(pre + p, anim.get_animation(pre + p).duplicate())
		ap.add_animation_library("", lib)
		part_players[p] = ap


func _aabb_of(node: Node3D, rel_to: Node3D) -> AABB:
	var result := AABB()
	var first := true
	var meshes: Array = []
	if node is MeshInstance3D:
		meshes.append(node)
	meshes.append_array(node.find_children("*", "MeshInstance3D", true, false))
	var inv := rel_to.global_transform.affine_inverse()
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var bb: AABB = (inv * mi.global_transform) * mi.get_aabb()
		if first:
			result = bb
			first = false
		else:
			result = result.merge(bb)
	return result


func _setup_wheels() -> void:
	if is_motorcycle:
		_setup_moto_wheels()
		return
	for key in ["FL", "FR", "RL", "RR"]:
		var wn := model.find_child("Wheel_" + key, true, false) as Node3D
		if wn == null:
			continue
		var bb := _aabb_of(wn, self)
		var radius := wheel_radius if wheel_radius > 0.0 else clampf(bb.size.y * 0.5, 0.25, 0.55)
		var vw := VehicleWheel3D.new()
		vw.name = "VW_" + key
		var axle := to_local(wn.global_position)
		vw.position = Vector3(axle.x, minf(radius, axle.y) + wheel_rest_length * 0.36, axle.z)  # respeta ruedas bajadas en el modelo
		add_child(vw)
		vw.wheel_radius = radius
		vw.wheel_rest_length = wheel_rest_length
		vw.suspension_travel = suspension_travel
		vw.suspension_stiffness = suspension_stiffness
		vw.suspension_max_force = suspension_max_force
		vw.damping_compression = 1.35
		vw.damping_relaxation = 1.85
		vw.wheel_friction_slip = wheel_friction_slip
		vw.wheel_roll_influence = wheel_roll_influence
		vw.use_as_steering = key.begins_with("F")
		vw.use_as_traction = true
		wn.reparent(vw, true)
		wn.position = Vector3.ZERO  # rueda centrada en el eje fisico (antes +4,2 cm: se veia alta)


func _setup_moto_wheels() -> void:
	var wf := model.find_child("Wheel_FL", true, false) as Node3D
	var wr := model.find_child("Wheel_RL", true, false) as Node3D
	var zf := to_local(wf.global_position).z if wf != null else -0.78
	var zr := to_local(wr.global_position).z if wr != null else 0.78
	var rad := wheel_radius
	for spec in [["FL", -0.14, zf, true, wf], ["FR", 0.14, zf, true, null], ["RL", -0.14, zr, false, wr], ["RR", 0.14, zr, false, null]]:
		var vw := VehicleWheel3D.new()
		vw.name = "VW_" + String(spec[0])
		vw.position = Vector3(float(spec[1]), rad + 0.055, float(spec[2]))
		add_child(vw)
		vw.wheel_radius = rad
		vw.wheel_rest_length = 0.12
		vw.suspension_travel = 0.16
		vw.suspension_stiffness = 75.0
		vw.suspension_max_force = 6000.0
		vw.wheel_friction_slip = 3.9
		vw.wheel_roll_influence = 0.05
		vw.use_as_steering = bool(spec[3])
		vw.use_as_traction = not bool(spec[3])
		var vis_w := spec[4] as Node3D
		if vis_w != null:
			vis_w.reparent(vw, true)
			vis_w.position = Vector3(-float(spec[1]), 0.042, 0.0)


func _setup_body_collision() -> void:
	if has_node("COL_Lower") and model_path == "":
		return
	for c in ["COL_Lower", "COL_Cabin", "COL_Chassis"]:
		var old := get_node_or_null(c)
		if old != null:
			old.queue_free()
	var bb := _model_bounds
	var bottom := maxf(bb.position.y, 0.30 if not is_motorcycle else 0.28)
	var top := bb.end.y
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(bb.size.x * 0.92, 0.55), maxf(top - bottom, 0.45), maxf(bb.size.z * 0.94, 1.4))
	var cs := CollisionShape3D.new()
	cs.name = "COL_Chassis"
	cs.shape = box
	cs.position = Vector3(bb.get_center().x, bottom + box.size.y * 0.5, bb.get_center().z)
	add_child(cs)


func _setup_parts() -> void:
	if is_motorcycle:
		return
	for p in PARTS:
		var n := model.find_child(p, true, false) as Node3D
		if n == null:
			continue
		part_nodes[p] = n
		part_open[p] = false
		var bb := _aabb_of(n, n)
		var box := BoxShape3D.new()
		box.size = Vector3(maxf(bb.size.x, 0.05), maxf(bb.size.y, 0.05), maxf(bb.size.z, 0.05))
		var cs := CollisionShape3D.new()
		cs.name = "COL_" + p
		cs.shape = box
		cs.disabled = true
		add_child(cs)
		part_cols[p] = cs
		part_boxes[p] = bb
		part_rest_center[p] = to_local(n.global_transform * bb.get_center())


func _setup_seats() -> void:
	for k in SEAT_POS:
		var m := Node3D.new()
		m.name = "Seat_" + k
		var marker := model.find_child("Seat_" + k, true, false) as Node3D
		m.position = to_local(marker.global_position) if marker != null else (SEAT_POS[k] as Vector3)
		add_child(m)
		seats[k] = m
	var anc := model.find_child("DoorAnchor_FL", true, false) as Node3D
	if anc != null:
		_door_anchor_fl = to_local(anc.global_position)
	else:
		_door_anchor_fl = Vector3(_model_bounds.position.x - 0.46, 0.0, (seats["driver"] as Node3D).position.z - 0.08)


func _setup_lights() -> void:
	var lx := clampf(_model_bounds.size.x * 0.34, 0.14 if is_motorcycle else 0.56, 0.88)
	var ly := clampf(_model_bounds.position.y + 0.62, 0.65, 1.05)
	var lz := _model_bounds.position.z + 0.08
	var xs := [-0.08, 0.08] if is_motorcycle else [-lx, lx]
	for sx in xs:
		var sp := SpotLight3D.new()
		sp.position = Vector3(sx, ly, lz)
		sp.rotation.x = deg_to_rad(-4.0)
		sp.spot_range = 42.0
		sp.spot_angle = 38.0
		sp.light_energy = 0.0
		add_child(sp)
		_head_lights.append(sp)


func seat_node(seat: String) -> Node3D:
	return seats.get(seat) as Node3D


func door_near_local() -> Vector3:
	return Vector3(_door_anchor_fl.x, 0.0, _door_anchor_fl.z)


func door_far_local() -> Vector3:
	return Vector3(_door_anchor_fl.x - 0.55, 0.0, _door_anchor_fl.z + 0.65)


func door_sill_local() -> Vector3:
	var drv := (seats["driver"] as Node3D).position
	return Vector3(_model_bounds.position.x + 0.08, drv.y - 0.05, drv.z)


func toggle_part(p: String) -> void:
	set_part_open(p, not bool(part_open.get(p, false)))


func is_open(p: String) -> bool:
	return bool(part_open.get(p, false))


func set_part_open(p: String, open: bool) -> void:
	if not part_nodes.has(p) or bool(part_open[p]) == open:
		return
	part_open[p] = open
	var an := ("Open_" if open else "Close_") + p
	var ap := part_players.get(p) as AnimationPlayer
	if ap != null and ap.has_animation(an):
		ap.play(an)
	else:
		_fallback_rotate(p, open)
	(part_cols[p] as CollisionShape3D).set_deferred("disabled", not open)


func _fallback_rotate(p: String, open: bool) -> void:
	var n := part_nodes[p] as Node3D
	var target := Vector3.ZERO
	if open:
		if p.begins_with("Door"):
			target.y = deg_to_rad(-66.0 if p.ends_with("L") else 66.0)
		elif p == "Hood":
			target.x = deg_to_rad(54.0)
		else:
			target.x = deg_to_rad(-76.0)
	var tw := create_tween()
	tw.tween_property(n, "rotation", target, 0.65)


func nearest_part(world_pos: Vector3, max_d: float = 2.6) -> String:
	var best := ""
	var bd := max_d
	for p in part_rest_center:
		var d: float = (global_transform * (part_rest_center[p] as Vector3)).distance_to(world_pos)
		if d < bd:
			bd = d
			best = p
	return best


func take_equipment(kind: String) -> bool:
	if int(equipment.get(kind, 0)) <= 0:
		return false
	equipment[kind] = int(equipment[kind]) - 1
	return true


func return_equipment(kind: String) -> void:
	equipment[kind] = int(equipment.get(kind, 0)) + 1


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func forward_speed() -> float:
	return -global_transform.basis.z.dot(linear_velocity)


func toggle_lights() -> void:
	lights_on = not lights_on
	for sp in _head_lights:
		sp.light_energy = 0.0 if sp.get_meta("broken", false) else (3.2 if lights_on else 0.0)


func apply_impact(world_pos: Vector3, world_dir: Vector3, impulse: float) -> void:
	if damage != null:
		damage.apply_impact(world_pos, world_dir, impulse)


func _on_body_entered(body: Node) -> void:
	if _impact_cooldown > 0.0:
		return
	var other_v: Vector3 = (body as RigidBody3D).linear_velocity if body is RigidBody3D else Vector3.ZERO
	var rel_v: Vector3 = _prev_lin_vel - other_v
	var imp: float = rel_v.length()
	if imp < 4.5:
		return
	_impact_cooldown = 0.25
	var dir: Vector3 = (-global_transform.basis.z if linear_velocity.length_squared() < 0.5 else rel_v.normalized())
	var hit_p: Vector3 = global_position + dir * (_model_bounds.size.z * 0.45)
	if body is Node3D:
		var to_b: Vector3 = (body as Node3D).global_position - global_position
		if to_b.length() > 0.2:
			hit_p = global_position + to_b.normalized() * clampf(to_b.length() * 0.5, 0.8, _model_bounds.size.z * 0.48)
			dir = to_b.normalized()
	apply_impact(hit_p, -dir, imp)
	if body is TrafficCar:
		(body as TrafficCar).crash(imp, hit_p, dir)
	elif body is PatrolVehicle:
		(body as PatrolVehicle).apply_impact(hit_p, dir, imp * 0.85)


func _physics_process(delta: float) -> void:
	_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	# Captura golpes fuertes contra muros estáticos incluso cuando body_entered solo dispara una vez
	var dv := (linear_velocity - _prev_lin_vel).length()
	if dv > 6.5 and _impact_cooldown <= 0.0 and _prev_lin_vel.length() > 5.0:
		_impact_cooldown = 0.25
		var dir := _prev_lin_vel.normalized()
		apply_impact(global_position + dir * (_model_bounds.size.z * 0.45), -dir, dv)
	_prev_lin_vel = linear_velocity

	if human_driven:
		var free := GameState.ui_open == 0
		in_throttle = Input.get_axis("move_back", "move_forward") if free else 0.0
		in_steer = Input.get_axis("move_right", "move_left") if free else 0.0
		in_handbrake = Input.is_action_pressed("handbrake") and free
		if free and Input.is_action_just_pressed("headlights"):
			toggle_lights()
	var fwd := forward_speed()
	var eng := 0.0
	var brk := in_brake
	var pwr := damage.engine_power_factor() if damage != null else 1.0
	var base_ef := (1350.0 if is_motorcycle else ENGINE_FORCE) * pwr
	if in_throttle > 0.0:
		if fwd < -0.5:
			brk = maxf(brk, BRAKE_FORCE * 0.6)
		else:
			eng = in_throttle * base_ef * (1.0 - clampf(fwd / (42.0 if is_motorcycle else 38.0), 0.0, 1.0))
	elif in_throttle < 0.0:
		if fwd > 0.8:
			brk = maxf(brk, -in_throttle * BRAKE_FORCE)
		else:
			eng = in_throttle * base_ef * 0.50 * (1.0 - clampf(-fwd / 10.0, 0.0, 1.0))
	if in_handbrake:
		brk = maxf(brk, 60.0)
	if not occupied and in_throttle == 0.0:
		brk = maxf(brk, 60.0)
	engine_force = -eng
	brake = brk
	var max_s := minf(MAX_STEER, atan(wheelbase * LAT_ACCEL / maxf(fwd * fwd, 1.0)))
	steering = move_toward(steering, in_steer * max_s, delta * 2.4)
	if is_motorcycle and model != null:
		var lean := clampf(-steering * clampf(absf(fwd) / 10.0, 0.0, 1.0) * 0.72, -0.32, 0.32)
		model.rotation.z = lerpf(model.rotation.z, lean, minf(1.0, delta * 8.0))
	var inv := global_transform.affine_inverse()
	for p in part_cols:
		if bool(part_open[p]):
			var n := part_nodes[p] as Node3D
			(part_cols[p] as CollisionShape3D).transform = inv * (n.global_transform * Transform3D(Basis(), (part_boxes[p] as AABB).get_center()))
