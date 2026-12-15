extends Node2D
## Mundo infinito procedural por chunks con ciclo dia/noche, biomas, construccion y combates.

const CHUNK_SCRIPT := preload("res://world/WorldChunk.gd")
const VILLAGER_SCRIPT := preload("res://entities/VillagerNPC.gd")
const PLAYER_SCRIPT := preload("res://entities/PlayerAvatar.gd")
const ITEM_SCRIPT := preload("res://entities/WorldItem.gd")
const ZONE_SCRIPT := preload("res://entities/AreaEffectZone.gd")
const MOB_SCRIPT := preload("res://entities/WildMob.gd")
const RESOURCE_SCRIPT := preload("res://entities/ResourceNode.gd")
const SPIRIT_TRACKS_SHADER := preload("res://world/spirit_tracks_camera.gdshader")

const CHUNK_SIZE: int = 512
const LOAD_RADIUS: int = 2 # 5x5 chunks alrededor del jugador

var _noise: FastNoiseLite
var _loaded_chunks: Dictionary = {} # Vector2i -> Node2D
var _chunk_pool: Array[Node2D] = []
var _last_center_chunk: Vector2i = Vector2i(99999, 99999)

var _chunks_container: Node2D
var _structures_container: Node2D
var _effects_container: Node2D
var _items_container: Node2D
var _entities_container: Node2D
var _mobs_container: Node2D
var _players_container: Node2D

var _day_night_overlay: ColorRect
var _weather_overlay: ColorRect
var _spirit_fx_overlay: ColorRect
var _weather_particles: CPUParticles2D
var _query_circle: CircleShape2D
var _shape_query: PhysicsShapeQueryParameters2D

var local_player: Node2D = null


func _ready() -> void:
	AtomicActions.register_world_map(self)
	y_sort_enabled = true

	_noise = FastNoiseLite.new()
	_noise.seed = WorldState.world_seed
	_noise.frequency = 0.015

	_query_circle = CircleShape2D.new()
	_shape_query = PhysicsShapeQueryParameters2D.new()
	_shape_query.collision_mask = 1
	_shape_query.collide_with_bodies = true
	_shape_query.collide_with_areas = false

	_chunks_container = Node2D.new()
	_chunks_container.name = "Chunks"
	_chunks_container.y_sort_enabled = true
	add_child(_chunks_container)

	_structures_container = Node2D.new()
	_structures_container.name = "Structures"
	_structures_container.y_sort_enabled = true
	add_child(_structures_container)

	_effects_container = Node2D.new()
	_effects_container.name = "Effects"
	add_child(_effects_container)

	_items_container = Node2D.new()
	_items_container.name = "Items"
	_items_container.y_sort_enabled = true
	add_child(_items_container)

	_entities_container = Node2D.new()
	_entities_container.name = "Entities"
	_entities_container.y_sort_enabled = true
	add_child(_entities_container)

	_mobs_container = Node2D.new()
	_mobs_container.name = "Mobs"
	_mobs_container.y_sort_enabled = true
	add_child(_mobs_container)

	_players_container = Node2D.new()
	_players_container.name = "Players"
	_players_container.y_sort_enabled = true
	add_child(_players_container)

	var canvas_fx := CanvasLayer.new()
	canvas_fx.layer = 2
	add_child(canvas_fx)

	_day_night_overlay = ColorRect.new()
	_day_night_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_day_night_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_day_night_overlay.color = Color(0, 0, 0, 0)
	canvas_fx.add_child(_day_night_overlay)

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
	_spirit_fx_overlay.material = fx_mat
	canvas_fx.add_child(_spirit_fx_overlay)

	_weather_particles = CPUParticles2D.new()
	_weather_particles.position = Vector2(640, -20)
	_weather_particles.emitting = false
	_weather_particles.amount = 180
	_weather_particles.lifetime = 1.6
	_weather_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_weather_particles.emission_rect_extents = Vector2(720, 10)
	_weather_particles.direction = Vector2(-0.25, 1.0)
	_weather_particles.spread = 8.0
	_weather_particles.gravity = Vector2(0, 0)
	_weather_particles.initial_velocity_min = 380.0
	_weather_particles.initial_velocity_max = 520.0
	_weather_particles.scale_amount_min = 2.0
	_weather_particles.scale_amount_max = 4.0
	canvas_fx.add_child(_weather_particles)

	_spawn_initial_village()
	_update_chunks(Vector2(256, 256))

	NetworkManager.players_updated.connect(_sync_player_avatars)
	_sync_player_avatars(NetworkManager.players)


