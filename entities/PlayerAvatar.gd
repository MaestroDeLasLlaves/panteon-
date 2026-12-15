extends Node2D
## Avatar controlable con sprites animados de Ninja Adventure, combate, recoleccion, construccion y red.

signal stats_updated(hp: int, max_hp: int, in_blind_zone: bool, near_station: String, inventory: Array)
signal resources_updated(res: Dictionary, level: int, xp: int, xp_next: int)

const TEX_NINJA := preload("res://assets/sprites/characters/ninja_hd.png")
const TEX_SAMURAI_BLUE := preload("res://assets/sprites/characters/samurai_blue_hd.png")
const TEX_SAMURAI_GREEN := preload("res://assets/sprites/characters/samurai_green_hd.png")
const TEX_ANOMALY := preload("res://assets/sprites/characters/anomaly_hd.png")
const TEX_SHADOW := preload("res://assets/sprites/characters/shadow.png")
const TEX_SWORD := preload("res://assets/sprites/weapons/big_sword.png")
const TEX_BOOK := preload("res://assets/sprites/weapons/book.png")
const TEX_AXE := preload("res://assets/sprites/weapons/axe.png")
const TEX_SPEAR := preload("res://assets/sprites/weapons/spear.png")
const TEX_BONE := preload("res://assets/sprites/weapons/bone.png")
const TEX_SHIELD := preload("res://assets/sprites/weapons/shield.png")
const WATER_FX := preload("res://entities/WaterFXHelper.gd")

var peer_id: int = 1
var player_name: String = "Jugador"
var role: int = WorldState.Role.MORTAL
var is_local_player: bool = true

var max_hp: int = 100
var hp: int = 100
var base_attack: int = 15
var armor: int = 0
var move_speed: float = 230.0
var speed_multiplier: float = 1.0

var level: int = 1
var xp: int = 0
var xp_next: int = 50

var thirst: float = 100.0
var ambient_temp: float = 22.0
var body_temp: float = 22.0

var resources: Dictionary = {
	"madera": 6,
	"piedra": 4,
	"oro": 5,
	"comida": 3,
	"agua": 2,
	"te": 0,
	"nectar": 0,
	"esencia": 0,
}

var selected_build: String = "fogata"
var inventory: Array[Dictionary] = []
var in_blind_zone: bool = false
var near_station: String = ""
var near_water: bool = false

var _camera: Camera2D
var _cam_zoom_level: float = 1.45
var _cam_target_zoom: float = 1.45
var _cam_look_offset: Vector2 = Vector2.ZERO
var _cam_shake: float = 0.0
var _cam_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _shadow_sprite: Sprite2D
var _body_sprite: Sprite2D
var _weapon_sprite: Sprite2D
var _shield_sprite: Sprite2D
var _water_particles: CPUParticles2D

var equipped_weapon: String = "sword" # sword, axe, book, spear, bone
var _water_depth: int = 0 # 0=seco, 1=orilla, 2=cintura, 3=profunda/nadando
var _ripple_timer: float = 0.0
var _ripples: Array[Dictionary] = []

var _facing_col: int = 0 # 0=Down, 1=Up, 2=Left, 3=Right
var _walk_frame: float = 0.0
var _dash_cooldown: float = 0.0
var _dash_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.ZERO
var _is_sprinting: bool = false
var _is_defending: bool = false
var _jump_z: float = 0.0
var _jump_vel: float = 0.0
var _defend_flash: float = 0.0
var _attack_cd: float = 0.0
var _attack_swing: float = 0.0
var _attack_duration: float = 0.24
var _swing_angle: float = 0.0
var _skill_cd: float = 0.0
var _buff_timer: float = 0.0
var _survival_timer: float = 0.0
var _sync_timer: float = 0.0
var _target_remote_pos: Vector2 = Vector2.ZERO
var _anim_t: float = 0.0
var _is_moving: bool = false
var _lightning_pos: Vector2 = Vector2.ZERO
var _lightning_fx: float = 0.0


