class_name ZoneSystem
extends CanvasLayer
## Ficha de la zona al entrar (nombre, población, delitos, historia) y ferry a las islas remotas.

var world: WorldBuilder
var player: PlayerOfficer
var patrol: PatrolVehicle

var _panel: PanelContainer
var _title: Label
var _body: Label
var _last := ""
var _t := 0.0
var _show := 0.0
var _port := Vector3.ZERO


func setup(w: WorldBuilder, p: PlayerOfficer, v: PatrolVehicle) -> void:
	world = w
	player = p
	patrol = v
	layer = 3
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.offset_top = 132.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.11, 0.86)
	style.border_color = UIKit.BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	_panel.add_child(box)
	_title = UIKit.label("", 22, UIKit.WARN)
	box.add_child(_title)
	_body = UIKit.label("", 14, Color.WHITE)
	box.add_child(_body)
	_panel.visible = false
	add_child(_panel)


func _process(delta: float) -> void:
	if world == null or world.chunks == null:
		return
	_show -= delta
	_panel.visible = _show > 0.0 and GameState.ui_open == 0
	_ferry()
	_t -= delta
	if _t > 0.0:
		return
	_t = 1.0
	var zone := world.chunks.settlements.zone_at(player.global_position)
	if zone.title != _last:
		_last = zone.title
		_title.text = "%s  —  %s" % [zone.title, zone.kind]
		# solo lo esencial en pantalla; la ficha completa está en la tablet (MDT)
		_body.text = "\n".join(SettlementDirector.card_text(zone).split("\n").slice(0, 2))
		_show = 5.0


## Puerto de la ciudad de origen y muelle de cada isla remota.
func _home_port() -> Vector3:
	if _port != Vector3.ZERO:
		return _port
	for s in world.chunks.gen.sites:
		if s.type == "puerto_deportivo":
			_port = s.pos
	return _port


func _ferry() -> void:
	var here := player.global_position
	var dir := world.chunks.settlements
	var port := _home_port()
	var island := dir.info(dir.role_cell("remote"))
	var near := dir.info(SettlementDirector.cell_of(here.x, here.z))
	var dest := Vector3.ZERO
	var name_ := ""
	if port != Vector3.ZERO and Vector2(here.x - port.x, here.z - port.z).length() < 30.0:
		dest = _pier_of(island)
		name_ = "a " + String(island.name)
	elif near.remote and Vector2(here.x - near.pos.x, here.z - _pier_of(near).z).length() < 45.0:
		dest = port
		name_ = "al puerto de San Lorenzo"
	if name_ == "" or GameState.ui_open != 0:
		return
	GameState.set_prompt("[E] Tomar el ferry %s" % name_)
	if Input.is_action_just_pressed("interact"):
		_travel(dest)
		GameState.say("El ferry ha atracado.", UIKit.OK)


func _pier_of(d: Dictionary) -> Vector3:
	var p: Vector3 = d.pos
	return Vector3(p.x, 0.2, p.z + maxf(d.radius, 70.0) + 90.0)


func _travel(dest: Vector3) -> void:
	var with_car := patrol != null and patrol.global_position.distance_to(player.global_position) < 40.0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			world.chunks.load_now(ChunkManager.key_of(dest) + Vector2i(dx, dz))
	var y := maxf(dest.y, world.chunks.gen.height(dest.x, dest.z))
	if player.vehicle == null:
		player.global_position = Vector3(dest.x, y + 0.8, dest.z)
		player.velocity = Vector3.ZERO
	if with_car or player.vehicle != null:
		var at := Vector3(dest.x + 6.0, 0, dest.z - 45.0)
		at.y = world.chunks.gen.height(at.x, at.z) + 0.6
		patrol.linear_velocity = Vector3.ZERO
		patrol.angular_velocity = Vector3.ZERO
		patrol.global_position = at
