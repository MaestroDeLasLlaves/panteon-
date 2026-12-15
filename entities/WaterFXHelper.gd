extends RefCounted
## Helper compartido 3D para billboards animados (Sprite3D shader), fisica en agua, altura de terreno y colisiones.

const SPRITE_3D_SHADER := preload("res://entities/sprite3d_water_toon.gdshader")
const WATER_SHADER_2D := preload("res://entities/water_depth_clip.gdshader")
const TOON_3D := preload("res://world/ToonAssets3D.gd")

static var _quad_cache: Dictionary = {}
static var _splash_mesh: SphereMesh = null


static func attach_water_shader(sprite: Sprite2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER_2D
	sprite.material = mat
	return mat


static func apply_depth_pose_2d(sprite: Sprite2D, shadow: Sprite2D, depth: int, anim_t: float, is_moving: bool, base_y: float = -3.0, base_mod: Color = Color.WHITE, submerged: bool = false) -> void:
	if sprite == null:
		return
	if shadow:
		shadow.visible = (depth == 0)
	if depth >= 3:
		sprite.position.y = base_y + 4.0 + sin(anim_t * 6.0) * 1.4
		sprite.rotation = (sin(anim_t * 7.0) * 0.12) if is_moving else (sin(anim_t * 2.5) * 0.04)
	elif depth == 2:
		sprite.position.y = base_y + 3.0 + (sin(anim_t * 8.0) * 1.0 if is_moving else 0.0)
		sprite.rotation = 0.0
	elif depth == 1:
		sprite.position.y = base_y + 1.0 + (sin(anim_t * 9.0) * 0.8 if is_moving else 0.0)
		sprite.rotation = 0.0
	else:
		sprite.position.y = base_y
		sprite.rotation = 0.0
	sprite.modulate = base_mod
	var mat := sprite.material as ShaderMaterial
	if mat:
		var vf := float(maxi(1, sprite.vframes))
		mat.set_shader_parameter("water_depth", depth)
		mat.set_shader_parameter("submerged", submerged)
		mat.set_shader_parameter("frame_v_range", Vector2(float(sprite.frame_coords.y) / vf, 1.0 / vf))


static func get_quad_mesh(width: float, height: float) -> QuadMesh:
	var key := "%.2f_%.2f" % [width, height]
	if _quad_cache.has(key):
		return _quad_cache[key]
	var q := QuadMesh.new()
	q.size = Vector2(width, height)
	_quad_cache[key] = q
	return q


static func create_sprite_billboard(tex: Texture2D, hframes: int, vframes: int, world_w: float, world_h: float, tilt: float = 0.72) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = get_quad_mesh(world_w, world_h)
	var mat := ShaderMaterial.new()
	mat.shader = SPRITE_3D_SHADER
	mat.set_shader_parameter("sprite_tex", tex)
	mat.set_shader_parameter("sheet_grid", Vector2(float(hframes), float(vframes)))
	mat.set_shader_parameter("frame_coords", Vector2.ZERO)
	mat.set_shader_parameter("tilt_factor", tilt)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.position = Vector3(0.0, world_h * 0.5, 0.0)
	return mi


static func create_splash_particles(parent: Node3D) -> CPUParticles3D:
	if _splash_mesh == null:
		_splash_mesh = SphereMesh.new()
		_splash_mesh.radius = 0.055
		_splash_mesh.height = 0.11
		_splash_mesh.radial_segments = 6
		_splash_mesh.rings = 4
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.vertex_color_use_as_albedo = true
		_splash_mesh.material = sm

	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 14
	p.lifetime = 0.45
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 65.0
	p.gravity = Vector3(0.0, -7.5, 0.0)
	p.initial_velocity_min = 1.1
	p.initial_velocity_max = 2.2
	p.color = Color(0.84, 0.97, 1.0, 0.9)
	p.position = Vector3(0.0, 0.12, 0.0)
	p.mesh = _splash_mesh
	parent.add_child(p)
	return p


static func _get_world_map(entity: Node) -> Node:
	var n := entity.get_parent()
	while n != null:
		if n.has_method("get_water_depth_at") and n.has_method("get_ground_y_at"):
			return n
		n = n.get_parent()
	return null


static func query_water_depth(entity: Node3D) -> int:
	var map := _get_world_map(entity)
	if map:
		return map.get_water_depth_at(entity.global_position)
	return 0


static func query_ground_y(entity: Node3D) -> float:
	var map := _get_world_map(entity)
	if map:
		return map.get_ground_y_at(entity.global_position)
	return 0.0


static func sync_ground_height(entity: Node3D, jump_y: float = 0.0, is_flying: bool = false, smooth_dt: float = 0.0) -> void:
	var target_y := 1.8 + jump_y if is_flying else (query_ground_y(entity) + jump_y)
	if smooth_dt > 0.0 and not is_flying and jump_y <= 0.01:
		entity.position.y = lerpf(entity.position.y, target_y, clampf(smooth_dt * 14.0, 0.0, 1.0))
	else:
		entity.position.y = target_y


static func query_is_climbable(entity: Node3D) -> bool:
	var map := _get_world_map(entity)
	if map and map.has_method("is_climbable_at"):
		return map.is_climbable_at(entity.global_position)
	return false


static func query_ground_state(entity: Node3D) -> Dictionary:
	var map := _get_world_map(entity)
	if map:
		return {
			"biome": map.get_biome_at(entity.global_position),
			"elev": map.get_elevation_at(entity.global_position),
		}
	return {"biome": "Pradera", "elev": 2}


static func move_with_world_collision(entity: Node3D, delta_xz: Vector3, radius: float = 0.32, ignore_collision: bool = false, jump_height: float = 0.0) -> Vector3:
	var map := _get_world_map(entity)
	if map and map.has_method("move_entity_with_collision"):
		return map.move_entity_with_collision(entity, delta_xz, radius, ignore_collision, jump_height)
	entity.position += delta_xz
	return delta_xz


static func update_ripples(_entity: Node3D, ripples: Array[Dictionary], timer: float, depth: int, is_moving: bool, submerged: bool, delta: float) -> float:
	if depth > 0:
		timer -= delta
		var interval := 0.25 if is_moving else 0.65
		if timer <= 0.0:
			timer = interval
			ripples.append({"age": 0.0, "max_age": 0.65, "submerged": submerged})
	for i in range(ripples.size() - 1, -1, -1):
		ripples[i]["age"] += delta
		if ripples[i]["age"] >= ripples[i]["max_age"]:
			ripples.remove_at(i)
	return timer


static func apply_depth_pose(sprite: MeshInstance3D, shadow: MeshInstance3D, depth: int, anim_t: float, is_moving: bool, base_h: float = 1.25, base_mod: Color = Color.WHITE, hit_flash: float = 0.0, frame_col: int = 0, frame_row: int = 0, flip_h: bool = false, submerged: bool = false) -> void:
	if sprite == null:
		return

	if shadow:
		shadow.visible = (depth == 0)

	var y_center := base_h * 0.5
	if depth >= 3:
		sprite.position.y = y_center - 0.10 + sin(anim_t * 6.0) * 0.045
		sprite.rotation.z = (sin(anim_t * 7.0) * 0.10) if is_moving else (sin(anim_t * 2.5) * 0.04)
	elif depth == 2:
		sprite.position.y = y_center - 0.06 + (sin(anim_t * 8.0) * 0.03 if is_moving else 0.0)
		sprite.rotation.z = 0.0
	elif depth == 1:
		sprite.position.y = y_center - 0.02 + (sin(anim_t * 9.0) * 0.02 if is_moving else 0.0)
		sprite.rotation.z = 0.0
	else:
		sprite.position.y = y_center
		sprite.rotation.z = 0.0

	var mat := sprite.material_override as ShaderMaterial
	if mat:
		mat.set_shader_parameter("frame_coords", Vector2(float(frame_col), float(frame_row)))
		mat.set_shader_parameter("flip_h", flip_h)
		mat.set_shader_parameter("tint_color", base_mod)
		mat.set_shader_parameter("flash_amount", clampf(hit_flash * 5.5, 0.0, 1.0))
		mat.set_shader_parameter("water_depth", depth)
		mat.set_shader_parameter("submerged", submerged)
