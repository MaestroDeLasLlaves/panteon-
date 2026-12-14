extends Node2D
## Recurso recolectable o estructura construida usando sprites pixel-art de Ninja Adventure.

const TEX_VILLAGE := preload("res://assets/sprites/tilesets/tileset_village_abandoned.png")
const TEX_ANIM := preload("res://assets/sprites/tilesets/tileset_animated.png")
const TEX_CRATE := preload("res://assets/sprites/props/crate.png")
const TEX_POT := preload("res://assets/sprites/props/pot.png")
const TEX_BOOK := preload("res://assets/sprites/weapons/book.png")
const TEX_GRASS := preload("res://assets/sprites/props/grass.png")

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


func setup(resource_kind: String) -> void:
	kind = resource_kind
	match kind:
		"arbol":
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

	if kind in ["fogata", "altar", "torreta"] or _hit_flash > 0.0:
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
	var tint := Color(2.0, 2.0, 2.0) if _hit_flash > 0.0 else Color.WHITE
	match kind:
		"arbol":
			draw_circle(Vector2(2, 16), 20.0, Color(0, 0, 0, 0.25))
			draw_texture_rect_region(TEX_VILLAGE, Rect2(Vector2(-38, -44), Vector2(76, 58)), Rect2(0, 96, 64, 48), tint)
		"roca":
			draw_circle(Vector2(2, 10), 15.0, Color(0, 0, 0, 0.28))
			draw_texture_rect_region(TEX_VILLAGE, Rect2(Vector2(-20, -20), Vector2(40, 40)), Rect2(64, 96, 32, 32), tint)
		"oro":
			draw_circle(Vector2(2, 10), 15.0, Color(0, 0, 0, 0.28))
			draw_texture_rect_region(TEX_VILLAGE, Rect2(Vector2(-20, -20), Vector2(40, 40)), Rect2(64, 96, 32, 32), Color(1.15, 0.98, 0.5) if _hit_flash <= 0.0 else tint)
			draw_rect(Rect2(Vector2(-6, -4), Vector2(5, 5)), Color("#ffd166"))
			draw_rect(Rect2(Vector2(4, 2), Vector2(4, 4)), Color("#ffb703"))
		"bayas":
			draw_texture_rect(TEX_GRASS, Rect2(Vector2(-14, -14), Vector2(28, 28)), false, tint)
			draw_rect(Rect2(Vector2(-5, -4), Vector2(4, 4)), Color("#d90429"))
			draw_rect(Rect2(Vector2(3, -6), Vector2(4, 4)), Color("#d90429"))
			draw_rect(Rect2(Vector2(1, 2), Vector2(4, 4)), Color("#d90429"))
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
			draw_texture_rect(TEX_CRATE, Rect2(Vector2(-16, -16), Vector2(32, 32)), false)
		"torreta":
			draw_texture_rect(TEX_CRATE, Rect2(Vector2(-14, -14), Vector2(28, 28)), false, Color("#adb5bd"))
			draw_circle(Vector2(0, -4), 6.0, Color("#ffb703"))

	if hp < max_hp:
		var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
		draw_rect(Rect2(Vector2(-14, -26), Vector2(28, 4)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(Vector2(-14, -26), Vector2(28 * ratio, 4)), Color("#ffd166"))