func _ready() -> void:
	_target_remote_pos = position

	_shadow_sprite = Sprite2D.new()
	_shadow_sprite.texture = TEX_SHADOW
	_shadow_sprite.scale = Vector2(2.3, 2.3)
	_shadow_sprite.position = Vector2(0, 12)
	add_child(_shadow_sprite)

	_body_sprite = Sprite2D.new()
	_body_sprite.hframes = 4
	_body_sprite.vframes = 22
	_body_sprite.scale = Vector2(0.58, 0.58)
	_body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_body_sprite.position = Vector2(0, -14)
	add_child(_body_sprite)
	WATER_FX.attach_water_shader(_body_sprite)

	_weapon_sprite = Sprite2D.new()
	_weapon_sprite.scale = Vector2(0.42, 0.42)
	_weapon_sprite.offset = Vector2(0, -18)
	_weapon_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_weapon_sprite.position = Vector2(9, -8)
	add_child(_weapon_sprite)

	_shield_sprite = Sprite2D.new()
	_shield_sprite.texture = TEX_SHIELD
	_shield_sprite.scale = Vector2(0.48, 0.48)
	_shield_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_shield_sprite.visible = false
	add_child(_shield_sprite)

	_water_particles = WATER_FX.create_splash_particles(self)

	_apply_role_visuals()

	if is_local_player:
		_cam_rng.randomize()
		_camera = Camera2D.new()
		_camera.enabled = true
		_camera.zoom = Vector2(_cam_zoom_level, _cam_zoom_level * 0.91)
		_camera.position_smoothing_enabled = true
		_camera.position_smoothing_speed = 8.0
		add_child(_camera)
		resources_updated.emit(resources, level, xp, xp_next)


func _apply_role_visuals() -> void:
	if _body_sprite == null:
		return
	if role == WorldState.Role.DIOS:
		_body_sprite.visible = false
		_weapon_sprite.visible = false
		if _shield_sprite:
			_shield_sprite.visible = false
		_shadow_sprite.modulate = Color(1, 0.85, 0.2, 0.5)
		return

	_body_sprite.visible = true
	_weapon_sprite.visible = true
	_shadow_sprite.modulate = Color.WHITE
	_body_sprite.modulate = Color.WHITE
	match role:
		WorldState.Role.MORTAL:
			_body_sprite.texture = TEX_NINJA
			equipped_weapon = "sword"
		WorldState.Role.PROFETA:
			_body_sprite.texture = TEX_SAMURAI_GREEN
			equipped_weapon = "book"
		WorldState.Role.GOBERNANTE:
			_body_sprite.texture = TEX_SAMURAI_BLUE
			equipped_weapon = "axe"
		WorldState.Role.ANOMALIA:
			_body_sprite.texture = TEX_ANOMALY
			equipped_weapon = "bone"
	_sync_weapon_texture()


func _sync_weapon_texture() -> void:
	if _weapon_sprite == null:
		return
	match equipped_weapon:
		"sword":
			_weapon_sprite.texture = TEX_SWORD
			_weapon_sprite.offset = Vector2(0, -18)
		"axe":
			_weapon_sprite.texture = TEX_AXE
			_weapon_sprite.offset = Vector2(0, -18)
		"book":
			_weapon_sprite.texture = TEX_BOOK
			_weapon_sprite.offset = Vector2(0, 0)
		"spear":
			_weapon_sprite.texture = TEX_SPEAR
			_weapon_sprite.offset = Vector2(0, -12)
		"bone":
			_weapon_sprite.texture = TEX_BONE
			_weapon_sprite.offset = Vector2(0, -18)
		_:
			_weapon_sprite.texture = TEX_SWORD
			_weapon_sprite.offset = Vector2(0, -18)


func _cycle_weapon() -> void:
	var order := ["sword", "axe", "book", "spear", "bone"]
	var idx := order.find(equipped_weapon)
	equipped_weapon = order[(idx + 1) % order.size()]
	_sync_weapon_texture()
	WorldState.add_chronicle("[EQUIPO] %s equipo: %s" % [player_name, equipped_weapon.capitalize()])


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_player:
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cam_target_zoom = clampf(_cam_target_zoom + 0.14, 0.85, 2.2)
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cam_target_zoom = clampf(_cam_target_zoom - 0.14, 0.85, 2.2)
			return
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var focus_owner := get_viewport().gui_get_focus_owner()
			if focus_owner:
				focus_owner.release_focus()
			if role == WorldState.Role.DIOS:
				cast_divine_bolt(get_global_mouse_position())
			else:
				perform_attack_or_gather()

	elif event is InputEventKey and event.pressed and not event.echo:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is LineEdit or focus_owner is TextEdit:
			if event.keycode == KEY_ESCAPE:
				focus_owner.release_focus()
			return

		match event.keycode:
			KEY_F:
				perform_attack_or_gather()
			KEY_E:
				interact_nearby()
			KEY_Q:
				_cycle_weapon()
			KEY_1:
				eat_food()
			KEY_2:
				build_structure(selected_build)
			KEY_3:
				use_role_ability()
			KEY_5:
				drink_or_fill()


