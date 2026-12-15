extends Node2D
## Criatura salvaje con sprites animados (Cerdo salvaje, Slime, Esqueleto, Golem) y combate real.

const TEX_PIG := preload("res://assets/sprites/characters/pig_hd.png")
const TEX_WOLF := preload("res://assets/sprites/characters/wolf_hd.png")
const TEX_SLIME := preload("res://assets/sprites/characters/slime_hd.png")
const TEX_DEER := preload("res://assets/sprites/characters/deer_hd.png")
const TEX_BIRD := preload("res://assets/sprites/characters/bird_hd.png")
const TEX_SKELETON := preload("res://assets/sprites/characters/skeleton_hd.png")
const TEX_GOLEM := preload("res://assets/sprites/characters/golem_hd.png")
const TEX_SHADOW := preload("res://assets/sprites/characters/shadow.png")
const WATER_FX := preload("res://entities/WaterFXHelper.gd")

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
var _attack_anim: float = 0.0
var _flee_timer: float = 0.0
var _hit_flash: float = 0.0
var _walk_t: float = 0.0
var _is_creature_64: bool = true
var _facing_col: int = 0
var _anim_t: float = 0.0
var _water_depth: int = 0
var _ripple_timer: float = 0.0
var _ripples: Array[Dictionary] = []
var _water_particles: CPUParticles2D


func setup(kind: String) -> void:
	mob_name = kind
	match kind:
		"Cerdo":
			max_hp = 22
			damage = 0
			move_speed = 62.0
			aggro_range = 0.0
			body_color = Color.WHITE
			drop_type = "comida"
			drop_amount = 2
			xp_reward = 10
			_is_creature_64 = true
		"Ciervo":
			max_hp = 30
			damage = 0
			move_speed = 95.0
			aggro_range = 0.0
			body_color = Color.WHITE
			drop_type = "comida"
			drop_amount = 3
			xp_reward = 15
			_is_creature_64 = true
		"Ave":
			max_hp = 12
			damage = 0
			move_speed = 110.0
			aggro_range = 0.0
			body_color = Color.WHITE
			drop_type = "comida"
			drop_amount = 1
			xp_reward = 8
			_is_creature_64 = true
		"Slime":
			max_hp = 25
			damage = 5
			move_speed = 65.0
			body_color = Color.WHITE
			drop_type = "esencia"
			drop_amount = 1
			xp_reward = 14
			_is_creature_64 = true
		"Lobo":
			max_hp = 40
			damage = 9
			move_speed = 115.0
			body_color = Color.WHITE
			drop_type = "comida"
			drop_amount = 2
			xp_reward = 20
			_is_creature_64 = true
		"Esqueleto":
			max_hp = 50
			damage = 12
			move_speed = 92.0
			body_color = Color.WHITE
			drop_type = "oro"
			drop_amount = 3
			xp_reward = 26
			_is_creature_64 = false
		"Golem":
			max_hp = 95
			damage = 16
			move_speed = 58.0
			body_color = Color.WHITE
			drop_type = "piedra"
			drop_amount = 5
			xp_reward = 45
			_is_creature_64 = false
	hp = max_hp


func _ready() -> void:
	_shadow = Sprite2D.new()
	_shadow.texture = TEX_SHADOW
	_shadow.scale = Vector2(2.1, 2.1)
	_shadow.position = Vector2(0, 10)
	add_child(_shadow)

	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _is_creature_64:
		if mob_name == "Lobo":
			_sprite.texture = TEX_WOLF
			_sprite.scale = Vector2(0.62, 0.62)
		elif mob_name == "Ciervo":
			_sprite.texture = TEX_DEER
			_sprite.scale = Vector2(0.62, 0.62)
		elif mob_name == "Ave":
			_sprite.texture = TEX_BIRD
			_sprite.scale = Vector2(0.50, 0.50)
		elif mob_name == "Slime":
			_sprite.texture = TEX_SLIME
			_sprite.scale = Vector2(0.56, 0.56)
		else:
			_sprite.texture = TEX_PIG
			_sprite.scale = Vector2(0.58, 0.58)
		_sprite.hframes = 4
		_sprite.vframes = 10
		_sprite.position = Vector2(0, -6)
	else:
		_sprite.texture = TEX_GOLEM if mob_name == "Golem" else TEX_SKELETON
		_sprite.hframes = 4
		_sprite.vframes = 22
		_sprite.scale = Vector2(0.68, 0.68) if mob_name == "Golem" else Vector2(0.58, 0.58)
		_sprite.position = Vector2(0, -14)
	_sprite.modulate = body_color
	add_child(_sprite)
	WATER_FX.attach_water_shader(_sprite)

	_water_particles = WATER_FX.create_splash_particles(self)

	_pick_patrol_point()


