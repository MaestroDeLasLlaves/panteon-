extends Control
## Menu Principal profesional estilo aventura: portada limpia, transiciones suaves, Cartografia de Mundos y Opciones con pestanas.

const BACKDROP_SCRIPT := preload("res://scenes/menu/MenuBackdrop.gd")
const CHUNK_CLASS := preload("res://world/WorldChunk.gd")
const ZELDA_THEME := preload("res://ui/ZeldaTheme.gd")

const LOGO_TEX := preload("res://assets/sprites/ui/panteon_logo.png")
const EDITOR_SCENE_PATH := "res://entities/character_editor/CharacterEditor.tscn"
const WORLDS_SAVE_PATH := "user://worlds.json"

const TEX_NINJA := preload("res://assets/sprites/characters/ninja_hd.png")
const TEX_SAMURAI_GREEN := preload("res://assets/sprites/characters/samurai_green_hd.png")
const TEX_SAMURAI_BLUE := preload("res://assets/sprites/characters/samurai_blue_hd.png")
const TEX_ANOMALY := preload("res://assets/sprites/characters/anomaly_hd.png")

const SFX_HOVER := preload("res://assets/audio/ui_hover.wav")
const SFX_CLICK := preload("res://assets/audio/ui_click.wav")
const SFX_OPEN := preload("res://assets/audio/ui_open.wav")

const PRESET_WORLDS: Array[Dictionary] = [
	{
		"name": "Valhalla Verde",
		"seed": 20261214,
		"difficulty": "Normal",
		"fe": 55,
		"herejia": 5,
		"hour": 9.0,
		"rule": "Valles verdes, dias apacibles y una aldea lista para prosperar.",
	},
	{
		"name": "Cenizas del Eclipse",
		"seed": 666999,
		"difficulty": "Caos",
		"fe": 25,
		"herejia": 40,
		"hour": 19.5,
		"rule": "Comienzas al caer la noche. Bestias inquietas y tension en las aldeas.",
	},
	{
		"name": "El Dorado Maldito",
		"seed": 777888,
		"difficulty": "Normal",
		"fe": 45,
		"herejia": 20,
		"hour": 11.0,
		"rule": "Ricas vetas de oro custodiadas por golems antiguos.",
	},
	{
		"name": "Pantano de los Susurros",
		"seed": 424242,
		"difficulty": "Pacifico",
		"fe": 70,
		"herejia": 10,
		"hour": 7.5,
		"rule": "Tierra mistica repleta de altares antiguos y fauna tranquila.",
	},
]

var _bgm: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _main_page: Control
var _worlds_page: Control
var _join_modal: Control
var _settings_modal: Control
var _create_world_modal: Control
var _fade_rect: ColorRect

# Identidad / Viajero
var _badge_preview: TextureRect
var _badge_name_lbl: Label
var _badge_role_lbl: Label
var _name_input: LineEdit
var _role_select: OptionButton
var _role_desc_label: Label
var _preview_time: float = 0.0

# Cartografia de mundos
var _worlds_list: VBoxContainer
var _custom_name_input: LineEdit
var _custom_seed_input: LineEdit
var _custom_diff_select: OptionButton
var _host_toggle: CheckBox
var _selected_world: Dictionary = PRESET_WORLDS[0].duplicate()
var _saved_worlds: Array[Dictionary] = []
var _preview_map_rect: TextureRect
var _world_info_label: Label

# Multijugador / Opciones
var _join_ip_input: LineEdit
var _vol_slider: HSlider
var _vol_pct_lbl: Label
var _mute_btn: Button
var _vsync_btn: Button
var _oracle_status_lbl: Label
var _oracle_key_input: LineEdit
var _model_select: OptionButton
var _settings_tabs: Array[Control] = []
var _settings_tab_btns: Array[Button] = []


func _ready() -> void:
	_load_saved_worlds()

	var backdrop := Node2D.new()
	backdrop.set_script(BACKDROP_SCRIPT)
	add_child(backdrop)

	_bgm = AudioStreamPlayer.new()
	add_child(_bgm)
	_play_menu_track("res://assets/audio/menu_awake.mp3")

	_sfx = AudioStreamPlayer.new()
	_sfx.volume_db = -6.0
	add_child(_sfx)

	_build_main_page()
	_build_worlds_page()
	_build_create_world_modal()
	_build_join_modal()
	_build_settings_modal()

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.03, 0.04, 0.07, 1.0)
	add_child(_fade_rect)

	_show_page("main", false)
	_update_role_preview()
	_select_world(_selected_world)

	var intro_tw := create_tween()
	intro_tw.tween_property(_fade_rect, "color:a", 0.0, 0.35)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _create_world_modal.visible:
			_close_modal(_create_world_modal)
		elif _join_modal.visible:
			_close_modal(_join_modal)
		elif _settings_modal.visible:
			WorldState.save_user_settings()
			_close_modal(_settings_modal)
		elif _worlds_page.visible:
			_show_page("main")


