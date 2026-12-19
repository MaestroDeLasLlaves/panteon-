class_name VehicleInteraction
extends Node
## Interacción con el vehículo: raycast [E] sobre puertas/capó/maletero, [F] entrar/salir,
## equipo del maletero ([G] sacar conos/baliza V-16, [T] recoger).

var player: PlayerOfficer
var looked_vehicle: PatrolVehicle = null
var looked_part := ""


func _ready() -> void:
	player = get_parent() as PlayerOfficer


func _tsm() -> Node:
	return get_tree().get_first_node_in_group("traffic_stop_manager")


func _physics_process(_delta: float) -> void:
	if player == null or GameState.ui_open > 0 or player.busy:
		return
	if player.vehicle != null:
		GameState.set_prompt("[F] Salir del vehículo")
		if Input.is_action_just_pressed("enter_exit"):
			player.try_exit()
		return
	_scan()
	var near := player.nearest_patrol(5.0)
	var tsm := _tsm()
	var contact := tsm != null and bool(tsm.get("contact_active"))
	var text := ""
	if looked_vehicle != null and looked_part != "" and not contact:
		var p := looked_part
		var verb := "Cerrar" if looked_vehicle.is_open(p) else "Abrir"
		text = "[E] %s %s" % [verb, PatrolVehicle.PART_LABELS[p]]
		if p == "Trunk" and looked_vehicle.is_open("Trunk"):
			text += "   [G] Sacar equipo (conos %d, V-16 %d)" % [looked_vehicle.equipment.cones, looked_vehicle.equipment.v16]
	if near != null:
		text += ("   " if text != "" else "") + "[F] Entrar al vehículo"
	var placed := _nearest_placed(3.5)
	if placed != null:
		text += ("   " if text != "" else "") + "[T] Recoger %s" % placed.get_meta("kind_label")
	if text != "" or not contact:
		GameState.set_prompt(text)
	if Input.is_action_just_pressed("interact") and not contact and looked_vehicle != null and looked_part != "":
		looked_vehicle.toggle_part(looked_part)
	if Input.is_action_just_pressed("enter_exit") and near != null:
		player.try_enter(near)
	if Input.is_action_just_pressed("equipment") and near != null and near.is_open("Trunk"):
		_place_equipment(near)
	if Input.is_action_just_pressed("pickup") and placed != null:
		_pick_up(placed, near)


func _scan() -> void:
	looked_vehicle = null
	looked_part = ""
	var from := player.cam.global_position
	var to := from - player.cam.global_transform.basis.z * 4.6
	var q := PhysicsRayQueryParameters3D.create(from, to, 2)
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var v := hit.collider as PatrolVehicle
	if v == null:
		return
	looked_vehicle = v
	looked_part = v.nearest_part(hit.position)


func _place_equipment(v: PatrolVehicle) -> void:
	var kind := ""
	if v.equipment.cones > 0:
		kind = "cones"
	elif v.equipment.v16 > 0:
		kind = "v16"
	else:
		GameState.say("No queda equipo en el maletero", UIKit.WARN)
		return
	v.take_equipment(kind)
	var fwd := -Basis(Vector3.UP, player.yaw).z
	var pos := player.global_position + fwd * 2.2
	pos.y = 0.0
	var item := make_item(kind)
	item.position = pos
	player.get_parent().add_child(item)
	GameState.say("%s colocado (%d conos / %d V-16 restantes)" % ["Cono" if kind == "cones" else "Baliza V-16", v.equipment.cones, v.equipment.v16], UIKit.MUTED)


func _nearest_placed(max_d: float) -> Node3D:
	var best: Node3D = null
	var bd := max_d
	for n in get_tree().get_nodes_in_group("placed_equipment"):
		var d := (n as Node3D).global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = n as Node3D
	return best


func _pick_up(item: Node3D, v: PatrolVehicle) -> void:
	var target := v if v != null else player.nearest_patrol(60.0)
	if target != null:
		target.return_equipment(String(item.get_meta("kind")))
	item.queue_free()
	GameState.say("Equipo recogido", UIKit.MUTED)


static func make_item(kind: String) -> Node3D:
	var n := Node3D.new()
	n.add_to_group("placed_equipment")
	n.set_meta("kind", kind)
	n.set_meta("kind_label", "cono" if kind == "cones" else "baliza V-16")
	var path := "res://assets/models/Prop_Cone.glb" if kind == "cones" else "res://assets/models/Prop_V16.glb"
	var model := (load(path) as PackedScene).instantiate() as Node3D
	if kind == "cones":
		model.scale = Vector3.ONE * 1.5  # cono de via de unos 70 cm
	n.add_child(model)
	return n
