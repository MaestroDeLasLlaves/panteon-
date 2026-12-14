extends Node2D
## Criatura salvaje o monstruo (Lobo, Slime, Esqueleto, Golem) con combate y botin real.

var mob_name: String = "Lobo"
var max_hp: int = 35
var hp: int = 35
var damage: int = 8
var move_speed: float = 85.0
var body_color: Color = Color("#6c757d")
var aggro_range: float = 210.0
var drop_type: String = "comida"
var drop_amount: int = 2
var xp_reward: int = 18

var _patrol_target: Vector2
var _attack_cd: float = 0.0
var _hit_flash: float = 0.0
var _walk_t: float = 0.0


func setup(kind: String) -> void:
	mob_name = kind
	match kind:
		"Slime":
			max_hp = 25
			damage = 5
			move_speed = 55.0
			body_color = Color("#52b788")
			drop_type = "esencia"
			drop_amount = 1
			xp_reward = 14
		"Lobo":
			max_hp = 40
			damage = 9
			move_speed = 105.0
			body_color = Color("#8d99ae")
			drop_type = "comida"
			drop_amount = 2
			xp_reward = 20
		"Esqueleto":
			max_hp = 50
			damage = 12
			move_speed = 90.0
			body_color = Color("#edf2f4")
			drop_type = "oro"
			drop_amount = 3
			xp_reward = 26
		"Golem":
			max_hp = 95
			damage = 16
			move_speed = 52.0
			body_color = Color("#9b5de5")
			drop_type = "piedra"
			drop_amount = 5
			xp_reward = 45
	hp = max_hp


func _ready() -> void:
	_pick_patrol_point()


func _process(delta: float) -> void:
	_walk_t += delta * 8.0
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _hit_flash > 0.0:
		_hit_flash -= delta

	var target_player := _find_nearest_mortal()
	var effective_aggro := aggro_range * (1.45 if WorldState.is_night else 1.0)

	if target_player and target_player.global_position.distance_to(global_position) <= effective_aggro:
		var dist := target_player.global_position.distance_to(global_position)
		if dist > 26.0:
			var dir := (target_player.global_position - global_position).normalized()
			global_position += dir * move_speed * delta
		elif _attack_cd <= 0.0:
			_attack_cd = 1.2
			if target_player.has_method("apply_damage"):
				target_player.apply_damage(damage)
	else:
		var dir := _patrol_target - global_position
		if dir.length() < 12.0:
			_pick_patrol_point()
		else:
			global_position += dir.normalized() * (move_speed * 0.55) * delta

	queue_redraw()


func _find_nearest_mortal() -> Node2D:
	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return null
	var players_node := map.get_node_or_null("Players")
	if players_node == null:
		return null
	var best: Node2D = null
	var best_d := 99999.0
	for p in players_node.get_children():
		var p_node := p as Node2D
		if p_node == null or p_node.get("role") == WorldState.Role.DIOS:
			continue
		var d: float = p_node.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = p_node
	return best


func _pick_patrol_point() -> void:
	_patrol_target = global_position + Vector2(randf_range(-160, 160), randf_range(-160, 160))


func take_damage(dmg: int, knockback_dir: Vector2, attacker: Node = null) -> void:
	hp -= dmg
	_hit_flash = 0.16
	global_position += knockback_dir * 22.0
	if hp <= 0:
		if attacker and attacker.has_method("gain_resource"):
			attacker.gain_resource(drop_type, drop_amount)
			attacker.gain_xp(xp_reward)
		queue_free()


func _draw() -> void:
	var bob := sin(_walk_t) * 1.5
	var col := Color.WHITE if _hit_flash > 0.0 else body_color

	draw_circle(Vector2(2, 10), 10.0, Color(0, 0, 0, 0.3))
	if mob_name == "Slime":
		draw_circle(Vector2(0, bob), 12.0, col)
		draw_circle(Vector2(-4, -3 + bob), 2.2, Color.BLACK)
		draw_circle(Vector2(4, -3 + bob), 2.2, Color.BLACK)
	elif mob_name == "Golem":
		draw_rect(Rect2(Vector2(-13, -14 + bob), Vector2(26, 26)), col)
		draw_rect(Rect2(Vector2(-13, -14 + bob), Vector2(26, 26)), Color("#e0aaff"), false, 2.0)
	else:
		draw_circle(Vector2(0, bob), 10.5, col)
		draw_circle(Vector2(0, bob), 10.5, Color("#d90429"), false, 1.8)
		draw_circle(Vector2(-3, -2 + bob), 2.0, Color("#d90429"))
		draw_circle(Vector2(3, -2 + bob), 2.0, Color("#d90429"))

	var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
	draw_rect(Rect2(Vector2(-14, -22 + bob), Vector2(28, 4)), Color(0, 0, 0, 0.75))
	draw_rect(Rect2(Vector2(-14, -22 + bob), Vector2(28 * ratio, 4)), Color("#e63946"))
	draw_string(ThemeDB.fallback_font, Vector2(-30, -26 + bob), mob_name, HORIZONTAL_ALIGNMENT_CENTER, 60, 9, Color("#ffb3c1"))