func _process(delta: float) -> void:
	_anim_t += delta
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _attack_swing > 0.0:
		_attack_swing -= delta
	if _defend_flash > 0.0:
		_defend_flash -= delta
	if _skill_cd > 0.0:
		_skill_cd -= delta
	if _lightning_fx > 0.0:
		_lightning_fx -= delta
	if _buff_timer > 0.0:
		_buff_timer -= delta
		if _buff_timer <= 0.0:
			speed_multiplier = 1.0

	if _jump_z > 0.0 or _jump_vel != 0.0:
		_jump_z += _jump_vel * delta
		_jump_vel -= 620.0 * delta
		if _jump_z <= 0.0:
			_jump_z = 0.0
			_jump_vel = 0.0
			if _water_particles and _water_depth == 0:
				_water_particles.color = Color(0.86, 0.80, 0.68, 0.72)
				_water_particles.restart()

	if is_local_player:
		_handle_local_movement(delta)
		_update_camera(delta)
		_check_environment()
		_update_survival(delta)
		_sync_timer += delta
		if _sync_timer >= 0.05 and multiplayer.has_multiplayer_peer():
			_sync_timer = 0.0
			_rpc_sync_transform.rpc(position, hp, in_blind_zone, _facing_col)
	else:
		var diff := _target_remote_pos - position
		_is_moving = diff.length() > 2.0
		position = position.lerp(_target_remote_pos, clampf(delta * 15.0, 0.0, 1.0))

	if role != WorldState.Role.DIOS and in_blind_zone and not is_local_player:
		visible = (NetworkManager.local_role != WorldState.Role.DIOS)
	else:
		visible = true

	_update_water_fx(delta)
	_update_sprite_animation(delta)
	queue_redraw()


func _update_water_fx(delta: float) -> void:
	WATER_FX.sync_elevation_depth(self, role == WorldState.Role.DIOS)
	if role == WorldState.Role.DIOS:
		_water_depth = 0
		if _water_particles:
			_water_particles.emitting = false
		return

	_water_depth = WATER_FX.query_water_depth(self)
	var is_submerged := (_water_depth >= 3 and Input.is_key_pressed(KEY_CTRL))
	if _water_particles:
		if _water_depth > 0:
			_water_particles.color = Color(0.84, 0.97, 1.0, 0.85)
			_water_particles.emitting = _is_moving
		elif _is_sprinting and _is_moving and _jump_z <= 0.5:
			_water_particles.color = Color(0.84, 0.78, 0.64, 0.60)
			_water_particles.emitting = true
		else:
			var g_state := WATER_FX.query_ground_state(self)
			var b_name := str(g_state["biome"])
			var g_elev := int(g_state["elev"])
			if b_name == "Desierto Dorado":
				_water_particles.color = Color(0.88, 0.74, 0.48, 0.65)
				_water_particles.emitting = _is_moving
			elif b_name == "Pantano Arcano":
				_water_particles.color = Color(0.32, 0.44, 0.28, 0.75)
				_water_particles.emitting = _is_moving
			elif b_name == "Montana Rocosa" and g_elev >= 5:
				_water_particles.color = Color(0.95, 0.98, 1.0, 0.85)
				_water_particles.emitting = _is_moving
			else:
				_water_particles.emitting = false
	_ripple_timer = WATER_FX.update_ripples(self, _ripples, _ripple_timer, _water_depth, _is_moving, is_submerged, delta)