func _process(delta: float) -> void:
	_preview_time += delta
	if _badge_preview and _badge_preview.texture is AtlasTexture:
		var row := 1 + int(fmod(_preview_time * 5.0, 4.0))
		(_badge_preview.texture as AtlasTexture).region = Rect2(0, row * 80, 64, 80)


func _play_menu_track(path: String) -> void:
	var st: AudioStream = load(path)
	if st == null:
		return
	if st is AudioStreamOggVorbis:
		st.loop = true
	elif st is AudioStreamMP3:
		st.loop = true
	_bgm.stream = st
	_bgm.volume_db = -80.0 if WorldState.music_muted else WorldState.music_volume_db
	_bgm.play()


func _style_input(inp: Control) -> void:
	var sb := ZELDA_THEME.make_parchment_box(true)
	sb.bg_color = Color("#120d08")
	sb.border_color = Color("#6b4e2b")
	sb.set_border_width_all(1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.shadow_size = 0
	inp.add_theme_stylebox_override("normal", sb)
	inp.add_theme_font_override("font", ZELDA_THEME.get_adventure_font())
	inp.add_theme_font_size_override("font_size", 13)
	inp.add_theme_color_override("font_color", Color("#fff6d6"))


func _add_divider(parent: Control) -> void:
	var line := ColorRect.new()
	line.color = Color("#6b4e2b")
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(line)


func _play_sfx(stream: AudioStream) -> void:
	if WorldState.music_muted or _sfx == null or stream == null:
		return
	_sfx.stream = stream
	_sfx.play()


func _make_ribbon_button(label_text: String, font_sz: int, accent: Color) -> Button:
	var btn := Button.new()
	btn.text = "  " + label_text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(310, 44)

	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.05, 0.06, 0.08, 0.62)
	n.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	n.border_width_left = 4
	n.border_width_bottom = 1
	n.set_corner_radius_all(4)
	n.content_margin_left = 16
	n.content_margin_right = 18
	n.content_margin_top = 8
	n.content_margin_bottom = 8

	var h := n.duplicate()
	h.bg_color = Color(0.14, 0.11, 0.08, 0.88)
	h.border_color = Color("#ffd166")
	h.border_width_left = 6
	h.border_width_top = 1
	h.border_width_right = 1
	h.border_width_bottom = 1

	var p := h.duplicate()
	p.bg_color = Color(0.08, 0.06, 0.04, 0.95)

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_font_override("font", ZELDA_THEME.get_adventure_font())
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color("#fff6d6"))
	btn.add_theme_color_override("font_hover_color", Color("#ffd166"))
	btn.add_theme_color_override("font_outline_color", Color("#0b0805"))
	btn.add_theme_constant_override("outline_size", 4)

	btn.pivot_offset = Vector2(0, 22)
	btn.mouse_entered.connect(func():
		_play_sfx(SFX_HOVER)
		btn.text = "◆ " + label_text
		var tw := create_tween()
		tw.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.09).set_trans(Tween.TRANS_QUAD)
	)
	btn.mouse_exited.connect(func():
		btn.text = "  " + label_text
		var tw := create_tween()
		tw.tween_property(btn, "scale", Vector2.ONE, 0.1)
	)
	btn.pressed.connect(func(): _play_sfx(SFX_CLICK))
	return btn