func _process(delta: float) -> void:
	_anim_t += delta
	_walk_t += delta * 6.5
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _attack_anim > 0.0:
		_attack_anim -= delta
	if _flee_timer > 0.0:
		_flee_timer -= delta
	var cur_mod := body_color
	if _hit_flash > 0.0:
		_hit_flash -= delta
		cur_mod = Color(1.0, 0.65, 0.65)

	WATER_FX.sync_elevation_depth(self, false)
	_water_depth = WATER_FX.query_water_depth(self)
	var water_factor := 0.62 if _water_depth >= 3 else (0.74 if _water_depth == 2 else (0.85 if _water_depth == 1 else 1.0))

	var target_player := _find_nearest_mortal()
	var effective_aggro := aggro_range * WorldState.mob_aggro_multiplier * (1.45 if WorldState.is_night else 1.0)
	var move_dir := Vector2.ZERO
	var is_chasing := false

	if effective_aggro > 0.0 and target_player and target_player.global_position.distance_to(global_position) <= effective_aggro:
		is_chasing = true
		var to_p := target_player.global_position - global_position
		var dist := to_p.length()
		if dist > 26.0:
			move_dir = to_p.normalized()
			WATER_FX.move_with_world_collision(self, move_dir * move_speed * water_factor * delta, 10.0, false)
		else:
			if to_p.length() > 0.1:
				var aim := to_p.normalized()
				_facing_col = (3 if aim.x > 0.0 else 2) if abs(aim.x) > abs(aim.y) else (0 if aim.y > 0.0 else 1)
			if _attack_cd <= 0.0:
				_attack_cd = 1.2
				_attack_anim = 0.28
				if target_player.has_method("apply_damage"):
					target_player.apply_damage(damage)
	elif _flee_timer > 0.0:
		is_chasing = true
		var dir := (_patrol_target - global_position)
		if dir.length() < 12.0:
			_pick_patrol_point()
		else:
			move_dir = dir.normalized()
			WATER_FX.move_with_world_collision(self, move_dir * (move_speed * 1.45 * water_factor) * delta, 10.0, false)
	else:
		var dir := _patrol_target - global_position
		if dir.length() < 12.0:
			_pick_patrol_point()
		else:
			move_dir = dir.normalized()
			var step := move_dir * (move_speed * 0.55 * water_factor) * delta
			var moved := WATER_FX.move_with_world_collision(self, step, 10.0, false)
			if moved.length() < step.length() * 0.25:
				_pick_patrol_point()

	var is_moving := move_dir != Vector2.ZERO
	if is_moving:
		if abs(move_dir.x) > abs(move_dir.y):
			_facing_col = 3 if move_dir.x > 0.0 else 2
		else:
			_facing_col = 0 if move_dir.y > 0.0 else 1

	if _water_particles:
		_water_particles.emitting = (_water_depth > 0 and is_moving)
	_ripple_timer = WATER_FX.update_ripples(self, _ripples, _ripple_timer, _water_depth, is_moving, false, delta)
	WATER_FX.apply_depth_pose(_sprite, _shadow, _water_depth, _anim_t, is_moving, -6.0 if _is_creature_64 else -14.0, cur_mod, false)

	if _is_creature_64:
		_sprite.flip_h = false
		var c_row := 0
		if _water_depth >= 2:
			c_row = 8 + (int(floor(_anim_t * 4.5)) % 2)
		elif _attack_anim > 0.0:
			c_row = 6 if _attack_anim > 0.14 else 7
		elif is_moving and is_chasing:
			c_row = 3 + (int(floor(_walk_t * 1.4)) % 2)
		elif is_moving:
			c_row = 1 + (int(floor(_walk_t)) % 2)
		_sprite.frame_coords = Vector2i(_facing_col, c_row)
	else:
		var h_row := 0
		if _water_depth >= 3:
			h_row = 20 + (int(floor(_anim_t * 4.5)) % 2)
		elif _attack_anim > 0.0:
			var base_atk := 14 if mob_name == "Golem" else 12
			h_row = base_atk if _attack_anim > 0.14 else base_atk + 1
		elif _water_depth in [1, 2] and is_moving:
			h_row = 19 if (int(floor(_walk_t)) % 2 == 0) else 1 + (int(floor(_walk_t)) % 4)
		elif is_moving and is_chasing:
			h_row = 5 + (int(floor(_walk_t * 1.4)) % 4)
		elif is_moving:
			h_row = 1 + (int(floor(_walk_t)) % 4)
		_sprite.frame_coords = Vector2i(_facing_col, h_row)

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
	if mob_name in ["Cerdo", "Ciervo", "Ave"]:
		_flee_timer = 2.8
		_patrol_target = global_position + knockback_dir * 160.0
	WATER_FX.move_with_world_collision(self, knockback_dir * 22.0, 10.0, false)
	if hp <= 0:
		if attacker and attacker.has_method("gain_resource"):
			attacker.gain_resource(drop_type, drop_amount)
			attacker.gain_xp(xp_reward)
		queue_free()


func _draw() -> void:
	WATER_FX.draw_water_fx(self, _ripples, _water_depth)
	var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
	draw_rect(Rect2(Vector2(-14, -26), Vector2(28, 4)), Color(0, 0, 0, 0.75))
	draw_rect(Rect2(Vector2(-14, -26), Vector2(28 * ratio, 4)), Color("#e63946"))
	draw_string(ThemeDB.fallback_font, Vector2(-30, -30), mob_name, HORIZONTAL_ALIGNMENT_CENTER, 60, 9, Color("#ffb3c1"))