func _update_sprite_animation(delta: float) -> void:
	if _body_sprite == null or role == WorldState.Role.DIOS:
		return

	var is_climbing := (_water_depth == 0 and WATER_FX.query_is_climbable(self))
	var is_submerged := (_water_depth >= 3 and Input.is_key_pressed(KEY_CTRL))
	var is_airborne := (_jump_z > 1.5)
	_weapon_sprite.visible = (_water_depth < 3 and not is_climbing and not _is_defending) or _attack_swing > 0.0
	if _shield_sprite:
		_shield_sprite.visible = _is_defending and _attack_swing <= 0.0 and _water_depth < 3

	var dir_vec := Vector2(0, 1)
	if _facing_col == 1: dir_vec = Vector2(0, -1)
	elif _facing_col == 2: dir_vec = Vector2(-1, 0)
	elif _facing_col == 3: dir_vec = Vector2(1, 0)

	if _attack_swing > 0.0:
		var prog := clampf(1.0 - (_attack_swing / maxf(_attack_duration, 0.01)), 0.0, 1.0)
		var base_row := 12
		if equipped_weapon in ["axe", "bone"]:
			base_row = 14
		elif equipped_weapon == "book":
			base_row = 16
		_body_sprite.frame_coords = Vector2i(_facing_col, base_row if prog < 0.40 else base_row + 1)

		_weapon_sprite.z_index = -1 if _facing_col == 1 else 2
		if equipped_weapon == "spear":
			var thrust := sin(prog * PI) * 18.0
			_weapon_sprite.position = Vector2(cos(_swing_angle), sin(_swing_angle)) * (9.0 + thrust) - Vector2(0, 9.0 + _jump_z)
			_weapon_sprite.rotation = _swing_angle + PI * 0.5
		elif equipped_weapon == "book":
			_weapon_sprite.position = Vector2(cos(_swing_angle), sin(_swing_angle)) * 16.0 - Vector2(0, 10.0 + _jump_z)
			_weapon_sprite.rotation = sin(prog * PI * 2.0) * 0.25
		else:
			var arc_off := lerpf(-1.35, 1.35, prog)
			var ang := _swing_angle + arc_off
			_weapon_sprite.position = Vector2(cos(ang), sin(ang)) * 11.0 - Vector2(0, 9.0 + _jump_z)
			_weapon_sprite.rotation = ang + PI * 0.5
	elif _is_defending and _water_depth < 3:
		_body_sprite.frame_coords = Vector2i(_facing_col, 10 + (int(floor(_anim_t * 4.0)) % 2))
		if _shield_sprite:
			_shield_sprite.position = dir_vec * 11.0 + Vector2(0, -6.0 - _jump_z)
			_shield_sprite.z_index = -1 if _facing_col == 1 else 2
	else:
		var walk_bob := sin(_walk_frame * PI * 0.5) * 1.1 if _is_moving else 0.0
		var water_sink := 4.0 if _water_depth == 2 else (2.0 if _water_depth == 1 else 0.0)
		if _facing_col == 1:
			_weapon_sprite.z_index = -1
			_weapon_sprite.rotation = 0.22
			_weapon_sprite.position = Vector2(9, -10 + walk_bob + water_sink - _jump_z)
		elif _facing_col == 2:
			_weapon_sprite.z_index = 1
			_weapon_sprite.rotation = -0.32
			_weapon_sprite.position = Vector2(-8, -8 + walk_bob + water_sink - _jump_z)
		elif _facing_col == 3:
			_weapon_sprite.z_index = 1
			_weapon_sprite.rotation = 0.32
			_weapon_sprite.position = Vector2(8, -8 + walk_bob + water_sink - _jump_z)
		else:
			_weapon_sprite.z_index = 1
			_weapon_sprite.rotation = 0.26
			_weapon_sprite.position = Vector2(9, -8 + walk_bob + water_sink - _jump_z)
		if _water_depth >= 3 and not is_airborne:
			_body_sprite.frame_coords = Vector2i(_facing_col, 20 + (int(floor(_anim_t * 5.0)) % 2))
		elif is_airborne or _dash_timer > 0.0:
			_body_sprite.frame_coords = Vector2i(_facing_col, 9)
		elif is_climbing:
			_body_sprite.frame_coords = Vector2i(1, 18)
		elif _water_depth >= 1 and _water_depth <= 2 and _is_moving:
			_walk_frame = fmod(_walk_frame + delta * 6.5, 4.0)
			_body_sprite.frame_coords = Vector2i(_facing_col, 19 if int(floor(_walk_frame)) % 2 == 0 else 1 + int(floor(_walk_frame)))
		elif _is_moving and _is_sprinting:
			_walk_frame = fmod(_walk_frame + delta * 13.0, 4.0)
			_body_sprite.frame_coords = Vector2i(_facing_col, 5 + int(floor(_walk_frame)))
		elif _is_moving:
			_walk_frame = fmod(_walk_frame + delta * 8.0, 4.0)
			_body_sprite.frame_coords = Vector2i(_facing_col, 1 + int(floor(_walk_frame)))
		else:
			_walk_frame = 0.0
			_body_sprite.frame_coords = Vector2i(_facing_col, 0)

	var base_mod := Color("#ff758f") if role == WorldState.Role.ANOMALIA else Color.WHITE
	if _defend_flash > 0.0:
		base_mod = Color(1.0, 0.94, 0.65)
	WATER_FX.apply_depth_pose(_body_sprite, _shadow_sprite, _water_depth, _anim_t, _is_moving, -14.0, base_mod, is_submerged)
	_body_sprite.position.y -= _jump_z
	if _shadow_sprite:
		var s_sc := clampf(1.0 - _jump_z / 50.0, 0.55, 1.0)
		_shadow_sprite.scale = Vector2(2.3, 2.3) * s_sc
		if is_airborne:
			_shadow_sprite.visible = true


