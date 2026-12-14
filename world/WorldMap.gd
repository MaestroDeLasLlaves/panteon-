extends Node2D
## Mapa 2D vivo (2400x1600): terreno procedural determinista, edificios, puente, clima y jugadores.

const VILLAGER_SCRIPT := preload("res://entities/VillagerNPC.gd")
const PLAYER_SCRIPT := preload("res://entities/PlayerAvatar.gd")
const ITEM_SCRIPT := preload("res://entities/WorldItem.gd")
const ZONE_SCRIPT := preload("res://entities/AreaEffectZone.gd")

const PLAZA_RECT := Rect2(980, 560, 420, 280)
const TEMPLE_RECT := Rect2(1340, 400, 200, 150)
const FORGE_RECT := Rect2(780, 590, 170, 140)
const MARKET_RECT := Rect2(1070, 860, 240, 130)
const BRIDGE_RECT := Rect2(1135, 995, 110, 120)
const BLIND_ZONE_RECT := Rect2(160, 1140, 420, 320)

var _weather_overlay: ColorRect
var _weather_particles: CPUParticles2D
var _entities_container: Node2D
var _effects_container: Node2D
var _items_container: Node2D
var _players_container: Node2D

var local_player: Node2D = null

var _trees: Array[Dictionary] = []
var _rocks: Array[Dictionary] = []
var _grass_tufts: Array[Vector2] = []
var _anim_time: float = 0.0


func _ready() -> void:
	AtomicActions.register_world_map(self)
	_generate_static_props()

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
	canvas_fx.layer = 2
	add_child(canvas_fx)

	_weather_overlay = ColorRect.new()
	_weather_overlay.name = "WeatherOverlay"
	_weather_overlay.size = Vector2(1280, 720)
	_weather_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_overlay.color = Color(0, 0, 0, 0)
	canvas_fx.add_child(_weather_overlay)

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
	NetworkManager.players_updated.connect(_sync_player_avatars)
	_sync_player_avatars(NetworkManager.players)


func _process(delta: float) -> void:
	_anim_time += delta
	queue_redraw()


func _generate_static_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261214

	# Arboles en el bosque norte y perimetro
	for i in range(95):
		var pos := Vector2(rng.randf_range(60, 2340), rng.randf_range(60, 1540))
		if i < 45:
			pos = Vector2(rng.randf_range(60, 820), rng.randf_range(60, 520))
		if _is_in_clear_zone(pos):
			continue
		_trees.append({
			"pos": pos,
			"scale": rng.randf_range(0.85, 1.35),
			"tint": rng.randf_range(-0.04, 0.04),
		})

	# Rocas decorativas
	for i in range(45):
		var pos := Vector2(rng.randf_range(80, 2320), rng.randf_range(80, 1520))
		if _is_in_clear_zone(pos):
			continue
		_rocks.append({"pos": pos, "r": rng.randf_range(8.0, 16.0)})

	# Matas de hierba
	for i in range(180):
		var pos := Vector2(rng.randf_range(40, 2360), rng.randf_range(40, 1560))
		if pos.y > 990 and pos.y < 1120:
			continue
		_grass_tufts.append(pos)


func _is_in_clear_zone(pos: Vector2) -> bool:
	if pos.y > 970 and pos.y < 1140:
		return true # Rio
	for rect in [PLAZA_RECT.grow(40), TEMPLE_RECT.grow(35), FORGE_RECT.grow(35), MARKET_RECT.grow(35), BLIND_ZONE_RECT.grow(40)]:
		if rect.has_point(pos):
			return true
	return false


