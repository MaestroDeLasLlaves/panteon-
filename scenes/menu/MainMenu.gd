extends Control
## Menu Principal, Selector de Mundos con previsualizacion procedural, Unirse por IP, Editor de PJ y Ajustes.

const BACKDROP_SCRIPT := preload("res://scenes/menu/MenuBackdrop.gd")
const CHUNK_CLASS := preload("res://world/WorldChunk.gd")
const ZELDA_THEME := preload("res://ui/ZeldaTheme.gd")
const MUSIC_MENU := preload("res://assets/audio/menu_awake.mp3")

const TEX_NINJA := preload("res://assets/sprites/characters/ninja_hd.png")
const TEX_SAMURAI_GREEN := preload("res://assets/sprites/characters/samurai_green_hd.png")
const TEX_SAMURAI_BLUE := preload("res://assets/sprites/characters/samurai_blue_hd.png")
const TEX_ANOMALY := preload("res://assets/sprites/characters/anomaly_hd.png")
const EDITOR_SCENE_PATH := "res://entities/character_editor/CharacterEditor.tscn"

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
var _join_popup: Control
var _settings_popup: Control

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
var _vol_pct_lbl: Label
var _mute_btn: Button
var _vsync_btn: Button
var _api_status_label: Label
var _api_key_input: LineEdit
var _model_select: OptionButton


func _ready() -> void:
	_load_saved_worlds()

	var backdrop := Node2D.new()
	backdrop.set_script(BACKDROP_SCRIPT)
	add_child(backdrop)

	_bgm = AudioStreamPlayer.new()
	_bgm.stream = MUSIC_MENU
	_bgm.volume_db = -80.0 if WorldState.music_muted else WorldState.music_volume_db
	if _bgm.stream is AudioStreamOggVorbis:
		_bgm.stream.loop = true
	elif _bgm.stream is AudioStreamMP3:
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
		var row := 1 + int(fmod(_preview_time * 5.0, 4.0))
		var at := _role_preview.texture as AtlasTexture
		at.region = Rect2(0, row * 80, 64, 80)


func _make_card_box(bg_col: Color = Color(0.08, 0.10, 0.14, 0.92), border_col: Color = Color("#9a7848"), pad_h: int = 16, pad_v: int = 14, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	return sb


func _add_divider(parent: Control, col: Color = Color("#5a472e")) -> void:
	var line := ColorRect.new()
	line.color = col
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(line)


func _style_btn(btn: Button, font_sz: int = 13, accent: Color = Color("#6b778d"), bg_col: Color = Color("#1e2533")) -> void:
	var n := _make_card_box(bg_col, accent, 12, 8, 4)
	n.set_border_width_all(1)
	n.shadow_size = 1

	var h := _make_card_box(bg_col.lightened(0.14), Color("#e6b86a"), 12, 8, 4)
	h.set_border_width_all(1)
	h.shadow_size = 1

	var p := _make_card_box(bg_col.darkened(0.18), Color("#ffd166"), 12, 8, 4)
	p.set_border_width_all(1)
	p.shadow_size = 0

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_font_override("font", ZELDA_THEME.get_adventure_font())
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color("#fff6d6"))
	btn.add_theme_color_override("font_hover_color", Color("#ffd166"))
	btn.add_theme_color_override("font_outline_color", Color("#1c120a"))
	btn.add_theme_constant_override("outline_size", 3)


func _style_input(inp: Control) -> void:
	var sb := _make_card_box(Color("#0c1017"), Color("#4b5870"), 10, 6, 4)
	sb.set_border_width_all(1)
	sb.shadow_size = 0
	inp.add_theme_stylebox_override("normal", sb)
	inp.add_theme_font_override("font", ZELDA_THEME.get_adventure_font())
	inp.add_theme_font_size_override("font_size", 13)
	inp.add_theme_color_override("font_color", Color("#fff6d6"))


func _style_lbl(lbl: Label, sz: int = 13, col: Color = Color("#fff6d6")) -> void:
	ZELDA_THEME.style_label(lbl, sz, col)