func _handle_local_movement(delta: float) -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		_is_moving = false
		_is_sprinting = false
		_is_defending = false
		return

	_is_defending = (role != WorldState.Role.DIOS) and (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(KEY_V))
	_is_sprinting = (role != WorldState.Role.DIOS) and Input.is_key_pressed(KEY_SHIFT) and not _is_defending and _water_depth < 2

	var input_vec := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_vec.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_vec.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_vec.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_vec.x += 1.0

	if _dash_cooldown > 0.0:
		_dash_cooldown -= delta

	_is_moving = input_vec != Vector2.ZERO
	if _is_moving:
		if abs(input_vec.x) > abs(input_vec.y):
			_facing_col = 3 if input_vec.x > 0.0 else 2
		else:
			_facing_col = 0 if input_vec.y > 0.0 else 1

	if role != WorldState.Role.DIOS and Input.is_key_pressed(KEY_SPACE) and _jump_z <= 0.1 and _dash_cooldown <= 0.0:
		_jump_vel = 172.0
		_dash_cooldown = 0.45
		if _is_moving:
			_dash_dir = input_vec.normalized()
			_dash_timer = 0.18

	if _dash_timer > 0.0:
		_dash_timer -= delta
		WATER_FX.move_with_world_collision(self, _dash_dir * move_speed * 2.15 * delta, 10.0, role == WorldState.Role.DIOS)
	elif _is_moving:
		var dir := input_vec.normalized()
		var water_factor := 1.0
		if role != WorldState.Role.DIOS:
			if _water_depth == 1:
				water_factor = 0.85
			elif _water_depth == 2:
				water_factor = 0.72
			elif _water_depth >= 3:
				water_factor = 0.62
			elif near_station == "Pantano Arcano":
				water_factor = 0.88
		var stance_mult := 0.55 if _is_defending else (1.55 if _is_sprinting else 1.0)
		var final_speed := move_speed * (2.0 if role == WorldState.Role.DIOS else speed_multiplier * water_factor * stance_mult)
		WATER_FX.move_with_world_collision(self, dir * final_speed * delta, 10.0, role == WorldState.Role.DIOS)


func perform_attack_or_gather() -> void:
	if _attack_cd > 0.0:
		return
	_attack_duration = 0.28 if equipped_weapon in ["axe", "bone"] else (0.20 if equipped_weapon == "spear" else 0.24)
	_attack_cd = _attack_duration + 0.06
	_attack_swing = _attack_duration
	_swing_angle = (get_global_mouse_position() - global_position).angle()

	var aim_vec := Vector2(cos(_swing_angle), sin(_swing_angle))
	if abs(aim_vec.x) > abs(aim_vec.y):
		_facing_col = 3 if aim_vec.x > 0.0 else 2
	else:
		_facing_col = 0 if aim_vec.y > 0.0 else 1

	var reach := 88.0 if equipped_weapon in ["book", "spear"] else 70.0
	var dmg := int(round(base_attack * (1.35 if equipped_weapon in ["axe", "bone"] else 1.0)))

	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return

	var landed_hit := false
	var mobs_node := map.get_node_or_null("Mobs")
	if mobs_node:
		for m in mobs_node.get_children():
			var m_node := m as Node2D
			if m_node and m_node.global_position.distance_to(global_position) <= reach:
				if m_node.has_method("take_damage"):
					var kb: Vector2 = (m_node.global_position - global_position).normalized()
					m_node.take_damage(dmg, kb, self)
					landed_hit = true

	var chunks_node := map.get_node_or_null("Chunks")
	if chunks_node:
		for ch in chunks_node.get_children():
			var search_roots := [ch]
			var ysort := ch.get_node_or_null("YSortProps")
			if ysort:
				search_roots.append(ysort)
			for root in search_roots:
				for child in root.get_children():
					var res_node := child as Node2D
					if res_node and res_node.has_method("take_hit") and res_node.global_position.distance_to(global_position) <= reach:
						res_node.take_hit(dmg, self)
						trigger_camera_shake(4.5)
						return
	if landed_hit:
		trigger_camera_shake(5.0)


func interact_nearby() -> void:
	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return
	var chunks_node := map.get_node_or_null("Chunks")
	if chunks_node:
		for ch in chunks_node.get_children():
			var search_roots := [ch]
			var ysort := ch.get_node_or_null("YSortProps")
			if ysort:
				search_roots.append(ysort)
			for root in search_roots:
				for child in root.get_children():
					var res_node := child as Node2D
					if res_node and res_node.has_method("interact") and res_node.global_position.distance_to(global_position) <= 64.0:
						if res_node.interact(self):
							return


func eat_food() -> void:
	if int(resources.get("comida", 0)) <= 0 or hp >= max_hp:
		return
	resources["comida"] = int(resources["comida"]) - 1
	apply_heal(25)
	resources_updated.emit(resources, level, xp, xp_next)


