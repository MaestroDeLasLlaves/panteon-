extends Node3D
## Recurso recolectable o estructura construida en 3D cel-shaded estilo Spirit Tracks.

const TOON_3D := preload("res://world/ToonAssets3D.gd")

var kind: String = "arbol"
var max_hp: int = 30
var hp: int = 30
var yield_type: String = "madera"
var yield_amount: int = 3
var xp_reward: int = 8

var _hit_flash: float = 0.0
var _anim_t: float = 0.0
var _turret_cd: float = 0.0
var _heal_cd: float = 0.0
var _collider_body: StaticBody3D = null
var _visual_root: Node3D = null
var _flame_mesh: MeshInstance3D = null
var _fire_light: OmniLight3D = null
var _sway_angle: float = 0.0
var _sway_vel: float = 0.0
var _rustle_cd: float = 0.0


func setup(resource_kind: String) -> void:
	kind = resource_kind
	match kind:
		"arbol", "pino", "pino_nevado", "manglar", "cipres", "arbol_seco":
			max_hp = 30
			yield_type = "madera"
			yield_amount = 3
			xp_reward = 6
		"roca":
			max_hp = 45
			yield_type = "piedra"
			yield_amount = 3
			xp_reward = 8
		"oro":
			max_hp = 55
			yield_type = "oro"
			yield_amount = 4
			xp_reward = 14
		"bayas":
			max_hp = 15
			yield_type = "comida"
			yield_amount = 2
			xp_reward = 5
		"altar":
			max_hp = 120
			yield_type = "esencia"
			yield_amount = 2
			xp_reward = 20
		"fogata":
			max_hp = 50
			yield_type = "madera"
			yield_amount = 1
		"muro":
			max_hp = 160
			yield_type = "piedra"
			yield_amount = 2
		"torreta":
			max_hp = 90
			yield_type = "piedra"
			yield_amount = 2
	hp = max_hp
	_rebuild_visual_and_collider()


