extends RefCounted
## Helper compartido para fisica visual en agua (shader de recorte por profundidad, ondas, burbujas y particulas).

const WATER_SHADER := preload("res://entities/water_depth_clip.gdshader")


static func attach_water_shader(sprite: Sprite2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	sprite.material = mat
	return mat


static func create_splash_particles(parent: Node2D) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.amount = 14
	p.lifetime = 0.42
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 7.0
	p.direction = Vector2(0, -1)
	p.spread = 110.0
	p.gravity = Vector2(0, 140)
	p.initial_velocity_min = 20.0
	p.initial_velocity_max = 46.0
	p.scale_amount_min = 1.8
	p.scale_amount_max = 3.2
	p.color = Color(0.84, 0.97, 1.0, 0.85)
	p.position = Vector2(0, 8)
	parent.add_child(p)
	return p


static func query_water_depth(entity: Node2D) -> int:
	var n := entity.get_parent()
	while n != null:
		if n.has_method("get_water_depth_at"):
			return n.get_water_depth_at(entity.global_position)
		n = n.get_parent()
	return 0


static func sync_elevation_depth(entity: Node2D, is_flying: bool = false) -> void:
	if is_flying:
		entity.z_index = 5
		return
	var n := entity.get_parent()
	while n != null:
		if n.has_method("get_elevation_at"):
			var elev: int = n.get_elevation_at(entity.global_position)
			entity.z_index = maxi(0, elev - 2)
			return
		n = n.get_parent()
	entity.z_index = 0


static func query_is_climbable(entity: Node2D) -> bool:
	var n := entity.get_parent()
	while n != null:
		if n.has_method("is_climbable_at"):
			return n.is_climbable_at(entity.global_position)
		n = n.get_parent()
	return false


static func query_ground_state(entity: Node2D) -> Dictionary:
	var n := entity.get_parent()
	while n != null:
		if n.has_method("get_biome_at") and n.has_method("get_elevation_at"):
			return {
				"biome": n.get_biome_at(entity.global_position),
				"elev": n.get_elevation_at(entity.global_position),
			}
		n = n.get_parent()
	return {"biome": "Pradera", "elev": 2}


static func move_with_world_collision(entity: Node2D, delta_pos: Vector2, radius: float = 10.0, ignore_collision: bool = false) -> Vector2:
	var n := entity.get_parent()
	while n != null:
		if n.has_method("move_entity_with_collision"):
			return n.move_entity_with_collision(entity, delta_pos, radius, ignore_collision)
		n = n.get_parent()
	entity.position += delta_pos
	return delta_pos


static func update_ripples(entity: Node2D, ripples: Array[Dictionary], timer: float, depth: int, is_moving: bool, submerged: bool, delta: float) -> float:
	if depth > 0:
		timer -= delta
		var interval := 0.22 if is_moving else 0.55
		if timer <= 0.0:
			timer = interval
			ripples.append({
				"pos": entity.global_position + Vector2(randf_range(-4, 4) if submerged else 0.0, 10 if depth == 1 else (0 if submerged else 4)),
				"age": 0.0,
				"max_age": 0.72,
				"deep": depth >= 2,
				"bubble": submerged,
			})

	for i in range(ripples.size() - 1, -1, -1):
		ripples[i]["age"] += delta
		if ripples[i]["age"] >= ripples[i]["max_age"]:
			ripples.remove_at(i)
	return timer


static func apply_depth_pose(sprite: Sprite2D, shadow: Sprite2D, depth: int, anim_t: float, is_moving: bool, base_y: float = -3.0, base_mod: Color = Color.WHITE, submerged: bool = false) -> void:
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
		var fy := float(sprite.frame_coords.y) / vf
		var fh := 1.0 / vf
		mat.set_shader_parameter("water_depth", depth)
		mat.set_shader_parameter("submerged", submerged)
		mat.set_shader_parameter("frame_v_range", Vector2(fy, fh))


static func draw_water_fx(canvas: Node2D, ripples: Array[Dictionary], depth: int) -> void:
	for r in ripples:
		var t: float = clampf(float(r["age"]) / float(r["max_age"]), 0.0, 1.0)
		var rp: Vector2 = canvas.to_local(r["pos"])
		if r.get("bubble", false):
			var by := rp.y - t * 18.0
			canvas.draw_circle(Vector2(rp.x, by), lerpf(2.0, 3.5, t), Color(0.82, 0.96, 1.0, (1.0 - t) * 0.85))
		else:
			var rad := lerpf(6.0, 20.0 if r["deep"] else 15.0, t)
			var col := Color(0.88, 0.98, 1.0, (1.0 - t) * 0.65)
			canvas.draw_arc(rp, rad, 0.0, TAU, 16, col, 1.8)