func drink_or_fill() -> void:
	if role == WorldState.Role.DIOS:
		return
	if near_water:
		thirst = minf(100.0, thirst + 40.0)
		body_temp = maxf(20.0, body_temp - 4.0)
		resources["agua"] = mini(6, int(resources.get("agua", 0)) + 2)
		WorldState.add_chronicle("[AGUA] %s bebio del rio y lleno su cantimplora." % player_name)
		resources_updated.emit(resources, level, xp, xp_next)
		return
	if int(resources.get("te", 0)) > 0:
		resources["te"] -= 1
		thirst = minf(100.0, thirst + 45.0)
		body_temp = minf(28.0, body_temp + 6.0)
		apply_heal(20)
		WorldState.add_chronicle("[BEBIDA] %s tomo Te Caliente (+Salud, +Calor)." % player_name)
		resources_updated.emit(resources, level, xp, xp_next)
		return
	if int(resources.get("nectar", 0)) > 0:
		resources["nectar"] -= 1
		thirst = minf(100.0, thirst + 55.0)
		speed_multiplier = 1.45
		_buff_timer = 6.0
		WorldState.add_chronicle("[BEBIDA] %s tomo Nectar Arcano (+Velocidad)." % player_name)
		resources_updated.emit(resources, level, xp, xp_next)
		return
	if int(resources.get("agua", 0)) > 0:
		resources["agua"] -= 1
		thirst = minf(100.0, thirst + 45.0)
		body_temp = maxf(18.0, body_temp - 4.0)
		resources_updated.emit(resources, level, xp, xp_next)


func _update_survival(delta: float) -> void:
	if role == WorldState.Role.DIOS:
		thirst = 100.0
		body_temp = 22.0
		return

	_survival_timer += delta
	if _survival_timer < 1.5:
		return
	_survival_timer = 0.0

	var map := get_parent().get_parent() if get_parent() else null
	var base_t := 22.0
	match near_station:
		"Desierto Dorado":
			base_t = 41.0
		"Montana Rocosa":
			base_t = 6.0
		"Pantano Arcano":
			base_t = 14.0
		"Bosque Denso":
			base_t = 18.0
		"Rio":
			base_t = 16.0

	if WorldState.is_night:
		base_t -= 10.0
	match WorldState.current_weather:
		"lluvia", "tormenta":
			base_t -= 6.0
		"nieve":
			base_t -= 15.0
		"eclipse":
			base_t -= 12.0

	if map and map.has_method("is_near_campfire") and map.is_near_campfire(position):
		base_t += 16.0

	ambient_temp = base_t
	body_temp = lerpf(body_temp, ambient_temp, 0.22)

	var thirst_drain := 1.0 if ambient_temp < 30.0 else 2.4
	thirst = maxf(0.0, thirst - thirst_drain)

	if thirst <= 0.0:
		apply_damage(2)
	if body_temp >= 38.0 or body_temp <= 4.0:
		apply_damage(2)


func build_structure(kind: String) -> bool:
	if role == WorldState.Role.DIOS:
		return false
	var cost_wood := 3
	var cost_stone := 0
	if kind == "muro":
		cost_wood = 0
		cost_stone = 3
	elif kind == "torreta":
		cost_wood = 3
		cost_stone = 4

	if int(resources.get("madera", 0)) < cost_wood or int(resources.get("piedra", 0)) < cost_stone:
		WorldState.add_chronicle("[CONSTRUCCION] Te faltan materiales para construir %s." % kind)
		return false

	resources["madera"] = int(resources["madera"]) - cost_wood
	resources["piedra"] = int(resources["piedra"]) - cost_stone
	resources_updated.emit(resources, level, xp, xp_next)

	var map := get_parent().get_parent() if get_parent() else null
	if map and map.has_method("place_structure"):
		var offset := (get_global_mouse_position() - global_position).normalized() * 44.0
		if offset.length() < 10.0:
			offset = Vector2(44, 0)
		map.place_structure(kind, global_position + offset)
		WorldState.add_chronicle("[CONSTRUCCION] %s construyo: %s" % [player_name, kind])
		return true
	return false


func cast_divine_bolt(target_pos: Vector2) -> void:
	if _skill_cd > 0.0:
		return
	if not WorldState.spend_god_mana(15):
		WorldState.add_chronicle("[DIOS] Sin mana suficiente para lanzar un rayo.")
		return
	_skill_cd = 0.6
	_lightning_pos = target_pos
	_lightning_fx = 0.28
	trigger_camera_shake(8.0)
	WorldState.modify_attitudes(0, 4, 0)

	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return
	var mobs_node := map.get_node_or_null("Mobs")
	if mobs_node:
		for m in mobs_node.get_children():
			var m_node := m as Node2D
			if m_node and m_node.global_position.distance_to(target_pos) <= 95.0 and m_node.has_method("take_damage"):
				m_node.take_damage(35, (m_node.global_position - target_pos).normalized(), self)


func use_role_ability() -> void:
	if _skill_cd > 0.0:
		return
	_skill_cd = 6.0
	match role:
		WorldState.Role.DIOS:
			cast_divine_bolt(get_global_mouse_position())
		WorldState.Role.MORTAL:
			speed_multiplier = 1.55
			_buff_timer = 4.0
			WorldState.add_chronicle("[HABILIDAD] %s uso Grito de Guerra (+Velocidad)." % player_name)
		WorldState.Role.PROFETA:
			apply_heal(25)
			WorldState.modify_attitudes(5, 0, -3)
			WorldState.add_chronicle("[BENDICION] %s sano sus heridas y elevo la Fe." % player_name)
		WorldState.Role.GOBERNANTE:
			apply_heal(20)
			gain_resource("oro", 2)
			WorldState.add_chronicle("[TRIBUTO] %s recaudo +2 oro." % player_name)
		WorldState.Role.ANOMALIA:
			perform_attack_or_gather()
			apply_heal(20)
			WorldState.add_chronicle("[ANOMALIA] %s dreno energia vital." % player_name)


