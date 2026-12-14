extends Control
## Menu Principal, Selector de Mundos con previsualizacion procedural, Unirse por IP y Ajustes.

const BACKDROP_SCRIPT := preload("res://scenes/menu/MenuBackdrop.gd")
const FONT_PIXEL := preload("res://assets/theme/font_normal.ttf")
const TEX_PANEL := preload("res://assets/theme/theme_1/nine_path_panel.png")
const TEX_PANEL_BG := preload("res://assets/theme/theme_1/nine_path_bg.png")
const TEX_BTN_NORMAL := preload("res://assets/theme/theme_1/button_normal.png")
const TEX_BTN_HOVER := preload("res://assets/theme/theme_1/button_hover.png")
const TEX_BTN_PRESSED := preload("res://assets/theme/theme_1/button_pressed.png")
const MUSIC_MENU := preload("res://assets/audio/theme_dream.ogg")

const TEX_NINJA := preload("res://assets/sprites/characters/ninja_blue.png")
const TEX_SAMURAI_GREEN := preload("res://assets/sprites/characters/samurai_green.png")
const TEX_SAMURAI_BLUE := preload("res://assets/sprites/characters/samurai_blue.png")

const WORLDS_SAVE_PATH := "user://worlds.json"

const PRESET_WORLDS: Array[Dictionary] = [
	{
		"name": "Valhalla Verde",
		"seed": 20261214,
		"difficulty": "Normal",
		"fe": 55,
		"herejia": 5,
		"hour": 9.0,
		"rule": "Dias equilibrados y aldea prospera. Ideal para explorar y construir.",
	},
	{
		"name": "Cenizas del Eclipse",
		"seed": 666999,
		"difficulty": "Caos",
		"fe": 25,
		"herejia": 40,
		"hour": 19.5,
		"rule": "Comienzas al anochecer. Monstruos agresivos y rebeliones constantes.",
	},
	{
		"name": "El Dorado Maldito",
		"seed": 777888,
		"difficulty": "Normal",
		"fe": 45,
		"herejia": 20,
		"hour": 11.0,
		"rule": "Abundan montanas de oro y Golems guardianes. Economia volatil.",
	},
	{
		"name": "Pantano de los Susurros",
		"seed": 424242,
		"difficulty": "Pacifico",
		"fe": 70,
		"herejia": 10,
		"hour": 7.5,
		"rule": "Alta densidad de altares antiguos y criaturas pacificas.",
	},
]

var _bgm: AudioStreamPlayer
var _main_page: Control
var _worlds_page: Control
var _join_popup: PanelContainer
var _settings_popup: PanelContainer

var _name_input: LineEdit
var _role_select: OptionButton
var _role_desc_label: Label
var _role_preview: TextureRect
var _preview_time: float = 0.0

# Selector de mundos
var _worlds_list: VBoxContainer
var _custom_name_input: LineEdit
var _custom_seed_input: LineEdit
var _custom_diff_select: OptionButton
var _host_toggle: CheckBox
var _selected_world: Dictionary = PRESET_WORLDS[0].duplicate()
var _saved_worlds: Array[Dictionary] = []

var _preview_map_rect: TextureRect
var _world_info_label: Label

# Unirse / Ajustes
var _join_ip_input: LineEdit
var _vol_slider: HSlider
var _api_status_label: Label


func _ready() -> void:
	_load_saved_worlds()

	var backdrop := Node2D.new()
	backdrop.set_script(BACKDROP_SCRIPT)
	add_child(backdrop)

	_bgm = AudioStreamPlayer.new()
	_bgm.stream = MUSIC_MENU
	_bgm.volume_db = WorldState.music_volume_db
	if _bgm.stream is AudioStreamOggVorbis:
		_bgm.stream.loop = true
	add_child(_bgm)
	_bgm.play()

	_build_main_page()
	_build_worlds_page()
	_build_join_popup()
	_build_settings_popup()

	_show_page("main")
	_update_role_preview()
	_select_world(_selected_world)


func _process(delta: float) -> void:
	_preview_time += delta
	if _role_preview and _role_preview.texture is AtlasTexture:
		var row := int(fmod(_preview_time * 5.0, 4.0))
		var at := _role_preview.texture as AtlasTexture
		at.region = Rect2(0, row * 16, 16, 16)


