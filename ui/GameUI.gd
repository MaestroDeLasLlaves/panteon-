extends CanvasLayer
## HUD unificado con el estilo pixel-art de Ninja Adventure (9-slice panels, fuente pixel e iconos).

const FONT_PIXEL := preload("res://assets/theme/font_normal.ttf")
const TEX_PANEL := preload("res://assets/theme/theme_1/nine_path_panel.png")
const TEX_PANEL_BG := preload("res://assets/theme/theme_1/nine_path_bg.png")
const TEX_BTN_NORMAL := preload("res://assets/theme/theme_1/button_normal.png")
const TEX_BTN_HOVER := preload("res://assets/theme/theme_1/button_hover.png")
const TEX_BTN_PRESSED := preload("res://assets/theme/theme_1/button_pressed.png")
const TEX_LIFE_BAR := preload("res://assets/theme/theme_1/life_bar.png")
const TEX_LIFE_BG := preload("res://assets/theme/theme_1/life_bar_bg.png")

const ICON_HEART := preload("res://assets/sprites/ui/heart.png")
const ICON_SWORD := preload("res://assets/sprites/weapons/big_sword.png")
const ICON_CRATE := preload("res://assets/sprites/props/crate.png")
const ICON_BOOK := preload("res://assets/sprites/weapons/book.png")

var _name_input: LineEdit
var _ip_input: LineEdit
var _role_select: OptionButton
var _status_label: Label
var _time_label: Label
var _biome_label: Label
var _resources_label: Label

var _fe_bar: ProgressBar
var _miedo_bar: ProgressBar
var _herejia_bar: ProgressBar
var _mana_bar: ProgressBar
var _hp_bar: ProgressBar
var _thirst_bar: ProgressBar
var _xp_bar: ProgressBar
var _temp_label: Label

var _left_panel: PanelContainer
var _craft_panel: PanelContainer
var _log_panel: PanelContainer
var _gemini_panel: PanelContainer

var _prayers_box: VBoxContainer
var _chronicle_log: RichTextLabel
var _intent_input: LineEdit

var _build_btn: Button
var _drink_btn: Button
var _skill_btn: Button
var _prayer_btn: Button
var _forge_btn: Button
var _speech_btn: Button

var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_body: Label
var _banner_tween: Tween

var _build_options: Array[String] = ["fogata", "muro", "torreta"]
var _build_idx: int = 0


func _ready() -> void:
	layer = 10
	_build_ui()

	WorldState.stats_changed.connect(_on_stats_changed)
	WorldState.time_changed.connect(_on_time_changed)
	WorldState.chronicle_added.connect(_on_chronicle_added)
	AtomicActions.announcement_received.connect(_show_banner)

	ContractManager.prayer_received.connect(_on_prayer_received)
	ContractManager.prayer_resolved.connect(_on_prayer_resolved)

	NetworkManager.connection_status_changed.connect(_on_connection_status)
	NetworkManager.players_updated.connect(_on_players_updated)
	GeminiClient.request_failed.connect(_on_gemini_error)

	_refresh_stats()
	_refresh_role_buttons()
	_refresh_chronicle("[color=#457b9d][CONTROLES][/color] WASD: Mover | Click/F: Talar/Picar/Atacar | E: Interactuar | Espacio: Dash | 1-3: Acciones")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is LineEdit or focus_owner is TextEdit:
			return
		if event.keycode == KEY_4:
			_craft_panel.visible = not _craft_panel.visible
		elif event.keycode == KEY_TAB:
			_gemini_panel.visible = not _gemini_panel.visible