func craft_recipe(recipe_id: String) -> bool:
	match recipe_id:
		"espada":
			if int(resources.get("madera", 0)) >= 2 and int(resources.get("piedra", 0)) >= 4:
				resources["madera"] -= 2
				resources["piedra"] -= 4
				base_attack += 10
				add_item("Espada Reforzada", "+10 Ataque", "#dee2e6")
				resources_updated.emit(resources, level, xp, xp_next)
				return true
		"armadura":
			if int(resources.get("piedra", 0)) >= 5 and int(resources.get("oro", 0)) >= 2:
				resources["piedra"] -= 5
				resources["oro"] -= 2
				armor += 4
				max_hp += 25
				apply_heal(25)
				add_item("Coraza de Piedra", "+4 Armadura / +25 HP", "#adb5bd")
				resources_updated.emit(resources, level, xp, xp_next)
				return true
		"pan":
			if int(resources.get("oro", 0)) >= WorldState.bread_price:
				resources["oro"] -= WorldState.bread_price
				gain_resource("comida", 2)
				return true
		"te":
			if int(resources.get("comida", 0)) >= 1 and int(resources.get("agua", 0)) >= 1:
				resources["comida"] -= 1
				resources["agua"] -= 1
				gain_resource("te", 1)
				return true
		"nectar":
			if int(resources.get("esencia", 0)) >= 1 and int(resources.get("agua", 0)) >= 1:
				resources["esencia"] -= 1
				resources["agua"] -= 1
				gain_resource("nectar", 1)
				return true
	return false


func gain_resource(res_name: String, amount: int) -> void:
	resources[res_name] = int(resources.get(res_name, 0)) + amount
	resources_updated.emit(resources, level, xp, xp_next)


func gain_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		xp_next = int(xp_next * 1.4)
		max_hp += 15
		hp = max_hp
		base_attack += 4
		WorldState.add_chronicle("[SUBIDA DE NIVEL] %s alcanzo Nivel %d!" % [player_name, level])
	resources_updated.emit(resources, level, xp, xp_next)


func _check_environment() -> void:
	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return

	var was_blind := in_blind_zone
	var old_station := near_station

	if map.has_method("is_in_blind_zone"):
		in_blind_zone = map.is_in_blind_zone(position)
	if map.has_method("get_station_at"):
		near_station = map.get_station_at(position)
	if map.has_method("is_near_water"):
		near_water = map.is_near_water(position)

	if was_blind != in_blind_zone or old_station != near_station:
		stats_updated.emit(hp, max_hp, in_blind_zone, near_station, inventory)


func apply_damage(amount: int) -> void:
	if role == WorldState.Role.DIOS:
		return
	var mitigated := amount
	if _is_defending and _water_depth < 3:
		mitigated = int(ceil(float(amount) * 0.25))
		_defend_flash = 0.18
	var final_dmg := maxi(1, mitigated - armor)
	hp = clampi(hp - final_dmg, 0, max_hp)
	trigger_camera_shake(3.0 if _is_defending else 6.5)
	if hp == 0:
		hp = max_hp
		position = Vector2(256, 256)
		WorldState.add_chronicle("[CAIDA] %s cayo en combate y reencarno en la aldea." % player_name)
	if is_local_player:
		stats_updated.emit(hp, max_hp, in_blind_zone, near_station, inventory)


func apply_heal(amount: int) -> void:
	hp = clampi(hp + amount, 0, max_hp)
	if is_local_player:
		stats_updated.emit(hp, max_hp, in_blind_zone, near_station, inventory)


func add_item(item_name: String, item_effect: String, item_color: String) -> void:
	inventory.append({"nombre": item_name, "efecto": item_effect, "color": item_color})
	if is_local_player:
		stats_updated.emit(hp, max_hp, in_blind_zone, near_station, inventory)


func set_role(new_role: int) -> void:
	role = new_role
	_apply_role_visuals()
	queue_redraw()


@rpc("any_peer", "unreliable_ordered")
func _rpc_sync_transform(new_pos: Vector2, new_hp: int, blind: bool, facing: int) -> void:
	_target_remote_pos = new_pos
	hp = new_hp
	in_blind_zone = blind
	_facing_col = facing


func trigger_camera_shake(intensity: float) -> void:
	if is_local_player:
		_cam_shake = maxf(_cam_shake, intensity)