func _process(_delta: float) -> void:
	if local_player:
		_update_chunks(local_player.position)
	_update_day_night_tint()


func _update_day_night_tint() -> void:
	var h := WorldState.time_of_day
	var night_alpha := 0.0
	if h >= 19.0:
		night_alpha = clampf((h - 19.0) / 3.0 * 0.45, 0.0, 0.45)
	elif h < 5.0:
		night_alpha = 0.45
	elif h < 7.5:
		night_alpha = clampf((7.5 - h) / 2.5 * 0.45, 0.0, 0.45)
	_day_night_overlay.color = Color(0.03, 0.05, 0.16, night_alpha)

	if _spirit_fx_overlay and _spirit_fx_overlay.material is ShaderMaterial:
		var mat := _spirit_fx_overlay.material as ShaderMaterial
		var is_golden_hour := (h >= 5.5 and h <= 8.5) or (h >= 17.0 and h <= 20.0)
		var target_warmth := -0.14 if night_alpha > 0.22 else (0.24 if is_golden_hour else 0.14)
		var target_beams := 0.02 if night_alpha > 0.22 else (0.14 if is_golden_hour else 0.10)
		var target_sat := 1.16
		var target_vig := 0.30 if night_alpha > 0.22 else 0.22
		if WorldState.current_weather in ["lluvia", "tormenta", "eclipse"]:
			target_beams = 0.02
			target_sat = 1.02
			target_warmth -= 0.08
		mat.set_shader_parameter("warmth", target_warmth)
		mat.set_shader_parameter("sunbeams", target_beams)
		mat.set_shader_parameter("saturation", target_sat)
		mat.set_shader_parameter("vignette_strength", target_vig)