func _build_main_page() -> void:
	_main_page = Control.new()
	_main_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_main_page)

	# 1. Emblema PANTEON a la izquierda-arriba dejando ver el valle iluminado
	var logo_box := VBoxContainer.new()
	logo_box.anchor_left = 0.0
	logo_box.anchor_top = 0.0
	logo_box.offset_left = 48
	logo_box.offset_top = 28
	logo_box.offset_right = 490
	logo_box.offset_bottom = 250
	logo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	logo_box.add_theme_constant_override("separation", 2)
	_main_page.add_child(logo_box)

	var logo_rect := TextureRect.new()
	logo_rect.texture = LOGO_TEX
	logo_rect.custom_minimum_size = Vector2(430, 178)
	logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo_box.add_child(logo_rect)

	var sub_lbl := Label.new()
	sub_lbl.text = "CRONICAS DE UN MUNDO SIN GUION"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ZELDA_THEME.style_label(sub_lbl, 14, Color("#ffd166"))
	logo_box.add_child(sub_lbl)

	# 2. Cintas flotantes de Menu sin caja tosca alrededor
	var mv := VBoxContainer.new()
	mv.anchor_left = 0.0
	mv.anchor_top = 1.0
	mv.anchor_bottom = 1.0
	mv.offset_left = 64
	mv.offset_top = -310
	mv.offset_right = 390
	mv.offset_bottom = -42
	mv.add_theme_constant_override("separation", 10)
	_main_page.add_child(mv)

	var play_btn := _make_ribbon_button("NUEVA AVENTURA", 17, Color("#ffd166"))
	play_btn.pressed.connect(func():
		_play_sfx(SFX_OPEN)
		_show_page("worlds")
	)
	mv.add_child(play_btn)

	var join_btn := _make_ribbon_button("MULTIJUGADOR", 15, Color("#6d94c9"))
	join_btn.pressed.connect(func():
		_play_sfx(SFX_OPEN)
		_open_modal(_join_modal)
	)
	mv.add_child(join_btn)

	var editor_btn := _make_ribbon_button("TALLER DE PERSONAJE", 15, Color("#89b45e"))
	editor_btn.pressed.connect(func():
		_apply_profile_to_network()
		_fade_to_scene(EDITOR_SCENE_PATH)
	)
	mv.add_child(editor_btn)

	var opt_btn := _make_ribbon_button("OPCIONES", 15, Color("#c89b3c"))
	opt_btn.pressed.connect(func():
		_play_sfx(SFX_OPEN)
		_open_modal(_settings_modal)
	)
	mv.add_child(opt_btn)

	var quit_btn := _make_ribbon_button("SALIR", 14, Color("#a15966"))
	quit_btn.pressed.connect(func(): get_tree().quit())
	mv.add_child(quit_btn)

	# 3. Medallon del Viajero actual en esquina inferior derecha
	var badge := PanelContainer.new()
	badge.anchor_left = 1.0
	badge.anchor_right = 1.0
	badge.anchor_top = 1.0
	badge.anchor_bottom = 1.0
	badge.offset_left = -286
	badge.offset_top = -90
	badge.offset_right = -24
	badge.offset_bottom = -18
	var b_sb := ZELDA_THEME.make_parchment_box(true)
	b_sb.bg_color = Color(0.06, 0.06, 0.08, 0.72)
	b_sb.set_border_width_all(1)
	badge.add_theme_stylebox_override("panel", b_sb)
	_main_page.add_child(badge)

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	badge.add_child(bh)

	_badge_preview = TextureRect.new()
	_badge_preview.custom_minimum_size = Vector2(50, 56)
	_badge_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bh.add_child(_badge_preview)

	var bv := VBoxContainer.new()
	bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bh.add_child(bv)

	_badge_name_lbl = Label.new()
	ZELDA_THEME.style_label(_badge_name_lbl, 14, Color("#ffd166"))
	bv.add_child(_badge_name_lbl)

	_badge_role_lbl = Label.new()
	ZELDA_THEME.style_label(_badge_role_lbl, 12, Color("#e5dfd3"))
	bv.add_child(_badge_role_lbl)


