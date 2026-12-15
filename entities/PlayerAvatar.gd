extends Node3D
## Avatar controlable en 3D hibrido (billboard Sprite3D + mundo 3D cel-shaded estilo Spirit Tracks,
## camara 3D orbital con zoom, raycasting de raton sobre plano 3D, combate, recoleccion y red).

signal stats_updated(hp: int, max_hp: int, in_blind_zone: bool, near_station: String, inventory: Array)
signal resources_updated(res: Dictionary, level: int, xp: int, xp_next: int)

const TEX_NINJA := preload("res://assets/sprites/characters/ninja_hd.png")
const TEX_SAMURAI_BLUE := preload("res://assets/sprites/characters/samurai_blue_hd.png")
const TEX_SAMURAI_GREEN := preload("res://assets/sprites/characters/samurai_green_hd.png")
const TEX_ANOMALY := preload("res://assets/sprites/characters/anomaly_hd.png")
const TEX_SWORD := preload("res://assets/sprites/weapons/big_sword.png")
const TEX_BOOK := preload("res://assets/sprites/weapons/book.png")
const TEX_AXE := preload("res://assets/sprites/weapons/axe.png")
const TEX_SPEAR := preload("res://assets/sprites/weapons/spear.png")
const TEX_BONE := preload("res://assets/sprites/weapons/bone.png")
const TEX_SHIELD := preload("res://assets/sprites/weapons/shield.png")
const WATER_FX := preload("res://entities/WaterFXHelper.gd")
const TOON_3D := preload("res://world/ToonAssets3D.gd")

var peer_id: int = 1
var player_name: String = "Jugador"
var role: int = WorldState.Role.MORTAL
var is_local_player: bool = true

var max_hp: int = 100
var hp: int = 100
var base_attack: int = 15
var armor: int = 0
var move_speed: float = 6.8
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

var _cam_pivot: Node3D
var _camera: Camera3D
var _cam_dist: float = 13.5
var _cam_target_dist: float = 13.5
var _cam_yaw: float = 0.0
var _cam_target_yaw: float = 0.0
var _cam_look_offset: Vector3 = Vector3.ZERO
var _cam_shake: float = 0.0
var _cam_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _orbit_dragging: bool = false

var _shadow_mesh: MeshInstance3D
var _body_sprite: MeshInstance3D
var _weapon_sprite: MeshInstance3D
var _shield_sprite: MeshInstance3D
var _god_orb: Node3D
var _slash_mesh: MeshInstance3D
var _bolt_mesh: MeshInstance3D
var _tag_lbl: Label3D
var _water_particles: CPUParticles3D

var equipped_weapon: String = "sword"
var _water_depth: int = 0
var _facing_col: int = 0 # 0=South(+Z), 1=North(-Z), 2=West(-X), 3=East(+X)
var _walk_frame: float = 0.0
var _dash_cooldown: float = 0.0
var _dash_timer: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO
var _is_sprinting: bool = false
var _is_defending: bool = false
var _jump_y: float = 0.0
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
var _target_remote_pos: Vector3 = Vector3.ZERO
var _anim_t: float = 0.0
var _is_moving: bool = false
var _lightning_fx: float = 0.0
var _hit_flash: float = 0.0
var _sprite_h: float = 1.42


