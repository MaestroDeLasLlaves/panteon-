extends Node3D
## Criatura salvaje en 3D con billboard Sprite3D cel-shaded, combate real y huida/persecucion.

const TEX_PIG := preload("res://assets/sprites/characters/pig_hd.png")
const TEX_WOLF := preload("res://assets/sprites/characters/wolf_hd.png")
const TEX_SLIME := preload("res://assets/sprites/characters/slime_hd.png")
const TEX_DEER := preload("res://assets/sprites/characters/deer_hd.png")
const TEX_BIRD := preload("res://assets/sprites/characters/bird_hd.png")
const TEX_SKELETON := preload("res://assets/sprites/characters/skeleton_hd.png")
const TEX_GOLEM := preload("res://assets/sprites/characters/golem_hd.png")
const WATER_FX := preload("res://entities/WaterFXHelper.gd")
const TOON_3D := preload("res://world/ToonAssets3D.gd")

var mob_name: String = "Lobo"
var max_hp: int = 35
var hp: int = 35
var damage: int = 8
var move_speed: float = 2.65
var body_color: Color = Color.WHITE
var aggro_range: float = 6.5
var drop_type: String = "comida"
var drop_amount: int = 2
var xp_reward: int = 18

var _sprite: MeshInstance3D
var _shadow: MeshInstance3D
var _hp_lbl: Label3D
var _patrol_target: Vector3
var _attack_cd: float = 0.0
var _attack_anim: float = 0.0
var _flee_timer: float = 0.0
var _hit_flash: float = 0.0
var _walk_t: float = 0.0
var _is_creature_64: bool = true
var _facing_col: int = 0
var _anim_t: float = 0.0
var _water_depth: int = 0
var _water_particles: CPUParticles3D
var _sprite_h: float = 1.15


func setup(kind: String) -> void:
	mob_name = kind
	match kind:
		"Cerdo":
			max_hp = 22
			damage = 0
			move_speed = 1.95
			aggro_range = 0.0
			drop_type = "comida"
			drop_amount = 2
			xp_reward = 10
			_is_creature_64 = true
		"Ciervo":
			max_hp = 30
			damage = 0
			move_speed = 2.95
			aggro_range = 0.0
			drop_type = "comida"
			drop_amount = 3
			xp_reward = 15
			_is_creature_64 = true
		"Ave":
			max_hp = 12
			damage = 0
			move_speed = 3.4
			aggro_range = 0.0
			drop_type = "comida"
			drop_amount = 1
			xp_reward = 8
			_is_creature_64 = true
		"Slime":
			max_hp = 25
			damage = 5
			move_speed = 2.0
			drop_type = "esencia"
			drop_amount = 1
			xp_reward = 14
			_is_creature_64 = true
		"Lobo":
			max_hp = 40
			damage = 9
			move_speed = 3.5
			drop_type = "comida"
			drop_amount = 2
			xp_reward = 20
			_is_creature_64 = true
		"Esqueleto":
			max_hp = 50
			damage = 12
			move_speed = 2.85
			drop_type = "oro"
			drop_amount = 3
			xp_reward = 26
			_is_creature_64 = false
		"Golem":
			max_hp = 95
			damage = 16
			move_speed = 1.8
			drop_type = "piedra"
			drop_amount = 5
			xp_reward = 45
			_is_creature_64 = false
	hp = max_hp


func _ready() -> void:
	_shadow = TOON_3D.create_shadow_disc(0.38 if mob_name != "Golem" else 0.54)
	add_child(_shadow)

	var tex: Texture2D = TEX_PIG
	var vf := 10
	var size_m := 1.10
	if _is_creature_64:
		if mob_name == "Lobo":
			tex = TEX_WOLF
			size_m = 1.18
		elif mob_name == "Ciervo":
			tex = TEX_DEER
			size_m = 1.24
		elif mob_name == "Ave":
			tex = TEX_BIRD
			size_m = 0.92
		elif mob_name == "Slime":
			tex = TEX_SLIME
			size_m = 1.05
	else:
		vf = 22
		tex = TEX_GOLEM if mob_name == "Golem" else TEX_SKELETON
		size_m = 1.65 if mob_name == "Golem" else 1.36

	_sprite_h = size_m
	_sprite = WATER_FX.create_sprite_billboard(tex, 4, vf, size_m, size_m, 0.72)
	add_child(_sprite)

	_hp_lbl = Label3D.new()
	_hp_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_lbl.font_size = 14
	_hp_lbl.pixel_size = 0.0058
	_hp_lbl.outline_size = 5
	_hp_lbl.outline_modulate = Color(0.05, 0.06, 0.09, 0.92)
	_hp_lbl.modulate = Color("#ffb3c1")
	_hp_lbl.position = Vector3(0, size_m + 0.22, 0)
	_refresh_hp_label()
	add_child(_hp_lbl)

	_water_particles = WATER_FX.create_splash_particles(self)
	_pick_patrol_point()


func _refresh_hp_label() -> void:
	if _hp_lbl:
		_hp_lbl.text = "%s (%d/%d)" % [mob_name, hp, max_hp] if hp < max_hp else mob_name


