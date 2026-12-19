class_name MDTSystem
extends CanvasLayer
## Terminal móvil de datos (tablet policial, tecla Tab):
## DGT (matrículas), DNI (personas) y Sala 091 / 062 (avisos, GPS y apoyos).

var callouts: CalloutManager
var traffic_stop: TrafficStopManager
var player: PlayerOfficer

var _root: Control
var _plate_in: LineEdit
var _dni_in: LineEdit
var _dgt_out: RichTextLabel
var _zone_out: RichTextLabel
var _dni_out: RichTextLabel
var _sala_list: VBoxContainer
var _sala_out: RichTextLabel
var _open := false


func _ready() -> void:
	layer = 22
	_build()
	_root.visible = false


func setup(c: CalloutManager, t: TrafficStopManager, p: PlayerOfficer) -> void:
	callouts = c
	traffic_stop = t
	player = p


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var pan := UIKit.panel(Color(0.03, 0.05, 0.08, 0.96), UIKit.BORDER)
	pan.position = Vector2(150, 50)
	pan.custom_minimum_size = Vector2(980, 600)
	_root.add_child(pan)
	var v := VBoxContainer.new()
	pan.add_child(v)
	var head := UIKit.label("MDT · TERMINAL MÓVIL DE DATOS   [Tab] cerrar", 20, UIKit.BORDER)
	v.add_child(head)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size = Vector2(950, 540)
	v.add_child(tabs)
	# --- DGT
	var dgt := VBoxContainer.new()
	dgt.name = "DGT · Matrículas"
	tabs.add_child(dgt)
	var r1 := HBoxContainer.new()
	dgt.add_child(r1)
	_plate_in = LineEdit.new()
	_plate_in.placeholder_text = "Matrícula (p. ej. 1234 BCD)"
	_plate_in.custom_minimum_size = Vector2(300, 0)
	_plate_in.text_submitted.connect(func(_t): _query_plate())
	r1.add_child(_plate_in)
	var b1 := UIKit.button("Consultar DGT")
	b1.pressed.connect(_query_plate)
	r1.add_child(b1)
	var b1b := UIKit.button("Última parada")
	b1b.pressed.connect(func():
		if traffic_stop != null and not traffic_stop.subject.is_empty() and traffic_stop.subject.get("vehicle", {}).has("plate"):
			_plate_in.text = traffic_stop.subject.vehicle.plate
			_query_plate())
	r1.add_child(b1b)
	_dgt_out = UIKit.rich(16)
	_dgt_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dgt.add_child(_dgt_out)
	# --- DNI
	var dni := VBoxContainer.new()
	dni.name = "DNI · Personas"
	tabs.add_child(dni)
	var r2 := HBoxContainer.new()
	dni.add_child(r2)
	_dni_in = LineEdit.new()
	_dni_in.placeholder_text = "DNI (12345678Z) o nombre y apellidos"
	_dni_in.custom_minimum_size = Vector2(360, 0)
	_dni_in.text_submitted.connect(func(_t): _query_dni())
	r2.add_child(_dni_in)
	var b2 := UIKit.button("Consultar filiación")
	b2.pressed.connect(_query_dni)
	r2.add_child(b2)
	var b2b := UIKit.button("Persona de la parada")
	b2b.pressed.connect(func():
		if traffic_stop != null and not traffic_stop.subject.is_empty():
			_dni_in.text = traffic_stop.subject.person.dni
			_query_dni())
	r2.add_child(b2b)
	_dni_out = UIKit.rich(16)
	_dni_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dni.add_child(_dni_out)
	# --- Zona
	var zn := VBoxContainer.new()
	zn.name = "Zona · Ficha"
	tabs.add_child(zn)
	_zone_out = UIKit.rich(16)
	_zone_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	zn.add_child(_zone_out)
	# --- Sala
	var sala := HBoxContainer.new()
	sala.name = "Sala 091 / 062"
	tabs.add_child(sala)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(380, 0)
	sala.add_child(left)
	left.add_child(UIKit.label("Avisos recibidos", 16, UIKit.WARN))
	_sala_list = VBoxContainer.new()
	left.add_child(_sala_list)
	left.add_child(UIKit.label("Solicitar apoyo", 16, UIKit.WARN))
	for k in [["Patrulla de apoyo", "patrulla"], ["Grúa municipal", "grua"], ["Ambulancia SAMUR / 061", "ambulancia"]]:
		var kind: String = k[1]
		var b := UIKit.button(k[0])
		b.pressed.connect(func(): _request_support(kind))
		left.add_child(b)
	_sala_out = UIKit.rich(16)
	_sala_out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sala.add_child(_sala_out)