func _ready() -> void:
	_target_remote_pos = position

	_shadow_mesh = TOON_3D.create_shadow_disc(0.38)
	add_child(_shadow_mesh)

	_body_sprite = WATER_FX.create_sprite_billboard(TEX_NINJA, 4, 22, 1.42, _sprite_h, 0.72)
	add_child(_body_sprite)

	_weapon_sprite = WATER_FX.create_sprite_billboard(TEX_SWORD, 1, 1, 0.62, 0.62, 0.72)
	_weapon_sprite.position = Vector3(0.35, 0.58, 0.12)
	add_child(_weapon_sprite)

	_shield_sprite = WATER_FX.create_sprite_billboard(TEX_SHIELD, 1, 1, 0.54, 0.54, 0.72)
	_shield_sprite.visible = false
	_shield_sprite.position = Vector3(0.0, 0.56, 0.22)
	add_child(_shield_sprite)

	_god_orb = Node3D.new()
	TOON_3D._add_part(_god_orb, TOON_3D._sphere_mesh(0.42, 0.68), TOON_3D.mat("god_core", Color("#ffd166"), 0.2, 2.0), Vector3(0, 0.6, 0), Vector3.ZERO, false)
	var g_light := OmniLight3D.new()
	g_light.light_color = Color("#ffe599")
	g_light.light_energy = 1.8
	g_light.omni_range = 7.0
	_god_orb.add_child(g_light)
	_god_orb.visible = false
	add_child(_god_orb)

	# Arco de tajo 3D
	var slash_box := BoxMesh.new()
	slash_box.size = Vector3(1.55, 0.10, 0.55)
	_slash_mesh = MeshInstance3D.new()
	_slash_mesh.mesh = slash_box
	_slash_mesh.material_override = TOON_3D.mat("slash_fx", Color("#e0fbfc"), 0.2, 2.0, 0.75)
	_slash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_slash_mesh.visible = false
	add_child(_slash_mesh)

	# Rayo divino 3D
	_bolt_mesh = MeshInstance3D.new()
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 0.16
	bcyl.bottom_radius = 0.34
	bcyl.height = 14.0
	_bolt_mesh.mesh = bcyl
	_bolt_mesh.material_override = TOON_3D.mat("bolt_fx", Color("#90e0ef"), 0.1, 3.0, 0.85)
	_bolt_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt_mesh.visible = false
	add_child(_bolt_mesh)

	_tag_lbl = Label3D.new()
	_tag_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag_lbl.font_size = 15
	_tag_lbl.pixel_size = 0.0062
	_tag_lbl.outline_size = 6
	_tag_lbl.outline_modulate = Color(0.05, 0.06, 0.09, 0.92)
	_tag_lbl.modulate = Color("#f8f9fa")
	_tag_lbl.position = Vector3(0, 1.62, 0)
	add_child(_tag_lbl)

	_water_particles = WATER_FX.create_splash_particles(self)
	_apply_role_visuals()

	if is_local_player:
		_cam_rng.randomize()
		_cam_pivot = Node3D.new()
		_cam_pivot.name = "SpiritTracksCamPivot"
		_cam_pivot.top_level = true
		_cam_pivot.position = position + Vector3(0.0, 0.75, 0.0)
		add_child(_cam_pivot)

		_camera = Camera3D.new()
		_camera.current = true
		_camera.fov = 38.0 # Lente ligeramente telefoto tipo diorama Spirit Tracks
		_camera.far = 140.0
		_cam_pivot.add_child(_camera)
		_apply_camera_transform()
		resources_updated.emit(resources, level, xp, xp_next)


func _apply_role_visuals() -> void:
	var sheet_tex: Texture2D = TEX_NINJA
	match role:
		WorldState.Role.DIOS:
			move_speed = 11.5
			max_hp = 999
			hp = 999
		WorldState.Role.PROFETA:
			move_speed = 6.9
			sheet_tex = TEX_SAMURAI_BLUE
			equipped_weapon = "book"
		WorldState.Role.GOBERNANTE:
			move_speed = 6.6
			sheet_tex = TEX_SAMURAI_GREEN
			equipped_weapon = "spear"
		WorldState.Role.ANOMALIA:
			move_speed = 7.4
			sheet_tex = TEX_ANOMALY
			equipped_weapon = "bone"
		_:
			move_speed = 6.8
			sheet_tex = TEX_NINJA
			equipped_weapon = "sword"

	if _body_sprite:
		var mat := _body_sprite.material_override as ShaderMaterial
		if mat:
			mat.set_shader_parameter("sprite_tex", sheet_tex)
		_body_sprite.visible = (role != WorldState.Role.DIOS)
	if _shadow_mesh:
		_shadow_mesh.visible = (role != WorldState.Role.DIOS)
	if _weapon_sprite:
		_weapon_sprite.visible = (role != WorldState.Role.DIOS)
	if _god_orb:
		_god_orb.visible = (role == WorldState.Role.DIOS)
	_update_weapon_texture()
	_refresh_name_tag()


