extends Node2D
## Recurso recolectable o estructura construida usando sprites pixel-art de Ninja Adventure.

const TEX_VILLAGE := preload("res://assets/sprites/tilesets/tileset_village_abandoned.png")
const TEX_ANIM := preload("res://assets/sprites/tilesets/tileset_animated.png")
const TEX_CRATE := preload("res://assets/sprites/props/crate.png")
const TEX_POT := preload("res://assets/sprites/props/pot.png")
const TEX_BOOK := preload("res://assets/sprites/weapons/book.png")
const TEX_GRASS := preload("res://assets/sprites/props/grass.png")
const TEX_PROPS_HD := preload("res://assets/sprites/tilesets/props_hd_world.png")

var kind: String = "arbol"
var max_hp: int = 30
var hp: int = 30
var yield_type: String = "madera"
var yield_amount: int = 3
var xp_reward: int = 8

var _hit_flash: float = 0.0
var _anim_t: float = 0.0
var _turret_cd: float = 0.0
var _heal_cd: float = 0.0
var _collider_body: StaticBody2D = null
var _sway_angle: float = 0.0
var _sway_vel: float = 0.0
var _canopy_alpha: float = 1.0
var _rustle_cd: float = 0.0
var _leaves: Array[Dictionary] = []


func setup(resource_kind: String) -> void:
	kind = resource_kind
	match kind:
		"arbol", "pino", "pino_nevado", "manglar", "cipres", "arbol_seco":
			max_hp = 30
			yield_type = "madera"
			yield_amount = 3
			xp_reward = 6
		"roca":
			max_hp = 45
			yield_type = "piedra"
			yield_amount = 3
			xp_reward = 8
		"oro":
			max_hp = 55
			yield_type = "oro"
			yield_amount = 4
			xp_reward = 14
		"bayas":
			max_hp = 15
			yield_type = "comida"
			yield_amount = 2
			xp_reward = 5
		"altar":
			max_hp = 120
			yield_type = "esencia"
			yield_amount = 2
			xp_reward = 20
		"fogata":
			max_hp = 50
			yield_type = "madera"
			yield_amount = 1
		"muro":
			max_hp = 160
			yield_type = "piedra"
			yield_amount = 2
		"torreta":
			max_hp = 90
			yield_type = "piedra"
			yield_amount = 2
	hp = max_hp
	_rebuild_collider()


func _rebuild_collider() -> void:
	if _collider_body:
		_collider_body.queue_free()
		_collider_body = null
	if kind == "bayas":
		return

	_collider_body = StaticBody2D.new()
	_collider_body.collision_layer = 1
	_collider_body.collision_mask = 0
	var cs := CollisionShape2D.new()
	if kind in ["arbol", "pino", "pino_nevado", "manglar", "cipres", "arbol_seco"]:
		# Solo el tronco base es solido; ramas y copa no bloquean al pasar por detras
		var circ := CircleShape2D.new()
		circ.radius = 9.0
		cs.shape = circ
		cs.position = Vector2(0, -4)
	elif kind in ["roca", "oro"]:
		var circ := CircleShape2D.new()
		circ.radius = 15.0
		cs.shape = circ
		cs.position = Vector2(0, -4)
	elif kind == "fogata":
		var circ := CircleShape2D.new()
		circ.radius = 9.0
		cs.shape = circ
	else:
		var rect := RectangleShape2D.new()
		rect.size = Vector2(30, 16)
		cs.shape = rect
		cs.position = Vector2(0, 4)
	_collider_body.add_child(cs)
	add_child(_collider_body)


func trigger_rustle(dir_x: float = 1.0) -> void:
	_sway_vel += (1.0 if dir_x >= 0.0 else -1.0) * 1.9
	for _i in range(3):
		_leaves.append({
			"pos": Vector2(randf_range(-20, 20), randf_range(-58, -22)),
			"vel": Vector2(randf_range(-18, 18), randf_range(12, 26)),
			"age": 0.0,
			"max_age": 0.75,
		})