func _rebuild_visual_and_collider() -> void:
	if _visual_root:
		_visual_root.queue_free()
	if _collider_body:
		_collider_body.queue_free()
		_collider_body = null

	_visual_root = Node3D.new()
	add_child(_visual_root)

	_flame_mesh = null
	_fire_light = null

	match kind:
		"arbol":
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.14, 0.22, 1.0, 8), TOON_3D.mat("tree_trunk", Color("#6b4423"), 0.88), Vector3(0, 0.50, 0))
			TOON_3D._add_part(_visual_root, TOON_3D._sphere_mesh(0.76, 1.05), TOON_3D.mat("tree_oak", Color("#479a44"), 0.85), Vector3(0, 1.32, 0))
			TOON_3D._add_part(_visual_root, TOON_3D._sphere_mesh(0.54, 0.72), TOON_3D.mat("tree_oak_hi", Color("#5cb852"), 0.85), Vector3(0.24, 1.65, 0.16))
		"pino":
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.12, 0.20, 0.9, 8), TOON_3D.mat("tree_trunk", Color("#6b4423"), 0.88), Vector3(0, 0.45, 0))
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.04, 0.76, 1.1, 8), TOON_3D.mat("tree_pine", Color("#2d6a4f"), 0.86), Vector3(0, 1.15, 0))
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.02, 0.56, 0.95, 8), TOON_3D.mat("tree_pine2", Color("#3b825e"), 0.86), Vector3(0, 1.75, 0))
		"pino_nevado":
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.12, 0.20, 0.9, 8), TOON_3D.mat("tree_trunk", Color("#6b4423"), 0.88), Vector3(0, 0.45, 0))
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.04, 0.76, 1.1, 8), TOON_3D.mat("tree_pine", Color("#2d6a4f"), 0.86), Vector3(0, 1.15, 0))
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.02, 0.58, 0.95, 8), TOON_3D.mat("tree_snow", Color("#ebf5fb"), 0.82), Vector3(0, 1.75, 0))
		"manglar":
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.16, 0.28, 1.0, 8), TOON_3D.mat("tree_swamp_bark", Color("#4e4235"), 0.90), Vector3(0, 0.50, 0))
			TOON_3D._add_part(_visual_root, TOON_3D._sphere_mesh(0.74, 0.88), TOON_3D.mat("tree_manglar", Color("#386641"), 0.88), Vector3(0, 1.25, 0))
		"cipres":
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.10, 0.18, 0.7, 8), TOON_3D.mat("tree_trunk", Color("#6b4423"), 0.88), Vector3(0, 0.35, 0))
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.18, 0.42, 1.9, 8), TOON_3D.mat("tree_cypress", Color("#2b5841"), 0.86), Vector3(0, 1.45, 0))
		"arbol_seco":
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.10, 0.20, 1.35, 7), TOON_3D.mat("tree_dry", Color("#7f6750"), 0.90), Vector3(0, 0.67, 0))
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.05, 0.09, 0.65, 6), TOON_3D.mat("tree_dry", Color("#7f6750"), 0.90), Vector3(0.24, 1.15, 0), Vector3(0, 0, -45))
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.05, 0.09, 0.55, 6), TOON_3D.mat("tree_dry", Color("#7f6750"), 0.90), Vector3(-0.22, 1.28, 0.1), Vector3(15, 0, 40))
		"roca":
			var rock := TOON_3D.build_boulder(false, 0.95)
			_visual_root.add_child(rock)
		"oro":
			var brock := TOON_3D.build_boulder(false, 0.95)
			_visual_root.add_child(brock)
			var m_gold := TOON_3D.mat("ore_gold", Color("#ffd166"), 0.28, 0.75)
			TOON_3D._add_part(_visual_root, TOON_3D._box_mesh(Vector3(0.24, 0.24, 0.24)), m_gold, Vector3(0.22, 0.48, 0.18), Vector3(20, 35, 15))
			TOON_3D._add_part(_visual_root, TOON_3D._box_mesh(Vector3(0.18, 0.18, 0.18)), m_gold, Vector3(-0.20, 0.36, 0.26), Vector3(-15, 12, 30))
		"bayas":
			TOON_3D._add_part(_visual_root, TOON_3D._sphere_mesh(0.45, 0.60), TOON_3D.mat("bush_leaf", Color("#4e9f3d"), 0.88), Vector3(0, 0.28, 0))
			var m_ber := TOON_3D.mat("bush_berry", Color("#e63946"), 0.5, 0.15)
			for bpos in [Vector3(0.22, 0.36, 0.28), Vector3(-0.20, 0.42, 0.24), Vector3(0.05, 0.48, -0.25)]:
				TOON_3D._add_part(_visual_root, TOON_3D._sphere_mesh(0.09, 0.10), m_ber, bpos, Vector3.ZERO, false)
		"altar":
			TOON_3D._add_part(_visual_root, TOON_3D._box_mesh(Vector3(0.92, 0.65, 0.92)), TOON_3D.mat("altar_stone", Color("#7c878e"), 0.86), Vector3(0, 0.32, 0))
			var orb := TOON_3D._add_part(_visual_root, TOON_3D._sphere_mesh(0.22, 0.32), TOON_3D.mat("altar_orb", Color("#c77dff"), 0.2, 1.4), Vector3(0, 0.92, 0), Vector3.ZERO, false)
			_flame_mesh = orb
			_fire_light = OmniLight3D.new()
			_fire_light.light_color = Color("#d7a1ff")
			_fire_light.light_energy = 1.4
			_fire_light.omni_range = 4.5
			_fire_light.position = Vector3(0, 1.0, 0)
			_visual_root.add_child(_fire_light)
		"fogata":
			var m_log := TOON_3D.mat("tree_trunk", Color("#6b4423"), 0.88)
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.10, 0.10, 0.72, 6), m_log, Vector3(0, 0.08, 0), Vector3(0, 35, 90))
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.10, 0.10, 0.72, 6), m_log, Vector3(0, 0.08, 0), Vector3(0, -35, 90))
			_flame_mesh = TOON_3D._add_part(_visual_root, TOON_3D._prism_mesh(Vector3(0.32, 0.56, 0.32)), TOON_3D.mat("fire_flame", Color("#ff9f1c"), 0.2, 2.2), Vector3(0, 0.32, 0), Vector3.ZERO, false)
			_fire_light = OmniLight3D.new()
			_fire_light.light_color = Color("#ffae42")
			_fire_light.light_energy = 2.0
			_fire_light.omni_range = 5.5
			_fire_light.position = Vector3(0, 0.65, 0)
			_visual_root.add_child(_fire_light)
		"muro":
			TOON_3D._add_part(_visual_root, TOON_3D._box_mesh(Vector3(0.95, 1.05, 0.95)), TOON_3D.mat("wall_wood", Color("#9c6644"), 0.86), Vector3(0, 0.52, 0))
			TOON_3D._add_part(_visual_root, TOON_3D._box_mesh(Vector3(1.02, 0.16, 1.02)), TOON_3D.mat("wall_stone", Color("#7d8597"), 0.88), Vector3(0, 1.02, 0))
		"torreta":
			TOON_3D._add_part(_visual_root, TOON_3D._cyl_mesh(0.36, 0.44, 1.1, 8), TOON_3D.mat("turret_base", Color("#6c757d"), 0.85), Vector3(0, 0.55, 0))
			_flame_mesh = TOON_3D._add_part(_visual_root, TOON_3D._sphere_mesh(0.24, 0.32), TOON_3D.mat("turret_gem", Color("#ffb703"), 0.25, 1.5), Vector3(0, 1.28, 0), Vector3.ZERO, false)

	if kind == "bayas":
		return

	_collider_body = StaticBody3D.new()
	_collider_body.collision_layer = 1
	_collider_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	if kind in ["arbol", "pino", "pino_nevado", "manglar", "cipres", "arbol_seco", "fogata"]:
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.28
		cyl.height = 1.4
		cs.shape = cyl
		cs.position = Vector3(0, 0.7, 0)
	elif kind in ["roca", "oro"]:
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.46
		cyl.height = 1.2
		cs.shape = cyl
		cs.position = Vector3(0, 0.6, 0)
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(0.95, 1.4, 0.95)
		cs.shape = box
		cs.position = Vector3(0, 0.7, 0)
	_collider_body.add_child(cs)
	add_child(_collider_body)


