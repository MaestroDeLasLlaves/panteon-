extends Node2D
## Mapa 2D vivo (2400x1600): biomas, zonas interactivas, Velo de Hierro y jugadores.

const VILLAGER_SCRIPT := preload("res://entities/VillagerNPC.gd")
const PLAYER_SCRIPT := preload("res://entities/PlayerAvatar.gd")
const ITEM_SCRIPT := preload("res://entities/WorldItem.gd")
const ZONE_SCRIPT := preload("res://entities/AreaEffectZone.gd")

const PLAZA_RECT := Rect2(980, 560, 420, 280)
const TEMPLE_RECT := Rect2(1320, 460, 180, 140)
const FORGE_RECT := Rect2(860, 620, 140, 120)
const MARKET_RECT := Rect2(1080, 860, 220, 130)
const BLIND_ZONE_RECT := Rect2(160, 1020, 380, 300)

var _weather_overlay: ColorRect
var _entities_container: Node2D
var _effects_container: Node2D
var _items_container: Node2D
var _players_container: Node2D

var local_player: Node2D = null


func _ready() -> void:
	AtomicActions.register_world_map(self)

	_effects_container = Node2D.new()
	_effects_container.name = "Effects"
	add_child(_effects_container)

	_items_container = Node2D.new()
	_items_container.name = "Items"
	add_child(_items_container)

	_entities_container = Node2D.new()
	_entities_container.name = "Entities"
	add_child(_entities_container)

	_players_container = Node2D.new()
	_players_container.name = "Players"
	add_child(_players_container)

	var canvas_fx := CanvasLayer.new()
	canvas_fx.layer = 1
	add_child(canvas_fx)

	_weather_overlay = ColorRect.new()
	_weather_overlay.name = "WeatherOverlay"
	_weather_overlay.size = Vector2(1280, 720)
	_weather_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_overlay.color = Color(0, 0, 0, 0)
	canvas_fx.add_child(_weather_overlay)

	_spawn_initial_village()
	NetworkManager.players_updated.connect(_sync_player_avatars)
	_sync_player_avatars(NetworkManager.players)