func _build_worlds_page() -> void:
	_worlds_page = Control.new()
	_worlds_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_worlds_page.visible = false
	add_child(_worlds_page)

	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 38
	frame.offset_top = 24
	frame.offset_right = -38
	frame.offset_bottom = -24
	frame.add_theme_stylebox_override("panel", ZELDA_THEME.make_parchment_box(true))
	_worlds_page.add_child(frame)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	frame.add_child(root_v)

	# Cabecera
	var hdr_h := HBoxContainer.new()
	hdr_h.add_theme_constant_override("separation", 12)
	root_v.add_child(hdr_h)

	var back_btn := Button.new()
	back_btn.text = "< VOLVER"
	ZELDA_THEME.style_button(back_btn, 13)
	back_btn.pressed.connect(func(): _show_page("main"))
	hdr_h.add_child(back_btn)

	var w_title := Label.new()
	w_title.text = "CARTOGRAFIA DE MUNDOS"
	w_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ZELDA_THEME.style_label(w_title, 20, Color("#ffd166"))
	hdr_h.add_child(w_title)

	var new_w_btn := Button.new()
	new_w_btn.text = "+ FORJAR NUEVO MUNDO"
	ZELDA_THEME.style_button(new_w_btn, 13, Color("#89b45e"))
	new_w_btn.pressed.connect(func(): _open_modal(_create_world_modal))
	hdr_h.add_child(new_w_btn)

	_add_divider(root_v)

	var split_h := HBoxContainer.new()
	split_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_h.add_theme_constant_override("separation", 16)
	root_v.add_child(split_h)

	# Izquierda: Lista limpia de regiones
	var list_scroll := ScrollContainer.new()
	list_scroll.custom_minimum_size = Vector2(530, 0)
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split_h.add_child(list_scroll)

	_worlds_list = VBoxContainer.new()
	_worlds_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_worlds_list.add_theme_constant_override("separation", 8)
	list_scroll.add_child(_worlds_list)
	_rebuild_world_cards()

	# Derecha: Mapa + Viajero + Lanzar
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", ZELDA_THEME.make_parchment_box(true))
	split_h.add_child(right_card)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right_card.add_child(rv)

	var top_r := HBoxContainer.new()
	top_r.add_theme_constant_override("separation", 14)
	rv.add_child(top_r)

	var map_frame := PanelContainer.new()
	map_frame.add_theme_stylebox_override("panel", ZELDA_THEME.make_parchment_box(false))
	top_r.add_child(map_frame)

	_preview_map_rect = TextureRect.new()
	_preview_map_rect.custom_minimum_size = Vector2(210, 210)
	_preview_map_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	map_frame.add_child(_preview_map_rect)

	_world_info_label = Label.new()
	_world_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_world_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ZELDA_THEME.style_label(_world_info_label, 13, Color("#fff6d6"))
	top_r.add_child(_world_info_label)

	_add_divider(rv)

	# Perfil del viajero justo antes de partir
	var prof_lbl := Label.new()
	prof_lbl.text = "VIAJERO Y ROL DE PARTIDA"
	ZELDA_THEME.style_label(prof_lbl, 12, Color("#ffd166"))
	rv.add_child(prof_lbl)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 8)
	rv.add_child(p_row)

	_name_input = LineEdit.new()
	_name_input.text = NetworkManager.local_name if NetworkManager.local_name != "Jugador" else "Alan"
	_name_input.placeholder_text = "Nombre del viajero"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.text_changed.connect(func(_t): _update_role_preview())
	_style_input(_name_input)
	p_row.add_child(_name_input)

	_role_select = OptionButton.new()
	_role_select.add_item("Dios (Camara y Milagros)", WorldState.Role.DIOS)
	_role_select.add_item("Mortal / Explorador", WorldState.Role.MORTAL)
	_role_select.add_item("Profeta", WorldState.Role.PROFETA)
	_role_select.add_item("Gobernante", WorldState.Role.GOBERNANTE)
	_role_select.add_item("Anomalia", WorldState.Role.ANOMALIA)
	_role_select.select(NetworkManager.local_role)
	_role_select.item_selected.connect(func(_i): _update_role_preview())
	_style_input(_role_select)
	p_row.add_child(_role_select)

	_role_desc_label = Label.new()
	_role_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ZELDA_THEME.style_label(_role_desc_label, 12, Color("#b8c4d9"))
	rv.add_child(_role_desc_label)

	_host_toggle = CheckBox.new()
	_host_toggle.text = "Abrir mundo a amigos (Servidor Multijugador :7777)"
	_host_toggle.add_theme_font_override("font", ZELDA_THEME.get_adventure_font())
	_host_toggle.add_theme_font_size_override("font_size", 12)
	_host_toggle.add_theme_color_override("font_color", Color("#e5dfd3"))
	rv.add_child(_host_toggle)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer)

	var enter_btn := Button.new()
	enter_btn.text = "PARTIR A LA AVENTURA"
	ZELDA_THEME.style_button(enter_btn, 16, Color("#ffd166"))
	enter_btn.pressed.connect(_on_enter_world_pressed)
	rv.add_child(enter_btn)