func trigger_rustle(dir_x: float = 1.0) -> void:
	_sway_vel += (1.0 if dir_x >= 0.0 else -1.0) * 1.9


func _process_foliage(delta: float) -> void:
	if _rustle_cd > 0.0:
		_rustle_cd -= delta

	if absf(_sway_angle) > 0.001 or absf(_sway_vel) > 0.001:
		var spring := -38.0 * _sway_angle - 6.5 * _sway_vel
		_sway_vel += spring * delta
		_sway_angle = clampf(_sway_angle + _sway_vel * delta, -0.22, 0.22)
		if _visual_root:
			_visual_root.rotation.z = _sway_angle
	elif _visual_root and absf(_visual_root.rotation.z) > 0.001:
		_visual_root.rotation.z = 0.0


func _process(delta: float) -> void:
	_anim_t += delta
	if _hit_flash > 0.0:
		_hit_flash -= delta
		if _visual_root:
			var sc := 1.0 + sin(_hit_flash * 40.0) * 0.08
			_visual_root.scale = Vector3(sc, 1.0 / sc, sc)
	elif _visual_root and _visual_root.scale != Vector3.ONE:
		_visual_root.scale = Vector3.ONE

	if kind == "fogata":
		_heal_cd += delta
		if _flame_mesh:
			_flame_mesh.rotation.y += delta * 4.5
			var s := 1.0 + sin(_anim_t * 14.0) * 0.16
			_flame_mesh.scale = Vector3(s, 1.0 + sin(_anim_t * 11.0) * 0.22, s)
		if _fire_light:
			_fire_light.light_energy = 1.85 + sin(_anim_t * 13.0) * 0.35
		if _heal_cd >= 1.5:
			_heal_cd = 0.0
			_heal_nearby_players()
	elif kind == "torreta":
		_turret_cd -= delta
		if _turret_cd <= 0.0:
			_try_turret_shot()
	elif kind == "altar" and _flame_mesh:
		_flame_mesh.position.y = 0.92 + sin(_anim_t * 3.0) * 0.10

	_process_foliage(delta)


func _heal_nearby_players() -> void:
	var map := _get_world_map()
	if map == null:
		return
	var players_node := map.get_node_or_null("Players")
	if players_node == null:
		return
	for p in players_node.get_children():
		var p_node := p as Node3D
		if p_node and p_node.get("role") != WorldState.Role.DIOS and p_node.global_position.distance_to(global_position) < 3.2:
			if p_node.has_method("apply_heal"):
				p_node.apply_heal(4)


func _try_turret_shot() -> void:
	var map := _get_world_map()
	if map == null:
		return
	var mobs_node := map.get_node_or_null("Mobs")
	if mobs_node == null:
		return
	var nearest: Node3D = null
	var best_d := 7.0
	for m in mobs_node.get_children():
		var m_node := m as Node3D
		if m_node == null:
			continue
		var d: float = m_node.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			nearest = m_node
	if nearest and nearest.has_method("take_damage"):
		_turret_cd = 1.1
		var kb := (nearest.global_position - global_position)
		kb.y = 0.0
		nearest.take_damage(14, kb.normalized(), null)
		WorldState.add_chronicle("[TORRETA] Disparo automatico impacto a %s." % str(nearest.get("mob_name")))


func take_hit(dmg: int, attacker: Node = null) -> bool:
	if kind in ["fogata", "muro", "torreta"]:
		return false
	hp -= dmg
	_hit_flash = 0.18
	trigger_rustle(1.0)
	if hp <= 0:
		if attacker and attacker.has_method("gain_resource"):
			attacker.gain_resource(yield_type, yield_amount)
			attacker.gain_xp(xp_reward)
		if kind == "altar":
			WorldState.modify_attitudes(8, 0, -4)
			WorldState.add_chronicle("[ALTAR] Un altar antiguo fue canalizado (+%d esencia)." % yield_amount)
		queue_free()
		return true
	return false


func interact(player: Node) -> bool:
	if kind == "altar":
		if player.has_method("gain_resource"):
			player.gain_resource("esencia", 1)
			player.gain_xp(10)
		WorldState.modify_attitudes(6, 0, -2)
		WorldState.add_chronicle("[REZO EN ALTAR] %s activo un altar (+Fe)." % str(player.get("player_name")))
		queue_free()
		return true
	elif kind == "bayas":
		if player.has_method("gain_resource"):
			player.gain_resource("comida", 2)
			player.gain_xp(4)
		queue_free()
		return true
	return false


func _get_world_map() -> Node:
	var n := get_parent()
	while n != null:
		if n.name == "WorldMap":
			return n
		n = n.get_parent()
	return null
