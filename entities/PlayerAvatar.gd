extends Node2D
## Avatar controlable en 2D para el jugador local (y sincronizado para jugadores remotos).

signal stats_updated(hp: int, max_hp: int, in_blind_zone: bool, near_station: String, inventory: Array)

var peer_id: int = 1
var player_name: String = "Jugador"
var role: int = WorldState.Role.DIOS
var is_local_player: bool = true

var max_hp: int = 100
var hp: int = 100
var move_speed: float = 210.0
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


func _ready() -> void:
	_target_remote_pos = position
	if is_local_player:
		_camera = Camera2D.new()
		_camera.enabled = true
		_camera.position_smoothing_enabled = true
		_camera.position_smoothing_speed = 8.0
		add_child(_camera)


func _process(delta: float) -> void:
	if is_local_player:
		_handle_local_movement(delta)
		_check_environment()
		_sync_timer += delta
		if _sync_timer >= 0.05 and multiplayer.has_multiplayer_peer():
			_sync_timer = 0.0
			_rpc_sync_transform.rpc(position, hp, in_blind_zone)
	else:
		position = position.lerp(_target_remote_pos, clampf(delta * 15.0, 0.0, 1.0))

	# Ocultar mortales en Zona Ciega ante la vista de un Dios remoto/local
	if role != WorldState.Role.DIOS and in_blind_zone and not is_local_player:
		visible = (NetworkManager.local_role != WorldState.Role.DIOS)
	else:
		visible = true

	queue_redraw()


func _handle_local_movement(delta: float) -> void:
	# No moverse si el usuario esta escribiendo en un LineEdit
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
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

	if _dash_timer > 0.0:
		_dash_timer -= delta
		position += _dash_dir * move_speed * 2.8 * delta
	elif input_vec != Vector2.ZERO:
		var dir := input_vec.normalized()
		if role != WorldState.Role.DIOS and Input.is_key_pressed(KEY_SPACE) and _dash_cooldown <= 0.0:
			_dash_dir = dir
			_dash_timer = 0.16
			_dash_cooldown = 1.0
		var final_speed := move_speed * (1.8 if role == WorldState.Role.DIOS else speed_multiplier)
		position += dir * final_speed * delta

	position.x = clampf(position.x, 24.0, 2376.0)
	position.y = clampf(position.y, 24.0, 1576.0)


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
		position = Vector2(1150, 720) # Reencarnacion en la plaza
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
	if role == WorldState.Role.DIOS:
		# Ojo divino flotante
		draw_circle(Vector2.ZERO, 18.0, Color(col.r, col.g, col.b, 0.35))
		draw_circle(Vector2.ZERO, 11.0, col)
		draw_circle(Vector2.ZERO, 18.0, Color.GOLD, false, 2.0)
	else:
		draw_circle(Vector2.ZERO, 13.0, col)
		draw_circle(Vector2.ZERO, 13.0, Color.WHITE if is_local_player else Color.BLACK, false, 2.0)
		# Barra de vida
		var ratio := float(hp) / float(max_hp)
		draw_rect(Rect2(Vector2(-16, -24), Vector2(32, 4)), Color.DARK_RED)
		draw_rect(Rect2(Vector2(-16, -24), Vector2(32 * ratio, 4)), Color.LIME_GREEN)

	var tag := "%s (%s)" % [player_name, WorldState.role_to_string(role)]
	draw_string(ThemeDB.fallback_font, Vector2(-45, -30), tag, HORIZONTAL_ALIGNMENT_CENTER, 100, 11, Color.WHITE)


func _get_role_color() -> Color:
	match role:
		WorldState.Role.DIOS:
			return Color("#ffd166")
		WorldState.Role.MORTAL:
			return Color("#4cc9f0")
		WorldState.Role.PROFETA:
			return Color("#c77dff")
		WorldState.Role.GOBERNANTE:
			return Color("#f77f00")
		WorldState.Role.ANOMALIA:
			return Color("#e63946")
	return Color.WHITE