func _refresh_name_tag() -> void:
	if _tag_lbl:
		_tag_lbl.text = "%s Nv.%d (%s)" % [player_name, level, WorldState.role_to_string(role)]


func _update_weapon_texture() -> void:
	if _weapon_sprite == null:
		return
	var tex: Texture2D = TEX_SWORD
	match equipped_weapon:
		"book": tex = TEX_BOOK
		"axe": tex = TEX_AXE
		"spear": tex = TEX_SPEAR
		"bone": tex = TEX_BONE
	var mat := _weapon_sprite.material_override as ShaderMaterial
	if mat:
		mat.set_shader_parameter("sprite_tex", tex)


func _cycle_weapon() -> void:
	var pool := ["sword", "axe", "spear", "book", "bone"]
	var idx := pool.find(equipped_weapon)
	equipped_weapon = pool[(idx + 1) % pool.size()]
	_update_weapon_texture()
	WorldState.add_chronicle("[EQUIPO] %s equipo: %s" % [player_name, equipped_weapon.capitalize()])


func get_mouse_world_point() -> Vector3:
	if _camera == null:
		return global_position + Vector3(0, 0, 1.5)
	var vp := get_viewport()
	if vp == null:
		return global_position + Vector3(0, 0, 1.5)
	var mpos := vp.get_mouse_position()
	var origin := _camera.project_ray_origin(mpos)
	var dir := _camera.project_ray_normal(mpos)
	var ground_plane := Plane(Vector3.UP, global_position.y)
	var hit = ground_plane.intersects_ray(origin, dir)
	if hit is Vector3:
		return hit
	return global_position + Vector3(0, 0, 1.5)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_player:
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_orbit_dragging = event.pressed
			return
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_cam_target_dist = clampf(_cam_target_dist - 1.2, 7.2, 25.0)
				return
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_cam_target_dist = clampf(_cam_target_dist + 1.2, 7.2, 25.0)
				return
			elif event.button_index == MOUSE_BUTTON_LEFT:
				var focus_owner := get_viewport().gui_get_focus_owner()
				if focus_owner:
					focus_owner.release_focus()
				if role == WorldState.Role.DIOS:
					cast_divine_bolt(get_mouse_world_point())
				else:
					perform_attack_or_gather()
	elif event is InputEventMouseMotion and _orbit_dragging:
		_cam_target_yaw -= event.relative.x * 0.008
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
			KEY_C:
				_cam_target_yaw = 0.0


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
	if _hit_flash > 0.0:
		_hit_flash -= delta
	if _lightning_fx > 0.0:
		_lightning_fx -= delta
		if _bolt_mesh:
			_bolt_mesh.visible = true
			var s := clampf(_lightning_fx / 0.28, 0.1, 1.0)
			_bolt_mesh.scale = Vector3(s, 1.0, s)
	elif _bolt_mesh:
		_bolt_mesh.visible = false

	if _buff_timer > 0.0:
		_buff_timer -= delta
		if _buff_timer <= 0.0:
			speed_multiplier = 1.0

	if _jump_y > 0.0 or _jump_vel != 0.0:
		_jump_y += _jump_vel * delta
		_jump_vel -= 19.5 * delta
		if _jump_y <= 0.0:
			_jump_y = 0.0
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
		_is_moving = Vector2(diff.x, diff.z).length() > 0.06
		position = position.lerp(_target_remote_pos, clampf(delta * 15.0, 0.0, 1.0))

	if role != WorldState.Role.DIOS and in_blind_zone and not is_local_player:
		visible = (NetworkManager.local_role != WorldState.Role.DIOS)
	else:
		visible = true

	_update_water_fx(delta)
	_update_sprite_animation(delta)


