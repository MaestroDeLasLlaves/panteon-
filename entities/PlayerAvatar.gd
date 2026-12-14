extends Node2D
## Avatar controlable en 2D con graficos diferenciados por rol, sombra, dash y red.

signal stats_updated(hp: int, max_hp: int, in_blind_zone: bool, near_station: String, inventory: Array)

var peer_id: int = 1
var player_name: String = "Jugador"
var role: int = WorldState.Role.DIOS
var is_local_player: bool = true

var max_hp: int = 100
var hp: int = 100
var move_speed: float = 215.0
var speed_multiplier: float = 1.0

var inventory: Array[Dictionary] = []
var in_blind_zone: bool = false
var near_station: String = ""

var _camera: Camera2D
var _dash_cooldown: float = 0.0
var _dash_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.ZERO
var _sync_timer: float = 0.0
var _target_remote_pos: Vector2 = Vector2.ZERO
var _anim_t: float = 0.0
var _is_moving: bool = false


func _ready() -> void:
	_target_remote_pos = position
	if is_local_player:
		_camera = Camera2D.new()
		_camera.enabled = true
		_camera.position_smoothing_enabled = true
		_camera.position_smoothing_speed = 8.0
		_camera.limit_left = 0
		_camera.limit_top = 0
		_camera.limit_right = 2400
		_camera.limit_bottom = 1600
		add_child(_camera)


func _process(delta: float) -> void:
	_anim_t += delta
	if is_local_player:
		_handle_local_movement(delta)
		_check_environment()
		_sync_timer += delta
		if _sync_timer >= 0.05 and multiplayer.has_multiplayer_peer():
			_sync_timer = 0.0
			_rpc_sync_transform.rpc(position, hp, in_blind_zone)
	else:
		_is_moving = position.distance_to(_target_remote_pos) > 2.0
		position = position.lerp(_target_remote_pos, clampf(delta * 15.0, 0.0, 1.0))

	if role != WorldState.Role.DIOS and in_blind_zone and not is_local_player:
		visible = (NetworkManager.local_role != WorldState.Role.DIOS)
	else:
		visible = true

	queue_redraw()


func _handle_local_movement(delta: float) -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		_is_moving = false
		return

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
	if _dash_timer > 0.0:
		_dash_timer -= delta
		position += _dash_dir * move_speed * 2.8 * delta
	elif _is_moving:
		var dir := input_vec.normalized()
		if role != WorldState.Role.DIOS and Input.is_key_pressed(KEY_SPACE) and _dash_cooldown <= 0.0:
			_dash_dir = dir
			_dash_timer = 0.16
			_dash_cooldown = 1.0
		var final_speed := move_speed * (1.85 if role == WorldState.Role.DIOS else speed_multiplier)
		position += dir * final_speed * delta

	position.x = clampf(position.x, 28.0, 2372.0)
	position.y = clampf(position.y, 28.0, 1572.0)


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

	if was_blind != in_blind_zone or old_station != near_station:
		stats_updated.emit(hp, max_hp, in_blind_zone, near_station, inventory)


func apply_damage(amount: int) -> void:
	if role == WorldState.Role.DIOS:
		return
	hp = clampi(hp - amount, 0, max_hp)
	if hp == 0:
		hp = max_hp
		position = Vector2(1150, 720)
		WorldState.add_chronicle("[MUERTE Y REENCARNACION] %s ha caido y reencarnado en la plaza." % player_name)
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
	queue_redraw()


@rpc("any_peer", "unreliable_ordered")
func _rpc_sync_transform(new_pos: Vector2, new_hp: int, blind: bool) -> void:
	_target_remote_pos = new_pos
	hp = new_hp
	in_blind_zone = blind


func _draw() -> void:
	var col := _get_role_color()
	var bob := sin(_anim_t * 10.0) * 2.0 if _is_moving else sin(_anim_t * 2.5) * 1.0

	if role == WorldState.Role.DIOS:
		# Aura celestial + anillo runico giratorio
		draw_circle(Vector2(0, 12), 16.0, Color(0, 0, 0, 0.25))
		draw_circle(Vector2(0, bob - 6), 24.0, Color(1.0, 0.85, 0.3, 0.2))
		draw_circle(Vector2(0, bob - 6), 14.0, col)
		draw_circle(Vector2(0, bob - 6), 6.0, Color.WHITE)
		for k in range(6):
			var a := _anim_t * 1.4 + k * TAU / 6.0
			draw_circle(Vector2(cos(a) * 22.0, bob - 6 + sin(a) * 22.0), 3.0, Color.GOLD)
	else:
		# Sombra proyectada
		draw_circle(Vector2(2, 12), 11.0, Color(0, 0, 0, 0.32))
		# Cuerpo / Tunica
		draw_circle(Vector2(0, 2 + bob * 0.5), 11.0, col)
		draw_circle(Vector2(0, 2 + bob * 0.5), 11.0, Color(0, 0, 0, 0.6), false, 1.5)
		# Cabeza
		var head_pos := Vector2(0, -10 + bob)
		draw_circle(head_pos, 7.5, Color("#f1d2b6"))
		draw_circle(head_pos, 7.5, Color(0, 0, 0, 0.55), false, 1.2)

		# Detalles unicos por rol
		if role == WorldState.Role.GOBERNANTE:
			draw_rect(Rect2(head_pos + Vector2(-6, -10), Vector2(12, 4)), Color.GOLD)
		elif role == WorldState.Role.PROFETA:
			draw_line(Vector2(12, 10), Vector2(12, -16 + bob), Color("#9d4edd"), 2.5)
			draw_circle(Vector2(12, -17 + bob), 3.5, Color("#e0aaff"))
		elif role == WorldState.Role.ANOMALIA:
			draw_line(head_pos + Vector2(-4, -5), head_pos + Vector2(-9, -13), Color("#e63946"), 2.5)
			draw_line(head_pos + Vector2(4, -5), head_pos + Vector2(9, -13), Color("#e63946"), 2.5)
		else:
			# Espada del Mortal
			draw_line(Vector2(10, 4 + bob), Vector2(17, -9 + bob), Color("#dee2e6"), 2.5)

		# Barra de vida estilizada
		var ratio := float(hp) / float(max_hp)
		draw_rect(Rect2(Vector2(-18, -28 + bob), Vector2(36, 5)), Color(0.1, 0.1, 0.1, 0.85))
		draw_rect(Rect2(Vector2(-17, -27 + bob), Vector2(34 * ratio, 3)), Color("#38b000"))

	var tag := "%s (%s)" % [player_name, WorldState.role_to_string(role)]
	draw_string(ThemeDB.fallback_font, Vector2(-50, -34 + bob), tag, HORIZONTAL_ALIGNMENT_CENTER, 100, 11, Color("#f8f9fa"))


func _get_role_color() -> Color:
	match role:
		WorldState.Role.DIOS:
			return Color("#ffd166")
		WorldState.Role.MORTAL:
			return Color("#3a86ff")
		WorldState.Role.PROFETA:
			return Color("#8338ec")
		WorldState.Role.GOBERNANTE:
			return Color("#fb5607")
		WorldState.Role.ANOMALIA:
			return Color("#d90429")
	return Color.WHITE