func _process_foliage(delta: float) -> void:
	if _rustle_cd > 0.0:
		_rustle_cd -= delta

	# Oscilacion tipo resorte para ramas/hojas
	if absf(_sway_angle) > 0.001 or absf(_sway_vel) > 0.001:
		var spring := -38.0 * _sway_angle - 6.5 * _sway_vel
		_sway_vel += spring * delta
		_sway_angle = clampf(_sway_angle + _sway_vel * delta, -0.22, 0.22)

	for i in range(_leaves.size() - 1, -1, -1):
		_leaves[i]["age"] += delta
		_leaves[i]["pos"] += _leaves[i]["vel"] * delta
		if _leaves[i]["age"] >= _leaves[i]["max_age"]:
			_leaves.remove_at(i)

	var is_tree := kind in ["arbol", "pino", "pino_nevado", "manglar", "cipres", "arbol_seco"]
	var is_wall := kind in ["muro", "altar"]
	if not is_tree and not is_wall and kind != "bayas":
		return

	var behind_local := false
	var map := _get_world_map()
	if map:
		for group_name in ["Players", "Entities", "Mobs"]:
			var grp := map.get_node_or_null(group_name)
			if grp == null:
				continue
			for ent in grp.get_children():
				var e_node := ent as Node2D
				if e_node == null:
					continue
				var diff := e_node.global_position - global_position
				if is_tree:
					# Si pasa bajo las ramas/hojas por detras del tronco, mecer copa y atenuar solo si es jugador local
					if absf(diff.x) < 36.0 and diff.y > -76.0 and diff.y < 6.0:
						if _rustle_cd <= 0.0 and diff.y > -64.0:
							_rustle_cd = 0.45
							trigger_rustle(diff.x)
						if e_node.get("is_local_player") == true and diff.y < -2.0:
							behind_local = true
				elif is_wall:
					if e_node.get("is_local_player") == true and absf(diff.x) < 22.0 and diff.y > -34.0 and diff.y < -2.0:
						behind_local = true
				elif kind == "bayas":
					if diff.length() < 24.0 and _rustle_cd <= 0.0:
						_rustle_cd = 0.40
						trigger_rustle(diff.x)

	var target_alpha := 0.62 if behind_local else 1.0
	_canopy_alpha = lerpf(_canopy_alpha, target_alpha, clampf(delta * 10.0, 0.0, 1.0))


func _process(delta: float) -> void:
	_anim_t += delta
	if _hit_flash > 0.0:
		_hit_flash -= delta

	if kind == "fogata":
		_heal_cd += delta
		if _heal_cd >= 1.5:
			_heal_cd = 0.0
			_heal_nearby_players()
	elif kind == "torreta":
		_turret_cd -= delta
		if _turret_cd <= 0.0:
			_try_turret_shot()

	_process_foliage(delta)

	if kind in ["fogata", "altar", "torreta"] or _hit_flash > 0.0 or absf(_sway_angle) > 0.002 or not _leaves.is_empty() or _canopy_alpha < 0.99:
		queue_redraw()


func _heal_nearby_players() -> void:
	var map := _get_world_map()
	if map == null:
		return
	var players_node := map.get_node_or_null("Players")
	if players_node == null:
		return
	for p in players_node.get_children():
		var p_node := p as Node2D
		if p_node and p_node.get("role") != WorldState.Role.DIOS and p_node.global_position.distance_to(global_position) < 95.0:
			if p_node.has_method("apply_heal"):
				p_node.apply_heal(4)


func _try_turret_shot() -> void:
	var map := _get_world_map()
	if map == null:
		return
	var mobs_node := map.get_node_or_null("Mobs")
	if mobs_node == null:
		return
	var nearest: Node2D = null
	var best_d := 220.0
	for m in mobs_node.get_children():
		var m_node := m as Node2D
		if m_node == null:
			continue
		var d: float = m_node.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			nearest = m_node
	if nearest and nearest.has_method("take_damage"):
		_turret_cd = 1.1
		nearest.take_damage(14, (nearest.global_position - global_position).normalized(), null)
		WorldState.add_chronicle("[TORRETA] Disparo automatico impacto a %s." % str(nearest.get("mob_name")))


func take_hit(dmg: int, attacker: Node = null) -> bool:
	if kind in ["fogata", "muro", "torreta"]:
		return false
	hp -= dmg
	_hit_flash = 0.14
	queue_redraw()
	if hp <= 0:
		if attacker and attacker.has_method("gain_resource"):
			attacker.gain_resource(yield_type, yield_amount)
			attacker.gain_xp(xp_reward)
		if kind == "altar":
			WorldState.modify_attitudes(8, 0, -4)
			WorldState.add_chronicle("[ALTAR] Un altar antiguo fue canalizado (+%d esencia)." % yield_amount)
		queue_free()
		return true
	return false


func interact(player: Node) -> bool:
	if kind == "altar":
		if player.has_method("gain_resource"):
			player.gain_resource("esencia", 1)
			player.gain_xp(10)
		WorldState.modify_attitudes(6, 0, -2)
		WorldState.add_chronicle("[REZO EN ALTAR] %s activo un altar (+Fe)." % str(player.get("player_name")))
		queue_free()
		return true
	elif kind == "bayas":
		if player.has_method("gain_resource"):
			player.gain_resource("comida", 2)
			player.gain_xp(4)
		queue_free()
		return true
	return false