func _update_water_fx(_delta: float) -> void:
	WATER_FX.sync_ground_height(self, _jump_y, role == WorldState.Role.DIOS, _delta)
	if role == WorldState.Role.DIOS:
		_water_depth = 0
		if _water_particles:
			_water_particles.emitting = false
		return

	_water_depth = WATER_FX.query_water_depth(self)
	if _water_particles:
		if _water_depth > 0:
			_water_particles.color = Color(0.84, 0.97, 1.0, 0.88)
			_water_particles.emitting = _is_moving
		elif _is_sprinting and _is_moving and _jump_y <= 0.05:
			_water_particles.color = Color(0.84, 0.78, 0.64, 0.65)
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


func _update_sprite_animation(delta: float) -> void:
	if role == WorldState.Role.DIOS:
		if _god_orb:
			_god_orb.position.y = 0.6 + sin(_anim_t * 2.5) * 0.14
			_god_orb.rotation.y += delta * 1.4
		return
	if _body_sprite == null:
		return

	var is_climbing := (_water_depth == 0 and WATER_FX.query_is_climbable(self))
	var is_submerged := (_water_depth >= 3 and Input.is_key_pressed(KEY_CTRL))
	var is_airborne := (_jump_y > 0.08)
	# Durante el ataque, el spritesheet ya dibuja el arma en mano; ocultar _weapon_sprite evita doble espada
	_weapon_sprite.visible = (_water_depth < 3 and not is_climbing and not _is_defending and _attack_swing <= 0.0)
	if _shield_sprite:
		_shield_sprite.visible = _is_defending and _attack_swing <= 0.0 and _water_depth < 3

	var dir_vec := Vector3(0, 0, 1)
	if _facing_col == 1:
		dir_vec = Vector3(0, 0, -1)
	elif _facing_col == 2:
		dir_vec = Vector3(-1, 0, 0)
	elif _facing_col == 3:
		dir_vec = Vector3(1, 0, 0)

	var cur_row := 0
	if _attack_swing > 0.0:
		var prog := clampf(1.0 - (_attack_swing / maxf(_attack_duration, 0.01)), 0.0, 1.0)
		var base_row := 12
		if equipped_weapon in ["axe", "bone"]:
			base_row = 14
		elif equipped_weapon == "book":
			base_row = 16
		cur_row = base_row if prog < 0.40 else base_row + 1
		var ang := _swing_angle + lerpf(-1.2, 1.2, prog)
		_weapon_sprite.position = Vector3(cos(ang) * 0.65, 0.62, sin(ang) * 0.65)
		if _slash_mesh:
			_slash_mesh.visible = true
			_slash_mesh.position = Vector3(cos(_swing_angle) * 0.85, 0.62, sin(_swing_angle) * 0.85)
			_slash_mesh.rotation.y = -_swing_angle + PI * 0.5
	else:
		if _slash_mesh:
			_slash_mesh.visible = false
		if is_climbing:
			_walk_frame = fmod(_walk_frame + delta * (7.5 if _is_moving else 0.0), 4.0)
			cur_row = 17 + (int(floor(_walk_frame)) % 2)
		elif _water_depth >= 3:
			_walk_frame = fmod(_walk_frame + delta * (7.0 if _is_moving else 3.2), 4.0)
			cur_row = 20 + (int(floor(_walk_frame)) % 2)
		elif is_airborne:
			cur_row = 11 if _jump_vel > 0.0 else 10
		elif _is_moving:
			var anim_spd := 12.0 if _is_sprinting else (5.5 if _is_defending else 8.0)
			_walk_frame = fmod(_walk_frame + delta * anim_spd, 4.0)
			var f_idx := int(floor(_walk_frame))
			if _water_depth in [1, 2]:
				cur_row = 19 if (f_idx % 2 == 0) else 1 + f_idx
			elif _is_sprinting:
				cur_row = 5 + f_idx
			else:
				cur_row = 1 + f_idx
		else:
			_walk_frame = 0.0
			cur_row = 0

		_weapon_sprite.position = dir_vec * 0.42 + Vector3(0.22, 0.55, 0.10)

	if _shield_sprite and _shield_sprite.visible:
		_shield_sprite.position = dir_vec * 0.42 + Vector3(0.0, 0.56, 0.0)

	var base_tint := Color(1.0, 0.75, 0.75) if _hit_flash > 0.0 else Color.WHITE
	var vis_col := _get_camera_relative_facing(_facing_col)
	WATER_FX.apply_depth_pose(_body_sprite, _shadow_mesh, _water_depth, _anim_t, _is_moving, _sprite_h, base_tint, _hit_flash, vis_col, cur_row, false, is_submerged)