func _make_pixel_panel_style(use_alt: bool = false) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = TEX_PANEL_BG if use_alt else TEX_PANEL
	sb.texture_margin_left = 5
	sb.texture_margin_right = 5
	sb.texture_margin_top = 5
	sb.texture_margin_bottom = 5
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _style_button(btn: Button, icon_tex: Texture2D = null, tint: Color = Color.WHITE) -> void:
	var normal := StyleBoxTexture.new()
	normal.texture = TEX_BTN_NORMAL
	normal.texture_margin_left = 4
	normal.texture_margin_right = 4
	normal.texture_margin_top = 2
	normal.texture_margin_bottom = 2
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	normal.modulate_color = tint

	var hover := normal.duplicate()
	hover.texture = TEX_BTN_HOVER

	var pressed := normal.duplicate()
	pressed.texture = TEX_BTN_PRESSED

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_font_override("font", FONT_PIXEL)
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", Color("#2b2118"))
	btn.add_theme_color_override("font_hover_color", Color("#000000"))
	if icon_tex:
		btn.icon = icon_tex


func _style_label(lbl: Label, sz: int = 11, col: Color = Color("#2b2118")) -> void:
	lbl.add_theme_font_override("font", FONT_PIXEL)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)


func _make_bar(title_txt: String, fill_col: Color, parent: Node, w: int = 82) -> ProgressBar:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)

	var lbl := Label.new()
	lbl.text = title_txt
	_style_label(lbl, 10, Color("#2b2118"))
	box.add_child(lbl)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(w, 14)
	bar.show_percentage = true
	bar.add_theme_font_override("font", FONT_PIXEL)
	bar.add_theme_font_size_override("font_size", 9)

	var bg := StyleBoxTexture.new()
	bg.texture = TEX_LIFE_BG
	bg.texture_margin_left = 3
	bg.texture_margin_right = 3
	bg.texture_margin_top = 1
	bg.texture_margin_bottom = 1

	var fill := StyleBoxTexture.new()
	fill.texture = TEX_LIFE_BAR
	fill.texture_margin_left = 3
	fill.texture_margin_right = 3
	fill.texture_margin_top = 1
	fill.texture_margin_bottom = 1
	fill.modulate_color = fill_col

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	box.add_child(bar)
	return bar