func _build_create_world_modal() -> void:
	var modal_data := _create_modal_shell(Vector2(500, 310), "FORJAR NUEVO MUNDO")
	_create_world_modal = modal_data["overlay"]
	var v: VBoxContainer = modal_data["body"]

	_custom_name_input = LineEdit.new()
	_custom_name_input.placeholder_text = "Nombre de la region (ej. Hyrule Norte)"
	_style_input(_custom_name_input)
	v.add_child(_custom_name_input)

	var r_seed := HBoxContainer.new()
	r_seed.add_theme_constant_override("separation", 8)
	v.add_child(r_seed)

	_custom_seed_input = LineEdit.new()
	_custom_seed_input.placeholder_text = "Semilla (numero o palabra)"
	_custom_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_input(_custom_seed_input)
	r_seed.add_child(_custom_seed_input)

	var rand_btn := Button.new()
	rand_btn.text = "Azar"
	ZELDA_THEME.style_button(rand_btn, 12)
	rand_btn.pressed.connect(_on_random_world_pressed)
	r_seed.add_child(rand_btn)

	_custom_diff_select = OptionButton.new()
	_custom_diff_select.add_item("Pacifico")
	_custom_diff_select.add_item("Normal")
	_custom_diff_select.add_item("Caos")
	_custom_diff_select.select(1)
	_style_input(_custom_diff_select)
	v.add_child(_custom_diff_select)

	var btn_h := HBoxContainer.new()
	btn_h.add_theme_constant_override("separation", 8)
	v.add_child(btn_h)

	var ok_btn := Button.new()
	ok_btn.text = "CREAR MUNDO"
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ZELDA_THEME.style_button(ok_btn, 13, Color("#89b45e"))
	ok_btn.pressed.connect(func():
		_on_create_custom_world()
		_close_modal(_create_world_modal)
	)
	btn_h.add_child(ok_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "CANCELAR"
	ZELDA_THEME.style_button(cancel_btn, 13, Color("#a15966"))
	cancel_btn.pressed.connect(func(): _close_modal(_create_world_modal))
	btn_h.add_child(cancel_btn)


func _build_join_modal() -> void:
	var modal_data := _create_modal_shell(Vector2(470, 260), "UNIRSE A PARTIDA")
	_join_modal = modal_data["overlay"]
	var v: VBoxContainer = modal_data["body"]

	var hint := Label.new()
	hint.text = "Introduce la direccion IP del anfitrion (puerto 7777):"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ZELDA_THEME.style_label(hint, 12, Color("#e5dfd3"))
	v.add_child(hint)

	_join_ip_input = LineEdit.new()
	_join_ip_input.text = "127.0.0.1"
	_join_ip_input.placeholder_text = "Ej: 127.0.0.1 o IP VPN"
	_style_input(_join_ip_input)
	v.add_child(_join_ip_input)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)

	var go_btn := Button.new()
	go_btn.text = "CONECTAR"
	go_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ZELDA_THEME.style_button(go_btn, 13, Color("#89b45e"))
	go_btn.pressed.connect(_on_join_confirm)
	h.add_child(go_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "VOLVER"
	ZELDA_THEME.style_button(cancel_btn, 13, Color("#a15966"))
	cancel_btn.pressed.connect(func(): _close_modal(_join_modal))
	h.add_child(cancel_btn)


func _build_settings_modal() -> void:
	var modal_data := _create_modal_shell(Vector2(620, 440), "OPCIONES")
	_settings_modal = modal_data["overlay"]
	var v: VBoxContainer = modal_data["body"]

	# Barra de Pestanas limpia
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 6)
	v.add_child(tab_bar)

	var tab_names := ["Audio", "Pantalla", "Controles", "Oraculo"]
	_settings_tabs.clear()
	_settings_tab_btns.clear()

	var body_holder := Control.new()
	body_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body_holder)

	for i in range(tab_names.size()):
		var tb := Button.new()
		tb.text = tab_names[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ZELDA_THEME.style_button(tb, 12)
		var idx := i
		tb.pressed.connect(func(): _switch_settings_tab(idx))
		tab_bar.add_child(tb)
		_settings_tab_btns.append(tb)

		var page := VBoxContainer.new()
		page.set_anchors_preset(Control.PRESET_FULL_RECT)
		page.add_theme_constant_override("separation", 10)
		page.visible = (i == 0)
		body_holder.add_child(page)
		_settings_tabs.append(page)

	# TAB 0: Audio
	var t_audio: VBoxContainer = _settings_tabs[0]
	var al1 := Label.new()
	al1.text = "Volumen Musical"
	ZELDA_THEME.style_label(al1, 13, Color("#ffd166"))
	t_audio.add_child(al1)

	var vol_row := HBoxContainer.new()
	vol_row.add_theme_constant_override("separation", 10)
	t_audio.add_child(vol_row)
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
	_vol_pct_lbl.custom_minimum_size = Vector2(48, 0)
	ZELDA_THEME.style_label(_vol_pct_lbl, 12, Color("#ffd166"))
	vol_row.add_child(_vol_pct_lbl)

	_mute_btn = Button.new()
	ZELDA_THEME.style_button(_mute_btn, 12)
	_mute_btn.pressed.connect(func():
		WorldState.music_muted = not WorldState.music_muted
		_bgm.volume_db = -80.0 if WorldState.music_muted else WorldState.music_volume_db
		_update_settings_labels()
	)
	vol_row.add_child(_mute_btn)

	var al2 := Label.new()
	al2.text = "Melodia de Prueba"
	ZELDA_THEME.style_label(al2, 13, Color("#ffd166"))
	t_audio.add_child(al2)

	var track_row := HBoxContainer.new()
	track_row.add_theme_constant_override("separation", 8)
	t_audio.add_child(track_row)
	for trk in [["Aventura", "res://assets/audio/menu_awake.mp3"], ["Aldea", "res://assets/audio/town_rpg.mp3"], ["Combate", "res://assets/audio/battle_rpg.mp3"]]:
		var tb := Button.new()
		tb.text = trk[0]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ZELDA_THEME.style_button(tb, 12)
		var p_str: String = trk[1]
		tb.pressed.connect(func(): _play_menu_track(p_str))
		track_row.add_child(tb)

	# TAB 1: Pantalla
	var t_vid: VBoxContainer = _settings_tabs[1]
	var vl1 := Label.new()
	vl1.text = "Modo de Ventana y Sincronizacion"
	ZELDA_THEME.style_label(vl1, 13, Color("#ffd166"))
	t_vid.add_child(vl1)

	var vr1 := HBoxContainer.new()
	vr1.add_theme_constant_override("separation", 8)
	t_vid.add_child(vr1)
	var fs_btn := Button.new()
	fs_btn.text = "Alternar Pantalla Completa"
	fs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ZELDA_THEME.style_button(fs_btn, 12)
	fs_btn.pressed.connect(func():
		var m := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	)
	vr1.add_child(fs_btn)

	_vsync_btn = Button.new()
	ZELDA_THEME.style_button(_vsync_btn, 12)
	_vsync_btn.pressed.connect(func():
		WorldState.vsync_enabled = not WorldState.vsync_enabled
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if WorldState.vsync_enabled else DisplayServer.VSYNC_DISABLED)
		_update_settings_labels()
	)
	vr1.add_child(_vsync_btn)

	var vl2 := Label.new()
	vl2.text = "Resolucion de Ventana"
	ZELDA_THEME.style_label(vl2, 13, Color("#ffd166"))
	t_vid.add_child(vl2)

	var vr2 := HBoxContainer.new()
	vr2.add_theme_constant_override("separation", 8)
	t_vid.add_child(vr2)
	for res_opt in [[1280, 720], [1600, 900], [1920, 1080]]:
		var rw: int = res_opt[0]
		var rh: int = res_opt[1]
		var rb := Button.new()
		rb.text = "%dx%d" % [rw, rh]
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ZELDA_THEME.style_button(rb, 12)
		rb.pressed.connect(func():
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(Vector2i(rw, rh))
		)
		vr2.add_child(rb)

	# TAB 2: Controles
	var t_ctrl: VBoxContainer = _settings_tabs[2]
	for pair in [
		["WASD / Flechas", "Mover al personaje o camara divina"],
		["Espacio", "Esquivar / Dash rapido"],
		["Click / F", "Atacar enemigos, talar arboles y picar vetas"],
		["E", "Interactuar con altares y entorno"],
		["1  /  5", "Comer alimento  /  Beber o llenar agua del rio"],
		["2  /  4", "Construir estructura  /  Abrir Mesa de Crafteo"],
		["3  /  TAB", "Poder especial del rol  /  Plegarias y Decretos"],
	]:
		var cr := HBoxContainer.new()
		t_ctrl.add_child(cr)
		var kl := Label.new()
		kl.text = pair[0]
		kl.custom_minimum_size = Vector2(150, 0)
		ZELDA_THEME.style_label(kl, 12, Color("#ffd166"))
		cr.add_child(kl)
		var dl := Label.new()
		dl.text = pair[1]
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ZELDA_THEME.style_label(dl, 12, Color("#e5dfd3"))
		cr.add_child(dl)

	# TAB 3: Oraculo (discreto)
	var t_ora: VBoxContainer = _settings_tabs[3]
	var ol1 := Label.new()
	ol1.text = "Configuracion del Oraculo Narrativo"
	ZELDA_THEME.style_label(ol1, 13, Color("#ffd166"))
	t_ora.add_child(ol1)

	_oracle_status_lbl = Label.new()
	_oracle_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ZELDA_THEME.style_label(_oracle_status_lbl, 12, Color("#e5dfd3"))
	t_ora.add_child(_oracle_status_lbl)

	var kr := HBoxContainer.new()
	kr.add_theme_constant_override("separation", 6)
	t_ora.add_child(kr)

	_oracle_key_input = LineEdit.new()
	_oracle_key_input.secret = true
	_oracle_key_input.placeholder_text = "Clave del Oraculo (opcional)"
	_oracle_key_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_input(_oracle_key_input)
	kr.add_child(_oracle_key_input)

	_model_select = OptionButton.new()
	_model_select.add_item("gemini-2.5-flash")
	_model_select.add_item("gemini-2.5-pro")
	_style_input(_model_select)
	kr.add_child(_model_select)

	var save_k := Button.new()
	save_k.text = "Guardar"
	ZELDA_THEME.style_button(save_k, 12, Color("#89b45e"))
	save_k.pressed.connect(_on_save_api_key)
	kr.add_child(save_k)

	var close_btn := Button.new()
	close_btn.text = "GUARDAR Y CERRAR"
	ZELDA_THEME.style_button(close_btn, 13, Color("#d4a359"))
	close_btn.pressed.connect(func():
		WorldState.save_user_settings()
		_close_modal(_settings_modal)
	)
	v.add_child(close_btn)

	_switch_settings_tab(0)
	_update_settings_labels()


