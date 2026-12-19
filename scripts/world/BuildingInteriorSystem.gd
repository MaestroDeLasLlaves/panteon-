class_name BuildingInteriorSystem
extends Node
## Interiores bajo demanda: se generan por semilla al abrir o romper una puerta/ventana, se
## descargan al cerrar y salir, y el estado de cada building_id se guarda en disco.

var player: PlayerOfficer
var buildings := {}   # id -> Building
var state := {}       # id -> {door, windows:{i:[open,broken]}, unlocked, searched:{n:true}}
var path := ""
var _dirty := false
var _save_t := 0.0


func _ready() -> void:
	add_to_group("interiors")
	process_physics_priority = 10  # después de la interacción con el coche (que limpia el aviso)


func setup(cache_dir: String) -> void:
	path = cache_dir + "/interiors.json"
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			state = d


func save() -> void:
	if not _dirty or path == "":
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(state))
		_dirty = false


func _exit_tree() -> void:
	save()


func create_building(parent: Node3D, d: Dictionary) -> Building:
	var b := Building.new()
	b.setup(d)
	b.roof_color = d.get("roof", Color("#a8502f"))
	parent.add_child(b)
	PropFactory.label(b, String(d.get("text", "")), Vector3(0, minf(b.dims.y - 0.35, 3.9), b.dims.z * 0.5 + 0.06), 0.0, 0.007)
	buildings[b.id] = b
	b.tree_exiting.connect(func():
		if buildings.get(b.id) == b:
			buildings.erase(b.id))
	var s: Dictionary = state.get(b.id, {})
	if not s.is_empty():
		if s.get("unlocked", false):
			b.door_locked = false
		if s.get("door", false):
			b.set_door(true, true)
		var wins: Dictionary = s.get("windows", {})
		for k in wins:
			if int(k) < b.windows.size():
				b.set_window(int(k), bool(wins[k][0]), bool(wins[k][1]))
		if not b.closed():
			load_interior(b)
	return b


func _record(b: Building) -> void:
	var s: Dictionary = state.get(b.id, {})
	s.door = b.door_open
	s.unlocked = not b.door_locked
	var wins := {}
	for i in b.windows.size():
		if b.windows[i].open or b.windows[i].broken:
			wins[str(i)] = [b.windows[i].open, b.windows[i].broken]
	s.windows = wins
	state[b.id] = s
	_dirty = true


func _physics_process(delta: float) -> void:
	_save_t += delta
	if _save_t > 4.0:
		_save_t = 0.0
		save()
	if player == null or player.vehicle != null or player.busy or GameState.ui_open > 0:
		return
	var here := player.global_position
	var best: Building = null
	var best_d := 2.2
	var best_win := -1
	for b: Building in buildings.values():
		var d_b := here.distance_to(b.global_position)
		if b.interior != null and (d_b > 70.0 or (b.closed() and d_b > maxf(b.dims.x, b.dims.z) * 0.5 + 6.0)):
			unload_interior(b)
		if d_b > maxf(b.dims.x, b.dims.z) + 4.0:
			continue
		var dd := _flat(here, b.to_global(b.door_point))
		if dd < best_d:
			best_d = dd
			best = b
			best_win = -1
		for i in b.windows.size():
			# la ventana de la planta en la que está el agente, no la de arriba o abajo
			var wd := _flat(here + Vector3(0, 1.6, 0), b.to_global(b.windows[i].pos), 1.55)
			if wd < best_d - 0.5:
				best_d = wd + 0.5
				best = b
				best_win = i
		if b.interior != null:
			var cab := b.interior.get_node_or_null("Cabinet") as Node3D
			if cab != null and _flat(here, cab.global_position) < 1.4:
				_cabinet(b, cab)
				return
	if best == null:
		return
	var baton := player.weapons != null and player.weapons.is_armed() and String(player.weapons.current_weapon().get("id", "")) == "baton"
	var pressed := Input.is_action_just_pressed("interact")
	if best_win < 0:
		if best.door_open:
			GameState.set_prompt("[E] Cerrar la puerta")
			if pressed:
				best.set_door(false)
				_record(best)
		elif best.door_locked:
			GameState.set_prompt("[E] Forzar la puerta" if baton else "Puerta cerrada con llave (saca la defensa [3] para forzarla)")
			if pressed and baton:
				best.door_locked = false
				_open_door(best)
				GameState.say("Puerta forzada. Queda registrado en el atestado.", UIKit.WARN)
		else:
			GameState.set_prompt("[E] Abrir la puerta")
			if pressed:
				_open_door(best)
		return
	var w: Dictionary = best.windows[best_win]
	if w.broken:
		GameState.set_prompt("[E] Reparar la ventana")
		if pressed:
			best.set_window(best_win, false, false)
			_record(best)
	elif baton:
		GameState.set_prompt("[E] Romper el cristal")
		if pressed:
			best.shatter(best_win)
			load_interior(best)
			best.set_window(best_win, false, true)
			_record(best)
	else:
		GameState.set_prompt("[E] Cerrar la ventana" if w.open else "[E] Abrir la ventana")
		if pressed:
			if not w.open:
				load_interior(best)
			best.set_window(best_win, not w.open, false)
			_record(best)


func _open_door(b: Building) -> void:
	load_interior(b)
	b.set_door(true)
	_record(b)


func _cabinet(b: Building, cab: Node3D) -> void:
	var s: Dictionary = state.get(b.id, {})
	if s.get("searched", false):
		GameState.set_prompt("Armario ya registrado")
		return
	GameState.set_prompt("[E] Registrar el armario")
	if Input.is_action_just_pressed("interact"):
		var rng := RandomNumberGenerator.new()
		rng.seed = b.seed_ + 99
		var finds := ["Sin nada de interés.", "Documentación a nombre del residente.", "Un sobre con dinero en efectivo.", "Una navaja de grandes dimensiones.", "Herramientas sin factura.", "Medicación y recibos."]
		GameState.say("Registro: " + finds[rng.randi() % finds.size()], UIKit.WARN)
		s.searched = true
		state[b.id] = s
		_dirty = true
		(cab.get_node("Door") as Node3D).rotation.y = -1.9


func _flat(a: Vector3, b: Vector3, height: float = 3.0) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length() if absf(a.y - b.y) < height else 1.0e6


func unload_interior(b: Building) -> void:
	if b.interior != null:
		b.interior.queue_free()
		b.interior = null


## Genera el interior de forma determinista: la misma semilla da siempre la misma casa.
func load_interior(b: Building) -> void:
	if b.interior != null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = b.seed_
	var root := Node3D.new()
	root.name = "Interior"
	root.position.y = 0.085
	b.add_child(root)
	b.interior = root
	var w := b.dims.x - Building.WALL * 2.0
	var d := b.dims.z - Building.WALL * 2.0
	if b.kind == "block":
		InteriorFurniture.stairwell(root, w, d, roundi(b.dims.y / 3.1), rng)
		return
	InteriorFurniture.furnish(root, b.kind, w, d, b.dims.y, rng)
	if b.kind == "house" and rng.randf() < 0.55:
		var npc := CharacterModel.npc({"sex": "F" if rng.randf() < 0.5 else "M"})
		npc.position = Vector3(rng.randf_range(-w * 0.2, w * 0.2), 0.0, rng.randf_range(-d * 0.15, d * 0.15))
		npc.rotation.y = rng.randf_range(2.4, 3.9)
		root.add_child(npc)
		npc.anim.play("Idle")