func _get_camera_relative_facing(world_col: int) -> int:
	if absf(_cam_yaw) < 0.15 or not is_local_player:
		return world_col
	var wv := Vector3(0, 0, 1)
	if world_col == 1: wv = Vector3(0, 0, -1)
	elif world_col == 2: wv = Vector3(-1, 0, 0)
	elif world_col == 3: wv = Vector3(1, 0, 0)
	var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
	var fwd := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
	var sx := wv.dot(right)
	var sz := -wv.dot(fwd)
	if absf(sx) > absf(sz):
		return 3 if sx > 0.0 else 2
	return 0 if sz > 0.0 else 1


func _handle_local_movement(delta: float) -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		_is_moving = false
		_is_sprinting = false
		_is_defending = false
		return

	if Input.is_key_pressed(KEY_Z):
		_cam_target_yaw += delta * 1.85
	if Input.is_key_pressed(KEY_X):
		_cam_target_yaw -= delta * 1.85

	_is_defending = (role != WorldState.Role.DIOS) and (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(KEY_V))
	_is_sprinting = (role != WorldState.Role.DIOS) and Input.is_key_pressed(KEY_SHIFT) and not _is_defending and _water_depth < 2

	var raw_in := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		raw_in.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		raw_in.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		raw_in.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		raw_in.x += 1.0

	if _dash_cooldown > 0.0:
		_dash_cooldown -= delta

	# Orientar entrada al yaw de la camara 3D
	var input_vec := Vector3.ZERO
	if raw_in != Vector2.ZERO:
		var rn := raw_in.normalized()
		var forward := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
		var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
		input_vec = (right * rn.x - forward * rn.y).normalized()

	_is_moving = input_vec.length() > 0.01
	if _is_moving:
		if absf(input_vec.x) > absf(input_vec.z):
			_facing_col = 3 if input_vec.x > 0.0 else 2
		else:
			_facing_col = 0 if input_vec.z > 0.0 else 1

	if role != WorldState.Role.DIOS and Input.is_key_pressed(KEY_SPACE) and _jump_y <= 0.02 and _dash_cooldown <= 0.0:
		_jump_vel = 5.6
		_dash_cooldown = 0.45
		if _is_moving:
			_dash_dir = input_vec
			_dash_timer = 0.18

	if _dash_timer > 0.0:
		_dash_timer -= delta
		WATER_FX.move_with_world_collision(self, _dash_dir * move_speed * 2.15 * delta, 0.30, role == WorldState.Role.DIOS)
	elif _is_moving:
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
		var final_speed := move_speed * (1.8 if role == WorldState.Role.DIOS else speed_multiplier * water_factor * stance_mult)
		WATER_FX.move_with_world_collision(self, input_vec * final_speed * delta, 0.30, role == WorldState.Role.DIOS)


