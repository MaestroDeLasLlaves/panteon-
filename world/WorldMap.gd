extends Node3D
## Mundo infinito 3D procedural por chunks con ciclo dia/noche en cielo e iluminacion,
## biomas, agua cel-shaded, construccion, combates y post-procesado diorama Spirit Tracks.

const CHUNK_SCRIPT := preload("res://world/WorldChunk.gd")
const VILLAGER_SCRIPT := preload("res://entities/VillagerNPC.gd")
const PLAYER_SCRIPT := preload("res://entities/PlayerAvatar.gd")
const ITEM_SCRIPT := preload("res://entities/WorldItem.gd")
const ZONE_SCRIPT := preload("res://entities/AreaEffectZone.gd")
const MOB_SCRIPT := preload("res://entities/WildMob.gd")
const RESOURCE_SCRIPT := preload("res://entities/ResourceNode.gd")
const SPIRIT_TRACKS_SHADER := preload("res://world/spirit_tracks_camera.gdshader")
const TOON_3D := preload("res://world/ToonAssets3D.gd")

const CHUNK_SIZE: int = 16
const LOAD_RADIUS: int = 2 # 5x5 chunks alrededor del jugador (80x80m activos)

var _noise: FastNoiseLite
var _loaded_chunks: Dictionary = {} # Vector2i -> Node3D
var _chunk_pool: Array[Node3D] = []
var _last_center_chunk: Vector2i = Vector2i(99999, 99999)

var _chunks_container: Node3D
var _structures_container: Node3D
var _effects_container: Node3D
var _items_container: Node3D
var _entities_container: Node3D
var _mobs_container: Node3D
var _players_container: Node3D

var _world_env: WorldEnvironment
var _env_res: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun_light: DirectionalLight3D
var _weather_particles: CPUParticles3D
var _weather_overlay: ColorRect
var _spirit_fx_overlay: ColorRect
var _query_sphere: SphereShape3D
var _shape_query: PhysicsShapeQueryParameters3D

var local_player: Node3D = null


func _ready() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = WorldState.world_seed
	_noise.frequency = 0.015

	_query_sphere = SphereShape3D.new()
	_query_sphere.radius = 0.30
	_shape_query = PhysicsShapeQueryParameters3D.new()
	_shape_query.collision_mask = 1

	_setup_environment_and_lights()

	_chunks_container = Node3D.new()
	_chunks_container.name = "Chunks"
	add_child(_chunks_container)

	_structures_container = Node3D.new()
	_structures_container.name = "Structures"
	add_child(_structures_container)

	_effects_container = Node3D.new()
	_effects_container.name = "Effects"
	add_child(_effects_container)

	_items_container = Node3D.new()
	_items_container.name = "Items"
	add_child(_items_container)

	_entities_container = Node3D.new()
	_entities_container.name = "Entities"
	add_child(_entities_container)

	_mobs_container = Node3D.new()
	_mobs_container.name = "Mobs"
	add_child(_mobs_container)

	_players_container = Node3D.new()
	_players_container.name = "Players"
	add_child(_players_container)

	# Particulas de clima en 3D siguiendo al jugador
	_weather_particles = CPUParticles3D.new()
	_weather_particles.emitting = false
	_weather_particles.amount = 220
	_weather_particles.lifetime = 1.4
	_weather_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_weather_particles.emission_box_extents = Vector3(14.0, 1.0, 14.0)
	_weather_particles.direction = Vector3(-0.18, -1.0, 0.08)
	_weather_particles.spread = 8.0
	_weather_particles.gravity = Vector3.ZERO
	_weather_particles.initial_velocity_min = 9.0
	_weather_particles.initial_velocity_max = 13.0
	var wm := BoxMesh.new()
	wm.size = Vector3(0.035, 0.32, 0.035)
	var wmat := StandardMaterial3D.new()
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wmat.vertex_color_use_as_albedo = true
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.material = wmat
	_weather_particles.mesh = wm
	add_child(_weather_particles)

	var canvas_fx := CanvasLayer.new()
	canvas_fx.layer = 2
	add_child(canvas_fx)

	_weather_overlay = ColorRect.new()
	_weather_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weather_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_overlay.color = Color(0, 0, 0, 0)
	canvas_fx.add_child(_weather_overlay)

	_spirit_fx_overlay = ColorRect.new()
	_spirit_fx_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_spirit_fx_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fx_mat := ShaderMaterial.new()
	fx_mat.shader = SPIRIT_TRACKS_SHADER
	fx_mat.set_shader_parameter("tilt_blur_strength", 0.25)
	fx_mat.set_shader_parameter("warmth", 0.03)
	fx_mat.set_shader_parameter("sunbeams", 0.025)
	fx_mat.set_shader_parameter("saturation", 1.18)
	_spirit_fx_overlay.material = fx_mat
	canvas_fx.add_child(_spirit_fx_overlay)

	_spawn_initial_village()
	_update_chunks(Vector3(8.0, 0.0, 8.0))

	NetworkManager.players_updated.connect(_sync_player_avatars)
	_sync_player_avatars(NetworkManager.players)