func _update_camera(delta: float) -> void:
	if _camera == null:
		return
	_cam_zoom_level = lerpf(_cam_zoom_level, _cam_target_zoom, clampf(delta * 7.5, 0.0, 1.0))
	_camera.zoom = Vector2(_cam_zoom_level, _cam_zoom_level * 0.91)

	var facing_vec := Vector2(0, 1)
	if _facing_col == 1:
		facing_vec = Vector2(0, -1)
	elif _facing_col == 2:
		facing_vec = Vector2(-1, 0)
	elif _facing_col == 3:
		facing_vec = Vector2(1, 0)

	var mouse_delta := (get_global_mouse_position() - global_position).limit_length(180.0) * 0.14
	var desired_look := (facing_vec * (24.0 if _is_moving else 10.0)) + mouse_delta
	_cam_look_offset = _cam_look_offset.lerp(desired_look, clampf(delta * 4.5, 0.0, 1.0))

	var shake_vec := Vector2.ZERO
	if _cam_shake > 0.05:
		shake_vec = Vector2(_cam_rng.randf_range(-1.0, 1.0), _cam_rng.randf_range(-1.0, 1.0)) * _cam_shake
		_cam_shake = maxf(0.0, _cam_shake - delta * 26.0)
	else:
		_cam_shake = 0.0

	_camera.offset = _cam_look_offset + shake_vec - Vector2(0, _jump_z * 0.35)


func _draw() -> void:
	if role != WorldState.Role.DIOS:
		WATER_FX.draw_water_fx(self, _ripples, _water_depth)

	if _lightning_fx > 0.0:
		var local_hit := to_local(_lightning_pos)
		draw_line(local_hit + Vector2(0, -320), local_hit, Color("#e0fbfc"), 4.0)
		draw_circle(local_hit, 75.0 * (_lightning_fx / 0.28), Color(0.5, 0.9, 1.0, 0.35))

	if _is_defending and _water_depth < 3:
		draw_arc(Vector2(0, -10.0 - _jump_z), 20.0, -PI * 0.85, -PI * 0.15, 10, Color(0.95, 0.85, 0.45, 0.80), 3.0)
	if _defend_flash > 0.0:
		draw_circle(Vector2(0, -10.0 - _jump_z), 24.0, Color(1.0, 0.92, 0.50, 0.35))

	if _attack_swing > 0.0:
		var prog := clampf(1.0 - (_attack_swing / maxf(_attack_duration, 0.01)), 0.0, 1.0)
		var arc_col := Color(0.92, 0.96, 1.0, 0.82)
		if equipped_weapon == "book":
			arc_col = Color(0.45, 0.92, 1.0, 0.85)
			draw_circle(Vector2(cos(_swing_angle), sin(_swing_angle)) * 34.0, lerpf(8.0, 26.0, prog), Color(0.45, 0.92, 1.0, (1.0 - prog) * 0.55))
		elif equipped_weapon in ["axe", "bone"]:
			arc_col = Color(1.0, 0.78, 0.35, 0.85)
		elif equipped_weapon == "spear":
			arc_col = Color(0.98, 0.38, 0.44, 0.85)
		draw_arc(Vector2(0, -4.0 - _jump_z), 46.0, _swing_angle - 0.9, _swing_angle + 0.9, 14, arc_col, 5.5)

	if role == WorldState.Role.DIOS:
		var bob := sin(_anim_t * 2.5) * 2.0
		draw_circle(Vector2(0, bob - 6), 24.0, Color(1.0, 0.85, 0.3, 0.22))
		draw_circle(Vector2(0, bob - 6), 13.0, Color("#ffd166"))
		draw_circle(Vector2(0, bob - 6), 5.5, Color.WHITE)
		for k in range(6):
			var a := _anim_t * 1.4 + k * TAU / 6.0
			draw_circle(Vector2(cos(a) * 22.0, bob - 6 + sin(a) * 22.0), 3.0, Color.GOLD)
	else:
		var ratio := float(hp) / float(max_hp)
		draw_rect(Rect2(Vector2(-18, -39), Vector2(36, 5)), Color(0.08, 0.09, 0.12, 0.88))
		draw_rect(Rect2(Vector2(-17, -38), Vector2(34 * ratio, 3)), Color("#38b000"))

	var tag := "%s Nv.%d (%s)" % [player_name, level, WorldState.role_to_string(role)]
	draw_string(ThemeDB.fallback_font, Vector2(-55, -43), tag, HORIZONTAL_ALIGNMENT_CENTER, 112, 11, Color(0, 0, 0, 0.78))
	draw_string(ThemeDB.fallback_font, Vector2(-56, -44), tag, HORIZONTAL_ALIGNMENT_CENTER, 112, 11, Color("#f8f9fa"))