func perform_attack_or_gather() -> void:
	if _attack_cd > 0.0:
		return
	_attack_duration = 0.28 if equipped_weapon in ["axe", "bone"] else (0.20 if equipped_weapon == "spear" else 0.24)
	_attack_cd = _attack_duration + 0.06
	_attack_swing = _attack_duration

	var mouse_pt := get_mouse_world_point()
	var aim := Vector3(mouse_pt.x - global_position.x, 0.0, mouse_pt.z - global_position.z)
	if aim.length() < 0.05:
		aim = Vector3(0, 0, 1)
	else:
		aim = aim.normalized()
	_swing_angle = atan2(aim.z, aim.x)

	if absf(aim.x) > absf(aim.z):
		_facing_col = 3 if aim.x > 0.0 else 2
	else:
		_facing_col = 0 if aim.z > 0.0 else 1

	var reach := 2.75 if equipped_weapon in ["book", "spear"] else 2.25
	var dmg := int(round(base_attack * (1.35 if equipped_weapon in ["axe", "bone"] else 1.0)))

	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return

	var landed_hit := false
	var mobs_node := map.get_node_or_null("Mobs")
	if mobs_node:
		for m in mobs_node.get_children():
			var m_node := m as Node3D
			if m_node:
				var d := Vector2(m_node.global_position.x - global_position.x, m_node.global_position.z - global_position.z).length()
				if d <= reach and m_node.has_method("take_damage"):
					var kb := (m_node.global_position - global_position)
					kb.y = 0.0
					m_node.take_damage(dmg, kb.normalized(), self)
					landed_hit = true

	var chunks_node := map.get_node_or_null("Chunks")
	if chunks_node:
		for ch in chunks_node.get_children():
			var props_root := ch.get_node_or_null("Props3D")
			if props_root == null:
				continue
			for child in props_root.get_children():
				var res_node := child as Node3D
				if res_node and res_node.has_method("take_hit"):
					var rd := Vector2(res_node.global_position.x - global_position.x, res_node.global_position.z - global_position.z).length()
					if rd <= reach:
						res_node.take_hit(dmg, self)
						trigger_camera_shake(0.24)
						return
	if landed_hit:
		trigger_camera_shake(0.26)


func interact_nearby() -> void:
	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return
	var chunks_node := map.get_node_or_null("Chunks")
	if chunks_node:
		for ch in chunks_node.get_children():
			var props_root := ch.get_node_or_null("Props3D")
			if props_root == null:
				continue
			for child in props_root.get_children():
				var res_node := child as Node3D
				if res_node and res_node.has_method("interact"):
					var d := Vector2(res_node.global_position.x - global_position.x, res_node.global_position.z - global_position.z).length()
					if d <= 2.1 and res_node.interact(self):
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
		"Desierto Dorado": base_t = 41.0
		"Montana Rocosa": base_t = 6.0
		"Pantano Arcano": base_t = 14.0
		"Bosque Denso": base_t = 18.0
		"Rio": base_t = 16.0

	if WorldState.is_night:
		base_t -= 10.0
	match WorldState.current_weather:
		"lluvia", "tormenta": base_t -= 6.0
		"nieve": base_t -= 15.0
		"eclipse": base_t -= 12.0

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
		var aim := Vector3(get_mouse_world_point().x - global_position.x, 0.0, get_mouse_world_point().z - global_position.z)
		var offset := aim.normalized() * 1.45 if aim.length() > 0.25 else Vector3(1.45, 0.0, 0.0)
		map.place_structure(kind, global_position + offset)
		WorldState.add_chronicle("[CONSTRUCCION] %s construyo: %s" % [player_name, kind])
		return true
	return false


func cast_divine_bolt(target_pos: Vector3) -> void:
	if _skill_cd > 0.0:
		return
	if not WorldState.spend_god_mana(15):
		WorldState.add_chronicle("[DIOS] Sin mana suficiente para lanzar un rayo.")
		return
	_skill_cd = 0.6
	_lightning_fx = 0.28
	if _bolt_mesh:
		_bolt_mesh.global_position = Vector3(target_pos.x, target_pos.y + 7.0, target_pos.z)
	trigger_camera_shake(0.38)
	WorldState.modify_attitudes(0, 4, 0)

	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return
	var mobs_node := map.get_node_or_null("Mobs")
	if mobs_node:
		for m in mobs_node.get_children():
			var m_node := m as Node3D
			if m_node:
				var d := Vector2(m_node.global_position.x - target_pos.x, m_node.global_position.z - target_pos.z).length()
				if d <= 3.1 and m_node.has_method("take_damage"):
					var kb := (m_node.global_position - target_pos)
					kb.y = 0.0
					m_node.take_damage(35, kb.normalized(), self)


