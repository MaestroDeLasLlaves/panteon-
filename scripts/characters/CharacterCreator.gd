class_name CharacterCreator
extends CanvasLayer
## Editor de personaje al estilo de un simulador de vida: cuerpo, cara, pelo, marcas y ropa,
## con vista previa 3D (arrastrar para girar, rueda para acercar). Guarda en user://character_profile.json.

signal closed(saved: bool)

const VIEWS := {"body": [0.95, 3.3], "face": [1.675, 0.75], "torso": [1.30, 1.6], "legs": [0.55, 2.1]}

var profile: Dictionary
var corp := 0
var _model: CharacterModel
var _viewport: SubViewport
var _cam: Camera3D
var _turn := 0.35
var _height := 0.95
var _dist := 3.3
var _tabs: TabContainer
var _current_tab := 0


func _ready() -> void:
	layer = 60
	profile = CharacterModel.load_profile()
	corp = GameState.corp
	GameState.open_ui()
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.07, 0.12, 1.0)
	add_child(bg)
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	_build_panel(root)
	_build_preview(root)
	_refresh_model()


func _build_panel(root: Control) -> void:
	var panel := UIKit.panel(Color("#0d1626"), Color("#24406b"))
	panel.custom_minimum_size = Vector2(500, 0)
	root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	col.add_child(UIKit.label("CREA TU PERSONAJE", 26, Color("#e8f3ff")))
	var sexes := HBoxContainer.new()
	col.add_child(sexes)
	for s in [["Male", "Hombre"], ["Female", "Mujer"]]:
		var b := _choice(s[1], profile.sex == s[0], func(): _set_sex(s[0]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sexes.add_child(b)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_tabs)
	_fill_tabs()
	_tabs.tab_changed.connect(func(i: int):
		_current_tab = i
		_focus(["body", "face", "face", "torso", "body"][i]))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	col.add_child(foot)
	for a in [["Aleatorio", _randomize], ["Guardar", _save], ["Cancelar", func(): _close(false)]]:
		var b := UIKit.button(a[0], 18)
		b.custom_minimum_size = Vector2(0, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(a[1])
		foot.add_child(b)


func _page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	return box


func _fill_tabs() -> void:
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	var female: bool = profile.sex == "Female"

	var body := _page("Cuerpo")
	_title(body, "Estatura")
	var base := float(CharacterModel.HEIGHT[profile.sex])
	_slider(body, "Altura", base * 0.92, base * 1.08, float(profile.height), func(v: float):
		profile.height = v
		_refresh_model())
	_title(body, "Complexión")
	for b in CharacterModel.BUILDS:
		if b[0] != "Female_Fit" or female:
			_morph(body, b[0], b[1], 0.0)
	_title(body, "Por zonas")
	for b in CharacterModel.BODY_PARTS:
		_morph(body, b[0], b[1], -1.0)
	_title(body, "Tono de piel")
	_swatches(body, CharacterModel.SKIN_TONES, "skin")

	var face := _page("Cara")
	_title(face, "Color de ojos")
	_swatches(face, CharacterModel.EYE_COLORS, "eyes")
	_slider(face, "Tamaño del iris", -1.0, 1.0, float(profile.get("iris", 0.0)), func(v: float):
		profile.iris = v
		_refresh_model())
	for f in CharacterModel.FACE_PARTS:
		if CharacterModel.FACE_GROUPS.has(f[0]):
			_title(face, CharacterModel.FACE_GROUPS[f[0]])
		_morph(face, f[0], f[1], -1.0)

	var hair := _page("Pelo")
	_title(hair, "Peinado")
	_options(hair, CharacterModel.HAIR_STYLES, "hair")
	if not female:
		_title(hair, "Barba y bigote")
		_options(hair, CharacterModel.BEARDS, "beard")
	_title(hair, "Color del pelo")
	_swatches(hair, CharacterModel.HAIR_COLORS, "hair_color")

	var marks := _page("Marcas")
	for o in CharacterModel.OVERLAYS:
		var check := CheckButton.new()
		check.text = o[1]
		check.button_pressed = bool(profile.overlays.get(o[0], false))
		check.toggled.connect(func(on: bool):
			profile.overlays[o[0]] = on
			_refresh_model())
		marks.add_child(check)
	marks.add_child(UIKit.label("Los tatuajes de brazos y torso se ven en manga corta o bañador.", 13, UIKit.MUTED))

	var clothes := _page("Ropa")
	_title(clothes, "Ropa que llevas puesta")
	var row := HBoxContainer.new()
	clothes.add_child(row)
	for o in [["uniform", "Uniforme"], ["civil", "Paisano"], ["swim", "Baño"]]:
		row.add_child(_choice(o[1], profile.outfit == o[0], func():
			profile.outfit = o[0]
			_rebuild_tabs()
			_refresh_model()))
	var cap := CheckButton.new()
	cap.text = "Gorra de servicio"
	cap.button_pressed = bool(profile.cap)
	cap.toggled.connect(func(on: bool):
		profile.cap = on
		_refresh_model())
	clothes.add_child(cap)
	_title(clothes, "De paisano: parte de arriba")
	_options(clothes, CharacterModel.TOPS if female else CharacterModel.TOPS.slice(0, -1), "top")
	_title(clothes, "Color de arriba")
	_swatches(clothes, CharacterModel.CLOTH_COLORS, "top_color")
	_title(clothes, "Estampado")
	_options(clothes, CharacterModel.PATTERNS, "pattern")
	_title(clothes, "Parte de abajo")
	_options(clothes, CharacterModel.BOTTOMS if female else CharacterModel.BOTTOMS.slice(0, -1), "bottom")
	_title(clothes, "Color de abajo")
	_swatches(clothes, CharacterModel.CLOTH_COLORS, "pants_color")
	_title(clothes, "Calzado")
	_options(clothes, CharacterModel.SHOES, "shoe")
	_swatches(clothes, CharacterModel.CLOTH_COLORS, "shoes_color")
	_slider(clothes, "Desgaste de la ropa", 0.0, 1.0, float(profile.get("wear", 0.0)), func(v: float):
		profile.wear = v
		_refresh_model())
	_tabs.current_tab = _current_tab


func _rebuild_tabs() -> void:
	var keep := _current_tab
	_fill_tabs.call_deferred()
	_current_tab = keep


func _title(box: Control, text: String) -> void:
	box.add_child(UIKit.label(text, 15, UIKit.WARN))


func _morph(box: Control, key: String, text: String, low: float) -> void:
	_slider(box, text, low, 1.0, float(profile.morphs.get(key, 0.0)), func(v: float):
		profile.morphs[key] = v
		_refresh_model())


func _slider(box: Control, text: String, low: float, high: float, value: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := UIKit.label(text, 14)
	l.custom_minimum_size = Vector2(190, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = 0.01
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(on_change)
	row.add_child(s)


func _choice(text: String, selected: bool, on_press: Callable) -> Button:
	var b := UIKit.button(text, 15)
	if selected:
		b.add_theme_stylebox_override("normal", UIKit.style(Color("#14508f"), Color("#7cc4ff"), 6, 2))
	b.pressed.connect(on_press)
	return b


func _options(box: Control, items: Array, key: String) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for it in items:
		var b := _choice(it[1], profile.get(key, "") == it[0], func():
			profile[key] = it[0]
			_rebuild_tabs()
			_refresh_model())
		b.custom_minimum_size = Vector2(225, 34)
		grid.add_child(b)


func _swatches(box: Control, colors: Array, key: String) -> void:
	var flow := HFlowContainer.new()
	box.add_child(flow)
	for hex in colors:
		var b := Button.new()
		b.custom_minimum_size = Vector2(36, 32)
		var on := Color(profile.get(key, "#000000")).is_equal_approx(Color(hex))
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, UIKit.style(Color(hex), Color.WHITE if on or state == "hover" else Color("#30486e"), 6, 3 if on else 1))
		b.pressed.connect(func():
			profile[key] = hex
			_rebuild_tabs()
			_refresh_model())
		flow.add_child(b)
	var pick := ColorPickerButton.new()
	pick.custom_minimum_size = Vector2(54, 32)
	pick.color = Color(profile.get(key, "#888888"))
	pick.edit_alpha = false
	pick.color_changed.connect(func(c: Color):
		profile[key] = "#" + c.to_html(false)
		_refresh_model())
	flow.add_child(pick)


func _build_preview(root: Control) -> void:
	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(holder)
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.gui_input.connect(_preview_input)
	holder.add_child(frame)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	frame.add_child(_viewport)
	GraphicsKit.quality()
	GraphicsKit.studio(_viewport)
	var floor_mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.75
	disc.bottom_radius = 0.8
	disc.height = 0.06
	floor_mesh.mesh = disc
	floor_mesh.position.y = -0.03
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("#22344c")
	floor_mesh.material_override = fm
	_viewport.add_child(floor_mesh)
	_cam = Camera3D.new()
	_cam.fov = 35.0
	_viewport.add_child(_cam)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 8)
	holder.add_child(bar)
	for v in [["Cuerpo", "body", 0.35], ["Cara", "face", 0.0], ["Torso", "torso", 0.35], ["Piernas", "legs", 0.35], ["Perfil", "", PI / 2.0], ["Espalda", "", PI]]:
		var b := UIKit.button(v[0], 15)
		b.custom_minimum_size = Vector2(100, 38)
		b.pressed.connect(func():
			_turn = v[2]
			if v[1] != "":
				_focus(v[1]))
		bar.add_child(b)


func _focus(view: String) -> void:
	_height = VIEWS[view][0]
	_dist = VIEWS[view][1]


func _preview_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turn += (event as InputEventMouseMotion).relative.x * 0.01
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(0.6, _dist * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(4.2, _dist * 1.1)


func _process(_delta: float) -> void:
	if _model == null:
		return
	_model.rotation.y = lerp_angle(_model.rotation.y, PI + _turn, 0.2)  # el modelo mira a -Z
	var h := _height * float(profile.height)
	var want := Vector3(0, h, _dist)
	_cam.position = _cam.position.lerp(want, 0.15)
	_cam.rotation = Vector3.ZERO


func _refresh_model() -> void:
	if _model == null:
		_model = CharacterModel.create(profile, profile.outfit, corp)
		_viewport.add_child(_model)
		_model.rotation.y = PI + _turn
		_cam.position = Vector3(0, _height, _dist)
		_idle()
	elif _model.apply(profile, profile.outfit, corp):
		_idle()


func _idle() -> void:
	if _model.anim != null and _model.anim.has_animation("Idle"):
		_model.anim.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
		_model.anim.play("Idle")


func _set_sex(sex: String) -> void:
	if profile.sex == sex:
		return
	var next := CharacterModel.default_profile(sex)
	for k in ["skin", "eyes", "iris", "hair_color", "top", "top_color", "pants_color", "shoes_color", "pattern", "wear", "bottom", "shoe", "overlays", "cap", "outfit"]:
		next[k] = profile[k]
	profile = next
	_rebuild_all()


func _rebuild_all() -> void:
	var saved := profile
	var col := _tabs.get_parent()
	var sexes := col.get_child(1)
	for i in 2:
		var b := sexes.get_child(i) as Button
		if (i == 1) == (saved.sex == "Female"):
			b.add_theme_stylebox_override("normal", UIKit.style(Color("#14508f"), Color("#7cc4ff"), 6, 2))
		else:
			b.remove_theme_stylebox_override("normal")
	_rebuild_tabs()
	_refresh_model()


func _randomize() -> void:
	var cap: bool = profile.cap
	var clothes: String = profile.outfit
	profile = CharacterModel.random_profile(profile.sex)
	profile.cap = cap
	profile.outfit = clothes
	_rebuild_all()


func _save() -> void:
	if CharacterModel.save_profile(profile):
		_close(true)
	else:
		GameState.say("No se ha podido guardar el personaje.", UIKit.WARN)


func _close(saved: bool) -> void:
	GameState.close_ui()
	closed.emit(saved)
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close(false)
