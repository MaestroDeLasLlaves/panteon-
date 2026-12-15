extends Node3D
## Criatura salvaje 3D animada con modelos Quaternius (Cerdo, Ciervo, Ave, Lobo, Slime, Esqueleto, Yeti/Golem).

const WATER_FX := preload("res://entities/WaterFXHelper.gd")
const TOON_3D := preload("res://world/ToonAssets3D.gd")
const QUAT := preload("res://world/QuaterniusCatalog.gd")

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

var _model_root: Node3D
var _anim_player: AnimationPlayer
var _shadow: MeshInstance3D
var _hp_lbl: Label3D
var _patrol_target: Vector3
var _attack_cd: float = 0.0
var _attack_anim: float = 0.0
var _flee_timer: float = 0.0
var _hit_flash: float = 0.0
var _anim_t: float = 0.0
var _water_depth: int = 0
var _water_particles: CPUParticles3D
var _desired_yaw: float = 0.0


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
		"Ciervo":
			max_hp = 30
			damage = 0
			move_speed = 2.95
			aggro_range = 0.0
			drop_type = "comida"
			drop_amount = 3
			xp_reward = 15
		"Ave":
			max_hp = 12
			damage = 0
			move_speed = 3.4
			aggro_range = 0.0
			drop_type = "comida"
			drop_amount = 1
			xp_reward = 8
		"Slime":
			max_hp = 25
			damage = 5
			move_speed = 2.0
			drop_type = "esencia"
			drop_amount = 1
			xp_reward = 14
		"Lobo":
			max_hp = 40
			damage = 9
			move_speed = 3.5
			drop_type = "comida"
			drop_amount = 2
			xp_reward = 20
		"Esqueleto":
			max_hp = 50
			damage = 12
			move_speed = 2.85
			drop_type = "oro"
			drop_amount = 3
			xp_reward = 26
		"Golem":
			max_hp = 95
			damage = 16
			move_speed = 1.8
			drop_type = "piedra"
			drop_amount = 5
			xp_reward = 45
	hp = max_hp


func _ready() -> void:
	_shadow = TOON_3D.create_shadow_disc(0.38 if mob_name != "Golem" else 0.56)
	add_child(_shadow)

	_model_root = QUAT.spawn_mob(mob_name)
	add_child(_model_root)
	_anim_player = QUAT.find_animation_player(_model_root)

	var lbl_h := 1.85 if mob_name == "Golem" else (1.45 if mob_name in ["Ciervo", "Esqueleto"] else 1.15)
	_hp_lbl = Label3D.new()
	_hp_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_lbl.font_size = 14
	_hp_lbl.pixel_size = 0.0058
	_hp_lbl.outline_size = 5
	_hp_lbl.outline_modulate = Color(0.05, 0.06, 0.09, 0.92)
	_hp_lbl.modulate = Color("#ffb3c1")
	_hp_lbl.position = Vector3(0, lbl_h, 0)
	_refresh_hp_label()
	add_child(_hp_lbl)

	_water_particles = WATER_FX.create_splash_particles(self)
	_pick_patrol_point()


func _refresh_hp_label() -> void:
	if _hp_lbl:
		_hp_lbl.text = "%s (%d/%d)" % [mob_name, hp, max_hp] if hp < max_hp else mob_name


func _process(delta: float) -> void:
	_anim_t += delta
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
	var actual_spd := 0.0

	if effective_aggro > 0.0 and target_player:
		var to_p := target_player.global_position - global_position
		to_p.y = 0.0
		var dist := to_p.length()
		if dist <= effective_aggro:
			is_chasing = true
			if dist > 1.05:
				move_dir = to_p.normalized()
				var m1 := WATER_FX.move_with_world_collision(self, move_dir * move_speed * water_factor * delta, 0.30, false)
				actual_spd = Vector2(m1.x, m1.z).length() / maxf(delta, 0.001)
			else:
				if to_p.length() > 0.05:
					_desired_yaw = atan2(to_p.x, to_p.z)
				if _attack_cd <= 0.0:
					_attack_cd = 1.2
					_attack_anim = 0.40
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
				var m2 := WATER_FX.move_with_world_collision(self, move_dir * (move_speed * 1.45 * water_factor) * delta, 0.30, false)
				actual_spd = Vector2(m2.x, m2.z).length() / maxf(delta, 0.001)
		else:
			var dir := _patrol_target - global_position
			dir.y = 0.0
			if dir.length() < 0.45:
				_pick_patrol_point()
			else:
				move_dir = dir.normalized()
				var step := move_dir * (move_speed * 0.55 * water_factor) * delta
				var moved := WATER_FX.move_with_world_collision(self, step, 0.30, false)
				actual_spd = Vector2(moved.x, moved.z).length() / maxf(delta, 0.001)
				if moved.length() < step.length() * 0.25:
					_pick_patrol_point()

	var is_moving := actual_spd > 0.20
	if move_dir != Vector3.ZERO:
		_desired_yaw = atan2(move_dir.x, move_dir.z)

	if _model_root:
		_model_root.rotation.y = lerp_angle(_model_root.rotation.y, _desired_yaw, clampf(delta * 10.0, 0.0, 1.0))
		_model_root.position.y = -0.22 if _water_depth >= 3 else (-0.10 if _water_depth == 2 else 0.0)
		var base_sc := float(QUAT.MOB_MODELS.get(mob_name, {}).get("scale", 0.45))
		var pulse := base_sc * (1.12 if _hit_flash > 0.0 else 1.0)
		_model_root.scale = Vector3(pulse, pulse, pulse)

	if _shadow:
		_shadow.visible = (_water_depth == 0)

	if _anim_player:
		if _hit_flash > 0.0:
			QUAT.play_anim(_anim_player, ["HitRecieve", "HitReact", "Idle_HitReact1", "Idle"], 1.2, false)
		elif _attack_anim > 0.0:
			QUAT.play_anim(_anim_player, ["Attack", "Attack_Headbutt", "Bite_Front", "Punch"], 1.2, false)
		elif is_moving:
			if is_chasing or actual_spd > 2.4:
				QUAT.play_anim(_anim_player, ["Gallop", "Run", "Walk", "Jump"], clampf(actual_spd / 3.8, 0.7, 1.6), true)
			else:
				QUAT.play_anim(_anim_player, ["Walk", "Gallop", "Jump"], clampf(actual_spd / 2.0, 0.55, 1.45), true)
		else:
			QUAT.play_anim(_anim_player, ["Idle", "Idle_2"], 1.0, true)

	if _water_particles:
		_water_particles.emitting = (_water_depth > 0 and is_moving)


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
	_hit_flash = 0.18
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