func _build_main_page() -> void:
	_main_page = Control.new()
	_main_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_main_page)

	# Titulo epico superior (centrado y responsivo)
	var title_box := PanelContainer.new()
	title_box.anchor_left = 0.5
	title_box.anchor_right = 0.5
	title_box.offset_left = -350
	title_box.offset_top = 28
	title_box.offset_right = 350
	title_box.offset_bottom = 142
	title_box.add_theme_stylebox_override("panel", _make_card_box(Color(0.08, 0.10, 0.14, 0.92), Color("#c2934e"), 20, 14, 6))
	_main_page.add_child(title_box)

	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 2)
	title_box.add_child(tv)

	var logo_rect := TextureRect.new()
	logo_rect.texture = load("res://assets/sprites/ui/panteon_logo.png")
	logo_rect.custom_minimum_size = Vector2(260, 72)
	logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tv.add_child(logo_rect)

	var sub_lbl := Label.new()
	sub_lbl.text = "MUNDO SIN GUION  •  DIOSES, MORTALES Y CAOS"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_lbl(sub_lbl, 12, Color("#b8c4d9"))
	tv.add_child(sub_lbl)

	# Panel Central: Perfil + Acciones principales (centrado)
	var center_hbox := HBoxContainer.new()
	center_hbox.anchor_left = 0.5
	center_hbox.anchor_right = 0.5
	center_hbox.anchor_top = 0.5
	center_hbox.anchor_bottom = 0.5
	center_hbox.offset_left = -420
	center_hbox.offset_top = -170
	center_hbox.offset_right = 420
	center_hbox.offset_bottom = 198
	center_hbox.add_theme_constant_override("separation", 20)
	_main_page.add_child(center_hbox)

	# Tarjeta de Identidad y Rol
	var profile_panel := PanelContainer.new()
	profile_panel.custom_minimum_size = Vector2(400, 368)
	profile_panel.add_theme_stylebox_override("panel", _make_card_box())
	center_hbox.add_child(profile_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	profile_panel.add_child(pv)

	var p_hdr := Label.new()
	p_hdr.text = "TU PERSONAJE"
	_style_lbl(p_hdr, 14, Color("#ffd166"))
	pv.add_child(p_hdr)

	_add_divider(pv)

	_name_input = LineEdit.new()
	_name_input.text = NetworkManager.local_name if NetworkManager.local_name != "Jugador" else "Alan"
	_name_input.placeholder_text = "Nombre del jugador"
	_style_input(_name_input)
	pv.add_child(_name_input)

	_role_select = OptionButton.new()
	_role_select.add_item("Dios (Rayo, Clima y Decretos)", WorldState.Role.DIOS)
	_role_select.add_item("Mortal / Explorador", WorldState.Role.MORTAL)
	_role_select.add_item("Profeta", WorldState.Role.PROFETA)
	_role_select.add_item("Gobernante", WorldState.Role.GOBERNANTE)
	_role_select.add_item("Anomalia", WorldState.Role.ANOMALIA)
	_role_select.select(1)
	_style_input(_role_select)
	_role_select.item_selected.connect(func(_i): _update_role_preview())
	pv.add_child(_role_select)

	var preview_bg := PanelContainer.new()
	preview_bg.custom_minimum_size = Vector2(0, 112)
	preview_bg.add_theme_stylebox_override("panel", _make_card_box(Color("#0c1017"), Color("#4b5870"), 12, 8, 4))
	pv.add_child(preview_bg)

	var prev_hbox := HBoxContainer.new()
	prev_hbox.add_theme_constant_override("separation", 12)
	preview_bg.add_child(prev_hbox)

	_role_preview = TextureRect.new()
	_role_preview.custom_minimum_size = Vector2(76, 92)
	_role_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_role_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	prev_hbox.add_child(_role_preview)

	_role_desc_label = Label.new()
	_role_desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role_desc_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_role_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(_role_desc_label, 12, Color("#e5dfd3"))
	prev_hbox.add_child(_role_desc_label)

	var editor_btn := Button.new()
	editor_btn.text = "PERSONALIZAR APARIENCIA (EDITOR PJ)"
	_style_btn(editor_btn, 12, Color("#89b45e"), Color("#263423"))
	editor_btn.pressed.connect(func():
		_apply_profile_to_network()
		get_tree().change_scene_to_file(EDITOR_SCENE_PATH)
	)
	pv.add_child(editor_btn)

	# Panel de Acciones del Menu
	var actions_panel := PanelContainer.new()
	actions_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_panel.add_theme_stylebox_override("panel", _make_card_box())
	center_hbox.add_child(actions_panel)

	var av := VBoxContainer.new()
	av.alignment = BoxContainer.ALIGNMENT_CENTER
	av.add_theme_constant_override("separation", 12)
	actions_panel.add_child(av)

	var m_hdr := Label.new()
	m_hdr.text = "MENU DE JUEGO"
	m_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_lbl(m_hdr, 14, Color("#ffd166"))
	av.add_child(m_hdr)

	_add_divider(av)

	var play_btn := Button.new()
	play_btn.text = "ELEGIR / CREAR MUNDO"
	_style_btn(play_btn, 15, Color("#d4a359"), Color("#2a3444"))
	play_btn.pressed.connect(func(): _show_page("worlds"))
	av.add_child(play_btn)

	var join_btn := Button.new()
	join_btn.text = "UNIRSE A PARTIDA (IP)"
	_style_btn(join_btn, 14, Color("#6d94c9"), Color("#222d3f"))
	join_btn.pressed.connect(func(): _join_popup.visible = true)
	av.add_child(join_btn)

	var settings_btn := Button.new()
	settings_btn.text = "AJUSTES Y GEMINI"
	_style_btn(settings_btn, 13, Color("#7c623d"), Color("#1e2533"))
	settings_btn.pressed.connect(func(): _settings_popup.visible = true)
	av.add_child(settings_btn)

	var quit_btn := Button.new()
	quit_btn.text = "SALIR"
	_style_btn(quit_btn, 13, Color("#a15966"), Color("#2c1d22"))
	quit_btn.pressed.connect(func(): get_tree().quit())
	av.add_child(quit_btn)

	# Pie de pagina con estado de version e IA
	var footer := PanelContainer.new()
	footer.anchor_left = 0.0
	footer.anchor_right = 1.0
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_left = 18
	footer.offset_top = -44
	footer.offset_right = -18
	footer.offset_bottom = -10
	footer.add_theme_stylebox_override("panel", _make_card_box(Color(0.06, 0.08, 0.12, 0.85), Color("#4b5870"), 14, 6, 4))
	_main_page.add_child(footer)

	var fh := HBoxContainer.new()
	footer.add_child(fh)

	var ver_lbl := Label.new()
	ver_lbl.text = "PANTEON v0.2  •  Mundo Infinito HD + Multijugador"
	ver_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_lbl(ver_lbl, 11, Color("#8d99ae"))
	fh.add_child(ver_lbl)

	var ai_badge := Label.new()
	ai_badge.text = "Gemini IA: Activa" if GeminiClient.has_valid_key() else "Gemini IA: Simulacion (configura en Ajustes)"
	_style_lbl(ai_badge, 11, Color("#95d5b2") if GeminiClient.has_valid_key() else Color("#ffd166"))
	fh.add_child(ai_badge)


func _build_worlds_page() -> void:
	_worlds_page = Control.new()
	_worlds_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_worlds_page.visible = false
	add_child(_worlds_page)

	var frame := PanelContainer.new()
	frame.position = Vector2(44, 28)
	frame.size = Vector2(1192, 660)
	frame.add_theme_stylebox_override("panel", _make_card_box())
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
	_style_lbl(w_title, 18, Color("#ffd166"))
	hdr_h.add_child(w_title)

	_add_divider(root_v)

	# Contenido dividido en Lista izquierda + Cartografia derecha
	var split_h := HBoxContainer.new()
	split_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_h.add_theme_constant_override("separation", 16)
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
	_worlds_list.add_theme_constant_override("separation", 8)
	list_scroll.add_child(_worlds_list)
	_rebuild_world_cards()

	# Creador de Mundo Personalizado
	var creator_panel := PanelContainer.new()
	creator_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#10151e"), Color("#6b593c"), 12, 10, 5))
	left_col.add_child(creator_panel)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	creator_panel.add_child(cv)

	var c_lbl := Label.new()
	c_lbl.text = "FORJAR NUEVO MUNDO"
	_style_lbl(c_lbl, 13, Color("#ffd166"))
	cv.add_child(c_lbl)

	var c_row1 := HBoxContainer.new()
	c_row1.add_theme_constant_override("separation", 6)
	cv.add_child(c_row1)

	_custom_name_input = LineEdit.new()
	_custom_name_input.placeholder_text = "Nombre del mundo (ej. Nova Terra)"
	_custom_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_input(_custom_name_input)
	c_row1.add_child(_custom_name_input)

	_custom_seed_input = LineEdit.new()
	_custom_seed_input.placeholder_text = "Semilla (numero o palabra)"
	_custom_seed_input.custom_minimum_size = Vector2(180, 0)
	_style_input(_custom_seed_input)
	c_row1.add_child(_custom_seed_input)

	var c_row2 := HBoxContainer.new()
	c_row2.add_theme_constant_override("separation", 6)
	cv.add_child(c_row2)

	_custom_diff_select = OptionButton.new()
	_custom_diff_select.add_item("Pacifico")
	_custom_diff_select.add_item("Normal")
	_custom_diff_select.add_item("Caos")
	_custom_diff_select.select(1)
	_style_input(_custom_diff_select)
	c_row2.add_child(_custom_diff_select)

	var rand_btn := Button.new()
	rand_btn.text = "Aleatorio"
	_style_btn(rand_btn, 12)
	rand_btn.pressed.connect(_on_random_world_pressed)
	c_row2.add_child(rand_btn)

	var save_btn := Button.new()
	save_btn.text = "Crear y Seleccionar"
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(save_btn, 12, Color("#89b45e"), Color("#263423"))
	save_btn.pressed.connect(_on_create_custom_world)
	c_row2.add_child(save_btn)

	# Columna Derecha: Mapa Cartografico Preview + Lanzar
	var right_col := PanelContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_stylebox_override("panel", _make_card_box(Color("#10151e"), Color("#6b593c"), 14, 12, 5))
	split_h.add_child(right_col)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right_col.add_child(rv)

	var r_hdr := Label.new()
	r_hdr.text = "PREVISUALIZACION DE BIOMAS"
	_style_lbl(r_hdr, 13, Color("#ffd166"))
	rv.add_child(r_hdr)

	var map_box := PanelContainer.new()
	map_box.add_theme_stylebox_override("panel", _make_card_box(Color("#090d13"), Color("#9a7848"), 6, 6, 4))
	rv.add_child(map_box)

	_preview_map_rect = TextureRect.new()
	_preview_map_rect.custom_minimum_size = Vector2(0, 260)
	_preview_map_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_map_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_box.add_child(_preview_map_rect)

	_world_info_label = Label.new()
	_world_info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_world_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(_world_info_label, 12, Color("#e5dfd3"))
	rv.add_child(_world_info_label)

	_host_toggle = CheckBox.new()
	_host_toggle.text = "Abrir servidor multijugador (Puerto 7777)"
	_host_toggle.add_theme_font_size_override("font_size", 12)
	_host_toggle.add_theme_color_override("font_color", Color("#90e0ef"))
	rv.add_child(_host_toggle)

	var enter_btn := Button.new()
	enter_btn.text = "ENTRAR AL MUNDO  >>>"
	_style_btn(enter_btn, 15, Color("#d4a359"), Color("#2c384a"))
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
		var is_sel := int(w["seed"]) == int(_selected_world.get("seed", -1))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_card_box(
			Color("#1b2330") if is_sel else Color("#111620"),
			Color("#ffd166") if is_sel else Color("#414d63"),
			12, 8, 4
		))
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
		_style_lbl(title, 13, Color("#ffd166"))
		txt_col.add_child(title)

		var sub := Label.new()
		sub.text = "Semilla: %d | %s" % [int(w["seed"]), str(w["rule"])]
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_lbl(sub, 11, Color("#b8c4d9"))
		txt_col.add_child(sub)

		var sel_btn := Button.new()
		sel_btn.text = "Elegido" if is_sel else "Elegir"
		_style_btn(sel_btn, 12, Color("#ffd166") if is_sel else Color("#6b778d"))
		var world_ref := w
		sel_btn.pressed.connect(func():
			_select_world(world_ref)
			_rebuild_world_cards()
		)
		row.add_child(sel_btn)

		if bool(w.get("is_saved", false)):
			var del_btn := Button.new()
			del_btn.text = "X"
			_style_btn(del_btn, 11, Color("#a15966"), Color("#2c1d22"))
			var del_seed := int(w["seed"])
			del_btn.pressed.connect(func(): _delete_saved_world(del_seed))
			row.add_child(del_btn)