func _get_world_map() -> Node:
	var n := get_parent()
	while n != null:
		if n.name == "WorldMap":
			return n
		n = n.get_parent()
	return null


func _draw() -> void:
	var tint := Color(2.0, 2.0, 2.0) if _hit_flash > 0.0 else Color(1.0, 1.0, 1.0, _canopy_alpha)
	var is_foliage := kind in ["arbol", "pino", "pino_nevado", "manglar", "cipres", "arbol_seco", "bayas"]
	if is_foliage and absf(_sway_angle) > 0.001:
		draw_set_transform(Vector2(0, 0), _sway_angle, Vector2.ONE)

	match kind:
		"arbol":
			var ox := 0 if (int(position.x + position.y) % 2 == 0) else 64
			draw_texture_rect_region(TEX_PROPS_HD, Rect2(Vector2(-48, -90), Vector2(96, 96)), Rect2(ox, 0, 64, 64), tint)
		"pino":
			draw_texture_rect_region(TEX_PROPS_HD, Rect2(Vector2(-48, -92), Vector2(96, 96)), Rect2(128, 0, 64, 64), tint)
		"pino_nevado":
			draw_texture_rect_region(TEX_PROPS_HD, Rect2(Vector2(-48, -92), Vector2(96, 96)), Rect2(128, 64, 64, 64), tint)
		"manglar":
			draw_texture_rect_region(TEX_PROPS_HD, Rect2(Vector2(-48, -90), Vector2(96, 96)), Rect2(256, 64, 64, 64), tint)
		"cipres":
			draw_texture_rect_region(TEX_PROPS_HD, Rect2(Vector2(-48, -90), Vector2(96, 96)), Rect2(320, 64, 64, 64), tint)
		"arbol_seco":
			draw_texture_rect_region(TEX_PROPS_HD, Rect2(Vector2(-48, -90), Vector2(96, 96)), Rect2(448, 64, 64, 64), tint)
		"roca":
			draw_texture_rect_region(TEX_PROPS_HD, Rect2(Vector2(-28, -46), Vector2(56, 56)), Rect2(0, 64, 64, 64), tint)
		"oro":
			draw_texture_rect_region(TEX_PROPS_HD, Rect2(Vector2(-28, -46), Vector2(56, 56)), Rect2(64, 64, 64, 64), Color(1.15, 0.98, 0.5, _canopy_alpha) if _hit_flash <= 0.0 else tint)
		"bayas":
			draw_texture_rect_region(TEX_PROPS_HD, Rect2(Vector2(-26, -44), Vector2(52, 52)), Rect2(256, 0, 64, 64), tint)
		"altar":
			var glow := 0.35 + sin(_anim_t * 3.5) * 0.15
			draw_circle(Vector2.ZERO, 24.0, Color(0.75, 0.45, 1.0, glow))
			draw_texture_rect(TEX_POT, Rect2(Vector2(-14, -14), Vector2(28, 28)), false, Color("#c77dff"))
			draw_texture_rect(TEX_BOOK, Rect2(Vector2(-9, -12), Vector2(18, 18)), false)
		"fogata":
			var frame_x := int(fmod(_anim_t * 8.0, 4.0)) * 16
			draw_circle(Vector2.ZERO, 88.0, Color(1.0, 0.55, 0.1, 0.08))
			draw_texture_rect_region(TEX_ANIM, Rect2(Vector2(-16, -16), Vector2(32, 32)), Rect2(frame_x, 0, 16, 16))
		"muro":
			draw_texture_rect(TEX_CRATE, Rect2(Vector2(-16, -28), Vector2(32, 34)), false, tint)
		"torreta":
			draw_texture_rect(TEX_CRATE, Rect2(Vector2(-14, -14), Vector2(28, 28)), false, Color("#adb5bd"))
			draw_circle(Vector2(0, -4), 6.0, Color("#ffb703"))

	if is_foliage and absf(_sway_angle) > 0.001:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	for lf in _leaves:
		var lt: float = clampf(float(lf["age"]) / float(lf["max_age"]), 0.0, 1.0)
		draw_rect(Rect2(lf["pos"], Vector2(3, 3)), Color(0.45, 0.78, 0.32, 1.0 - lt))

	if hp < max_hp:
		var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
		draw_rect(Rect2(Vector2(-14, -26), Vector2(28, 4)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(Vector2(-14, -26), Vector2(28 * ratio, 4)), Color("#ffd166"))
