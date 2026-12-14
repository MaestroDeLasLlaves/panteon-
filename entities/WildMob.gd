extends Node2D
## Criatura salvaje con sprites animados (Cerdo salvaje, Slime, Esqueleto, Golem) y combate real.

const TEX_PIG := preload("res://assets/sprites/characters/pig.png")
const TEX_SAMURAI := preload("res://assets/sprites/characters/samurai_blue.png")
const TEX_NINJA := preload("res://assets/sprites/characters/ninja_blue.png")
const TEX_SHADOW := preload("res://assets/sprites/characters/shadow.png")

var mob_name: String = "Lobo"
var max_hp: int = 35
var hp: int = 35
var damage: int = 8
var move_speed: float = 85.0
var body_color: Color = Color.WHITE
var aggro_range: float = 210.0
var drop_type: String = "comida"
var drop_amount: int = 2
var xp_reward: int = 18

var _sprite: Sprite2D
var _shadow: Sprite2D
var _patrol_target: Vector2
var _attack_cd: float = 0.0
var _hit_flash: float = 0.0
var _walk_t: float = 0.0
var _is_pig: bool = false
var _facing_col: int = 0


func setup(kind: String) -> void:
	mob_name = kind
	match kind:
		"Slime":
			max_hp = 25
			damage = 5
			move_speed = 65.0
			body_color = Color("#52b788")
			drop_type = "esencia"
			drop_amount = 1
			xp_reward = 14
			_is_pig = true
		"Lobo":
			max_hp = 40
			damage = 9
			move_speed = 105.0
			body_color = Color("#d9a066")
			drop_type = "comida"
			drop_amount = 2
			xp_reward = 20
			_is_pig = true
		"Esqueleto":
			max_hp = 50
			damage = 12
			move_speed = 90.0
			body_color = Color("#e9ecef")
			drop_type = "oro"
			drop_amount = 3
			xp_reward = 26
			_is_pig = false
		"Golem":
			max_hp = 95
			damage = 16
			move_speed = 55.0
			body_color = Color("#b185db")
			drop_type = "piedra"
			drop_amount = 5
			xp_reward = 45
			_is_pig = false
	hp = max_hp


func _ready() -> void:
	_shadow = Sprite2D.new()
	_shadow.texture = TEX_SHADOW
	_shadow.scale = Vector2(2.0, 2.0)
	_shadow.position = Vector2(0, 10)
	add_child(_shadow)

	_sprite = Sprite2D.new()
	if _is_pig:
		_sprite.texture = TEX_PIG
		_sprite.hframes = 2
		_sprite.vframes = 1
		_sprite.scale = Vector2(2.2, 2.2)
	else:
		_sprite.texture = TEX_SAMURAI if mob_name == "Golem" else TEX_NINJA
		_sprite.hframes = 4
		_sprite.vframes = 7
		_sprite.scale = Vector2(2.7, 2.7) if mob_name == "Golem" else Vector2(2.2, 2.2)
	_sprite.modulate = body_color
	_sprite.position = Vector2(0, -3)
	add_child(_sprite)

	_pick_patrol_point()


func _process(delta: float) -> void:
	_walk_t += delta * 6.0
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _hit_flash > 0.0:
		_hit_flash -= delta
		_sprite.modulate = Color.WHITE
	else:
		_sprite.modulate = body_color

	var target_player := _find_nearest_mortal()
	var effective_aggro := aggro_range * WorldState.mob_aggro_multiplier * (1.45 if WorldState.is_night else 1.0)
	var move_dir := Vector2.ZERO

	if target_player and target_player.global_position.distance_to(global_position) <= effective_aggro:
		var dist := target_player.global_position.distance_to(global_position)
		if dist > 26.0:
			move_dir = (target_player.global_position - global_position).normalized()
			global_position += move_dir * move_speed * delta
		elif _attack_cd <= 0.0:
			_attack_cd = 1.2
			if target_player.has_method("apply_damage"):
				target_player.apply_damage(damage)
	else:
		var dir := _patrol_target - global_position
		if dir.length() < 12.0:
			_pick_patrol_point()
		else:
			move_dir = dir.normalized()
			global_position += move_dir * (move_speed * 0.55) * delta

	if _is_pig:
		_sprite.frame = int(floor(fmod(_walk_t, 2.0)))
		if abs(move_dir.x) > 0.1:
			_sprite.flip_h = move_dir.x < 0.0
	else:
		if move_dir != Vector2.ZERO:
			if abs(move_dir.x) > abs(move_dir.y):
				_facing_col = 3 if move_dir.x > 0.0 else 2
			else:
				_facing_col = 0 if move_dir.y > 0.0 else 1
		_sprite.frame_coords = Vector2i(_facing_col, int(floor(fmod(_walk_t, 4.0))))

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
	var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
	draw_rect(Rect2(Vector2(-14, -26), Vector2(28, 4)), Color(0, 0, 0, 0.75))
	draw_rect(Rect2(Vector2(-14, -26), Vector2(28 * ratio, 4)), Color("#e63946"))
	draw_string(ThemeDB.fallback_font, Vector2(-30, -30), mob_name, HORIZONTAL_ALIGNMENT_CENTER, 60, 9, Color("#ffb3c1"))