func _make_panel(alt: bool = false) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = TEX_PANEL_BG if alt else TEX_PANEL
	sb.texture_margin_left = 5
	sb.texture_margin_right = 5
	sb.texture_margin_top = 5
	sb.texture_margin_bottom = 5
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


func _style_btn(btn: Button, font_sz: int = 13) -> void:
	var n := StyleBoxTexture.new()
	n.texture = TEX_BTN_NORMAL
	n.texture_margin_left = 4
	n.texture_margin_right = 4
	n.texture_margin_top = 2
	n.texture_margin_bottom = 2
	n.content_margin_left = 12
	n.content_margin_right = 12
	n.content_margin_top = 8
	n.content_margin_bottom = 8
	var h := n.duplicate()
	h.texture = TEX_BTN_HOVER
	var p := n.duplicate()
	p.texture = TEX_BTN_PRESSED
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_font_override("font", FONT_PIXEL)
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color("#2b2118"))
	btn.add_theme_color_override("font_hover_color", Color("#000000"))


func _style_lbl(lbl: Label, sz: int = 12, col: Color = Color("#2b2118")) -> void:
	lbl.add_theme_font_override("font", FONT_PIXEL)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)


func _build_main_page() -> void:
	_main_page = Control.new()
	_main_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_main_page)

	# Titulo epico superior
	var title_box := PanelContainer.new()
	title_box.position = Vector2(310, 32)
	title_box.size = Vector2(660, 112)
	title_box.add_theme_stylebox_override("panel", _make_panel())
	_main_page.add_child(title_box)

	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_child(tv)

	var t_lbl := Label.new()
	t_lbl.text = "PANTEON"
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_lbl(t_lbl, 38, Color("#6b3e1b"))
	tv.add_child(t_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "MUNDO SIN GUION  •  DIOSES, MORTALES Y CAOS"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_lbl(sub_lbl, 13, Color("#495057"))
	tv.add_child(sub_lbl)

	# Panel Central: Perfil + Botones principales
	var center_hbox := HBoxContainer.new()
	center_hbox.position = Vector2(240, 175)
	center_hbox.size = Vector2(800, 330)
	center_hbox.add_theme_constant_override("separation", 20)
	_main_page.add_child(center_hbox)

	# Tarjeta de Identidad y Rol
	var profile_panel := PanelContainer.new()
	profile_panel.custom_minimum_size = Vector2(380, 320)
	profile_panel.add_theme_stylebox_override("panel", _make_panel(true))
	center_hbox.add_child(profile_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	profile_panel.add_child(pv)

	var p_hdr := Label.new()
	p_hdr.text = "TU PERSONAJE"
	_style_lbl(p_hdr, 14, Color("#6b3e1b"))
	pv.add_child(p_hdr)

	_name_input = LineEdit.new()
	_name_input.text = NetworkManager.local_name if NetworkManager.local_name != "Jugador" else "Alan"
	_name_input.placeholder_text = "Nombre del jugador"
	_name_input.add_theme_font_override("font", FONT_PIXEL)
	pv.add_child(_name_input)

	_role_select = OptionButton.new()
	_role_select.add_item("Dios (Rayo, Clima y Decretos)", WorldState.Role.DIOS)
	_role_select.add_item("Mortal / Explorador", WorldState.Role.MORTAL)
	_role_select.add_item("Profeta", WorldState.Role.PROFETA)
	_role_select.add_item("Gobernante", WorldState.Role.GOBERNANTE)
	_role_select.add_item("Anomalia", WorldState.Role.ANOMALIA)
	_role_select.select(1)
	_role_select.add_theme_font_override("font", FONT_PIXEL)
	_role_select.item_selected.connect(func(_i): _update_role_preview())
	pv.add_child(_role_select)

	var preview_bg := PanelContainer.new()
	preview_bg.custom_minimum_size = Vector2(0, 96)
	preview_bg.add_theme_stylebox_override("panel", _make_panel())
	pv.add_child(preview_bg)

	var prev_hbox := HBoxContainer.new()
	prev_hbox.add_theme_constant_override("separation", 14)
	preview_bg.add_child(prev_hbox)

	_role_preview = TextureRect.new()
	_role_preview.custom_minimum_size = Vector2(64, 64)
	_role_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	prev_hbox.add_child(_role_preview)

	_role_desc_label = Label.new()
	_role_desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(_role_desc_label, 11, Color("#2b2118"))
	prev_hbox.add_child(_role_desc_label)

	# Panel de Acciones del Menu
	var actions_panel := PanelContainer.new()
	actions_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_panel.add_theme_stylebox_override("panel", _make_panel())
	center_hbox.add_child(actions_panel)

	var av := VBoxContainer.new()
	av.alignment = BoxContainer.ALIGNMENT_CENTER
	av.add_theme_constant_override("separation", 12)
	actions_panel.add_child(av)

	var play_btn := Button.new()
	play_btn.text = "ELEGIR / CREAR MUNDO"
	_style_btn(play_btn, 15)
	play_btn.pressed.connect(func(): _show_page("worlds"))
	av.add_child(play_btn)

	var join_btn := Button.new()
	join_btn.text = "UNIRSE A PARTIDA (IP)"
	_style_btn(join_btn, 14)
	join_btn.pressed.connect(func(): _join_popup.visible = true)
	av.add_child(join_btn)

	var settings_btn := Button.new()
	settings_btn.text = "AJUSTES Y GEMINI"
	_style_btn(settings_btn, 13)
	settings_btn.pressed.connect(func(): _settings_popup.visible = true)
	av.add_child(settings_btn)

	var quit_btn := Button.new()
	quit_btn.text = "SALIR"
	_style_btn(quit_btn, 13)
	quit_btn.pressed.connect(func(): get_tree().quit())
	av.add_child(quit_btn)


func _build_worlds_page() -> void:
	_worlds_page = Control.new()
	_worlds_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_worlds_page.visible = false
	add_child(_worlds_page)

	var frame := PanelContainer.new()
	frame.position = Vector2(44, 28)
	frame.size = Vector2(1192, 660)
	frame.add_theme_stylebox_override("panel", _make_panel())
	_worlds_page.add_child(frame)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	frame.add_child(root_v)

	# Cabecera
	var hdr_h := HBoxContainer.new()
	root_v.add_child(hdr_h)

	var back_btn := Button.new()
	back_btn.text = "< VOLVER"
	_style_btn(back_btn, 12)
	back_btn.pressed.connect(func(): _show_page("main"))
	hdr_h.add_child(back_btn)

	var w_title := Label.new()
	w_title.text = "  CARTOGRAFIA DE MUNDOS (SELECTOR DE SEMILLAS)"
	w_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_lbl(w_title, 18, Color("#6b3e1b"))
	hdr_h.add_child(w_title)

	# Contenido dividido en Lista izquierda + Cartografia derecha
	var split_h := HBoxContainer.new()
	split_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_h.add_theme_constant_override("separation", 14)
	root_v.add_child(split_h)

	# Columna Izquierda: Presets + Guardados + Creador
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(580, 0)
	left_col.add_theme_constant_override("separation", 8)
	split_h.add_child(left_col)

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(list_scroll)

	_worlds_list = VBoxContainer.new()
	_worlds_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_worlds_list.add_theme_constant_override("separation", 6)
	list_scroll.add_child(_worlds_list)
	_rebuild_world_cards()

	# Creador de Mundo Personalizado
	var creator_panel := PanelContainer.new()
	creator_panel.add_theme_stylebox_override("panel", _make_panel(true))
	left_col.add_child(creator_panel)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	creator_panel.add_child(cv)

	var c_lbl := Label.new()
	c_lbl.text = "FORJAR NUEVO MUNDO"
	_style_lbl(c_lbl, 12, Color("#6b3e1b"))
	cv.add_child(c_lbl)

	var c_row1 := HBoxContainer.new()
	c_row1.add_theme_constant_override("separation", 6)
	cv.add_child(c_row1)

	_custom_name_input = LineEdit.new()
	_custom_name_input.placeholder_text = "Nombre del mundo (ej. Nova Terra)"
	_custom_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_custom_name_input.add_theme_font_override("font", FONT_PIXEL)
	c_row1.add_child(_custom_name_input)

	_custom_seed_input = LineEdit.new()
	_custom_seed_input.placeholder_text = "Semilla (numero o palabra)"
	_custom_seed_input.custom_minimum_size = Vector2(180, 0)
	_custom_seed_input.add_theme_font_override("font", FONT_PIXEL)
	c_row1.add_child(_custom_seed_input)

	var c_row2 := HBoxContainer.new()
	c_row2.add_theme_constant_override("separation", 6)
	cv.add_child(c_row2)

	_custom_diff_select = OptionButton.new()
	_custom_diff_select.add_item("Pacifico")
	_custom_diff_select.add_item("Normal")
	_custom_diff_select.add_item("Caos")
	_custom_diff_select.select(1)
	_custom_diff_select.add_theme_font_override("font", FONT_PIXEL)
	c_row2.add_child(_custom_diff_select)

	var rand_btn := Button.new()
	rand_btn.text = "Aleatorio"
	_style_btn(rand_btn, 11)
	rand_btn.pressed.connect(_on_random_world_pressed)
	c_row2.add_child(rand_btn)

	var save_btn := Button.new()
	save_btn.text = "Crear y Seleccionar"
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(save_btn, 11)
	save_btn.pressed.connect(_on_create_custom_world)
	c_row2.add_child(save_btn)

	# Columna Derecha: Mapa Cartografico Preview + Lanzar
	var right_col := PanelContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_stylebox_override("panel", _make_panel(true))
	split_h.add_child(right_col)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right_col.add_child(rv)

	var r_hdr := Label.new()
	r_hdr.text = "PREVISUALIZACION DE BIOMAS"
	_style_lbl(r_hdr, 12, Color("#6b3e1b"))
	rv.add_child(r_hdr)

	_preview_map_rect = TextureRect.new()
	_preview_map_rect.custom_minimum_size = Vector2(0, 270)
	_preview_map_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rv.add_child(_preview_map_rect)

	_world_info_label = Label.new()
	_world_info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_world_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(_world_info_label, 11, Color("#2b2118"))
	rv.add_child(_world_info_label)

	_host_toggle = CheckBox.new()
	_host_toggle.text = "Abrir servidor multijugador (Puerto 7777)"
	_host_toggle.add_theme_font_override("font", FONT_PIXEL)
	_host_toggle.add_theme_color_override("font_color", Color("#2b2118"))
	rv.add_child(_host_toggle)

	var enter_btn := Button.new()
	enter_btn.text = "ENTRAR AL MUNDO  >>>"
	_style_btn(enter_btn, 15)
	enter_btn.pressed.connect(_on_enter_world_pressed)
	rv.add_child(enter_btn)


func _rebuild_world_cards() -> void:
	for c in _worlds_list.get_children():
		c.queue_free()

	var all_worlds: Array[Dictionary] = []
	for w in _saved_worlds:
		var copy := w.duplicate()
		copy["is_saved"] = true
		all_worlds.append(copy)
	for w in PRESET_WORLDS:
		var copy := w.duplicate()
		copy["is_saved"] = false
		all_worlds.append(copy)

	for w in all_worlds:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_panel(true))
		_worlds_list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var txt_col := VBoxContainer.new()
		txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(txt_col)

		var tag := "[GUARDADO] " if bool(w.get("is_saved", false)) else ""
		var title := Label.new()
		title.text = "%s%s  (%s)" % [tag, str(w["name"]), str(w["difficulty"])]
		_style_lbl(title, 12, Color("#6b3e1b"))
		txt_col.add_child(title)

		var sub := Label.new()
		sub.text = "Semilla: %d | %s" % [int(w["seed"]), str(w["rule"])]
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_lbl(sub, 10, Color("#495057"))
		txt_col.add_child(sub)

		var sel_btn := Button.new()
		sel_btn.text = "Elegir"
		_style_btn(sel_btn, 11)
		var world_ref := w
		sel_btn.pressed.connect(func(): _select_world(world_ref))
		row.add_child(sel_btn)

		if bool(w.get("is_saved", false)):
			var del_btn := Button.new()
			del_btn.text = "X"
			_style_btn(del_btn, 11)
			var del_seed := int(w["seed"])
			del_btn.pressed.connect(func(): _delete_saved_world(del_seed))
			row.add_child(del_btn)


func _select_world(w: Dictionary) -> void:
	_selected_world = w.duplicate()
	_generate_minimap_preview(int(w["seed"]))
	_world_info_label.text = "MUNDO: %s\nSEMILLA: %d\nDIFICULTAD: %s\nFE INICIAL: %d%% | HEREJIA: %d%%\n\n%s" % [
		str(w["name"]),
		int(w["seed"]),
		str(w["difficulty"]),
		int(w.get("fe", 50)),
		int(w.get("herejia", 5)),
		str(w.get("rule", "")),
	]


func _generate_minimap_preview(seed_val: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 0.015

	var size_px := 96
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var half := size_px / 2

	for px in range(size_px):
		for py in range(size_px):
			var cx := px - half
			var cy := py - half
			if cx == 0 and cy == 0:
				img.set_pixel(px, py, Color("#ffd166")) # Aldea Central
				continue
			var n_val := noise.get_noise_2d(cx * 18.0, cy * 18.0)
			var m_val := noise.get_noise_2d(cx * 18.0 + 400.0, cy * 18.0 + 400.0)
			var col := Color("#52b788") # Pradera
			if abs(noise.get_noise_2d(cx * 7.0, cy * 2.0)) < 0.06:
				col = Color("#3a86ff") # Rio
			elif n_val < -0.25:
				col = Color("#1b4332") # Bosque
			elif n_val > 0.30:
				col = Color("#6c757d") # Montana
			elif m_val < -0.22:
				col = Color("#e9c46a") # Desierto
			elif m_val > 0.32:
				col = Color("#3c5a5a") # Pantano
			img.set_pixel(px, py, col)

	img.resize(260, 260, Image.INTERPOLATE_NEAREST)
	_preview_map_rect.texture = ImageTexture.create_from_image(img)


func _on_random_world_pressed() -> void:
	var prefixes := ["Tierras de", "Reino de", "Abismo de", "Valle de", "Islas de"]
	var roots := ["Aethel", "Khorne", "Solaria", "Vesper", "Drakoria", "Bruma"]
	_custom_name_input.text = "%s %s" % [prefixes[randi() % prefixes.size()], roots[randi() % roots.size()]]
	_custom_seed_input.text = str(randi_range(100000, 9999999))


func _on_create_custom_world() -> void:
	var w_name := _custom_name_input.text.strip_edges()
	if w_name == "":
		w_name = "Mundo Sin Nombre"
	var seed_raw := _custom_seed_input.text.strip_edges()
	var w_seed: int = int(seed_raw) if seed_raw.is_valid_int() else absi(hash(seed_raw if seed_raw != "" else w_name))
	var diff := _custom_diff_select.get_item_text(_custom_diff_select.selected)
	var new_w := {
		"name": w_name,
		"seed": w_seed,
		"difficulty": diff,
		"fe": 50,
		"herejia": 10 if diff != "Caos" else 35,
		"hour": 9.0,
		"rule": "Mundo forjado por %s (%s)." % [_name_input.text, diff],
	}
	_saved_worlds.push_front(new_w)
	_save_worlds_to_disk()
	_rebuild_world_cards()
	_select_world(new_w)


func _delete_saved_world(target_seed: int) -> void:
	for i in range(_saved_worlds.size() - 1, -1, -1):
		if int(_saved_worlds[i]["seed"]) == target_seed:
			_saved_worlds.remove_at(i)
	_save_worlds_to_disk()
	_rebuild_world_cards()


func _load_saved_worlds() -> void:
	if not FileAccess.file_exists(WORLDS_SAVE_PATH):
		return
	var txt := FileAccess.get_file_as_string(WORLDS_SAVE_PATH)
	var parsed = JSON.parse_string(txt)
	if parsed is Array:
		_saved_worlds.clear()
		for item in parsed:
			if item is Dictionary:
				_saved_worlds.append(item)


func _save_worlds_to_disk() -> void:
	var f := FileAccess.open(WORLDS_SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_saved_worlds))


func _build_join_popup() -> void:
	_join_popup = PanelContainer.new()
	_join_popup.position = Vector2(420, 230)
	_join_popup.size = Vector2(440, 210)
	_join_popup.visible = false
	_join_popup.add_theme_stylebox_override("panel", _make_panel())
	add_child(_join_popup)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_join_popup.add_child(v)

	var lbl := Label.new()
	lbl.text = "UNIRSE A MUNDO MULTIJUGADOR"
	_style_lbl(lbl, 13, Color("#6b3e1b"))
	v.add_child(lbl)

	_join_ip_input = LineEdit.new()
	_join_ip_input.text = "127.0.0.1"
	_join_ip_input.placeholder_text = "IP del Host"
	_join_ip_input.add_theme_font_override("font", FONT_PIXEL)
	v.add_child(_join_ip_input)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)

	var go_btn := Button.new()
	go_btn.text = "CONECTAR"
	go_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(go_btn, 12)
	go_btn.pressed.connect(_on_join_confirm)
	h.add_child(go_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "CANCELAR"
	_style_btn(cancel_btn, 12)
	cancel_btn.pressed.connect(func(): _join_popup.visible = false)
	h.add_child(cancel_btn)


func _build_settings_popup() -> void:
	_settings_popup = PanelContainer.new()
	_settings_popup.position = Vector2(390, 190)
	_settings_popup.size = Vector2(500, 280)
	_settings_popup.visible = false
	_settings_popup.add_theme_stylebox_override("panel", _make_panel())
	add_child(_settings_popup)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_settings_popup.add_child(v)

	var lbl := Label.new()
	lbl.text = "AJUSTES Y ESTADO DE IA"
	_style_lbl(lbl, 14, Color("#6b3e1b"))
	v.add_child(lbl)

	var vol_lbl := Label.new()
	vol_lbl.text = "Volumen de Musica"
	_style_lbl(vol_lbl, 11)
	v.add_child(vol_lbl)

	_vol_slider = HSlider.new()
	_vol_slider.min_value = -36.0
	_vol_slider.max_value = 0.0
	_vol_slider.value = WorldState.music_volume_db
	_vol_slider.value_changed.connect(func(val):
		WorldState.music_volume_db = val
		_bgm.volume_db = val
	)
	v.add_child(_vol_slider)

	var fs_btn := Button.new()
	fs_btn.text = "Alternar Pantalla Completa"
	_style_btn(fs_btn, 12)
	fs_btn.pressed.connect(func():
		var mode := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	)
	v.add_child(fs_btn)

	_api_status_label = Label.new()
	_api_status_label.text = "Gemini API: Conectada" if GeminiClient.has_valid_key() else "Gemini API: Modo simulacion local (sin secrets.cfg)"
	_api_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(_api_status_label, 11, Color("#1d3557"))
	v.add_child(_api_status_label)

	var close_btn := Button.new()
	close_btn.text = "LISTO"
	_style_btn(close_btn, 12)
	close_btn.pressed.connect(func(): _settings_popup.visible = false)
	v.add_child(close_btn)


func _update_role_preview() -> void:
	var role_id := _role_select.get_selected_id()
	var tex: Texture2D = TEX_NINJA
	var desc := ""
	match role_id:
		WorldState.Role.DIOS:
			tex = TEX_SAMURAI_BLUE
			desc = "Vista aerea divina. Lanzas rayos con Click, controlas clima y aceptas plegarias."
		WorldState.Role.MORTAL:
			tex = TEX_NINJA
			desc = "Explorador agil. Tala, pica, lucha, construye torretas y ocultate en el Velo de Hierro."
		WorldState.Role.PROFETA:
			tex = TEX_SAMURAI_GREEN
			desc = "Intermediario sagrado. Cura aliados, eleva la Fe o funda tu propia secta."
		WorldState.Role.GOBERNANTE:
			tex = TEX_SAMURAI_BLUE
			desc = "Maestro de aldeas. Recauda oro, construye defensas y dicta leyes."
		WorldState.Role.ANOMALIA:
			tex = TEX_SAMURAI_BLUE
			desc = "Entidad salvaje. Drena vida al atacar y evoluciona en el mundo."

	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(0, 0, 16, 16)
	_role_preview.texture = at
	_role_desc_label.text = desc


func _show_page(page_name: String) -> void:
	_main_page.visible = (page_name == "main")
	_worlds_page.visible = (page_name == "worlds")


func _apply_profile_to_network() -> void:
	var p_name := _name_input.text.strip_edges()
	if p_name == "":
		p_name = "Viajero"
	NetworkManager.local_name = p_name
	NetworkManager.local_role = _role_select.get_selected_id()


func _on_enter_world_pressed() -> void:
	_apply_profile_to_network()
	WorldState.apply_world_preset(
		str(_selected_world["name"]),
		int(_selected_world["seed"]),
		str(_selected_world["difficulty"]),
		int(_selected_world.get("fe", 50)),
		int(_selected_world.get("herejia", 5)),
		float(_selected_world.get("hour", 9.0)),
		str(_selected_world.get("rule", ""))
	)
	WorldState.pending_auto_host = _host_toggle.button_pressed
	WorldState.pending_join_ip = ""
	get_tree().change_scene_to_file("res://scenes/menu/LoadingScreen.tscn")


func _on_join_confirm() -> void:
	_apply_profile_to_network()
	WorldState.pending_auto_host = false
	WorldState.pending_join_ip = _join_ip_input.text.strip_edges()
	get_tree().change_scene_to_file("res://scenes/menu/LoadingScreen.tscn")