func _update_chunks(center_pos: Vector2) -> void:
	var cx := int(floor(center_pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(center_pos.y / float(CHUNK_SIZE)))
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
				var chunk: Node2D
				if _chunk_pool.size() > 0:
					chunk = _chunk_pool.pop_back()
					chunk.visible = true
				else:
					chunk = Node2D.new()
					chunk.set_script(CHUNK_SCRIPT)
					_chunks_container.add_child(chunk)
				chunk.generate(c, _noise, _mobs_container, MOB_SCRIPT)
				_loaded_chunks[c] = chunk
			else:
				_loaded_chunks[c].visible = true

	# Culling fuera de pantalla y reciclaje al pool
	for c in _loaded_chunks.keys():
		if not needed.has(c):
			var dist := Vector2(c - center_coord).length()
			if dist > float(LOAD_RADIUS + 2):
				var old_chunk: Node2D = _loaded_chunks[c]
				old_chunk.visible = false
				_chunk_pool.append(old_chunk)
				_loaded_chunks.erase(c)
			else:
				_loaded_chunks[c].visible = false


func get_biome_at(pos: Vector2) -> String:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.y / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("get_local_biome"):
			return chunk.get_local_biome(pos - chunk.position)
		return str(chunk.get("biome"))
	return "Desconocido"


func is_near_water(pos: Vector2) -> bool:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.y / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("is_near_water"):
			return chunk.is_near_water(pos - chunk.position)
	return false


func get_water_depth_at(pos: Vector2) -> int:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.y / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("get_water_depth_at"):
			return chunk.get_water_depth_at(pos - chunk.position)
	return 0


func is_climbable_at(pos: Vector2) -> bool:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.y / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("is_climbable_at"):
			return chunk.is_climbable_at(pos - chunk.position)
	return false


func is_bridge_at(pos: Vector2) -> bool:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.y / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("is_bridge_at"):
			return chunk.is_bridge_at(pos - chunk.position)
	return false


func get_elevation_at(pos: Vector2) -> int:
	var cx := int(floor(pos.x / float(CHUNK_SIZE)))
	var cy := int(floor(pos.y / float(CHUNK_SIZE)))
	var c := Vector2i(cx, cy)
	if _loaded_chunks.has(c):
		var chunk = _loaded_chunks[c]
		if chunk.has_method("get_elevation_at"):
			return chunk.get_elevation_at(pos - chunk.position)
	return 2


func _is_phys_blocked(world_pos: Vector2, radius: float, push_dir_x: float = 0.0) -> bool:
	if _query_circle == null or not is_inside_tree():
		return false
	_query_circle.radius = radius
	_shape_query.shape = _query_circle
	_shape_query.transform = Transform2D(0.0, world_pos)
	var hits := get_world_2d().direct_space_state.intersect_shape(_shape_query, 1)
	if not hits.is_empty() and absf(push_dir_x) > 0.01:
		var col_node := hits[0].get("collider") as Node
		if col_node and col_node.get_parent() and col_node.get_parent().has_method("trigger_rustle"):
			var res_p := col_node.get_parent()
			if res_p.get("_rustle_cd") != null and float(res_p.get("_rustle_cd")) <= 0.0:
				res_p.set("_rustle_cd", 0.35)
				res_p.trigger_rustle(push_dir_x)
	return not hits.is_empty()


func _can_traverse_step(from_pos: Vector2, to_pos: Vector2) -> bool:
	var e_from := get_elevation_at(from_pos)
	var e_to := get_elevation_at(to_pos)
	if e_from <= 2 and e_to <= 2:
		return true
	if e_from == e_to:
		return true
	return is_climbable_at(from_pos) or is_climbable_at(to_pos) or is_bridge_at(from_pos) or is_bridge_at(to_pos)


func move_entity_with_collision(entity: Node2D, delta_pos: Vector2, radius: float = 10.0, ignore_collision: bool = false) -> Vector2:
	if ignore_collision or delta_pos == Vector2.ZERO:
		entity.position += delta_pos
		return delta_pos

	var start := entity.position
	var cur := start
	var already_stuck := _is_phys_blocked(start, radius)

	if absf(delta_pos.x) > 0.0001:
		var try_x := cur + Vector2(delta_pos.x, 0.0)
		if _can_traverse_step(cur, try_x) and (already_stuck or not _is_phys_blocked(try_x, radius, delta_pos.x)):
			cur = try_x

	if absf(delta_pos.y) > 0.0001:
		var try_y := cur + Vector2(0.0, delta_pos.y)
		if _can_traverse_step(cur, try_y) and (already_stuck or not _is_phys_blocked(try_y, radius, delta_pos.x)):
			cur = try_y

	entity.position = cur
	return cur - start


func is_near_campfire(pos: Vector2) -> bool:
	for st in _structures_container.get_children():
		var st_node := st as Node2D
		if st_node and st_node.get("kind") == "fogata" and st_node.global_position.distance_to(pos) <= 130.0:
			return true
	return false


func is_in_blind_zone(pos: Vector2) -> bool:
	return Rect2(20, 360, 130, 130).has_point(pos)


func get_station_at(pos: Vector2) -> String:
	if is_in_blind_zone(pos):
		return "Velo de Hierro"
	return get_biome_at(pos)


func place_structure(kind: String, world_pos: Vector2) -> void:
	var st := Node2D.new()
	st.set_script(RESOURCE_SCRIPT)
	st.setup(kind)
	st.position = world_pos
	_structures_container.add_child(st)


func _spawn_initial_village() -> void:
	for i in range(10):
		var villager := Node2D.new()
		villager.set_script(VILLAGER_SCRIPT)
		# 8 habitantes de Aldea Central (ropa compartida + rasgos unicos) + 2 viajeros de Aldea Libre (ropa libre)
		villager.set("village_id", 4 if i >= 8 else 0)
		# Spawnear en la plaza y caminos centrales (evitando las casas)
		if i % 2 == 0:
			villager.position = Vector2(randf_range(228, 284), randf_range(160, 360))
		else:
			villager.position = Vector2(randf_range(140, 380), randf_range(232, 282))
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
			var avatar := Node2D.new()
			avatar.name = node_name
			avatar.set_script(PLAYER_SCRIPT)
			avatar.set("peer_id", int(pid))
			avatar.set("player_name", str(p_data.get("name", "Jugador")))
			avatar.set("role", int(p_data.get("role", WorldState.Role.MORTAL)))
			avatar.set("is_local_player", int(pid) == my_id)
			avatar.position = Vector2(256 + randf_range(-40, 40), 256 + randf_range(-40, 40))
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
			_weather_overlay.color = Color(0.08, 0.18, 0.45, 0.25)
			_weather_particles.color = Color(0.6, 0.8, 1.0, 0.7)
			_weather_particles.initial_velocity_min = 420.0
			_weather_particles.initial_velocity_max = 560.0
			_weather_particles.emitting = true
		"tormenta":
			_weather_overlay.color = Color(0.04, 0.05, 0.14, 0.45)
			_weather_particles.color = Color(0.7, 0.85, 1.0, 0.85)
			_weather_particles.initial_velocity_min = 520.0
			_weather_particles.initial_velocity_max = 680.0
			_weather_particles.emitting = true
		"lluvia_acida":
			_weather_overlay.color = Color(0.12, 0.55, 0.12, 0.26)
			_weather_particles.color = Color(0.45, 1.0, 0.3, 0.8)
			_weather_particles.initial_velocity_min = 380.0
			_weather_particles.initial_velocity_max = 480.0
			_weather_particles.emitting = true
		"nieve":
			_weather_overlay.color = Color(0.75, 0.85, 1.0, 0.22)
			_weather_particles.color = Color(1.0, 1.0, 1.0, 0.85)
			_weather_particles.initial_velocity_min = 90.0
			_weather_particles.initial_velocity_max = 150.0
			_weather_particles.emitting = true
		"eclipse":
			_weather_overlay.color = Color(0.04, 0.0, 0.08, 0.62)
		_:
			_weather_overlay.color = Color(0, 0, 0, 0)


func spawn_custom_entity(entity_name: String, count: int, hex_color: String) -> void:
	var base := local_player.position if local_player else Vector2(256, 256)
	var clamped_count := clampi(count, 1, 15)
	var col := Color.from_string(hex_color, Color.WHITE)
	for i in range(clamped_count):
		var mob := Node2D.new()
		mob.set_script(VILLAGER_SCRIPT)
		mob.set("entity_label", entity_name)
		mob.set("body_color", col)
		mob.position = base + Vector2(randf_range(-180, 180), randf_range(-180, 180))
		_entities_container.add_child(mob)


func spawn_world_item(item_name: String, item_effect: String, hex_color: String) -> void:
	var base := local_player.position if local_player else Vector2(256, 256)
	var item := Node2D.new()
	item.set_script(ITEM_SCRIPT)
	item.set("item_name", item_name)
	item.set("item_effect", item_effect)
	item.set("item_color", Color.from_string(hex_color, Color("#ffd166")))
	item.position = base + Vector2(randf_range(-90, 90), randf_range(-90, 90))
	_items_container.add_child(item)


func spawn_area_effect(effect_type: String, radius: float, duration: float, intensity: int, _zone_name: String) -> void:
	var base := local_player.position if local_player else Vector2(256, 256)
	var zone := Node2D.new()
	zone.set_script(ZONE_SCRIPT)
	zone.set("effect_type", effect_type)
	zone.set("radius", clampf(radius, 40.0, 260.0))
	zone.set("duration", clampf(duration, 3.0, 40.0))
	zone.set("intensity", clampi(intensity, 1, 35))
	zone.position = base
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
