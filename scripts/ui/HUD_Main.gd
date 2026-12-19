class_name HUDMain
extends CanvasLayer
## HUD táctico anclado a las esquinas: estado de servicio en fichas, aviso activo, avisos emergentes,
## tecla de interacción, minimapa redondo, velocímetro con arco y panel de luces y sirena.

var player: PlayerOfficer
var patrol: PatrolVehicle
var world: WorldBuilder
var callouts: CalloutManager

var _chips := {}
var _speed: Label
var _gear: Label
var _gauge: Control
var _kmh := 0.0
var _els_boxes: Array[ColorRect] = []
var _els_text: Label
var _tone: Label
var _prompt: Label
var _prompt_panel: PanelContainer
var _notice: Label
var _notice_panel: PanelContainer
var _notice_t := 0.0
var _callout_title: Label
var _callout_obj: Label
var _callout_dist: Label
var _minimap: MiniMap
var _els_panel: PanelContainer
var _speed_panel: PanelContainer
var _els_pulse := 0.0
var _queue: Array = []


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_status(root)
	_build_callout(root)
	_build_messages(root)
	_build_minimap(root)
	_build_vehicle(root)
	GameState.notify.connect(_on_notify)
	GameState.prompt_changed.connect(_set_prompt)


## Ancla un control a una esquina o borde y lo hace crecer hacia dentro de la pantalla.
func _pin(c: Control, ax: float, ay: float, offset: Vector2) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.grow_horizontal = Control.GROW_DIRECTION_END if ax == 0.0 else (Control.GROW_DIRECTION_BEGIN if ax == 1.0 else Control.GROW_DIRECTION_BOTH)
	c.grow_vertical = Control.GROW_DIRECTION_END if ay == 0.0 else Control.GROW_DIRECTION_BEGIN
	c.offset_left = offset.x
	c.offset_right = offset.x
	c.offset_top = offset.y
	c.offset_bottom = offset.y
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_status(root: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	root.add_child(row)
	_pin(row, 0.0, 0.0, Vector2(16, 14))
	for key: Array in [["corp", ""], ["clock", "HORA"], ["services", "SERVICIOS"], ["arrests", "DETENIDOS"], ["fines", "MULTAS"], ["score", "PUNTOS"]]:
		var chip := UIKit.panel(UIKit.BG, Color(1, 1, 1, 0.08))
		row.add_child(chip)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", -3)
		chip.add_child(box)
		if key[1] != "":
			box.add_child(UIKit.label(key[1], 9, UIKit.MUTED))
		var value := UIKit.label("", 15 if key[1] != "" else 17)
		box.add_child(value)
		_chips[key[0]] = value
		if key[0] == "corp":
			value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			value.size_flags_vertical = Control.SIZE_EXPAND_FILL


func _build_callout(root: Control) -> void:
	var card := UIKit.accent_panel(UIKit.WARN)
	card.custom_minimum_size = Vector2(300, 0)
	root.add_child(card)
	_pin(card, 1.0, 0.0, Vector2(-16, 14))
	var box := VBoxContainer.new()
	card.add_child(box)
	_callout_title = UIKit.label("Patrulla libre", 16, UIKit.WARN)
	_callout_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_callout_title.custom_minimum_size = Vector2(276, 0)
	box.add_child(_callout_title)
	_callout_obj = UIKit.label("", 13)
	_callout_obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_callout_obj.custom_minimum_size = Vector2(276, 0)
	box.add_child(_callout_obj)
	_callout_dist = UIKit.label("", 14, UIKit.OK)
	box.add_child(_callout_dist)


func _build_messages(root: Control) -> void:
	_notice_panel = UIKit.accent_panel(UIKit.BORDER)
	_notice_panel.visible = false
	root.add_child(_notice_panel)
	_pin(_notice_panel, 0.5, 0.0, Vector2(0, 78))
	_notice = UIKit.label("", 17)
	_notice.custom_minimum_size = Vector2(540, 0)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_panel.add_child(_notice)
	_prompt_panel = UIKit.panel(Color(0.03, 0.05, 0.08, 0.78), Color(1, 1, 1, 0.14))
	_prompt_panel.visible = false
	root.add_child(_prompt_panel)
	_pin(_prompt_panel, 0.5, 1.0, Vector2(0, -92))
	_prompt = UIKit.label("", 17)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt)


func _build_minimap(root: Control) -> void:
	# el padre dibuja un círculo y recorta con él al mapa
	var mask := Control.new()
	mask.custom_minimum_size = Vector2(220, 220)
	mask.size = Vector2(220, 220)
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.draw.connect(func(): mask.draw_circle(Vector2(110, 110), 108.0, Color.WHITE))
	root.add_child(mask)
	_pin(mask, 0.0, 1.0, Vector2(18, -18))
	mask.offset_top = -238
	mask.offset_right = 238
	_minimap = MiniMap.new()
	mask.add_child(_minimap)
	var ring := Control.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.draw.connect(func():
		ring.draw_arc(Vector2(110, 110), 108.0, 0.0, TAU, 96, Color(0, 0, 0, 0.55), 6.0, true)
		ring.draw_arc(Vector2(110, 110), 108.0, 0.0, TAU, 96, UIKit.BORDER, 2.0, true))
	root.add_child(ring)
	_pin(ring, 0.0, 1.0, Vector2(18, -18))
	ring.offset_top = -238
	ring.offset_right = 238