func _setup_environment_and_lights() -> void:
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color("#3b8eea")
	_sky_mat.sky_horizon_color = Color("#b8e1ff")
	_sky_mat.ground_bottom_color = Color("#2d6a4f")
	_sky_mat.ground_horizon_color = Color("#95d5b2")

	var sky := Sky.new()
	sky.sky_material = _sky_mat

	_env_res = Environment.new()
	_env_res.background_mode = Environment.BG_SKY
	_env_res.sky = sky
	_env_res.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env_res.ambient_light_color = Color("#5b7aa1")
	_env_res.ambient_light_energy = 0.42
	_env_res.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env_res.tonemap_exposure = 0.88
	_env_res.fog_enabled = true
	_env_res.fog_light_color = Color("#9fd4ff")
	_env_res.fog_density = 0.0055

	_world_env = WorldEnvironment.new()
	_world_env.environment = _env_res
	add_child(_world_env)

	_sun_light = DirectionalLight3D.new()
	_sun_light.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	_sun_light.light_color = Color("#fff2d4")
	_sun_light.light_energy = 0.88
	_sun_light.shadow_enabled = true
	_sun_light.shadow_bias = 0.03
	_sun_light.directional_shadow_max_distance = 62.0
	add_child(_sun_light)


func _process(_delta: float) -> void:
	if local_player:
		_update_chunks(local_player.position)
		if _weather_particles:
			_weather_particles.position = local_player.position + Vector3(0.0, 9.5, 0.0)
	_update_day_night_lighting()