func _create_modal_shell(card_size: Vector2, title_text: String) -> Dictionary:
	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.02, 0.03, 0.05, 0.76)
	overlay.visible = false
	add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = card_size
	card.pivot_offset = card_size * 0.5
	card.add_theme_stylebox_override("panel", ZELDA_THEME.make_parchment_box(true))
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	var title := Label.new()
	title.text = title_text
	ZELDA_THEME.style_label(title, 16, Color("#ffd166"))
	v.add_child(title)
	_add_divider(v)

	return {"overlay": overlay, "card": card, "body": v}


func _switch_settings_tab(idx: int) -> void:
	for i in range(_settings_tabs.size()):
		_settings_tabs[i].visible = (i == idx)
		_settings_tab_btns[i].modulate = Color("#ffd166") if i == idx else Color(0.85, 0.85, 0.85)


func _open_modal(modal_overlay: Control) -> void:
	modal_overlay.visible = true
	modal_overlay.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(modal_overlay, "modulate:a", 1.0, 0.16)


func _close_modal(modal_overlay: Control) -> void:
	var tw := create_tween()
	tw.tween_property(modal_overlay, "modulate:a", 0.0, 0.14)
	tw.tween_callback(func(): modal_overlay.visible = false)


func _show_page(page_name: String, animate: bool = true) -> void:
	var target := _main_page if page_name == "main" else _worlds_page
	var other := _worlds_page if page_name == "main" else _main_page
	other.visible = false
	target.visible = true
	if animate:
		target.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(target, "modulate:a", 1.0, 0.22)


