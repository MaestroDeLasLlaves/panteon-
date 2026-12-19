extends Node3D
## Capturas de un vehículo (env CARSCN=escena, CARSHOTS=carpeta, CARVIEWS=ext|int). Uso: tools/car_shots.tscn
func _ready() -> void:
	var env := WorldEnvironment.new(); var e := Environment.new()
	var sky := Sky.new(); var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.30,0.48,0.80); sm.sky_horizon_color = Color(0.70,0.78,0.88); sm.ground_horizon_color = Color(0.62,0.62,0.60); sm.ground_bottom_color = Color(0.25,0.25,0.25)
	sky.sky_material = sm; e.sky = sky; e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES; e.ssao_enabled = true; e.ssao_intensity = 2.0
	env.environment = e; add_child(env)
	var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-42,35,0); l.shadow_enabled = true; l.light_energy = 1.3; add_child(l)
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60,60); fl.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.22,0.22,0.23); gm.roughness = 0.85; fl.material_override = gm; add_child(fl)
	var car = load("res://scenes/vehicles/" + OS.get_environment("CARSCN") + ".tscn").instantiate(); car.freeze = true; add_child(car); car.position = Vector3(0,0.5,0)
	var cam := Camera3D.new(); add_child(cam); cam.current = true; cam.fov = 38
	await get_tree().create_timer(1.0).timeout
	var ext := OS.get_environment("CARVIEWS") != "int"
	var views := []
	var cust := OS.get_environment("CARCUSTOM")
	if ext:
		views = [[Vector3(4.2,1.7,-5.2),Vector3(0,0.9,0),"fq"],[Vector3(5.8,1.1,0),Vector3(0,0.9,0),"side"],[Vector3(3.8,1.9,5.2),Vector3(0,0.9,0),"rq"],[Vector3(0,1.2,-6.5),Vector3(0,0.9,0),"front"],[Vector3(2.6,1.0,-3.2),Vector3(0.3,0.75,-1.6),"nose"],[Vector3(-2.4,2.6,-2.0),Vector3(0,1.2,0.3),"roof"]]
	else:
		car.set_part_open("Door_FL", true); car.set_part_open("Door_RL", true)
		await get_tree().create_timer(1.2).timeout
		views = [[Vector3(-2.9,1.35,0.5),Vector3(0.2,1.0,0.3),"int_door"],[Vector3(-1.15,1.3,0.2),Vector3(0.1,0.95,-0.8),"int_dash"],[Vector3(-1.25,1.3,1.35),Vector3(0.2,0.8,0.55),"int_rear"],[Vector3(0.0,1.55,0.35),Vector3(0.0,1.0,-1.0),"int_top"]]
	if cust != "":
		views = []
		var i := 0
		for s in cust.split(";"):
			var n := s.split(",")
			views.append([Vector3(float(n[0]),float(n[1]),float(n[2])),Vector3(float(n[3]),float(n[4]),float(n[5])),"c%d" % i])
			i += 1
	for v in views:
		cam.position = v[0]; cam.look_at(v[1])
		await get_tree().create_timer(0.4).timeout
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [OS.get_environment("CARSHOTS"), OS.get_environment("CARSCN"), v[2]])
	get_tree().quit()