func _update_day_night_lighting() -> void:
	var h := WorldState.time_of_day
	var night_alpha := 0.0
	if h >= 19.0:
		night_alpha = clampf((h - 19.0) / 3.0, 0.0, 1.0)
	elif h < 5.0:
		night_alpha = 1.0
	elif h < 7.5:
		night_alpha = clampf((7.5 - h) / 2.5, 0.0, 1.0)

	var is_golden := (h >= 5.5 and h <= 8.5) or (h >= 17.0 and h <= 20.0)
	if _sun_light:
		var sun_pitch := lerpf(-22.0, -58.0, clampf(1.0 - night_alpha, 0.0, 1.0))
		_sun_light.rotation_degrees = Vector3(sun_pitch, 28.0 + (h - 12.0) * 6.0, 0.0)
		if night_alpha > 0.45:
			_sun_light.light_color = Color("#7fa4f0")
			_sun_light.light_energy = 0.36
		elif is_golden:
			_sun_light.light_color = Color("#ffba70")
			_sun_light.light_energy = 0.82
		else:
			_sun_light.light_color = Color("#fff3d6")
			_sun_light.light_energy = 0.88

	if _sky_mat and _env_res:
		var day_top := Color("#3b8eea")
		var day_hor := Color("#b8e1ff")
		var night_top := Color("#0b132b")
		var night_hor := Color("#1c2541")
		var t_col := day_top.lerp(night_top, night_alpha)
		var h_col := day_hor.lerp(night_hor, night_alpha)
		if is_golden and night_alpha < 0.7:
			h_col = h_col.lerp(Color("#ffd180"), 0.55)
		_sky_mat.sky_top_color = t_col
		_sky_mat.sky_horizon_color = h_col
		_env_res.ambient_light_color = Color("#5b7aa1").lerp(Color("#1f2e4d"), night_alpha)
		_env_res.ambient_light_energy = lerpf(0.42, 0.22, night_alpha)
		_env_res.fog_light_color = h_col

	if _spirit_fx_overlay and _spirit_fx_overlay.material is ShaderMaterial:
		var mat := _spirit_fx_overlay.material as ShaderMaterial
		var target_warmth := -0.06 if night_alpha > 0.45 else (0.08 if is_golden else 0.03)
		var target_beams := 0.01 if night_alpha > 0.45 else (0.045 if is_golden else 0.025)
		var target_sat := 1.18
		var target_vig := 0.24 if night_alpha > 0.45 else 0.16
		if WorldState.current_weather in ["lluvia", "tormenta", "eclipse"]:
			target_beams = 0.01
			target_sat = 1.04
			target_warmth -= 0.04
		mat.set_shader_parameter("warmth", target_warmth)
		mat.set_shader_parameter("sunbeams", target_beams)
		mat.set_shader_parameter("saturation", target_sat)
		mat.set_shader_parameter("vignette_strength", target_vig)