func _build_ui() -> void:
	# Icono de corazon de 16x16 recortado del spritesheet heart.png (80x16)
	var heart_atlas := AtlasTexture.new()
	heart_atlas.atlas = ICON_HEART
	heart_atlas.region = Rect2(0, 0, 16, 16)

	# 1. Barra superior estilo pergamino pixel-art
	var top_bar := PanelContainer.new()
	top_bar.position = Vector2(12, 10)
	top_bar.size = Vector2(1256, 62)
	top_bar.add_theme_stylebox_override("panel", _make_pixel_panel_style())
	add_child(top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 10)
	top_bar.add_child(top_hbox)

	var menu_btn := Button.new()
	menu_btn.text = "Red/Rol"
	_style_button(menu_btn)
	menu_btn.pressed.connect(func(): _left_panel.visible = not _left_panel.visible)
	top_hbox.add_child(menu_btn)

	var heart_rect := TextureRect.new()
	heart_rect.texture = heart_atlas
	heart_rect.custom_minimum_size = Vector2(24, 24)
	heart_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_hbox.add_child(heart_rect)

	_hp_bar = _make_bar("SALUD", Color("#e63946"), top_hbox, 78)
	_hp_bar.value = 100
	_thirst_bar = _make_bar("SED", Color("#00b4d8"), top_hbox, 70)
	_thirst_bar.value = 100
	_xp_bar = _make_bar("XP", Color("#3a86ff"), top_hbox, 66)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(info_vbox)

	var line1 := HBoxContainer.new()
	line1.add_theme_constant_override("separation", 14)
	info_vbox.add_child(line1)

	_time_label = Label.new()
	_time_label.text = "Dia 1 - 09:00"
	_style_label(_time_label, 11, Color("#6b3e1b"))
	line1.add_child(_time_label)

	_biome_label = Label.new()
	_biome_label.text = "Aldea Central"
	_style_label(_biome_label, 11, Color("#1d3557"))
	line1.add_child(_biome_label)

	_temp_label = Label.new()
	_temp_label.text = "22°C"
	_style_label(_temp_label, 11, Color("#2a9d8f"))
	line1.add_child(_temp_label)

	_status_label = Label.new()
	_status_label.text = "Local"
	_style_label(_status_label, 10, Color("#495057"))
	line1.add_child(_status_label)

	_resources_label = Label.new()
	_resources_label.text = "Nv.1 | Mad:6 | Pie:4 | Oro:5 | Com:3 | Ese:0"
	_style_label(_resources_label, 11, Color("#2b2118"))
	info_vbox.add_child(_resources_label)

	_fe_bar = _make_bar("FE", Color("#f4a261"), top_hbox, 60)
	_miedo_bar = _make_bar("MIEDO", Color("#d90429"), top_hbox, 60)
	_herejia_bar = _make_bar("HEREJIA", Color("#8338ec"), top_hbox, 60)
	_mana_bar = _make_bar("MANA", Color("#00bbf9"), top_hbox, 60)
	_mana_bar.max_value = WorldState.max_god_mana

	var craft_btn := Button.new()
	craft_btn.text = "[4] Craft"
	_style_button(craft_btn, ICON_CRATE)
	craft_btn.pressed.connect(func(): _craft_panel.visible = not _craft_panel.visible)
	top_hbox.add_child(craft_btn)

	var log_btn := Button.new()
	log_btn.text = "Cronicas"
	_style_button(log_btn, ICON_BOOK)
	log_btn.pressed.connect(func(): _log_panel.visible = not _log_panel.visible)
	top_hbox.add_child(log_btn)

	# 2. Panel izquierdo (colapsado al inicio)
	_left_panel = PanelContainer.new()
	_left_panel.position = Vector2(12, 80)
	_left_panel.size = Vector2(280, 470)
	_left_panel.visible = false
	_left_panel.add_theme_stylebox_override("panel", _make_pixel_panel_style(true))
	add_child(_left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 6)
	_left_panel.add_child(left_vbox)

	var net_title := Label.new()
	net_title.text = "ROL Y MULTIJUGADOR"
	_style_label(net_title, 12, Color("#6b3e1b"))
	left_vbox.add_child(net_title)

	_name_input = LineEdit.new()
	_name_input.text = NetworkManager.local_name
	_name_input.add_theme_font_override("font", FONT_PIXEL)
	left_vbox.add_child(_name_input)

	_role_select = OptionButton.new()
	_role_select.add_item("Dios (Rayo y Camara)", WorldState.Role.DIOS)
	_role_select.add_item("Mortal / Explorador", WorldState.Role.MORTAL)
	_role_select.add_item("Profeta", WorldState.Role.PROFETA)
	_role_select.add_item("Gobernante", WorldState.Role.GOBERNANTE)
	_role_select.add_item("Anomalia", WorldState.Role.ANOMALIA)
	_role_select.select(NetworkManager.local_role)
	_role_select.add_theme_font_override("font", FONT_PIXEL)
	_role_select.item_selected.connect(_on_role_selected)
	left_vbox.add_child(_role_select)

	_ip_input = LineEdit.new()
	_ip_input.text = "127.0.0.1"
	_ip_input.add_theme_font_override("font", FONT_PIXEL)
	left_vbox.add_child(_ip_input)

	var btn_hbox := HBoxContainer.new()
	left_vbox.add_child(btn_hbox)

	var host_btn := Button.new()
	host_btn.text = "Hostear"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(host_btn)
	host_btn.pressed.connect(func(): NetworkManager.host_game(_name_input.text, _role_select.get_selected_id()))
	btn_hbox.add_child(host_btn)

	var join_btn := Button.new()
	join_btn.text = "Unirse"
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(join_btn)
	join_btn.pressed.connect(func(): NetworkManager.join_game(_ip_input.text, _name_input.text, _role_select.get_selected_id()))
	btn_hbox.add_child(join_btn)

	left_vbox.add_child(HSeparator.new())
	var prayers_title := Label.new()
	prayers_title.text = "PLEGARIAS ENTRANTES"
	_style_label(prayers_title, 11, Color("#6b3e1b"))
	left_vbox.add_child(prayers_title)

	_prayers_box = VBoxContainer.new()
	left_vbox.add_child(_prayers_box)

	var menu_exit_btn := Button.new()
	menu_exit_btn.text = "Volver al Menu"
	_style_button(menu_exit_btn)
	menu_exit_btn.pressed.connect(func():
		multiplayer.multiplayer_peer = null
		get_tree().change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	)
	left_vbox.add_child(menu_exit_btn)

	# 3. Panel de Crafteo Rapido
	_craft_panel = PanelContainer.new()
	_craft_panel.position = Vector2(440, 150)
	_craft_panel.size = Vector2(420, 315)
	_craft_panel.visible = false
	_craft_panel.add_theme_stylebox_override("panel", _make_pixel_panel_style())
	add_child(_craft_panel)

	var c_vbox := VBoxContainer.new()
	c_vbox.add_theme_constant_override("separation", 8)
	_craft_panel.add_child(c_vbox)

	var c_title := Label.new()
	c_title.text = "CRAFTEO Y BEBIDAS"
	_style_label(c_title, 12, Color("#6b3e1b"))
	c_vbox.add_child(c_title)

	var sword_btn := Button.new()
	sword_btn.text = "Espada (+10 ATK) [2 Mad, 4 Pie]"
	_style_button(sword_btn, ICON_SWORD)
	sword_btn.pressed.connect(func(): _do_craft("espada"))
	c_vbox.add_child(sword_btn)

	var armor_btn := Button.new()
	armor_btn.text = "Coraza (+4 DEF, +25 HP) [5 Pie, 2 Oro]"
	_style_button(armor_btn, ICON_CRATE)
	armor_btn.pressed.connect(func(): _do_craft("armadura"))
	c_vbox.add_child(armor_btn)

	var tea_btn := Button.new()
	tea_btn.text = "Te Caliente (+Sed, +HP, +Calor) [1 Com, 1 Agua]"
	_style_button(tea_btn, heart_atlas)
	tea_btn.pressed.connect(func(): _do_craft("te"))
	c_vbox.add_child(tea_btn)

	var nectar_btn := Button.new()
	nectar_btn.text = "Nectar Arcano (+Sed, +Velocidad) [1 Ese, 1 Agua]"
	_style_button(nectar_btn, ICON_BOOK)
	nectar_btn.pressed.connect(func(): _do_craft("nectar"))
	c_vbox.add_child(nectar_btn)

	var bread_btn := Button.new()
	bread_btn.text = "Comprar Comida (+2 Comida) [Oro]"
	_style_button(bread_btn, heart_atlas)
	bread_btn.pressed.connect(func(): _do_craft("pan"))
	c_vbox.add_child(bread_btn)

	var close_craft := Button.new()
	close_craft.text = "Cerrar"
	_style_button(close_craft)
	close_craft.pressed.connect(func(): _craft_panel.visible = false)
	c_vbox.add_child(close_craft)

	# 4. Panel de Cronicas
	_log_panel = PanelContainer.new()
	_log_panel.position = Vector2(890, 80)
	_log_panel.size = Vector2(378, 490)
	_log_panel.visible = false
	_log_panel.add_theme_stylebox_override("panel", _make_pixel_panel_style(true))
	add_child(_log_panel)

	_chronicle_log = RichTextLabel.new()
	_chronicle_log.bbcode_enabled = true
	_chronicle_log.scroll_following = true
	_chronicle_log.add_theme_font_override("normal_font", FONT_PIXEL)
	_chronicle_log.add_theme_font_size_override("normal_font_size", 11)
	_chronicle_log.add_theme_color_override("default_color", Color("#2b2118"))
	_log_panel.add_child(_chronicle_log)

	# 5. Panel secundario de Gemini
	_gemini_panel = PanelContainer.new()
	_gemini_panel.position = Vector2(120, 582)
	_gemini_panel.size = Vector2(1040, 58)
	_gemini_panel.visible = false
	_gemini_panel.add_theme_stylebox_override("panel", _make_pixel_panel_style(true))
	add_child(_gemini_panel)

	var g_hbox := HBoxContainer.new()
	g_hbox.add_theme_constant_override("separation", 6)
	_gemini_panel.add_child(g_hbox)

	_intent_input = LineEdit.new()
	_intent_input.placeholder_text = "Opcional (IA): escribe un decreto, plegaria, discurso o receta..."
	_intent_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intent_input.add_theme_font_override("font", FONT_PIXEL)
	_intent_input.text_submitted.connect(func(t): _send_mode(t, "libre"))
	g_hbox.add_child(_intent_input)

	var send_btn := Button.new()
	send_btn.text = "Enviar"
	_style_button(send_btn)
	send_btn.pressed.connect(func(): _send_mode(_intent_input.text, "libre"))
	g_hbox.add_child(send_btn)

	_prayer_btn = Button.new()
	_prayer_btn.text = "Rezar"
	_style_button(_prayer_btn)
	_prayer_btn.pressed.connect(_on_send_prayer_pressed)
	g_hbox.add_child(_prayer_btn)

	_forge_btn = Button.new()
	_forge_btn.text = "Forja IA"
	_style_button(_forge_btn)
	_forge_btn.pressed.connect(func(): _send_mode(_intent_input.text, "forja"))
	g_hbox.add_child(_forge_btn)

	_speech_btn = Button.new()
	_speech_btn.text = "Discurso"
	_style_button(_speech_btn)
	_speech_btn.pressed.connect(func(): _send_mode(_intent_input.text, "discurso"))
	g_hbox.add_child(_speech_btn)

	# 6. Banner Central
	_banner_panel = PanelContainer.new()
	_banner_panel.position = Vector2(380, 84)
	_banner_panel.size = Vector2(520, 74)
	_banner_panel.modulate.a = 0.0
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.add_theme_stylebox_override("panel", _make_pixel_panel_style())
	add_child(_banner_panel)

	var b_vbox := VBoxContainer.new()
	_banner_panel.add_child(b_vbox)
	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_banner_title, 13, Color("#6b3e1b"))
	b_vbox.add_child(_banner_title)
	_banner_body = Label.new()
	_banner_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_banner_body, 11, Color("#2b2118"))
	b_vbox.add_child(_banner_body)

	# 7. Hotbar de Juego con iconos pixel-art
	var hotbar := PanelContainer.new()
	hotbar.position = Vector2(110, 648)
	hotbar.size = Vector2(1060, 60)
	hotbar.add_theme_stylebox_override("panel", _make_pixel_panel_style())
	add_child(hotbar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	hotbar.add_child(hbox)

	var atk_btn := Button.new()
	atk_btn.text = "[Click/F] Atacar"
	_style_button(atk_btn, ICON_SWORD)
	atk_btn.pressed.connect(_trigger_attack)
	hbox.add_child(atk_btn)

	var eat_btn := Button.new()
	eat_btn.text = "[1] Comer"
	_style_button(eat_btn, heart_atlas)
	eat_btn.pressed.connect(_trigger_eat)
	hbox.add_child(eat_btn)

	_drink_btn = Button.new()
	_drink_btn.text = "[5] Beber"
	_style_button(_drink_btn)
	_drink_btn.pressed.connect(_trigger_drink)
	hbox.add_child(_drink_btn)

	_build_btn = Button.new()
	_build_btn.text = "[2] Fogata"
	_style_button(_build_btn, ICON_CRATE)
	_build_btn.pressed.connect(_cycle_and_build)
	hbox.add_child(_build_btn)

	_skill_btn = Button.new()
	_skill_btn.text = "[3] Habilidad"
	_style_button(_skill_btn, ICON_BOOK)
	_skill_btn.pressed.connect(_trigger_skill)
	hbox.add_child(_skill_btn)

	var ai_toggle := Button.new()
	ai_toggle.text = "[TAB] IA"
	_style_button(ai_toggle)
	ai_toggle.pressed.connect(func(): _gemini_panel.visible = not _gemini_panel.visible)
	hbox.add_child(ai_toggle)


func _process(_delta: float) -> void:
	var lp := _get_local_player()
	if lp and lp.get("max_hp") != null:
		_hp_bar.max_value = int(lp.get("max_hp"))
		_hp_bar.value = int(lp.get("hp"))
		_thirst_bar.value = float(lp.get("thirst"))
		var lvl := int(lp.get("level"))
		_xp_bar.max_value = int(lp.get("xp_next"))
		_xp_bar.value = int(lp.get("xp"))
		var res: Dictionary = lp.get("resources")
		_resources_label.text = "Nv.%d | Mad:%d Pie:%d Oro:%d Com:%d Agua:%d Te:%d Nec:%d Ese:%d" % [
			lvl,
			int(res.get("madera", 0)),
			int(res.get("piedra", 0)),
			int(res.get("oro", 0)),
			int(res.get("comida", 0)),
			int(res.get("agua", 0)),
			int(res.get("te", 0)),
			int(res.get("nectar", 0)),
			int(res.get("esencia", 0)),
		]
		var st := str(lp.get("near_station"))
		var blind := bool(lp.get("in_blind_zone"))
		_biome_label.text = "%s%s" % [st if st != "" else "Explorando", " [OCULTO]" if blind else ""]

		var bt := float(lp.get("body_temp"))
		var t_warn := ""
		var t_col := Color("#2a9d8f")
		if bt >= 36.0:
			t_warn = " CALOR!"
			t_col = Color("#e63946")
		elif bt <= 6.0:
			t_warn = " FRIO!"
			t_col = Color("#457b9d")
		_temp_label.text = "%d°C%s" % [int(round(bt)), t_warn]
		_temp_label.add_theme_color_override("font_color", t_col)

		if bool(lp.get("near_water")):
			_drink_btn.text = "[5] Beber/Llenar Rio"
		else:
			_drink_btn.text = "[5] Beber"


func _get_local_player() -> Node:
	var map := get_parent().get_node_or_null("WorldMap") if get_parent() else null
	return map.get("local_player") if map else null


func _trigger_attack() -> void:
	var lp := _get_local_player()
	if lp and lp.has_method("perform_attack_or_gather"):
		lp.perform_attack_or_gather()


func _trigger_eat() -> void:
	var lp := _get_local_player()
	if lp and lp.has_method("eat_food"):
		lp.eat_food()


func _trigger_drink() -> void:
	var lp := _get_local_player()
	if lp and lp.has_method("drink_or_fill"):
		lp.drink_or_fill()


func _cycle_and_build() -> void:
	var lp := _get_local_player()
	if lp and lp.has_method("build_structure"):
		var kind := _build_options[_build_idx]
		lp.build_structure(kind)
		_build_idx = (_build_idx + 1) % _build_options.size()
		var next_kind := _build_options[_build_idx]
		lp.set("selected_build", next_kind)
		_build_btn.text = "[2] Construir: " + next_kind.capitalize()


func _trigger_skill() -> void:
	var lp := _get_local_player()
	if lp and lp.has_method("use_role_ability"):
		lp.use_role_ability()


func _do_craft(recipe_id: String) -> void:
	var lp := _get_local_player()
	if lp and lp.has_method("craft_recipe"):
		if lp.craft_recipe(recipe_id):
			_show_banner("Crafteo Completado", "Has fabricado: " + recipe_id.capitalize())
		else:
			_show_banner("Sin Materiales", "Necesitas mas recursos para fabricar " + recipe_id)


func _on_time_changed(hour: float, is_night: bool, day: int) -> void:
	var h := int(floor(hour))
	var m := int((hour - float(h)) * 60.0)
	_time_label.text = "Dia %d - %02d:%02d (%s)" % [day, h, m, "Noche" if is_night else "Dia"]


func _show_banner(title_txt: String, msg_txt: String) -> void:
	_banner_title.text = title_txt.to_upper()
	_banner_body.text = msg_txt
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_panel.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_panel, "modulate:a", 1.0, 0.2)
	_banner_tween.tween_interval(3.2)
	_banner_tween.tween_property(_banner_panel, "modulate:a", 0.0, 0.5)


