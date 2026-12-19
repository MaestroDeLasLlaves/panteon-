class_name DocumentViewer
extends CanvasLayer
## Visor de documentación: tarjetas visuales de DNI español, permiso de conducir, permiso de circulación
## y seguro, para cotejar manualmente los datos con el MDT. Algunas tarjetas están manipuladas.

var _root: Control
var _holder: VBoxContainer
var _hint: Label


func _ready() -> void:
	layer = 18
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	add_child(_root)
	_holder = VBoxContainer.new()
	_holder.position = Vector2(960, 90)
	_holder.add_theme_constant_override("separation", 10)
	_root.add_child(_holder)
	_hint = UIKit.label("[Retroceso] cerrar documentos", 14, UIKit.MUTED)
	_hint.position = Vector2(960, 70)
	_root.add_child(_hint)
	GameState.document_requested.connect(show_doc)


func _process(_d: float) -> void:
	if _root.visible and Input.is_action_just_pressed("close_doc"):
		close_all()


func close_all() -> void:
	for c in _holder.get_children():
		c.queue_free()
	_root.visible = false


func _card(bg: Color, header: String, header_col: Color, rows: Array, w: int = 300) -> PanelContainer:
	var p := UIKit.panel(bg, Color(0.1, 0.1, 0.15, 0.9))
	p.custom_minimum_size = Vector2(w, 0)
	var v := VBoxContainer.new()
	p.add_child(v)
	var h := UIKit.label(header, 14, header_col)
	v.add_child(h)
	var hb := HBoxContainer.new()
	v.add_child(hb)
	var photo := ColorRect.new()
	photo.color = Color(0.45, 0.5, 0.58)
	photo.custom_minimum_size = Vector2(72, 92)
	hb.add_child(photo)
	var grid := VBoxContainer.new()
	hb.add_child(grid)
	for r in rows:
		var l := UIKit.label("%s: %s" % [r[0], r[1]], 13, Color("#10141c"))
		grid.add_child(l)
	return p


func show_doc(kind: String, data: Dictionary) -> void:
	_root.visible = true
	for c in _holder.get_children():
		c.queue_free()
	var p: Dictionary = data if kind in ["dni", "permiso"] else data.get("person", {})
	var shown_birth: String = p.get("birth", "")
	var shown_dni: String = p.get("dni", "")
	if kind in ["dni", "permiso"] and p.get("doc_tampered", false):
		# La tarjeta falsificada difiere del registro (año de nacimiento y letra del DNI)
		shown_birth = shown_birth.substr(0, 6) + str(int(shown_birth.substr(6)) + 2)
		shown_dni = shown_dni.substr(0, 8) + ("Z" if shown_dni[8] != "Z" else "B")
	match kind:
		"dni":
			_holder.add_child(_card(Color("#cfe3f2"), "ESPAÑA · DOCUMENTO NACIONAL DE IDENTIDAD", Color("#7a1020"), [
				["Apellidos y nombre", p.name], ["DNI", shown_dni], ["Nacimiento", shown_birth],
				["Sexo", p.sex], ["Nacionalidad", "ESPAÑA"], ["Domicilio", p.address]], 340))
		"permiso":
			var exp := "caducado" if not p.license_valid else "vigente"
			_holder.add_child(_card(Color("#f0d9e6"), "PERMISO DE CONDUCIR · CLASE B", Color("#40205a"), [
				["Titular", p.name], ["Nº", shown_dni], ["Nacimiento", shown_birth], ["Estado", exp.to_upper()]], 340))
		"circulacion":
			var v: Dictionary = data.vehicle
			_holder.add_child(_card(Color("#e8e2c8"), "PERMISO DE CIRCULACIÓN", Color("#40351a"), [
				["Matrícula", v.plate], ["Marca / modelo", "%s %s" % [v.make, v.model]], ["Color", v.color_name],
				["Titular", v.owner_name], ["Año", str(v.year)], ["ITV hasta", v.itv_until]], 340))
		"seguro":
			var v2: Dictionary = data.vehicle
			_holder.add_child(_card(Color("#dfe9d6"), "CERTIFICADO DE SEGURO OBLIGATORIO", Color("#1a4020"), [
				["Matrícula", v2.plate], ["Tomador", v2.owner_name], ["Vigencia hasta", v2.insurance_until]], 340))