func _process(delta: float) -> void:
	_anim_t += delta
	_walk_t += delta * 6.5
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _attack_anim > 0.0:
		_attack_anim -= delta
	if _flee_timer > 0.0:
		_flee_timer -= delta
	if _hit_flash > 0.0:
		_hit_flash -= delta

	WATER_FX.sync_ground_height(self, 0.0, false, delta)
	_water_depth = WATER_FX.query_water_depth(self)
	var water_factor := 0.62 if _water_depth >= 3 else (0.74 if _water_depth == 2 else (0.85 if _water_depth == 1 else 1.0))

	var target_player := _find_nearest_mortal()
	var effective_aggro := aggro_range * WorldState.mob_aggro_multiplier * (1.45 if WorldState.is_night else 1.0)
	var move_dir := Vector3.ZERO
	var is_chasing := false

	if effective_aggro > 0.0 and target_player:
		var to_p := target_player.global_position - global_position
		to_p.y = 0.0
		var dist := to_p.length()
		if dist <= effective_aggro:
			is_chasing = true
			if dist > 0.95:
				move_dir = to_p.normalized()
				WATER_FX.move_with_world_collision(self, move_dir * move_speed * water_factor * delta, 0.30, false)
			else:
				if to_p.length() > 0.05:
					var aim := to_p.normalized()
					_facing_col = (3 if aim.x > 0.0 else 2) if absf(aim.x) > absf(aim.z) else (0 if aim.z > 0.0 else 1)
				if _attack_cd <= 0.0:
					_attack_cd = 1.2
					_attack_anim = 0.28
					if target_player.has_method("apply_damage"):
						target_player.apply_damage(damage)

	if not is_chasing:
		if _flee_timer > 0.0:
			is_chasing = true
			var dir := _patrol_target - global_position
			dir.y = 0.0
			if dir.length() < 0.45:
				_pick_patrol_point()
			else:
				move_dir = dir.normalized()
				WATER_FX.move_with_world_collision(self, move_dir * (move_speed * 1.45 * water_factor) * delta, 0.30, false)
		else:
			var dir := _patrol_target - global_position
			dir.y = 0.0
			if dir.length() < 0.45:
				_pick_patrol_point()
			else:
				move_dir = dir.normalized()
				var step := move_dir * (move_speed * 0.55 * water_factor) * delta
				var moved := WATER_FX.move_with_world_collision(self, step, 0.30, false)
				if moved.length() < step.length() * 0.25:
					_pick_patrol_point()

	var is_moving := move_dir != Vector3.ZERO
	if is_moving:
		if absf(move_dir.x) > absf(move_dir.z):
			_facing_col = 3 if move_dir.x > 0.0 else 2
		else:
			_facing_col = 0 if move_dir.z > 0.0 else 1

	var cur_row := 0
	if _is_creature_64:
		if _water_depth >= 2:
			cur_row = 8 + (int(floor(_anim_t * 4.5)) % 2)
		elif _attack_anim > 0.0:
			cur_row = 6 if _attack_anim > 0.14 else 7
		elif is_moving and is_chasing:
			cur_row = 3 + (int(floor(_walk_t * 1.4)) % 2)
		elif is_moving:
			cur_row = 1 + (int(floor(_walk_t)) % 2)
	else:
		if _water_depth >= 3:
			cur_row = 20 + (int(floor(_anim_t * 4.5)) % 2)
		elif _attack_anim > 0.0:
			var base_atk := 14 if mob_name == "Golem" else 12
			cur_row = base_atk if _attack_anim > 0.14 else base_atk + 1
		elif _water_depth in [1, 2] and is_moving:
			cur_row = 19 if (int(floor(_walk_t)) % 2 == 0) else 1 + (int(floor(_walk_t)) % 4)
		elif is_moving and is_chasing:
			cur_row = 5 + (int(floor(_walk_t * 1.4)) % 4)
		elif is_moving:
			cur_row = 1 + (int(floor(_walk_t)) % 4)

	if _water_particles:
		_water_particles.emitting = (_water_depth > 0 and is_moving)
	var cur_mod := Color(1.0, 0.55, 0.55) if _hit_flash > 0.0 else body_color
	WATER_FX.apply_depth_pose(_sprite, _shadow, _water_depth, _anim_t, is_moving, _sprite_h, cur_mod, _hit_flash, _facing_col, cur_row, false, false)


func _find_nearest_mortal() -> Node3D:
	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return null
	var players_node := map.get_node_or_null("Players")
	if players_node == null:
		return null
	var best: Node3D = null
	var best_d := 99999.0
	for p in players_node.get_children():
		var p_node := p as Node3D
		if p_node == null or p_node.get("role") == WorldState.Role.DIOS:
			continue
		var d: float = Vector2(p_node.global_position.x - global_position.x, p_node.global_position.z - global_position.z).length()
		if d < best_d:
			best_d = d
			best = p_node
	return best


func _pick_patrol_point() -> void:
	_patrol_target = global_position + Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(-5.0, 5.0))


func take_damage(dmg: int, knockback_dir: Vector3, attacker: Node = null) -> void:
	hp -= dmg
	_hit_flash = 0.16
	_refresh_hp_label()
	var kb := Vector3(knockback_dir.x, 0.0, knockback_dir.z)
	if kb.length() > 0.01:
		kb = kb.normalized()
	if mob_name in ["Cerdo", "Ciervo", "Ave"]:
		_flee_timer = 2.8
		_patrol_target = global_position + kb * 5.0
	WATER_FX.move_with_world_collision(self, kb * 0.65, 0.30, false)
	if hp <= 0:
		if attacker and attacker.has_method("gain_resource"):
			attacker.gain_resource(drop_type, drop_amount)
			attacker.gain_xp(xp_reward)
		queue_free()