func _fade_to_scene(scene_path: String) -> void:
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.28)
	tw.tween_callback(func(): get_tree().change_scene_to_file(scene_path))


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
		card.add_theme_stylebox_override("panel", ZELDA_THEME.make_parchment_box(true))
		_worlds_list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var txt_col := VBoxContainer.new()
		txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(txt_col)

		var diff_str := str(w["difficulty"])
		var diff_col := Color("#95d5b2") if diff_str == "Pacifico" else (Color("#ff6b6b") if diff_str == "Caos" else Color("#ffd166"))
		var title := Label.new()
		title.text = "%s  •  %s" % [str(w["name"]), diff_str]
		ZELDA_THEME.style_label(title, 14, diff_col)
		txt_col.add_child(title)

		var sub := Label.new()
		sub.text = str(w["rule"])
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ZELDA_THEME.style_label(sub, 11, Color("#e5dfd3"))
		txt_col.add_child(sub)

		var sel_btn := Button.new()
		sel_btn.text = "Seleccionar"
		ZELDA_THEME.style_button(sel_btn, 11)
		var world_ref := w
		sel_btn.pressed.connect(func(): _select_world(world_ref))
		row.add_child(sel_btn)

		if bool(w.get("is_saved", false)):
			var del_btn := Button.new()
			del_btn.text = "X"
			ZELDA_THEME.style_button(del_btn, 11, Color("#a15966"))
			var del_seed := int(w["seed"])
			del_btn.pressed.connect(func(): _delete_saved_world(del_seed))
			row.add_child(del_btn)