func _draw() -> void:
	# 1. Pradera base y zonas de tierra/bosque
	draw_rect(Rect2(0, 0, 2400, 1600), Color("#2d4a2d"))
	draw_rect(Rect2(40, 40, 820, 520), Color("#203a23"))
	draw_rect(Rect2(1650, 120, 620, 500), Color("#364f2c"))

	# Matas de hierba sutiles
	for g in _grass_tufts:
		draw_line(g, g + Vector2(-4, -7), Color("#3d6639"), 1.5)
		draw_line(g, g + Vector2(3, -8), Color("#467542"), 1.5)

	# 2. Caminos empedrados conectando los distritos
	_draw_road(PLAZA_RECT.get_center(), TEMPLE_RECT.get_center(), 46.0)
	_draw_road(PLAZA_RECT.get_center(), FORGE_RECT.get_center(), 42.0)
	_draw_road(PLAZA_RECT.get_center(), MARKET_RECT.get_center(), 46.0)
	_draw_road(MARKET_RECT.get_center(), BRIDGE_RECT.get_center(), 44.0)
	_draw_road(BRIDGE_RECT.get_center(), BLIND_ZONE_RECT.get_center(), 38.0)

	# 3. Rio animado con orillas de arena y ondas de agua
	draw_rect(Rect2(0, 995, 2400, 120), Color("#8a795d"))
	draw_rect(Rect2(0, 1005, 2400, 100), Color("#1d5882"))
	draw_rect(Rect2(0, 1020, 2400, 70), Color("#246a9c"))
	for wx in range(40, 2360, 110):
		var offset := fmod(_anim_time * 35.0 + wx, 2400.0)
		var wave_y := 1045.0 + sin(_anim_time * 2.0 + wx * 0.05) * 6.0
		draw_line(Vector2(offset, wave_y), Vector2(offset + 34.0, wave_y), Color(0.75, 0.9, 1.0, 0.35), 2.0)

	# Puente de madera sobre el rio
	_draw_bridge()

	# 4. Plaza Central + Fuente
	_draw_plaza()

	# 5. Edificios principales
	_draw_temple()
	_draw_forge()
	_draw_market()
	_draw_blind_zone()

	# 6. Rocas y arboles con sombra
	for r in _rocks:
		var p: Vector2 = r["pos"]
		var rad: float = r["r"]
		draw_circle(p + Vector2(3, 4), rad, Color(0, 0, 0, 0.28))
		draw_circle(p, rad, Color("#5f6368"))
		draw_circle(p + Vector2(-rad * 0.25, -rad * 0.25), rad * 0.55, Color("#80868b"))

	for t in _trees:
		_draw_tree(t["pos"], t["scale"], t["tint"])


func _draw_road(a: Vector2, b: Vector2, width: float) -> void:
	draw_line(a, b, Color("#594f43"), width)
	draw_line(a, b, Color("#6e6253"), width - 10.0)


func _draw_bridge() -> void:
	draw_rect(BRIDGE_RECT.grow(4), Color(0, 0, 0, 0.35))
	draw_rect(BRIDGE_RECT, Color("#6e4726"))
	for py in range(int(BRIDGE_RECT.position.y) + 8, int(BRIDGE_RECT.end.y), 14):
		draw_line(Vector2(BRIDGE_RECT.position.x, py), Vector2(BRIDGE_RECT.end.x, py), Color("#472b14"), 2.0)
	draw_rect(Rect2(BRIDGE_RECT.position, Vector2(8, BRIDGE_RECT.size.y)), Color("#8c5c34"))
	draw_rect(Rect2(Vector2(BRIDGE_RECT.end.x - 8, BRIDGE_RECT.position.y), Vector2(8, BRIDGE_RECT.size.y)), Color("#8c5c34"))


func _draw_plaza() -> void:
	draw_rect(PLAZA_RECT.grow(6), Color("#4a4238"))
	draw_rect(PLAZA_RECT, Color("#7d7060"))
	draw_rect(PLAZA_RECT, Color("#968876"), false, 3.0)
	# Fuente central
	var c := PLAZA_RECT.get_center()
	draw_circle(c + Vector2(4, 6), 34.0, Color(0, 0, 0, 0.3))
	draw_circle(c, 34.0, Color("#9e9e9e"))
	draw_circle(c, 26.0, Color("#2c82c9"))
	var ripple := 8.0 + fmod(_anim_time * 14.0, 16.0)
	draw_circle(c, ripple, Color(0.8, 0.95, 1.0, 0.45), false, 1.5)
	draw_circle(c, 7.0, Color("#bdbdbd"))
	draw_string(ThemeDB.fallback_font, PLAZA_RECT.position + Vector2(14, 24), "PLAZA CENTRAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#f4f1de"))


