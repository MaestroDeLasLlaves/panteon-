extends Node2D
## Avatar controlable sin limites de mapa: combate, recoleccion, construccion, XP, habilidades y red.

signal stats_updated(hp: int, max_hp: int, in_blind_zone: bool, near_station: String, inventory: Array)
signal resources_updated(res: Dictionary, level: int, xp: int, xp_next: int)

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

var resources: Dictionary = {
	"madera": 6,
	"piedra": 4,
	"oro": 5,
	"comida": 3,
	"esencia": 0,
}

var selected_build: String = "fogata" # fogata, muro, torreta
var inventory: Array[Dictionary] = []
var in_blind_zone: bool = false
var near_station: String = ""

var _camera: Camera2D
var _dash_cooldown: float = 0.0
var _dash_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.ZERO
var _attack_cd: float = 0.0
var _attack_swing: float = 0.0
var _swing_angle: float = 0.0
var _skill_cd: float = 0.0
var _buff_timer: float = 0.0
var _sync_timer: float = 0.0
var _target_remote_pos: Vector2 = Vector2.ZERO
var _anim_t: float = 0.0
var _is_moving: bool = false
var _lightning_pos: Vector2 = Vector2.ZERO
var _lightning_fx: float = 0.0


func _ready() -> void:
	_target_remote_pos = position
	if is_local_player:
		_camera = Camera2D.new()
		_camera.enabled = true
		_camera.position_smoothing_enabled = true
		_camera.position_smoothing_speed = 9.0
		add_child(_camera)
		resources_updated.emit(resources, level, xp, xp_next)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_player:
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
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
			KEY_1:
				eat_food()
			KEY_2:
				build_structure(selected_build)
			KEY_3:
				use_role_ability()


func _process(delta: float) -> void:
	_anim_t += delta
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _attack_swing > 0.0:
		_attack_swing -= delta
	if _skill_cd > 0.0:
		_skill_cd -= delta
	if _lightning_fx > 0.0:
		_lightning_fx -= delta
	if _buff_timer > 0.0:
		_buff_timer -= delta
		if _buff_timer <= 0.0:
			speed_multiplier = 1.0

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
			_dash_cooldown = 0.9
		var final_speed := move_speed * (2.0 if role == WorldState.Role.DIOS else speed_multiplier)
		position += dir * final_speed * delta


func perform_attack_or_gather() -> void:
	if _attack_cd > 0.0:
		return
	_attack_cd = 0.28
	_attack_swing = 0.16
	_swing_angle = (get_global_mouse_position() - global_position).angle()

	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return

	# 1. Atacar mobs cercanos
	var mobs_node := map.get_node_or_null("Mobs")
	if mobs_node:
		for m in mobs_node.get_children():
			var m_node := m as Node2D
			if m_node and m_node.global_position.distance_to(global_position) <= 68.0:
				if m_node.has_method("take_damage"):
					var kb: Vector2 = (m_node.global_position - global_position).normalized()
					m_node.take_damage(base_attack, kb, self)

	# 2. Picar recursos en chunks cercanos
	var chunks_node := map.get_node_or_null("Chunks")
	if chunks_node:
		for ch in chunks_node.get_children():
			for child in ch.get_children():
				var res_node := child as Node2D
				if res_node and res_node.has_method("take_hit") and res_node.global_position.distance_to(global_position) <= 64.0:
					res_node.take_hit(base_attack, self)
					return


func interact_nearby() -> void:
	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return
	var chunks_node := map.get_node_or_null("Chunks")
	if chunks_node:
		for ch in chunks_node.get_children():
			for child in ch.get_children():
				if child.has_method("interact") and child.global_position.distance_to(global_position) <= 64.0:
					if child.interact(self):
						return


func eat_food() -> void:
	if int(resources.get("comida", 0)) <= 0 or hp >= max_hp:
		return
	resources["comida"] = int(resources["comida"]) - 1
	apply_heal(25)
	resources_updated.emit(resources, level, xp, xp_next)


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
	WorldState.modify_attitudes(0, 4, 0)

	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return
	var mobs_node := map.get_node_or_null("Mobs")
	if mobs_node:
		for m in mobs_node.get_children():
			if m.global_position.distance_to(target_pos) <= 95.0 and m.has_method("take_damage"):
				m.take_damage(35, (m.global_position - target_pos).normalized(), self)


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

	if was_blind != in_blind_zone or old_station != near_station:
		stats_updated.emit(hp, max_hp, in_blind_zone, near_station, inventory)