func _select_world(w: Dictionary) -> void:
	_selected_world = w.duplicate()
	_generate_minimap_preview(int(w["seed"]))
	_world_info_label.text = "%s\n\nDificultad: %s\nSemilla: %d\n\n%s" % [
		str(w["name"]).to_upper(),
		str(w["difficulty"]),
		int(w["seed"]),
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
			var tb := CHUNK_CLASS.sample_tile_biome((px - half) * 2, (py - half) * 2, noise)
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
	img.resize(210, 210, Image.INTERPOLATE_NEAREST)
	_preview_map_rect.texture = ImageTexture.create_from_image(img)


func _on_random_world_pressed() -> void:
	var prefixes := ["Tierras de", "Reino de", "Valle de", "Islas de", "Costa de"]
	var roots := ["Aethel", "Solaria", "Vesper", "Drakoria", "Bruma", "Eldora"]
	_custom_name_input.text = "%s %s" % [prefixes[randi() % prefixes.size()], roots[randi() % roots.size()]]
	_custom_seed_input.text = str(randi_range(100000, 9999999))


func _on_create_custom_world() -> void:
	var w_name := _custom_name_input.text.strip_edges()
	if w_name == "":
		w_name = "Region Inexplorada"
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
		"rule": "Region fundada por %s (%s)." % [_name_input.text, diff],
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


func _update_settings_labels() -> void:
	var pct := int(round(((_vol_slider.value + 36.0) / 36.0) * 100.0))
	_vol_pct_lbl.text = "%d%%" % pct
	_mute_btn.text = "Silenciado" if WorldState.music_muted else "Silenciar"
	_vsync_btn.text = "V-Sync: ON" if WorldState.vsync_enabled else "V-Sync: OFF"
	if GeminiClient.has_valid_key():
		_oracle_status_lbl.text = "Oraculo conectado y activo (%s)." % GeminiClient.model
		_oracle_status_lbl.add_theme_color_override("font_color", Color("#95d5b2"))
	else:
		_oracle_status_lbl.text = "Oraculo en modo clasico local (introduce una clave si deseas respuestas dinamicas)."
		_oracle_status_lbl.add_theme_color_override("font_color", Color("#ffd166"))


func _on_save_api_key() -> void:
	var raw_key := _oracle_key_input.text.strip_edges()
	if raw_key == "":
		return
	var cfg := ConfigFile.new()
	cfg.set_value("gemini", "api_key", raw_key)
	cfg.set_value("gemini", "model", _model_select.get_item_text(_model_select.selected))
	cfg.save("res://secrets.cfg")
	GeminiClient.reload_credentials()
	_oracle_key_input.text = ""
	_update_settings_labels()


func _update_role_preview() -> void:
	var role_id := _role_select.get_selected_id()
	var tex: Texture2D = TEX_NINJA
	var desc := ""
	match role_id:
		WorldState.Role.DIOS:
			tex = TEX_SAMURAI_BLUE
			desc = "Vista aerea divina. Invocas rayos, moldeas el clima y escuchas plegarias."
		WorldState.Role.MORTAL:
			tex = TEX_NINJA
			desc = "Explorador agil. Tala, pica, lucha, construye defensas y ocultate en el Velo de Hierro."
		WorldState.Role.PROFETA:
			tex = TEX_SAMURAI_GREEN
			desc = "Guias a las aldeas. Sanas aliados y elevas la Fe o desatas la herejia."
		WorldState.Role.GOBERNANTE:
			tex = TEX_SAMURAI_BLUE
			desc = "Lider civil. Recaudas oro, levantas defensas y diriges la ciudad."
		WorldState.Role.ANOMALIA:
			tex = TEX_ANOMALY
			desc = "Entidad salvaje. Drenas vitalidad al golpear y mutas en la sombra."

	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(0, 80, 64, 80)
	_badge_preview.texture = at
	_badge_name_lbl.text = _name_input.text if _name_input.text.strip_edges() != "" else "Viajero"
	_badge_role_lbl.text = WorldState.role_to_string(role_id)
	_role_desc_label.text = desc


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
	_fade_to_scene("res://scenes/menu/LoadingScreen.tscn")


func _on_join_confirm() -> void:
	_apply_profile_to_network()
	WorldState.pending_auto_host = false
	WorldState.pending_join_ip = _join_ip_input.text.strip_edges()
	_fade_to_scene("res://scenes/menu/LoadingScreen.tscn")