func _build_vehicle(root: Control) -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(column)
	_pin(column, 1.0, 1.0, Vector2(-16, -16))
	_speed_panel = UIKit.panel()
	_speed_panel.custom_minimum_size = Vector2(264, 112)
	column.add_child(_speed_panel)
	_gauge = Control.new()
	_gauge.custom_minimum_size = Vector2(244, 96)
	_gauge.draw.connect(_draw_gauge)
	_speed_panel.add_child(_gauge)
	_speed = UIKit.label("0", 44, Color("#eef6ff"))
	_speed.position = Vector2(20, 30)
	_speed.size = Vector2(150, 56)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gauge.add_child(_speed)
	var unit := UIKit.label("km/h", 12, UIKit.MUTED)
	unit.position = Vector2(80, 78)
	_gauge.add_child(unit)
	_gear = UIKit.label("N", 34, UIKit.WARN)
	_gear.position = Vector2(188, 34)
	_gauge.add_child(_gear)
	_els_panel = UIKit.panel()
	_els_panel.custom_minimum_size = Vector2(264, 0)
	column.add_child(_els_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	_els_panel.add_child(box)
	box.add_child(UIKit.label("LUCES Y SIRENA", 11, UIKit.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for i in 4:
		var lamp := ColorRect.new()
		lamp.custom_minimum_size = Vector2(56, 8)
		lamp.color = Color(0.14, 0.17, 0.24)
		row.add_child(lamp)
		_els_boxes.append(lamp)
	_els_text = UIKit.label("", 14)
	box.add_child(_els_text)
	_tone = UIKit.label("", 12, UIKit.MUTED)
	box.add_child(_tone)
	box.add_child(UIKit.label("Q modo · R tono · X bocina", 10, UIKit.MUTED))


func _draw_gauge() -> void:
	var c := Vector2(95, 64)
	var from := PI * 0.86
	var to := PI * 2.14
	_gauge.draw_arc(c, 56.0, from, to, 48, Color(1, 1, 1, 0.1), 7.0, true)
	var f := clampf(_kmh / 200.0, 0.0, 1.0)
	if f > 0.005:
		var col := UIKit.BORDER.lerp(UIKit.BAD, clampf((f - 0.45) * 2.5, 0.0, 1.0))
		_gauge.draw_arc(c, 56.0, from, lerpf(from, to, f), 48, col, 7.0, true)


func setup(p: PlayerOfficer, v: PatrolVehicle, w: WorldBuilder, c: CalloutManager) -> void:
	player = p
	patrol = v
	world = w
	callouts = c
	_minimap.world = w
	_minimap.player = p
	_minimap.callouts = c


func _set_prompt(text: String) -> void:
	_prompt.text = text
	_prompt_panel.visible = text != ""
	_prompt_panel.reset_size()


func _on_notify(text: String, color: Color) -> void:
	_queue.append([text, color])


func _process(delta: float) -> void:
	if player == null:
		return
	_chips.corp.text = GameState.CORP_NAMES[GameState.corp]
	_chips.fines.text = "%d €" % GameState.fines_total
	_chips.arrests.text = str(GameState.arrests)
	_chips.services.text = str(GameState.services_done)
	_chips.score.text = str(GameState.score)
	var clock := get_tree().get_first_node_in_group("traffic_director")
	_chips.clock.text = clock.clock_text() if clock != null else "--:--"
	if _notice_t > 0.0:
		_notice_t -= delta
		_notice_panel.modulate.a = clampf(_notice_t * 1.5, 0.0, 1.0)
		_notice_panel.visible = _notice_t > 0.0
	elif _queue.size() > 0:
		var n: Array = _queue.pop_front()
		_notice.text = n[0]
		_notice.add_theme_color_override("font_color", n[1])
		_notice_panel.visible = true
		_notice_panel.reset_size()
		_notice_t = 4.5
	# velocímetro / marcha
	var car := player.vehicle
	_speed_panel.visible = car != null
	if car != null:
		_kmh = car.speed_kmh()
		_speed.text = str(int(_kmh))
		var f := car.forward_speed()
		_gear.text = "R" if f < -0.5 else ("N" if _kmh < 1.0 else "D%d" % clampi(1 + int(_kmh / 28.0), 1, 5))
		_gauge.queue_redraw()
	# panel ELS: en el coche, o a pie mientras las luces sigan puestas
	if patrol != null and patrol.els != null:
		_els_pulse += delta
		var m := patrol.els.mode
		_els_panel.visible = car != null or m > 0
		for i in 4:
			var col := Color(0.14, 0.17, 0.24)
			if i == m:
				col = Color(0.45, 0.5, 0.6) if i == 0 else GameState.BLUE
				if i >= 2 and fmod(_els_pulse * (4.0 if i == 2 else 8.0), 2.0) >= 1.0:
					col = Color(0.0, 0.2, 0.4)
			_els_boxes[i].color = col
		_els_text.text = ELSController.MODE_NAMES[m]
		_tone.text = "Sirena: %s" % (patrol.els.tone_name() if m == 3 else "apagada")
	# aviso activo
	if callouts != null:
		var busy := not callouts.active.is_empty()
		_callout_obj.visible = busy
		_callout_dist.visible = busy
		if busy:
			var a: Dictionary = callouts.active
			_callout_title.text = a.title
			_callout_obj.text = a.objective
			_callout_dist.text = "Distancia: %d m" % int(player.global_position.distance_to(a.pos))
		else:
			_callout_title.text = "Patrulla libre · sin avisos"
