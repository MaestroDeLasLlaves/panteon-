extends Node
## Prueba headless: la patrulla asienta sobre la suspensiÃ³n, acelera, frena y abre puertas.

var car: PatrolVehicle
var frames := 0


func _ready() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 2, 600)
	cs.shape = box
	cs.position = Vector3(0, -1, 0)
	ground.add_child(cs)
	add_child(ground)
	var corp := 1
	for a in OS.get_cmdline_user_args():
		if a == "cnp":
			corp = 0
	car = load("res://scenes/vehicles/Patrol_CNP.tscn" if corp == 0 else "res://scenes/vehicles/Patrol_GC.tscn").instantiate()
	car.position = Vector3(0, 0.6, 0)
	add_child(car)
	print("ANIMS: ", car.anim.get_animation_list() if car.anim else "NONE")
	print("PARTS: ", car.part_nodes.keys(), " wheels: ", car.get_children().filter(func(n): return n is VehicleWheel3D).size())


func _physics_process(_delta: float) -> void:
	frames += 1
	if frames > 120 and frames % 40 == 0 and frames < 420:
		print("T", frames, " v=", car.linear_velocity, " w=", car.angular_velocity, " y=", car.global_position.y, " eng=", car.engine_force, " rpm=", (car.get_node("VW_RL") as VehicleWheel3D).get_rpm())
	if frames == 120:
		for w in car.get_children():
			if w is VehicleWheel3D:
				print("W ", w.name, " r=", w.wheel_radius, " pos=", w.position, " contact=", w.is_in_contact(), " rpm=", w.get_rpm(), " skid=", w.get_skidinfo())
		print("MASS ", car.mass, " com=", car.center_of_mass)
		var cc := car.get_node_or_null("COL_Chassis") as CollisionShape3D
		if cc == null:
			cc = car.get_node_or_null("COL_Lower") as CollisionShape3D
		print("CHASSIS size=", (cc.shape as BoxShape3D).size, " pos=", cc.position, " global=", cc.global_position)
		print("REST y=", car.global_position.y, " speed=", car.speed_kmh())
		car.occupied = true
		car.in_throttle = -1.0 if OS.get_cmdline_user_args().has("rev") else 1.0
	if frames == 420:
		print("ACCEL speed=", car.speed_kmh(), " z=", car.global_position.z, " eng=", car.engine_force, " brake=", car.brake, " thr=", car.in_throttle, " fwd=", car.forward_speed(), " rpm=", car.get_child(-1).name)
		for w in car.get_children():
			if w is VehicleWheel3D:
				print("  ", w.name, " rpm=", w.get_rpm(), " contact=", w.is_in_contact(), " pos=", w.position, " traction=", w.use_as_traction)
		car.in_throttle = 0.0
		car.in_brake = 40.0
		car.set_part_open("Door_FL", true)
		car.set_part_open("Trunk", true)
	if frames == 560:
		print("BRAKED speed=", car.speed_kmh(), " door open=", car.is_open("Door_FL"), " col enabled=", not car.part_cols["Door_FL"].disabled)
		print("NEAREST to door: ", car.nearest_part(car.global_transform * Vector3(-1.2, 0.8, -0.8)))
		get_tree().quit()