func _select_world(w: Dictionary) -> void:
	_selected_world = w.duplicate()
	_generate_minimap_preview(int(w["seed"]))
	_world_info_label.text = "MUNDO: %s\nSEMILLA: %d  •  DIFICULTAD: %s\nFE INICIAL: %d%%  |  HEREJIA: %d%%\n\n%s" % [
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
			var wx := (px - half) * 2
			var wy := (py - half) * 2
			var tb := CHUNK_CLASS.sample_tile_biome(wx, wy, noise)
			var col := Color("#52b788")
			match tb:
				"Aldea Central":
					col = Color("#ffd166")
				"Rio":
					col = Color("#3a86ff")
				"Orilla":
					col = Color("#c89f72")
				"Bosque Denso":
					col = Color("#1b4332")
				"Montana Rocosa":
					col = Color("#6c757d")
				"Desierto Dorado":
					col = Color("#e9c46a")
				"Pantano Arcano":
					col = Color("#3c5a5a")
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
	_select_world(new_w)
	_rebuild_world_cards()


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
	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.02, 0.03, 0.06, 0.72)
	overlay.visible = false
	add_child(overlay)
	_join_popup = overlay

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460, 210)
	card.add_theme_stylebox_override("panel", _make_card_box())
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	var lbl := Label.new()
	lbl.text = "UNIRSE A MUNDO MULTIJUGADOR (PUERTO 7777)"
	_style_lbl(lbl, 13, Color("#ffd166"))
	v.add_child(lbl)

	_add_divider(v)

	_join_ip_input = LineEdit.new()
	_join_ip_input.text = "127.0.0.1"
	_join_ip_input.placeholder_text = "IP del Host"
	_style_input(_join_ip_input)
	v.add_child(_join_ip_input)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)

	var go_btn := Button.new()
	go_btn.text = "CONECTAR"
	go_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(go_btn, 13, Color("#89b45e"), Color("#263423"))
	go_btn.pressed.connect(_on_join_confirm)
	h.add_child(go_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "CANCELAR"
	_style_btn(cancel_btn, 13, Color("#a15966"), Color("#2c1d22"))
	cancel_btn.pressed.connect(func(): _join_popup.visible = false)
	h.add_child(cancel_btn)


func _build_settings_popup() -> void:
	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.02, 0.03, 0.06, 0.75)
	overlay.visible = false
	add_child(overlay)
	_settings_popup = overlay

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(580, 480)
	card.add_theme_stylebox_override("panel", _make_card_box())
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	card.add_child(v)

	var lbl := Label.new()
	lbl.text = "AJUSTES DE AUDIO, VIDEO E IA (GEMINI)"
	_style_lbl(lbl, 15, Color("#ffd166"))
	v.add_child(lbl)

	_add_divider(v)

	# Audio
	var audio_hdr := Label.new()
	audio_hdr.text = "AUDIO"
	_style_lbl(audio_hdr, 12, Color("#90e0ef"))
	v.add_child(audio_hdr)

	var vol_row := HBoxContainer.new()
	vol_row.add_theme_constant_override("separation", 10)
	v.add_child(vol_row)

	_vol_slider = HSlider.new()
	_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vol_slider.min_value = -36.0
	_vol_slider.max_value = 0.0
	_vol_slider.value = WorldState.music_volume_db
	_vol_slider.value_changed.connect(func(val):
		WorldState.music_volume_db = val
		if not WorldState.music_muted:
			_bgm.volume_db = val
		_update_settings_labels()
	)
	vol_row.add_child(_vol_slider)

	_vol_pct_lbl = Label.new()
	_vol_pct_lbl.custom_minimum_size = Vector2(46, 0)
	_style_lbl(_vol_pct_lbl, 12, Color("#ffd166"))
	vol_row.add_child(_vol_pct_lbl)

	_mute_btn = Button.new()
	_style_btn(_mute_btn, 11)
	_mute_btn.pressed.connect(func():
		WorldState.music_muted = not WorldState.music_muted
		_bgm.volume_db = -80.0 if WorldState.music_muted else WorldState.music_volume_db
		_update_settings_labels()
	)
	vol_row.add_child(_mute_btn)

	_add_divider(v)

	# Video
	var vid_hdr := Label.new()
	vid_hdr.text = "PANTALLA Y RENDIMIENTO"
	_style_lbl(vid_hdr, 12, Color("#90e0ef"))
	v.add_child(vid_hdr)

	var vid_row := HBoxContainer.new()
	vid_row.add_theme_constant_override("separation", 6)
	v.add_child(vid_row)

	var fs_btn := Button.new()
	fs_btn.text = "Pantalla Completa / Ventana"
	fs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(fs_btn, 11)
	fs_btn.pressed.connect(func():
		var mode := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	)
	vid_row.add_child(fs_btn)

	_vsync_btn = Button.new()
	_style_btn(_vsync_btn, 11)
	_vsync_btn.pressed.connect(func():
		WorldState.vsync_enabled = not WorldState.vsync_enabled
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if WorldState.vsync_enabled else DisplayServer.VSYNC_DISABLED)
		_update_settings_labels()
	)
	vid_row.add_child(_vsync_btn)

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 6)
	v.add_child(res_row)
	for res_opt in [[1280, 720], [1600, 900], [1920, 1080]]:
		var rw: int = res_opt[0]
		var rh: int = res_opt[1]
		var rb := Button.new()
		rb.text = "%dx%d" % [rw, rh]
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(rb, 11)
		rb.pressed.connect(func():
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(Vector2i(rw, rh))
		)
		res_row.add_child(rb)

	_add_divider(v)

	# Gemini API
	var ai_hdr := Label.new()
	ai_hdr.text = "INTELIGENCIA ARTIFICIAL (GEMINI)"
	_style_lbl(ai_hdr, 12, Color("#e0aaff"))
	v.add_child(ai_hdr)

	_api_status_label = Label.new()
	_api_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(_api_status_label, 11)
	v.add_child(_api_status_label)

	var key_row := HBoxContainer.new()
	key_row.add_theme_constant_override("separation", 6)
	v.add_child(key_row)

	_api_key_input = LineEdit.new()
	_api_key_input.secret = true
	_api_key_input.placeholder_text = "Pega aqui tu Gemini API Key (opcional, se guarda en local)"
	_api_key_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_input(_api_key_input)
	key_row.add_child(_api_key_input)

	_model_select = OptionButton.new()
	_model_select.add_item("gemini-2.5-flash")
	_model_select.add_item("gemini-2.5-pro")
	_style_input(_model_select)
	key_row.add_child(_model_select)

	var save_key_btn := Button.new()
	save_key_btn.text = "Guardar Key"
	_style_btn(save_key_btn, 11, Color("#89b45e"), Color("#263423"))
	save_key_btn.pressed.connect(_on_save_api_key)
	key_row.add_child(save_key_btn)

	_add_divider(v)

	var guide_lbl := Label.new()
	guide_lbl.text = "Controles: WASD Mover | Click/F Atacar/Picar | E Interactuar | 1-5 Acciones | TAB Gemini"
	guide_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(guide_lbl, 11, Color("#8d99ae"))
	v.add_child(guide_lbl)

	var close_btn := Button.new()
	close_btn.text = "GUARDAR Y CERRAR"
	_style_btn(close_btn, 13, Color("#d4a359"), Color("#2a3444"))
	close_btn.pressed.connect(func():
		WorldState.save_user_settings()
		_settings_popup.visible = false
	)
	v.add_child(close_btn)

	_update_settings_labels()