func _update_chunks(center_pos: Vector3) -> void:
	var cx := int(floor(center_pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(center_pos.z / float(CHUNK_SIZE)))
	var center_coord := Vector2i(cx, cy)
	if center_coord == _last_center_chunk:
		return
	_last_center_chunk = center_coord

	var needed: Dictionary = {}
	for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dy in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var c := Vector2i(cx + dx, cy + dy)
			needed[c] = true
			if not _loaded_chunks.has(c):
				var chunk: Node3D
				if _chunk_pool.size() > 0:
					chunk = _chunk_pool.pop_back()
					chunk.visible = true
				else:
					chunk = Node3D.new()
					chunk.set_script(CHUNK_SCRIPT)
					_chunks_container.add_child(chunk)
				chunk.generate(c, _noise, _mobs_container, MOB_SCRIPT)
				_loaded_chunks[c] = chunk
			else:
				_loaded_chunks[c].visible = true

	for c in _loaded_chunks.keys():
		if not needed.has(c):
			var dist := Vector2(c - center_coord).length()
			if dist > float(LOAD_RADIUS + 2):
				var old_chunk: Node3D = _loaded_chunks[c]
				old_chunk.visible = false
				_chunk_pool.append(old_chunk)
				_loaded_chunks.erase(c)
			else:
				_loaded_chunks[c].visible = false


func get_biome_at(pos: Vector3) -> String:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.z / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("get_local_biome"):
			return chunk.get_local_biome(pos - chunk.position)
		return str(chunk.get("biome"))
	return "Desconocido"


func is_near_water(pos: Vector3) -> bool:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.z / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("is_near_water"):
			return chunk.is_near_water(pos - chunk.position)
	return false


func get_water_depth_at(pos: Vector3) -> int:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.z / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("get_water_depth_at"):
			return chunk.get_water_depth_at(pos - chunk.position)
	return 0


func is_climbable_at(pos: Vector3) -> bool:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.z / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("is_climbable_at"):
			return chunk.is_climbable_at(pos - chunk.position)
	return false


func is_bridge_at(pos: Vector3) -> bool:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.z / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("is_bridge_at"):
			return chunk.is_bridge_at(pos - chunk.position)
	return false


func get_elevation_at(pos: Vector3) -> int:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.z / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("get_elevation_at"):
			return chunk.get_elevation_at(pos - chunk.position)
	return 2


func get_ground_y_at(pos: Vector3) -> float:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.z / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("get_ground_y_at"):
			return chunk.get_ground_y_at(pos - chunk.position)
	if _noise != null:
		return CHUNK_SCRIPT.sample_height_at(pos.x, pos.z, _noise)
	return 0.35


func _is_phys_blocked(world_pos: Vector3, radius: float, push_dir_x: float = 0.0) -> bool:
	if _query_sphere == null or not is_inside_tree():
		return false
	var gy := get_ground_y_at(world_pos)
	_query_sphere.radius = radius
	_shape_query.shape = _query_sphere
	_shape_query.transform = Transform3D(Basis.IDENTITY, Vector3(world_pos.x, gy + 0.52, world_pos.z))
	var hits := get_world_3d().direct_space_state.intersect_shape(_shape_query, 1)
	if not hits.is_empty() and absf(push_dir_x) > 0.01:
		var col_node := hits[0].get("collider") as Node
		if col_node and col_node.get_parent() and col_node.get_parent().has_method("trigger_rustle"):
			var res_p := col_node.get_parent()
			if res_p.get("_rustle_cd") != null and float(res_p.get("_rustle_cd")) <= 0.0:
				res_p.set("_rustle_cd", 0.35)
				res_p.trigger_rustle(push_dir_x)
	return not hits.is_empty()


func _can_traverse_step(from_pos: Vector3, to_pos: Vector3, jump_height: float = 0.0) -> bool:
	if is_climbable_at(from_pos) or is_climbable_at(to_pos) or is_bridge_at(from_pos) or is_bridge_at(to_pos):
		return true
	var y_from := get_ground_y_at(from_pos)
	var y_to := get_ground_y_at(to_pos)
	var dy := y_to - y_from
	var d_xz := maxf(Vector2(to_pos.x - from_pos.x, to_pos.z - from_pos.z).length(), 0.02)

	# Subida continua segun pendiente real (~38 grados caminables) + altura de salto real
	var max_up := 0.16 + d_xz * 0.78 + maxf(jump_height, 0.0)
	if dy > max_up:
		return false

	# Evitar caer por precipicios muy verticales sin saltar o usar escaleras
	if jump_height <= 0.06 and dy < -0.55 and (-dy / d_xz) > 2.15:
		return false
	return true


func _get_height_slide_vec(cur: Vector3, delta_xz: Vector3, jump_height: float) -> Vector3:
	var gx := get_ground_y_at(cur + Vector3(0.28, 0.0, 0.0)) - get_ground_y_at(cur - Vector3(0.28, 0.0, 0.0))
	var gz := get_ground_y_at(cur + Vector3(0.0, 0.0, 0.28)) - get_ground_y_at(cur - Vector3(0.0, 0.0, 0.28))
	var grad := Vector2(gx, gz)
	if grad.length() < 0.001:
		return Vector3.ZERO
	var n := grad.normalized()
	var d2 := Vector2(delta_xz.x, delta_xz.z)
	var proj := d2 - n * d2.dot(n)
	var slide := Vector3(proj.x, 0.0, proj.y)
	if slide.length() < 0.0005:
		return Vector3.ZERO
	if _can_traverse_step(cur, cur + slide, jump_height):
		return slide
	return Vector3.ZERO


func move_entity_with_collision(entity: Node3D, delta_xz: Vector3, radius: float = 0.30, ignore_collision: bool = false, jump_height: float = 0.0) -> Vector3:
	if ignore_collision or (absf(delta_xz.x) < 0.0001 and absf(delta_xz.z) < 0.0001):
		entity.position.x += delta_xz.x
		entity.position.z += delta_xz.z
		return delta_xz

	var start := entity.position
	var cur := start
	var already_stuck := _is_phys_blocked(start, radius)

	var try_full := cur + delta_xz
	if _can_traverse_step(cur, try_full, jump_height) and (already_stuck or not _is_phys_blocked(try_full, radius, delta_xz.x)):
		cur = try_full
	else:
		if absf(delta_xz.x) > 0.0001:
			var try_x := cur + Vector3(delta_xz.x, 0.0, 0.0)
			if _can_traverse_step(cur, try_x, jump_height) and (already_stuck or not _is_phys_blocked(try_x, radius, delta_xz.x)):
				cur = try_x

		if absf(delta_xz.z) > 0.0001:
			var try_z := cur + Vector3(0.0, 0.0, delta_xz.z)
			if _can_traverse_step(cur, try_z, jump_height) and (already_stuck or not _is_phys_blocked(try_z, radius, delta_xz.x)):
				cur = try_z

		# Deslizamiento suave paralelo a la ladera si chocamos contra una pendiente escarpada
		if cur.is_equal_approx(start):
			var slide := _get_height_slide_vec(cur, delta_xz, jump_height)
			if slide != Vector3.ZERO and (already_stuck or not _is_phys_blocked(cur + slide, radius, slide.x)):
				cur += slide

	entity.position.x = cur.x
	entity.position.z = cur.z
	return cur - start


func is_near_campfire(pos: Vector3) -> bool:
	for st in _structures_container.get_children():
		var st_node := st as Node3D
		if st_node and st_node.get("kind") == "fogata":
			var d := Vector2(st_node.global_position.x - pos.x, st_node.global_position.z - pos.z).length()
			if d <= 4.0:
				return true
	return false


func is_in_blind_zone(pos: Vector3) -> bool:
	return Rect2(1.0, 11.0, 3.8, 3.8).has_point(Vector2(pos.x, pos.z))


func get_station_at(pos: Vector3) -> String:
	if is_in_blind_zone(pos):
		return "Velo de Hierro"
	return get_biome_at(pos)


func place_structure(kind: String, world_pos: Vector3) -> void:
	var st := Node3D.new()
	st.set_script(RESOURCE_SCRIPT)
	st.setup(kind)
	st.position = Vector3(world_pos.x, get_ground_y_at(world_pos), world_pos.z)
	_structures_container.add_child(st)


func _spawn_initial_village() -> void:
	for i in range(10):
		var villager := Node3D.new()
		villager.set_script(VILLAGER_SCRIPT)
		villager.set("village_id", 4 if i >= 8 else 0)
		if i % 2 == 0:
			villager.position = Vector3(randf_range(7.0, 9.0), 0.35, randf_range(5.4, 10.6))
		else:
			villager.position = Vector3(randf_range(5.4, 10.6), 0.35, randf_range(7.2, 8.8))
		villager.name = "Aldeano_%d" % (i + 1)
		_entities_container.add_child(villager)


func _sync_player_avatars(players_dict: Dictionary) -> void:
	var active_ids: Array = players_dict.keys()
	if active_ids.is_empty():
		active_ids = [1]
		players_dict = {1: {"name": NetworkManager.local_name, "role": NetworkManager.local_role}}

	var my_id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1

	for child in _players_container.get_children():
		var pid: int = int(child.get("peer_id"))
		if not active_ids.has(pid):
			child.queue_free()

	for pid in active_ids:
		var node_name := "Player_%d" % int(pid)
		var existing := _players_container.get_node_or_null(node_name)
		var p_data: Dictionary = players_dict[pid]
		if existing == null:
			var avatar := Node3D.new()
			avatar.name = node_name
			avatar.set_script(PLAYER_SCRIPT)
			avatar.set("peer_id", int(pid))
			avatar.set("player_name", str(p_data.get("name", "Jugador")))
			avatar.set("role", int(p_data.get("role", WorldState.Role.MORTAL)))
			avatar.set("is_local_player", int(pid) == my_id)
			var sp := Vector3(8.0 + randf_range(-1.2, 1.2), 0.0, 8.0 + randf_range(-1.2, 1.2))
			sp.y = get_ground_y_at(sp)
			avatar.position = sp
			_players_container.add_child(avatar)
			if int(pid) == my_id:
				local_player = avatar
		else:
			existing.set("player_name", str(p_data.get("name", "Jugador")))
			existing.set_role(int(p_data.get("role", WorldState.Role.MORTAL)))


func apply_weather(clima: String) -> void:
	_weather_particles.emitting = false
	match clima:
		"lluvia":
			_weather_overlay.color = Color(0.08, 0.18, 0.45, 0.14)
			_weather_particles.color = Color(0.65, 0.85, 1.0, 0.78)
			_weather_particles.initial_velocity_min = 10.0
			_weather_particles.initial_velocity_max = 14.0
			_weather_particles.emitting = true
		"tormenta":
			_weather_overlay.color = Color(0.04, 0.05, 0.14, 0.30)
			_weather_particles.color = Color(0.75, 0.90, 1.0, 0.90)
			_weather_particles.initial_velocity_min = 13.0
			_weather_particles.initial_velocity_max = 17.0
			_weather_particles.emitting = true
		"lluvia_acida":
			_weather_overlay.color = Color(0.12, 0.55, 0.12, 0.16)
			_weather_particles.color = Color(0.45, 1.0, 0.3, 0.82)
			_weather_particles.initial_velocity_min = 9.0
			_weather_particles.initial_velocity_max = 12.0
			_weather_particles.emitting = true
		"nieve":
			_weather_overlay.color = Color(0.75, 0.85, 1.0, 0.12)
			_weather_particles.color = Color(1.0, 1.0, 1.0, 0.90)
			_weather_particles.initial_velocity_min = 2.5
			_weather_particles.initial_velocity_max = 4.2
			_weather_particles.emitting = true
		"eclipse":
			_weather_overlay.color = Color(0.04, 0.0, 0.08, 0.52)
		_:
			_weather_overlay.color = Color(0, 0, 0, 0)


func spawn_custom_entity(entity_name: String, count: int, hex_color: String) -> void:
	var base := local_player.position if local_player else Vector3(8.0, 0.0, 8.0)
	var clamped_count := clampi(count, 1, 15)
	var col := Color.from_string(hex_color, Color.WHITE)
	for i in range(clamped_count):
		var mob := Node3D.new()
		mob.set_script(VILLAGER_SCRIPT)
		mob.set("entity_label", entity_name)
		mob.set("body_color", col)
		var p := base + Vector3(randf_range(-5.5, 5.5), 0.0, randf_range(-5.5, 5.5))
		p.y = get_ground_y_at(p)
		mob.position = p
		_entities_container.add_child(mob)


func spawn_world_item(item_name: String, item_effect: String, hex_color: String) -> void:
	var base := local_player.position if local_player else Vector3(8.0, 0.0, 8.0)
	var item := Node3D.new()
	item.set_script(ITEM_SCRIPT)
	item.set("item_name", item_name)
	item.set("item_effect", item_effect)
	item.set("item_color", Color.from_string(hex_color, Color("#ffd166")))
	var p := base + Vector3(randf_range(-2.8, 2.8), 0.0, randf_range(-2.8, 2.8))
	p.y = get_ground_y_at(p)
	item.position = p
	_items_container.add_child(item)


func spawn_area_effect(effect_type: String, radius: float, duration: float, intensity: int, _zone_name: String) -> void:
	var base := local_player.position if local_player else Vector3(8.0, 0.0, 8.0)
	var zone := Node3D.new()
	zone.set_script(ZONE_SCRIPT)
	zone.set("effect_type", effect_type)
	zone.set("radius", radius)
	zone.set("duration", clampf(duration, 3.0, 40.0))
	zone.set("intensity", clampi(intensity, 1, 35))
	zone.position = Vector3(base.x, get_ground_y_at(base), base.z)
	_effects_container.add_child(zone)


func apply_stat_modifier(_target: String, stat: String, delta_val: int) -> void:
	for p in _players_container.get_children():
		if stat == "vida" or stat == "hp":
			if delta_val < 0 and p.has_method("apply_damage"):
				p.apply_damage(abs(delta_val))
			elif delta_val > 0 and p.has_method("apply_heal"):
				p.apply_heal(delta_val)
		elif stat == "velocidad":
			var cur := float(p.get("speed_multiplier"))
			p.set("speed_multiplier", clampf(cur + float(delta_val) * 0.05, 0.3, 2.5))