func _refresh_zone() -> void:
	if callouts == null or callouts.world == null or callouts.world.chunks == null or player == null:
		return
	var z := callouts.world.chunks.settlements.zone_at(player.global_position)
	var text := "[font_size=22][color=#ffc040]%s[/color][/font_size]  (%s)\n\n%s" % [z.title, z.kind, SettlementDirector.card_text(z)]
	var d: Dictionary = z.data
	if not d.is_empty() and not (d.districts as Dictionary).is_empty():
		text += "\n\n[b]Barrios de %s[/b] (%s habitantes)" % [d.name, SettlementDirector._thousands(d.population)]
		for k in d.districts:
			var q: Dictionary = d.districts[k]
			text += "\n• %s: %s hab., nivel %s, criminalidad %d/100" % [q.title, SettlementDirector._thousands(q.population), q.wealth, q.crime]
	_zone_out.text = text


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mdt"):
		if _open:
			_close()
		elif GameState.ui_open == 0:
			_openit()
		get_viewport().set_input_as_handled()


func _openit() -> void:
	_open = true
	_root.visible = true
	GameState.open_ui()
	if player != null and player.vehicle == null and not player.busy:
		player.play_anim("Use_Tablet_Radio")
	_refresh_sala()
	_refresh_zone()
	_dgt_out.text = "Introduce una matrícula para consultar titular, seguro, ITV y alertas de robo."
	_dni_out.text = "Introduce un DNI o nombre para consultar filiación, puntos, antecedentes y requisitorias."


func _close() -> void:
	_open = false
	_root.visible = false
	GameState.close_ui()
	if player != null and player.vehicle == null and not player.busy:
		player._cur_anim = ""
		player.play_anim("Idle")


func _query_plate() -> void:
	var plate := GameState.normalize_plate(_plate_in.text)
	if not GameState.vehicles.has(plate):
		_dgt_out.text = "[b]%s[/b]\n[color=#ffc040]SIN REGISTROS en DGT para esa matrícula.[/color]" % plate
		return
	var v: Dictionary = GameState.vehicles[plate]
	var t := "[b]DGT · %s[/b]\n" % plate
	t += "Vehículo: %s %s (%d) — %s\n" % [v.make, v.model, v.year, v.color_name]
	t += "Titular: %s (%s)\n" % [v.owner_name, v.owner_dni]
	t += "Seguro obligatorio: %s (hasta %s)\n" % ["[color=#60e080]VIGENTE[/color]" if v.insurance_ok else "[color=#ff5040]SIN SEGURO[/color]", v.insurance_until]
	t += "ITV: %s (hasta %s)\n" % ["[color=#60e080]VIGENTE[/color]" if v.itv_ok else "[color=#ff5040]CADUCADA[/color]", v.itv_until]
	if v.stolen:
		t += "\n[color=#ff3030][b]ALERTA: VEHÍCULO CON DENUNCIA POR ROBO. Proceder con precaución.[/b][/color]"
	_dgt_out.text = t


func _query_dni() -> void:
	var q := _dni_in.text.strip_edges().to_upper()
	var found: Dictionary = {}
	if GameState.people.has(q):
		found = GameState.people[q]
	else:
		for k in GameState.people:
			if String(GameState.people[k].name).to_upper().contains(q) and q.length() > 3:
				found = GameState.people[k]
				break
	if found.is_empty():
		_dni_out.text = "[color=#ffc040]Sin coincidencias para «%s».[/color]" % q
		return
	var t := "[b]Filiación[/b]\nNombre: %s\nDNI: %s\nNacimiento: %s (%d años)\nDomicilio: %s\n" % [found.name, found.dni, found.birth, found.age, found.address]
	t += "Permiso de conducir: %s — Puntos: [b]%d[/b]\n" % ["[color=#60e080]vigente[/color]" if found.license_valid else "[color=#ff5040]SIN PERMISO VIGENTE[/color]", found.points]
	t += "Antecedentes: %s\n" % (", ".join(found.antecedentes) if found.antecedentes.size() > 0 else "ninguno")
	if found.requisitoria != "":
		t += "\n[color=#ff3030][b]REQUISITORIA JUDICIAL: %s[/b][/color]" % found.requisitoria
	_dni_out.text = t


func _refresh_sala() -> void:
	for c in _sala_list.get_children():
		c.queue_free()
	if callouts == null:
		return
	if callouts.active.is_empty():
		_sala_list.add_child(UIKit.label("Sin avisos activos.", 15, UIKit.MUTED))
		return
	var b := UIKit.button("%s\n%s" % [callouts.active.title, callouts.active.desc], 14)
	b.custom_minimum_size = Vector2(360, 70)
	b.pressed.connect(func():
		callouts.set_gps(callouts.active.pos)
		_sala_out.text = "[b]%s[/b]\n%s\n\n[color=#60e080]Ruta GPS establecida en el minimapa.[/color]\nObjetivo: %s" % [callouts.active.title, callouts.active.desc, callouts.active.objective])
	_sala_list.add_child(b)


func _request_support(kind: String) -> void:
	if callouts == null:
		return
	var target := player.global_position
	if not callouts.active.is_empty():
		target = callouts.active.pos
	var ok := callouts.request_support(kind, target)
	_sala_out.text = ok if ok != "" else "Apoyo solicitado."