func _update_settings_labels() -> void:
	var pct := int(round(((_vol_slider.value + 36.0) / 36.0) * 100.0))
	_vol_pct_lbl.text = "%d%%" % pct
	_mute_btn.text = "Silenciado" if WorldState.music_muted else "Silenciar"
	_vsync_btn.text = "V-Sync: ON" if WorldState.vsync_enabled else "V-Sync: OFF"
	if GeminiClient.has_valid_key():
		_api_status_label.text = "Estado: API Key activa (Modelo: %s)" % GeminiClient.model
		_api_status_label.add_theme_color_override("font_color", Color("#95d5b2"))
	else:
		_api_status_label.text = "Estado: Modo simulacion local (pega tu clave abajo para activar Gemini real)"
		_api_status_label.add_theme_color_override("font_color", Color("#ffd166"))


func _on_save_api_key() -> void:
	var raw_key := _api_key_input.text.strip_edges()
	if raw_key == "":
		return
	var cfg := ConfigFile.new()
	cfg.set_value("gemini", "api_key", raw_key)
	cfg.set_value("gemini", "model", _model_select.get_item_text(_model_select.selected))
	cfg.save("res://secrets.cfg")
	GeminiClient.reload_credentials()
	_api_key_input.text = ""
	_update_settings_labels()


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
			desc = "Explorador agil. Tala, pica, lucha, construye defensas y ocultate en el Velo de Hierro."
		WorldState.Role.PROFETA:
			tex = TEX_SAMURAI_GREEN
			desc = "Intermediario sagrado. Cura aliados, eleva la Fe o funda tu propia secta."
		WorldState.Role.GOBERNANTE:
			tex = TEX_SAMURAI_BLUE
			desc = "Maestro de aldeas. Recauda oro, construye defensas y dicta leyes."
		WorldState.Role.ANOMALIA:
			tex = TEX_ANOMALY
			desc = "Entidad salvaje. Drena vida al atacar y evoluciona en el mundo."

	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(0, 80, 64, 80)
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