func _draw_temple() -> void:
	var r := TEMPLE_RECT
	draw_rect(Rect2(r.position + Vector2(8, 10), r.size), Color(0, 0, 0, 0.35))
	draw_rect(r, Color("#cfc2a3"))
	draw_rect(r.grow(-14), Color("#e6dcc3"))
	draw_rect(r, Color("#d4af37"), false, 3.5)
	# Columnas frontales
	for cx in range(int(r.position.x) + 18, int(r.end.x) - 10, 42):
		draw_circle(Vector2(cx, r.end.y - 12), 7.0, Color("#f7f1e3"))
		draw_circle(Vector2(cx, r.end.y - 12), 7.0, Color("#8a7335"), false, 1.5)
	# Simbolo sagrado central pulsante
	var c := r.get_center()
	var glow := 0.55 + sin(_anim_time * 3.0) * 0.25
	draw_circle(c, 22.0, Color(1.0, 0.85, 0.25, glow * 0.35))
	draw_circle(c, 16.0, Color("#ffd166"), false, 2.5)
	draw_string(ThemeDB.fallback_font, r.position + Vector2(14, 24), "TEMPLO SAGRADO", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#7f5539"))


func _draw_forge() -> void:
	var r := FORGE_RECT
	draw_rect(Rect2(r.position + Vector2(8, 10), r.size), Color(0, 0, 0, 0.38))
	draw_rect(r, Color("#3d342f"))
	draw_rect(r, Color("#e85d04"), false, 3.0)
	# Caldero / Lava brillante
	var c := r.get_center()
	var pulse := 18.0 + sin(_anim_time * 6.0) * 2.5
	draw_circle(c, pulse + 8.0, Color(1.0, 0.4, 0.0, 0.25))
	draw_circle(c, pulse, Color("#f48c06"))
	draw_circle(c, pulse * 0.55, Color("#ffba08"))
	draw_string(ThemeDB.fallback_font, r.position + Vector2(14, 24), "FORJA LIBRE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffba08"))


func _draw_market() -> void:
	var r := MARKET_RECT
	draw_rect(Rect2(r.position + Vector2(6, 8), r.size), Color(0, 0, 0, 0.3))
	draw_rect(r, Color("#6b4f3a"))
	# 3 Puestos de mercado con toldos rayados
	for i in range(3):
		var stall := Rect2(r.position.x + 16 + i * 74, r.position.y + 42, 58, 44)
		draw_rect(stall, Color("#d62828"))
		draw_rect(Rect2(stall.position.x + 14, stall.position.y, 14, stall.size.y), Color("#f8f9fa"))
		draw_rect(Rect2(stall.position.x + 42, stall.position.y, 14, stall.size.y), Color("#f8f9fa"))
		draw_rect(stall, Color("#3b2818"), false, 2.0)
	draw_string(ThemeDB.fallback_font, r.position + Vector2(14, 24), "MERCADO CENTRAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#f4f1de"))


func _draw_blind_zone() -> void:
	var r := BLIND_ZONE_RECT
	var is_god := (NetworkManager.local_role == WorldState.Role.DIOS)
	var fill := Color(0.03, 0.02, 0.06, 0.96) if is_god else Color("#181424")
	draw_rect(r, fill)
	draw_rect(r, Color("#9d4edd"), false, 4.0)

	var c := r.get_center()
	var rot := _anim_time * 0.7
	for k in range(6):
		var ang := rot + k * TAU / 6.0
		var p1 := c + Vector2(cos(ang), sin(ang)) * 55.0
		draw_circle(p1, 5.0, Color("#c77dff"))

	var label := "VELO DE HIERRO (Oculto a tu vista)" if is_god else "VELO DE HIERRO (Refugio Secreto)"
	draw_string(ThemeDB.fallback_font, r.position + Vector2(16, 28), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#e0aaff"))


func _draw_tree(pos: Vector2, sc: float, tint: float) -> void:
	var r := 22.0 * sc
	draw_circle(pos + Vector2(7, 10), r * 0.95, Color(0, 0, 0, 0.28))
	draw_rect(Rect2(pos + Vector2(-4 * sc, 0), Vector2(8 * sc, 16 * sc)), Color("#4a2e1b"))
	draw_circle(pos + Vector2(0, -6 * sc), r, Color(0.11 + tint, 0.29 + tint, 0.14))
	draw_circle(pos + Vector2(-5 * sc, -11 * sc), r * 0.75, Color(0.16 + tint, 0.39 + tint, 0.19))
	draw_circle(pos + Vector2(-7 * sc, -14 * sc), r * 0.4, Color(0.24 + tint, 0.48 + tint, 0.25))


func _spawn_initial_village() -> void:
	for i in range(16):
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
	var clamped_count := clampi(count, 1, 15)
	var col := Color.from_string(hex_color, Color.WHITE)
	for i in range(clamped_count):
		var mob := Node2D.new()
		mob.set_script(VILLAGER_SCRIPT)
		mob.set("entity_label", entity_name)
		mob.set("body_color", col)
		mob.position = Vector2(randf_range(820, 1520), randf_range(440, 920))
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