func use_role_ability() -> void:
	if _skill_cd > 0.0:
		return
	_skill_cd = 6.0
	match role:
		WorldState.Role.DIOS:
			cast_divine_bolt(get_mouse_world_point())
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
				armor += 5
				max_hp += 30
				hp = mini(hp + 30, max_hp)
				add_item("Armadura Hierro", "+5 Armadura +30 HP", "#adb5bd")
				resources_updated.emit(resources, level, xp, xp_next)
				return true
		"pocion":
			if int(resources.get("comida", 0)) >= 2 and int(resources.get("esencia", 0)) >= 1:
				resources["comida"] -= 2
				resources["esencia"] -= 1
				apply_heal(50)
				resources_updated.emit(resources, level, xp, xp_next)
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
		_refresh_name_tag()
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
	_hit_flash = 0.16
	trigger_camera_shake(0.16 if _is_defending else 0.34)
	if hp == 0:
		hp = max_hp
		position = Vector3(8.0, 0.0, 8.0)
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


@rpc("any_peer", "unreliable_ordered")
func _rpc_sync_transform(new_pos: Vector3, new_hp: int, blind: bool, facing: int) -> void:
	_target_remote_pos = new_pos
	hp = new_hp
	in_blind_zone = blind
	_facing_col = facing


func trigger_camera_shake(intensity: float) -> void:
	if is_local_player:
		_cam_shake = maxf(_cam_shake, intensity)


func _apply_camera_transform() -> void:
	if _cam_pivot == null or _camera == null:
		return
	var pitch := deg_to_rad(-47.0)
	var horiz := cos(pitch) * _cam_dist
	var vert := -sin(pitch) * _cam_dist
	_camera.position = Vector3(sin(_cam_yaw) * horiz, vert, cos(_cam_yaw) * horiz)
	_camera.look_at(_cam_pivot.global_position, Vector3.UP)


func _update_camera(delta: float) -> void:
	if _cam_pivot == null or _camera == null:
		return
	_cam_dist = lerpf(_cam_dist, _cam_target_dist, clampf(delta * 8.0, 0.0, 1.0))
	_cam_yaw = lerpf(_cam_yaw, _cam_target_yaw, clampf(delta * 10.0, 0.0, 1.0))

	var facing_vec := Vector3(0, 0, 1)
	if _facing_col == 1:
		facing_vec = Vector3(0, 0, -1)
	elif _facing_col == 2:
		facing_vec = Vector3(-1, 0, 0)
	elif _facing_col == 3:
		facing_vec = Vector3(1, 0, 0)

	var desired_look := facing_vec * (0.85 if _is_moving else 0.35)
	_cam_look_offset = _cam_look_offset.lerp(desired_look, clampf(delta * 5.0, 0.0, 1.0))

	var shake_vec := Vector3.ZERO
	if _cam_shake > 0.01:
		shake_vec = Vector3(_cam_rng.randf_range(-1.0, 1.0), _cam_rng.randf_range(-0.5, 0.5), _cam_rng.randf_range(-1.0, 1.0)) * _cam_shake
		_cam_shake = maxf(0.0, _cam_shake - delta * 1.4)
	else:
		_cam_shake = 0.0

	var target_pivot := Vector3(global_position.x, global_position.y + 0.72, global_position.z) + _cam_look_offset + shake_vec
	_cam_pivot.global_position = _cam_pivot.global_position.lerp(target_pivot, clampf(delta * 10.0, 0.0, 1.0))
	_apply_camera_transform()