func _draw() -> void:
	# Pradera base
	draw_rect(Rect2(0, 0, 2400, 1600), Color("#2b4c2f"))
	# Bosque norte
	draw_rect(Rect2(60, 60, 680, 420), Color("#1d3822"))
	# Rio central
	draw_rect(Rect2(0, 920, 2400, 90), Color("#235f8c"))
	# Plaza de la aldea
	draw_rect(PLAZA_RECT, Color("#706452"))
	# Templo
	draw_rect(TEMPLE_RECT, Color("#b59e6b"))
	draw_rect(TEMPLE_RECT, Color.GOLD, false, 3.0)
	# Forja / Caldero
	draw_rect(FORGE_RECT, Color("#5c3a21"))
	draw_rect(FORGE_RECT, Color("#f77f00"), false, 3.0)
	# Mercado
	draw_rect(MARKET_RECT, Color("#6b4f3a"))
	# Zona Ciega (Velo de Hierro)
	var blind_fill := Color("#07060a") if NetworkManager.local_role == WorldState.Role.DIOS else Color("#1e1b26")
	draw_rect(BLIND_ZONE_RECT, blind_fill)
	draw_rect(BLIND_ZONE_RECT, Color("#7b2cbf"), false, 4.0)

	# Etiquetas de zonas
	draw_string(ThemeDB.fallback_font, PLAZA_RECT.position + Vector2(14, 24), "PLAZA CENTRAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_string(ThemeDB.fallback_font, TEMPLE_RECT.position + Vector2(14, 24), "TEMPLO", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.GOLD)
	draw_string(ThemeDB.fallback_font, FORGE_RECT.position + Vector2(12, 24), "FORJA LIBRE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffb703"))
	draw_string(ThemeDB.fallback_font, MARKET_RECT.position + Vector2(14, 24), "MERCADO", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	draw_string(ThemeDB.fallback_font, BLIND_ZONE_RECT.position + Vector2(14, 26), "VELO DE HIERRO (Zona Ciega)", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#c77dff"))


func _spawn_initial_village() -> void:
	for i in range(14):
		var villager := Node2D.new()
		villager.set_script(VILLAGER_SCRIPT)
		villager.position = Vector2(randf_range(990, 1380), randf_range(570, 820))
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
			avatar.set("role", int(p_data.get("role", WorldState.Role.DIOS)))
			avatar.set("is_local_player", int(pid) == my_id)
			avatar.position = Vector2(1150 + randf_range(-80, 80), 700 + randf_range(-60, 60))
			_players_container.add_child(avatar)
			if int(pid) == my_id:
				local_player = avatar
		else:
			existing.set("player_name", str(p_data.get("name", "Jugador")))
			existing.set_role(int(p_data.get("role", WorldState.Role.DIOS)))
	queue_redraw()


func is_in_blind_zone(pos: Vector2) -> bool:
	return BLIND_ZONE_RECT.has_point(pos)


func get_station_at(pos: Vector2) -> String:
	if TEMPLE_RECT.has_point(pos):
		return "Templo"
	if FORGE_RECT.has_point(pos):
		return "Forja Libre"
	if MARKET_RECT.has_point(pos):
		return "Mercado"
	if PLAZA_RECT.has_point(pos):
		return "Plaza Central"
	if BLIND_ZONE_RECT.has_point(pos):
		return "Zona Ciega"
	return ""


func apply_weather(clima: String) -> void:
	match clima:
		"lluvia":
			_weather_overlay.color = Color(0.1, 0.25, 0.6, 0.22)
		"tormenta":
			_weather_overlay.color = Color(0.05, 0.05, 0.15, 0.42)
		"lluvia_acida":
			_weather_overlay.color = Color(0.15, 0.75, 0.15, 0.25)
		"nieve":
			_weather_overlay.color = Color(0.85, 0.92, 1.0, 0.25)
		"eclipse":
			_weather_overlay.color = Color(0.05, 0.0, 0.08, 0.6)
		_:
			_weather_overlay.color = Color(0, 0, 0, 0)


func spawn_custom_entity(entity_name: String, count: int, hex_color: String) -> void:
	var clamped_count := clampi(count, 1, 15)
	var col := Color.from_string(hex_color, Color.WHITE)
	for i in range(clamped_count):
		var mob := Node2D.new()
		mob.set_script(VILLAGER_SCRIPT)
		mob.set("entity_label", entity_name)
		mob.set("body_color", col)
		mob.position = Vector2(randf_range(750, 1550), randf_range(400, 950))
		_entities_container.add_child(mob)


func spawn_world_item(item_name: String, item_effect: String, hex_color: String) -> void:
	var item := Node2D.new()
	item.set_script(ITEM_SCRIPT)
	item.set("item_name", item_name)
	item.set("item_effect", item_effect)
	item.set("item_color", Color.from_string(hex_color, Color("#ffd166")))
	item.position = Vector2(randf_range(950, 1380), randf_range(580, 820))
	_items_container.add_child(item)


func spawn_area_effect(effect_type: String, radius: float, duration: float, intensity: int, zone_name: String) -> void:
	var zone := Node2D.new()
	zone.set_script(ZONE_SCRIPT)
	zone.set("effect_type", effect_type)
	zone.set("radius", clampf(radius, 40.0, 260.0))
	zone.set("duration", clampf(duration, 3.0, 40.0))
	zone.set("intensity", clampi(intensity, 1, 35))
	zone.position = _zone_to_pos(zone_name)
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


func _zone_to_pos(zone_name: String) -> Vector2:
	match zone_name.to_lower():
		"templo":
			return TEMPLE_RECT.get_center()
		"forja":
			return FORGE_RECT.get_center()
		"mercado":
			return MARKET_RECT.get_center()
		"bosque":
			return Vector2(360, 260)
		_:
			return PLAZA_RECT.get_center()
