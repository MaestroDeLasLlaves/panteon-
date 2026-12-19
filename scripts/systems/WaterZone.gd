class_name WaterZone
extends Area3D
## Volumen de agua: avisa al jugador al entrar (vadeo / nado), dibuja la superficie animada y salpica.

const WATER_SHADER := "res://scripts/world/WaterShader.gdshader"

var size := Vector2(10, 10)
var depth := 1.55
var surface_y := 0.0
var visual := true
var _splash: CPUParticles3D
static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load(WATER_SHADER)
		for cfg in [["waves_a", 11, 0.012, true], ["waves_b", 23, 0.022, true], ["noise_tex", 5, 0.03, false]]:
			var n := FastNoiseLite.new()
			n.seed = cfg[1]
			n.frequency = cfg[2]
			n.fractal_octaves = 3
			var tex := NoiseTexture2D.new()
			tex.width = 256
			tex.height = 256
			tex.seamless = true
			tex.noise = n
			tex.as_normal_map = cfg[3]
			tex.bump_strength = 6.0
			_mat.set_shader_parameter(cfg[0], tex)
	return _mat


## Crea una masa de agua rectangular. `center` es el centro de la superficie.
static func create(center: Vector3, area_size: Vector2, water_depth: float, with_surface: bool = true) -> WaterZone:
	var z := WaterZone.new()
	z.visual = with_surface
	z.position = center
	z.size = area_size
	z.depth = water_depth
	z.surface_y = center.y
	return z


func _ready() -> void:
	add_to_group("water")
	collision_layer = 0
	collision_mask = 4  # jugador
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, depth + 0.6, size.y)
	cs.shape = box
	cs.position.y = -(depth - 0.6) * 0.5
	add_child(cs)
	body_entered.connect(func(b: Node3D):
		if b is PlayerOfficer:
			(b as PlayerOfficer).water = self)
	body_exited.connect(func(b: Node3D):
		if b is PlayerOfficer and (b as PlayerOfficer).water == self:
			(b as PlayerOfficer).water = null)
	if not visual:
		return
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = size
	var detail := 48 if maxf(size.x, size.y) < 60.0 else 16  # las láminas de mar son grandes
	plane.subdivide_width = mini(detail, int(size.x * 4))
	plane.subdivide_depth = mini(detail, int(size.y * 4))
	mi.mesh = plane
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_splash = CPUParticles3D.new()
	_splash.emitting = false
	_splash.amount = 40
	_splash.lifetime = 0.55
	_splash.direction = Vector3.UP
	_splash.spread = 55.0
	_splash.initial_velocity_min = 0.9
	_splash.initial_velocity_max = 2.2
	_splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_splash.emission_sphere_radius = 0.28
	var drop := SphereMesh.new()
	drop.radius = 0.016
	drop.height = 0.032
	drop.radial_segments = 6
	drop.rings = 3
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.85, 0.95, 1.0)
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = dm
	_splash.mesh = drop
	add_child(_splash)


func splash(at: Vector3, on: bool) -> void:
	if _splash == null:
		return
	_splash.global_position = Vector3(at.x, surface_y, at.z)
	_splash.emitting = on


## Piscina de pruebas sobre el terreno: rampa exterior, rampa interior (vadeo) y zona honda (nado).
static func build_test_pool(world: Node3D, origin: Vector3) -> WaterZone:
	var tile := StandardMaterial3D.new()
	tile.albedo_color = Color("#9fb7c4")
	tile.roughness = 0.55
	var floor_m := StandardMaterial3D.new()
	floor_m.albedo_color = Color("#3d8fb0")
	var h := 1.7
	var add_box := func(center: Vector3, dims: Vector3, mat: Material, tilt: float):
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.position = origin + center
		body.rotation.z = tilt
		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = dims
		mesh.mesh = bm
		mesh.material_override = mat
		body.add_child(mesh)
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = dims
		shape.shape = bs
		body.add_child(shape)
		world.add_child(body)
	# fondo, paredes y andén
	add_box.call(Vector3(-2.0, 0.02, 0), Vector3(14.0, 0.04, 8.0), floor_m, 0.0)
	add_box.call(Vector3(-9.2, h * 0.5, 0), Vector3(0.4, h, 8.8), tile, 0.0)
	for side in [-4.2, 4.2]:
		add_box.call(Vector3(-2.0, h * 0.5, side), Vector3(14.0, h, 0.4), tile, 0.0)
	add_box.call(Vector3(5.4, h - 0.1, 0), Vector3(0.9, 0.2, 8.8), tile, 0.0)
	# rampa exterior (sube desde el suelo, +X) e interior (baja al agua)
	var out_len := 4.4
	add_box.call(Vector3(5.85 + out_len * 0.5, h * 0.5 - 0.09, 0), Vector3(sqrt(out_len * out_len + h * h), 0.2, 3.0), tile, -atan2(h, out_len))
	var in_len := 5.0
	add_box.call(Vector3(5.0 - in_len * 0.5, h * 0.5 - 0.09, 0), Vector3(sqrt(in_len * in_len + h * h), 0.2, 8.0), floor_m, atan2(h, in_len))
	var zone := WaterZone.create(origin + Vector3(-2.3, 1.55, 0), Vector2(13.4, 8.0), 1.55)
	world.add_child(zone)
	return zone