func _on_role_selected(_idx: int) -> void:
	var role_id := _role_select.get_selected_id()
	NetworkManager.update_local_profile(_name_input.text, role_id)
	_refresh_role_buttons()


func _refresh_role_buttons() -> void:
	var is_god := (_role_select.get_selected_id() == WorldState.Role.DIOS)
	_prayer_btn.visible = not is_god
	_forge_btn.visible = not is_god
	_speech_btn.visible = not is_god
	_skill_btn.text = "[3] Rayo Divino" if is_god else "[3] Habilidad"


func _send_mode(text: String, mode: String) -> void:
	var clean := text.strip_edges()
	if clean == "":
		return
	_intent_input.text = ""
	_intent_input.release_focus()
	NetworkManager.local_name = _name_input.text
	NetworkManager.local_role = _role_select.get_selected_id()
	NetworkManager.submit_free_action(clean, mode)


func _on_send_prayer_pressed() -> void:
	var clean := _intent_input.text.strip_edges()
	if clean == "":
		return
	_intent_input.text = ""
	_intent_input.release_focus()
	NetworkManager.local_name = _name_input.text
	NetworkManager.submit_prayer(clean)


func _on_prayer_received(prayer: Dictionary) -> void:
	var pid: int = int(prayer["id"])
	var card := PanelContainer.new()
	card.name = "Prayer_%d" % pid
	card.add_theme_stylebox_override("panel", _make_pixel_panel_style())

	var row := VBoxContainer.new()
	card.add_child(row)

	var lbl := Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(lbl, 10)
	lbl.text = "%s: \"%s\"" % [str(prayer["requester"]), str(prayer["text"])]
	row.add_child(lbl)

	if _role_select.get_selected_id() == WorldState.Role.DIOS:
		var actions := HBoxContainer.new()
		var ok_btn := Button.new()
		ok_btn.text = "Aceptar"
		_style_button(ok_btn)
		ok_btn.pressed.connect(func(): NetworkManager.resolve_prayer(pid, true))
		var no_btn := Button.new()
		no_btn.text = "Rechazar"
		_style_button(no_btn)
		no_btn.pressed.connect(func(): NetworkManager.resolve_prayer(pid, false))
		actions.add_child(ok_btn)
		actions.add_child(no_btn)
		row.add_child(actions)

	_prayers_box.add_child(card)


func _on_prayer_resolved(prayer_id: int, _accepted: bool) -> void:
	var card := _prayers_box.get_node_or_null("Prayer_%d" % prayer_id)
	if card:
		card.queue_free()


func _on_stats_changed(_fe: int, _miedo: int, _herejia: int, _mana: int) -> void:
	_refresh_stats()


func _refresh_stats() -> void:
	_fe_bar.value = WorldState.fe
	_miedo_bar.value = WorldState.miedo
	_herejia_bar.value = WorldState.herejia
	_mana_bar.max_value = WorldState.max_god_mana
	_mana_bar.value = WorldState.god_mana


func _on_chronicle_added(entry: String) -> void:
	_refresh_chronicle(entry)


func _refresh_chronicle(line: String) -> void:
	_chronicle_log.append_text(line + "\n\n")


func _on_connection_status(status: String) -> void:
	_status_label.text = status


func _on_players_updated(players: Dictionary) -> void:
	_status_label.text = "Jugadores: %d" % players.size()


func _on_gemini_error(err: String) -> void:
	_refresh_chronicle("[color=#d90429][ERROR GEMINI][/color] " + err)