func apply_damage(amount: int) -> void:
	if role == WorldState.Role.DIOS:
		return
	var final_dmg := maxi(1, amount - armor)
	hp = clampi(hp - final_dmg, 0, max_hp)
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
	queue_redraw()


@rpc("any_peer", "unreliable_ordered")
func _rpc_sync_transform(new_pos: Vector2, new_hp: int, blind: bool) -> void:
	_target_remote_pos = new_pos
	hp = new_hp
	in_blind_zone = blind


func _draw() -> void:
	var col := _get_role_color()
	var bob := sin(_anim_t * 10.0) * 2.0 if _is_moving else sin(_anim_t * 2.5) * 1.0

	if _lightning_fx > 0.0:
		var local_hit := to_local(_lightning_pos)
		draw_line(local_hit + Vector2(0, -320), local_hit, Color("#e0fbfc"), 4.0)
		draw_circle(local_hit, 75.0 * (_lightning_fx / 0.28), Color(0.5, 0.9, 1.0, 0.35))

	if _attack_swing > 0.0:
		draw_arc(Vector2.ZERO, 44.0, _swing_angle - 0.8, _swing_angle + 0.8, 12, Color(1, 1, 1, 0.75), 5.0)

	if role == WorldState.Role.DIOS:
		draw_circle(Vector2(0, 12), 16.0, Color(0, 0, 0, 0.25))
		draw_circle(Vector2(0, bob - 6), 24.0, Color(1.0, 0.85, 0.3, 0.2))
		draw_circle(Vector2(0, bob - 6), 14.0, col)
		draw_circle(Vector2(0, bob - 6), 6.0, Color.WHITE)
		for k in range(6):
			var a := _anim_t * 1.4 + k * TAU / 6.0
			draw_circle(Vector2(cos(a) * 22.0, bob - 6 + sin(a) * 22.0), 3.0, Color.GOLD)
	else:
		draw_circle(Vector2(2, 12), 11.0, Color(0, 0, 0, 0.32))
		draw_circle(Vector2(0, 2 + bob * 0.5), 11.0, col)
		draw_circle(Vector2(0, 2 + bob * 0.5), 11.0, Color(0, 0, 0, 0.6), false, 1.5)
		var head_pos := Vector2(0, -10 + bob)
		draw_circle(head_pos, 7.5, Color("#f1d2b6"))
		draw_circle(head_pos, 7.5, Color(0, 0, 0, 0.55), false, 1.2)

		if role == WorldState.Role.GOBERNANTE:
			draw_rect(Rect2(head_pos + Vector2(-6, -10), Vector2(12, 4)), Color.GOLD)
		elif role == WorldState.Role.PROFETA:
			draw_line(Vector2(12, 10), Vector2(12, -16 + bob), Color("#9d4edd"), 2.5)
			draw_circle(Vector2(12, -17 + bob), 3.5, Color("#e0aaff"))
		elif role == WorldState.Role.ANOMALIA:
			draw_line(head_pos + Vector2(-4, -5), head_pos + Vector2(-9, -13), Color("#e63946"), 2.5)
			draw_line(head_pos + Vector2(4, -5), head_pos + Vector2(9, -13), Color("#e63946"), 2.5)
		else:
			draw_line(Vector2(10, 4 + bob), Vector2(17, -9 + bob), Color("#dee2e6"), 2.5)

		var ratio := float(hp) / float(max_hp)
		draw_rect(Rect2(Vector2(-18, -28 + bob), Vector2(36, 5)), Color(0.1, 0.1, 0.1, 0.85))
		draw_rect(Rect2(Vector2(-17, -27 + bob), Vector2(34 * ratio, 3)), Color("#38b000"))

	var tag := "%s Nv.%d (%s)" % [player_name, level, WorldState.role_to_string(role)]
	draw_string(ThemeDB.fallback_font, Vector2(-56, -34 + bob), tag, HORIZONTAL_ALIGNMENT_CENTER, 112, 11, Color("#f8f9fa"))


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
