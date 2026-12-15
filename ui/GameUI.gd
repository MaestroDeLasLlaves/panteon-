extends CanvasLayer
## HUD RPG limpio e intuitivo anclado a las esquinas: tarjeta de jugador, minimapa en vivo, hotbar y paneles desplegables.

const CHUNK_CLASS := preload("res://world/WorldChunk.gd")
const ICON_HEART := preload("res://assets/sprites/ui/heart.png")
const ICON_SWORD := preload("res://assets/sprites/weapons/big_sword.png")
const ICON_CRATE := preload("res://assets/sprites/props/crate.png")
const ICON_BOOK := preload("res://assets/sprites/weapons/book.png")

var _root: Control

# Top-Left: Tarjeta de jugador y recursos
var _player_hdr_label: Label
var _equip_badge_label: Label
var _hp_bar: ProgressBar
var _hp_value_lbl: Label
var _thirst_bar: ProgressBar
var _thirst_value_lbl: Label
var _xp_bar: ProgressBar
var _xp_value_lbl: Label
var _res_labels: Dictionary = {}

# Top-Right: Minimapa en vivo, tiempo, bioma, temperatura
var _minimap_rect: TextureRect
var _time_label: Label
var _biome_label: Label
var _temp_label: Label
var _status_label: Label
var _menu_btn: Button
var _log_btn: Button
var _world_btn: Button
var _last_minimap_tile: Vector2i = Vector2i(999999, 999999)
var _minimap_noise: FastNoiseLite

# Bottom-Right: Medidores de Panteon
var _pantheon_panel: PanelContainer
var _fe_bar: ProgressBar
var _miedo_bar: ProgressBar
var _herejia_bar: ProgressBar
var _mana_bar: ProgressBar

# Ventanas secundarias
var _left_panel: PanelContainer
var _craft_panel: PanelContainer
var _log_panel: PanelContainer
var _gemini_panel: PanelContainer

var _name_input: LineEdit
var _ip_input: LineEdit
var _role_select: OptionButton
var _prayers_box: VBoxContainer
var _chronicle_log: RichTextLabel
var _intent_input: LineEdit

# Hotbar
var _build_btn: Button
var _drink_btn: Button
var _skill_btn: Button
var _weapon_btn: Button
var _craft_btn: Button
var _ai_btn: Button
var _prayer_btn: Button
var _forge_btn: Button
var _speech_btn: Button

# Banner central
var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_body: Label
var _banner_tween: Tween

var _build_options: Array[String] = ["fogata", "muro", "torreta"]
var _build_idx: int = 0


func _ready() -> void:
	layer = 10
	_minimap_noise = FastNoiseLite.new()
	_minimap_noise.seed = WorldState.world_seed
	_minimap_noise.frequency = 0.015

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
	_refresh_chronicle("[color=#ffd166][CONTROLES][/color] WASD: Mover | Click/F: Atacar/Picar | Q: Cambiar Arma | E: Interactuar | Espacio: Dash | 1-5: Acciones")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is LineEdit or focus_owner is TextEdit:
			return
		if event.keycode == KEY_4:
			_craft_panel.visible = not _craft_panel.visible
		elif event.keycode == KEY_TAB:
			_gemini_panel.visible = not _gemini_panel.visible


func _make_card_style(bg_col: Color = Color(0.08, 0.10, 0.14, 0.90), border_col: Color = Color("#8c6d46"), pad_h: int = 12, pad_v: int = 10, radius: int = 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 2)
	return sb


func _make_chip_style(bg_col: Color = Color("#0c1017"), border_col: Color = Color("#2f384a")) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb


func _add_divider(parent: Control, col: Color = Color("#5a472e")) -> void:
	var line := ColorRect.new()
	line.color = col
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(line)


func _style_button(btn: Button, icon_tex: Texture2D = null, accent: Color = Color("#4a5568"), font_sz: int = 12, bg_col: Color = Color("#1d2330")) -> void:
	var normal := _make_card_style(bg_col, accent, 8, 5, 4)
	normal.set_border_width_all(1)
	normal.shadow_size = 1

	var hover := _make_card_style(bg_col.lightened(0.14), Color("#e6b86a"), 8, 5, 4)
	hover.set_border_width_all(1)
	hover.shadow_size = 1

	var pressed := _make_card_style(bg_col.darkened(0.18), Color("#ffd166"), 8, 5, 4)
	pressed.set_border_width_all(1)
	pressed.shadow_size = 0

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color("#f6f2e9"))
	btn.add_theme_color_override("font_hover_color", Color("#ffd166"))
	btn.add_theme_color_override("font_outline_color", Color("#0b0e14"))
	btn.add_theme_constant_override("outline_size", 2)
	if icon_tex:
		btn.icon = icon_tex
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 18)
		btn.add_theme_constant_override("h_separation", 6)
		btn.custom_minimum_size = Vector2(maxf(btn.custom_minimum_size.x, 102.0), maxf(btn.custom_minimum_size.y, 32.0))


func _style_input(inp: Control) -> void:
	var sb := _make_chip_style(Color("#0c1017"), Color("#4b5870"))
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	inp.add_theme_stylebox_override("normal", sb)
	inp.add_theme_font_size_override("font_size", 12)
	inp.add_theme_color_override("font_color", Color("#f6f2e9"))


func _style_lbl(lbl: Label, sz: int = 12, col: Color = Color("#f6f2e9")) -> void:
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color("#0b0e14"))
	lbl.add_theme_constant_override("outline_size", 2)


func _make_bar(fill_col: Color, h: int = 12) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, h)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.show_percentage = false

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#0b0e14")
	bg.border_color = Color("#394254")
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(3)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.border_color = fill_col.lightened(0.25)
	fill.border_width_top = 1
	fill.set_corner_radius_all(2)

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var heart_atlas := AtlasTexture.new()
	heart_atlas.atlas = ICON_HEART
	heart_atlas.region = Rect2(0, 0, 16, 16)

	_build_top_left_card(heart_atlas)
	_build_top_right_compass()
	_build_pantheon_corner()
	_build_hotbar(heart_atlas)
	_build_secondary_panels(heart_atlas)
	_build_banner()


func _build_top_left_card(heart_atlas: Texture2D) -> void:
	var card := PanelContainer.new()
	card.anchor_left = 0.0
	card.anchor_top = 0.0
	card.offset_left = 14
	card.offset_top = 14
	card.offset_right = 330
	card.add_theme_stylebox_override("panel", _make_card_style())
	_root.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)

	# Cabecera Jugador + Arma/Defensa
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 6)
	v.add_child(hdr_row)

	_player_hdr_label = Label.new()
	_player_hdr_label.text = "Alan  •  Nv.1  •  Mortal"
	_player_hdr_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_lbl(_player_hdr_label, 13, Color("#ffd166"))
	hdr_row.add_child(_player_hdr_label)

	_equip_badge_label = Label.new()
	_equip_badge_label.text = "Espada"
	_style_lbl(_equip_badge_label, 11, Color("#b8c4d9"))
	hdr_row.add_child(_equip_badge_label)

	_add_divider(v)

	# Fila Salud
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 6)
	v.add_child(hp_row)

	var h_icon := TextureRect.new()
	h_icon.texture = heart_atlas
	h_icon.custom_minimum_size = Vector2(18, 18)
	h_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hp_row.add_child(h_icon)

	_hp_bar = _make_bar(Color("#d93848"), 13)
	_hp_bar.value = 100
	hp_row.add_child(_hp_bar)

	_hp_value_lbl = Label.new()
	_hp_value_lbl.custom_minimum_size = Vector2(62, 0)
	_hp_value_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp_value_lbl.text = "100/100"
	_style_lbl(_hp_value_lbl, 11, Color("#f6f2e9"))
	hp_row.add_child(_hp_value_lbl)

	# Fila Sed
	var th_row := HBoxContainer.new()
	th_row.add_theme_constant_override("separation", 6)
	v.add_child(th_row)

	var th_lbl := Label.new()
	th_lbl.text = "SED"
	th_lbl.custom_minimum_size = Vector2(22, 0)
	_style_lbl(th_lbl, 10, Color("#72efdd"))
	th_row.add_child(th_lbl)

	_thirst_bar = _make_bar(Color("#00a8e8"), 11)
	_thirst_bar.value = 100
	th_row.add_child(_thirst_bar)

	_thirst_value_lbl = Label.new()
	_thirst_value_lbl.custom_minimum_size = Vector2(62, 0)
	_thirst_value_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_thirst_value_lbl.text = "100%"
	_style_lbl(_thirst_value_lbl, 11, Color("#90e0ef"))
	th_row.add_child(_thirst_value_lbl)

	# Fila XP
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 6)
	v.add_child(xp_row)

	var xp_lbl := Label.new()
	xp_lbl.text = "XP"
	xp_lbl.custom_minimum_size = Vector2(22, 0)
	_style_lbl(xp_lbl, 10, Color("#f6bd60"))
	xp_row.add_child(xp_lbl)

	_xp_bar = _make_bar(Color("#f4a261"), 7)
	xp_row.add_child(_xp_bar)

	_xp_value_lbl = Label.new()
	_xp_value_lbl.custom_minimum_size = Vector2(62, 0)
	_xp_value_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_xp_value_lbl.text = "0/100"
	_style_lbl(_xp_value_lbl, 10, Color("#d4cab8"))
	xp_row.add_child(_xp_value_lbl)

	_add_divider(v, Color("#303847"))

	# Grid 4x2 de Recursos con chips individuales
	var res_grid := GridContainer.new()
	res_grid.columns = 4
	res_grid.add_theme_constant_override("h_separation", 5)
	res_grid.add_theme_constant_override("v_separation", 4)
	v.add_child(res_grid)

	var items := [
		["madera", "Mad", "Madera", Color("#ddb892")],
		["piedra", "Pie", "Piedra", Color("#bfc7d1")],
		["oro", "Oro", "Oro", Color("#ffd166")],
		["esencia", "Ese", "Esencia Arcana", Color("#e0aaff")],
		["comida", "Com", "Comida", Color("#80ed99")],
		["agua", "Agu", "Agua", Color("#72efdd")],
		["te", "Te", "Te Caliente", Color("#f4a261")],
		["nectar", "Nec", "Nectar Arcano", Color("#d896ff")],
	]
	for item in items:
		var chip := PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.tooltip_text = item[2]
		chip.add_theme_stylebox_override("panel", _make_chip_style(Color("#0d1118"), Color("#2c3445")))
		res_grid.add_child(chip)

		var lbl := Label.new()
		lbl.text = "%s: 0" % item[1]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_style_lbl(lbl, 11, item[3])
		chip.add_child(lbl)
		_res_labels[item[0]] = lbl


func _build_top_right_compass() -> void:
	var card := PanelContainer.new()
	card.anchor_left = 1.0
	card.anchor_right = 1.0
	card.anchor_top = 0.0
	card.offset_left = -312
	card.offset_top = 14
	card.offset_right = -14
	card.add_theme_stylebox_override("panel", _make_card_style())
	_root.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)

	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 10)
	v.add_child(top_h)

	# Minimapa en tiempo real con marco limpio
	var map_frame := PanelContainer.new()
	map_frame.custom_minimum_size = Vector2(96, 96)
	map_frame.add_theme_stylebox_override("panel", _make_card_style(Color("#0b0e14"), Color("#9a7848"), 4, 4, 4))
	top_h.add_child(map_frame)

	_minimap_rect = TextureRect.new()
	_minimap_rect.custom_minimum_size = Vector2(88, 88)
	_minimap_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_minimap_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_frame.add_child(_minimap_rect)

	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.add_theme_constant_override("separation", 4)
	top_h.add_child(info_v)

	_time_label = Label.new()
	_time_label.text = "Dia 1 • 09:00 (Dia)"
	_style_lbl(_time_label, 12, Color("#ffd166"))
	info_v.add_child(_time_label)

	_biome_label = Label.new()
	_biome_label.text = "Aldea Central"
	_biome_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(_biome_label, 12, Color("#8ecae6"))
	info_v.add_child(_biome_label)

	_temp_label = Label.new()
	_temp_label.text = "22°C"
	_style_lbl(_temp_label, 12, Color("#80ed99"))
	info_v.add_child(_temp_label)

	_status_label = Label.new()
	_status_label.text = "Modo Local"
	_style_lbl(_status_label, 11, Color("#adb5bd"))
	info_v.add_child(_status_label)

	_add_divider(v, Color("#303847"))

	# Pestanas de ventanas secundarias
	var btn_h := HBoxContainer.new()
	btn_h.add_theme_constant_override("separation", 6)
	v.add_child(btn_h)

	_menu_btn = Button.new()
	_menu_btn.text = "Red / Rol"
	_menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_menu_btn, null, Color("#60708a"), 11)
	_menu_btn.pressed.connect(func():
		_left_panel.visible = not _left_panel.visible
		_refresh_drawer_tabs()
	)
	btn_h.add_child(_menu_btn)

	_log_btn = Button.new()
	_log_btn.text = "Cronicas"
	_log_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_log_btn, null, Color("#60708a"), 11)
	_log_btn.pressed.connect(func():
		_log_panel.visible = not _log_panel.visible
		_refresh_drawer_tabs()
	)
	btn_h.add_child(_log_btn)

	_world_btn = Button.new()
	_world_btn.text = "Panteon"
	_world_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_world_btn, null, Color("#60708a"), 11)
	_world_btn.pressed.connect(func():
		_pantheon_panel.visible = not _pantheon_panel.visible
		_refresh_drawer_tabs()
	)
	btn_h.add_child(_world_btn)


func _refresh_drawer_tabs() -> void:
	if _menu_btn:
		_menu_btn.modulate = Color("#ffd166") if _left_panel and _left_panel.visible else Color.WHITE
	if _log_btn:
		_log_btn.modulate = Color("#ffd166") if _log_panel and _log_panel.visible else Color.WHITE
	if _world_btn:
		_world_btn.modulate = Color("#ffd166") if _pantheon_panel and _pantheon_panel.visible else Color.WHITE


func _build_pantheon_corner() -> void:
	_pantheon_panel = PanelContainer.new()
	_pantheon_panel.anchor_left = 1.0
	_pantheon_panel.anchor_right = 1.0
	_pantheon_panel.anchor_top = 1.0
	_pantheon_panel.anchor_bottom = 1.0
	_pantheon_panel.offset_left = -244
	_pantheon_panel.offset_top = -170
	_pantheon_panel.offset_right = -14
	_pantheon_panel.offset_bottom = -14
	_pantheon_panel.visible = false
	_pantheon_panel.add_theme_stylebox_override("panel", _make_card_style())
	_root.add_child(_pantheon_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_pantheon_panel.add_child(v)

	var hdr_hb := HBoxContainer.new()
	v.add_child(hdr_hb)
	var hdr := Label.new()
	hdr.text = "EQUILIBRIO DIVINO"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_lbl(hdr, 12, Color("#ffd166"))
	hdr_hb.add_child(hdr)
	var x_btn := Button.new()
	x_btn.text = "X"
	_style_button(x_btn, null, Color("#6b778d"), 10, Color("#242b38"))
	x_btn.pressed.connect(func():
		_pantheon_panel.visible = false
		_refresh_drawer_tabs()
	)
	hdr_hb.add_child(x_btn)

	_add_divider(v)

	for pair in [["Fe", Color("#f4a261")], ["Miedo", Color("#e63946")], ["Herejia", Color("#9d4edd")], ["Mana", Color("#3a86ff")]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		v.add_child(row)
		var l := Label.new()
		l.text = pair[0]
		l.custom_minimum_size = Vector2(58, 0)
		_style_lbl(l, 11)
		row.add_child(l)
		var b := _make_bar(pair[1], 11)
		row.add_child(b)
		match pair[0]:
			"Fe":
				_fe_bar = b
			"Miedo":
				_miedo_bar = b
			"Herejia":
				_herejia_bar = b
			"Mana":
				_mana_bar = b
				_mana_bar.max_value = WorldState.max_god_mana


func _build_hotbar(heart_atlas: Texture2D) -> void:
	var hotbar := PanelContainer.new()
	hotbar.anchor_left = 0.5
	hotbar.anchor_right = 0.5
	hotbar.anchor_top = 1.0
	hotbar.anchor_bottom = 1.0
	hotbar.offset_left = -475
	hotbar.offset_top = -62
	hotbar.offset_right = 475
	hotbar.offset_bottom = -12
	hotbar.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.10, 0.14, 0.92), Color("#9a7848"), 10, 6, 6))
	_root.add_child(hotbar)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 6)
	hotbar.add_child(hbox)

	var atk_btn := Button.new()
	atk_btn.text = "[F] Atacar"
	atk_btn.tooltip_text = "Atacar o recolectar recursos cercanos (F o Click)"
	_style_button(atk_btn, ICON_SWORD, Color("#b56576"), 11)
	atk_btn.pressed.connect(_trigger_attack)
	hbox.add_child(atk_btn)

	_weapon_btn = Button.new()
	_weapon_btn.text = "[Q] Espada"
	_weapon_btn.tooltip_text = "Cambiar entre Espada, Hacha, Libro, Lanza y Hueso"
	_style_button(_weapon_btn, null, Color("#778da9"), 11)
	_weapon_btn.pressed.connect(_trigger_cycle_weapon)
	hbox.add_child(_weapon_btn)

	var eat_btn := Button.new()
	eat_btn.text = "[1] Comer"
	eat_btn.tooltip_text = "Consumir comida para recuperar salud"
	_style_button(eat_btn, heart_atlas, Color("#52b788"), 11)
	eat_btn.pressed.connect(_trigger_eat)
	hbox.add_child(eat_btn)

	_drink_btn = Button.new()
	_drink_btn.text = "[5] Beber"
	_drink_btn.tooltip_text = "Beber del rio o usar cantimplora"
	_style_button(_drink_btn, null, Color("#48cae4"), 11)
	_drink_btn.pressed.connect(_trigger_drink)
	hbox.add_child(_drink_btn)

	_build_btn = Button.new()
	_build_btn.text = "[2] Fogata"
	_build_btn.tooltip_text = "Construir Fogata, Muro o Torreta"
	_style_button(_build_btn, ICON_CRATE, Color("#b08968"), 11)
	_build_btn.pressed.connect(_cycle_and_build)
	hbox.add_child(_build_btn)

	_skill_btn = Button.new()
	_skill_btn.text = "[3] Poder"
	_skill_btn.tooltip_text = "Usar habilidad especial de tu rol"
	_style_button(_skill_btn, ICON_BOOK, Color("#72a1e5"), 11)
	_skill_btn.pressed.connect(_trigger_skill)
	hbox.add_child(_skill_btn)

	_craft_btn = Button.new()
	_craft_btn.text = "[4] Craft"
	_craft_btn.tooltip_text = "Abrir o cerrar mesa de crafteo"
	_style_button(_craft_btn, ICON_CRATE, Color("#d4a359"), 11)
	_craft_btn.pressed.connect(func(): _craft_panel.visible = not _craft_panel.visible)
	hbox.add_child(_craft_btn)

	_ai_btn = Button.new()
	_ai_btn.text = "[TAB] IA"
	_ai_btn.tooltip_text = "Abrir panel de plegarias y decretos"
	_style_button(_ai_btn, null, Color("#b583e8"), 11)
	_ai_btn.pressed.connect(func(): _gemini_panel.visible = not _gemini_panel.visible)
	hbox.add_child(_ai_btn)


func _build_secondary_panels(heart_atlas: Texture2D) -> void:
	# Panel Red/Rol debajo de la tarjeta izquierda
	_left_panel = PanelContainer.new()
	_left_panel.anchor_left = 0.0
	_left_panel.anchor_top = 0.0
	_left_panel.offset_left = 14
	_left_panel.offset_top = 186
	_left_panel.offset_right = 330
	_left_panel.offset_bottom = 590
	_left_panel.visible = false
	_left_panel.add_theme_stylebox_override("panel", _make_card_style())
	_root.add_child(_left_panel)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 7)
	_left_panel.add_child(lv)

	var net_hdr_hb := HBoxContainer.new()
	lv.add_child(net_hdr_hb)
	var net_title := Label.new()
	net_title.text = "IDENTIDAD Y RED"
	net_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_lbl(net_title, 13, Color("#ffd166"))
	net_hdr_hb.add_child(net_title)
	var net_x := Button.new()
	net_x.text = "X"
	_style_button(net_x, null, Color("#6b778d"), 10, Color("#242b38"))
	net_x.pressed.connect(func():
		_left_panel.visible = false
		_refresh_drawer_tabs()
	)
	net_hdr_hb.add_child(net_x)

	_add_divider(lv)

	_name_input = LineEdit.new()
	_name_input.text = NetworkManager.local_name
	_name_input.placeholder_text = "Nombre del jugador"
	_style_input(_name_input)
	lv.add_child(_name_input)

	_role_select = OptionButton.new()
	_role_select.add_item("Dios (Rayo y Camara)", WorldState.Role.DIOS)
	_role_select.add_item("Mortal / Explorador", WorldState.Role.MORTAL)
	_role_select.add_item("Profeta", WorldState.Role.PROFETA)
	_role_select.add_item("Gobernante", WorldState.Role.GOBERNANTE)
	_role_select.add_item("Anomalia", WorldState.Role.ANOMALIA)
	_role_select.select(NetworkManager.local_role)
	_style_input(_role_select)
	_role_select.item_selected.connect(_on_role_selected)
	lv.add_child(_role_select)

	_ip_input = LineEdit.new()
	_ip_input.text = "127.0.0.1"
	_ip_input.placeholder_text = "IP del servidor"
	_style_input(_ip_input)
	lv.add_child(_ip_input)

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 6)
	lv.add_child(bh)
	var host_btn := Button.new()
	host_btn.text = "Hostear"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(host_btn, null, Color("#6b9080"), 12)
	host_btn.pressed.connect(func(): NetworkManager.host_game(_name_input.text, _role_select.get_selected_id()))
	bh.add_child(host_btn)

	var join_btn := Button.new()
	join_btn.text = "Unirse"
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(join_btn, null, Color("#5e81ac"), 12)
	join_btn.pressed.connect(func(): NetworkManager.join_game(_ip_input.text, _name_input.text, _role_select.get_selected_id()))
	bh.add_child(join_btn)

	_add_divider(lv)
	var p_hdr := Label.new()
	p_hdr.text = "PLEGARIAS ENTRANTES"
	_style_lbl(p_hdr, 11, Color("#ffd166"))
	lv.add_child(p_hdr)

	_prayers_box = VBoxContainer.new()
	_prayers_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(_prayers_box)

	var exit_btn := Button.new()
	exit_btn.text = "Volver al Menu Principal"
	_style_button(exit_btn, null, Color("#a15966"), 11, Color("#2c1d22"))
	exit_btn.pressed.connect(func():
		multiplayer.multiplayer_peer = null
		get_tree().change_scene_to_file("res://scenes/menu/MainMenu.tscn")
	)
	lv.add_child(exit_btn)

	# Panel Crafteo Centrado
	_craft_panel = PanelContainer.new()
	_craft_panel.anchor_left = 0.5
	_craft_panel.anchor_right = 0.5
	_craft_panel.anchor_top = 0.5
	_craft_panel.anchor_bottom = 0.5
	_craft_panel.offset_left = -235
	_craft_panel.offset_top = -175
	_craft_panel.offset_right = 235
	_craft_panel.offset_bottom = 175
	_craft_panel.visible = false
	_craft_panel.add_theme_stylebox_override("panel", _make_card_style())
	_root.add_child(_craft_panel)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	_craft_panel.add_child(cv)

	var ch_hb := HBoxContainer.new()
	cv.add_child(ch_hb)
	var ct := Label.new()
	ct.text = "MESA DE CRAFTEO Y BEBIDAS"
	ct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_lbl(ct, 13, Color("#ffd166"))
	ch_hb.add_child(ct)
	var cx_btn := Button.new()
	cx_btn.text = "X"
	_style_button(cx_btn, null, Color("#6b778d"), 10, Color("#242b38"))
	cx_btn.pressed.connect(func(): _craft_panel.visible = false)
	ch_hb.add_child(cx_btn)

	_add_divider(cv)

	for r in [
		["espada", "Espada Reforzada (+10 ATK)  •  2 Mad, 4 Pie", ICON_SWORD],
		["armadura", "Coraza de Piedra (+4 DEF, +25 HP)  •  5 Pie, 2 Oro", ICON_CRATE],
		["te", "Te Caliente (+Sed, +HP, +Calor)  •  1 Com, 1 Agua", heart_atlas],
		["nectar", "Nectar Arcano (+Sed, +Velocidad)  •  1 Ese, 1 Agua", ICON_BOOK],
		["pan", "Comprar Racion (+2 Comida)  •  Oro", heart_atlas],
	]:
		var b := Button.new()
		b.text = r[1]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_style_button(b, r[2], Color("#7c623d"), 12)
		var rid: String = r[0]
		b.pressed.connect(func(): _do_craft(rid))
		cv.add_child(b)

	var c_close := Button.new()
	c_close.text = "Cerrar [4]"
	_style_button(c_close, null, Color("#6b778d"), 11)
	c_close.pressed.connect(func(): _craft_panel.visible = false)
	cv.add_child(c_close)

	# Panel Cronicas debajo del minimapa
	_log_panel = PanelContainer.new()
	_log_panel.anchor_left = 1.0
	_log_panel.anchor_right = 1.0
	_log_panel.anchor_top = 0.0
	_log_panel.offset_left = -360
	_log_panel.offset_top = 186
	_log_panel.offset_right = -14
	_log_panel.offset_bottom = 520
	_log_panel.visible = false
	_log_panel.add_theme_stylebox_override("panel", _make_card_style())
	_root.add_child(_log_panel)

	var log_vb := VBoxContainer.new()
	log_vb.add_theme_constant_override("separation", 6)
	_log_panel.add_child(log_vb)

	var log_hdr := HBoxContainer.new()
	log_vb.add_child(log_hdr)
	var log_t := Label.new()
	log_t.text = "CRONICAS DEL MUNDO"
	log_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_lbl(log_t, 12, Color("#ffd166"))
	log_hdr.add_child(log_t)
	var log_x := Button.new()
	log_x.text = "X"
	_style_button(log_x, null, Color("#6b778d"), 10, Color("#242b38"))
	log_x.pressed.connect(func():
		_log_panel.visible = false
		_refresh_drawer_tabs()
	)
	log_hdr.add_child(log_x)

	_add_divider(log_vb)

	_chronicle_log = RichTextLabel.new()
	_chronicle_log.bbcode_enabled = true
	_chronicle_log.scroll_following = true
	_chronicle_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chronicle_log.add_theme_font_size_override("normal_font_size", 12)
	_chronicle_log.add_theme_color_override("default_color", Color("#f2ece1"))
	log_vb.add_child(_chronicle_log)

	# Panel IA / Gemini opcional encima de la Hotbar
	_gemini_panel = PanelContainer.new()
	_gemini_panel.anchor_left = 0.5
	_gemini_panel.anchor_right = 0.5
	_gemini_panel.anchor_top = 1.0
	_gemini_panel.anchor_bottom = 1.0
	_gemini_panel.offset_left = -450
	_gemini_panel.offset_top = -124
	_gemini_panel.offset_right = 450
	_gemini_panel.offset_bottom = -68
	_gemini_panel.visible = false
	_gemini_panel.add_theme_stylebox_override("panel", _make_card_style())
	_root.add_child(_gemini_panel)

	var gh := HBoxContainer.new()
	gh.add_theme_constant_override("separation", 6)
	_gemini_panel.add_child(gh)

	_intent_input = LineEdit.new()
	_intent_input.placeholder_text = "Escribe una plegaria, decreto, discurso o receta..."
	_intent_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_input(_intent_input)
	_intent_input.text_submitted.connect(func(t): _send_mode(t, "libre"))
	gh.add_child(_intent_input)

	var s_btn := Button.new()
	s_btn.text = "Enviar"
	_style_button(s_btn, null, Color("#6b9080"), 11)
	s_btn.pressed.connect(func(): _send_mode(_intent_input.text, "libre"))
	gh.add_child(s_btn)

	_prayer_btn = Button.new()
	_prayer_btn.text = "Rezar"
	_style_button(_prayer_btn, null, Color("#d4a359"), 11)
	_prayer_btn.pressed.connect(_on_send_prayer_pressed)
	gh.add_child(_prayer_btn)

	_forge_btn = Button.new()
	_forge_btn.text = "Forja IA"
	_style_button(_forge_btn, null, Color("#72a1e5"), 11)
	_forge_btn.pressed.connect(func(): _send_mode(_intent_input.text, "forja"))
	gh.add_child(_forge_btn)

	_speech_btn = Button.new()
	_speech_btn.text = "Discurso"
	_style_button(_speech_btn, null, Color("#b583e8"), 11)
	_speech_btn.pressed.connect(func(): _send_mode(_intent_input.text, "discurso"))
	gh.add_child(_speech_btn)


func _build_banner() -> void:
	_banner_panel = PanelContainer.new()
	_banner_panel.anchor_left = 0.5
	_banner_panel.anchor_right = 0.5
	_banner_panel.anchor_top = 0.0
	_banner_panel.offset_left = -260
	_banner_panel.offset_top = 18
	_banner_panel.offset_right = 260
	_banner_panel.offset_bottom = 86
	_banner_panel.modulate.a = 0.0
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.08, 0.10, 0.14, 0.94), Color("#d4a359"), 14, 10, 6))
	_root.add_child(_banner_panel)

	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_panel.add_child(bv)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_lbl(_banner_title, 13, Color("#ffd166"))
	bv.add_child(_banner_title)

	_banner_body = Label.new()
	_banner_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(_banner_body, 12, Color("#f6f2e9"))
	bv.add_child(_banner_body)


func _process(_delta: float) -> void:
	var lp := _get_local_player()
	if lp and lp.get("max_hp") != null:
		var hp_val := int(lp.get("hp"))
		var max_hp_val := int(lp.get("max_hp"))
		var lvl := int(lp.get("level"))
		var role_id := int(lp.get("role"))
		_player_hdr_label.text = "%s  •  Nv.%d  •  %s" % [str(lp.get("player_name")), lvl, WorldState.role_to_string(role_id)]

		var eq_w := str(lp.get("equipped_weapon"))
		var w_label := "Espada"
		match eq_w:
			"axe": w_label = "Hacha"
			"book": w_label = "Libro"
			"spear": w_label = "Lanza"
			"bone": w_label = "Hueso"
			_: w_label = "Espada"
		var arm := int(lp.get("armor")) if lp.get("armor") != null else 0
		if _equip_badge_label:
			_equip_badge_label.text = "%s%s" % [w_label, (" • %d DEF" % arm) if arm > 0 else ""]
		if _weapon_btn:
			_weapon_btn.text = "[Q] " + w_label

		_hp_bar.max_value = max_hp_val
		_hp_bar.value = hp_val
		_hp_value_lbl.text = "%d/%d" % [hp_val, max_hp_val]

		var th := float(lp.get("thirst"))
		_thirst_bar.value = th
		_thirst_value_lbl.text = "%d%%" % int(round(th))

		var xp_cur := int(lp.get("xp"))
		var xp_max := int(lp.get("xp_next"))
		_xp_bar.max_value = xp_max
		_xp_bar.value = xp_cur
		if _xp_value_lbl:
			_xp_value_lbl.text = "%d/%d" % [xp_cur, xp_max]

		var res: Dictionary = lp.get("resources")
		for k in _res_labels.keys():
			var short_name := str(_res_labels[k].text).split(":")[0]
			_res_labels[k].text = "%s: %d" % [short_name, int(res.get(k, 0))]

		var st := str(lp.get("near_station"))
		var blind := bool(lp.get("in_blind_zone"))
		_biome_label.text = "%s%s" % [st if st != "" else "Explorando", " [Oculto]" if blind else ""]

		var bt := float(lp.get("body_temp"))
		var t_warn := " (Normal)"
		var t_col := Color("#80ed99")
		if bt >= 36.0:
			t_warn = " CALOR!"
			t_col = Color("#ff595e")
		elif bt <= 6.0:
			t_warn = " FRIO!"
			t_col = Color("#90e0ef")
		_temp_label.text = "%d°C%s" % [int(round(bt)), t_warn]
		_temp_label.add_theme_color_override("font_color", t_col)

		_drink_btn.text = "[5] Rio!" if bool(lp.get("near_water")) else "[5] Beber"
		if _craft_btn:
			_craft_btn.modulate = Color("#ffd166") if _craft_panel.visible else Color.WHITE
		if _ai_btn:
			_ai_btn.modulate = Color("#e0aaff") if _gemini_panel.visible else Color.WHITE
		_update_live_minimap(lp.global_position)


func _update_live_minimap(player_pos: Vector2) -> void:
	var tile_pos := Vector2i(int(floor(player_pos.x / 32.0)), int(floor(player_pos.y / 32.0)))
	if (tile_pos - _last_minimap_tile).length() < 2.0:
		return
	_last_minimap_tile = tile_pos

	var sz := 44
	var half := sz / 2
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for px in range(sz):
		for py in range(sz):
			var wx := tile_pos.x + (px - half) * 2
			var wy := tile_pos.y + (py - half) * 2
			var tb := CHUNK_CLASS.sample_tile_biome(wx, wy, _minimap_noise)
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

	for ox in range(-1, 2):
		for oy in range(-1, 2):
			img.set_pixel(half + ox, half + oy, Color.WHITE)
	img.resize(88, 88, Image.INTERPOLATE_NEAREST)
	_minimap_rect.texture = ImageTexture.create_from_image(img)


func _get_local_player() -> Node2D:
	var map := get_parent().get_node_or_null("WorldMap") if get_parent() else null
	return map.get("local_player") if map else null


func _trigger_attack() -> void:
	var lp := _get_local_player()
	if lp and lp.has_method("perform_attack_or_gather"):
		lp.perform_attack_or_gather()


func _trigger_cycle_weapon() -> void:
	var lp := _get_local_player()
	if lp and lp.has_method("_cycle_weapon"):
		lp._cycle_weapon()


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
		_build_btn.text = "[2] " + next_kind.capitalize()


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
	_time_label.text = "Dia %d • %02d:%02d (%s)" % [day, h, m, "Noche" if is_night else "Dia"]


func _show_banner(title_txt: String, msg_txt: String) -> void:
	_banner_title.text = title_txt.to_upper()
	_banner_body.text = msg_txt
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_panel.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_panel, "modulate:a", 1.0, 0.2)
	_banner_tween.tween_interval(3.0)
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
	_pantheon_panel.visible = is_god
	_skill_btn.text = "[3] Rayo" if is_god else "[3] Poder"
	_refresh_drawer_tabs()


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
	card.add_theme_stylebox_override("panel", _make_chip_style(Color("#151a24"), Color("#6b593c")))

	var row := VBoxContainer.new()
	card.add_child(row)

	var lbl := Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_lbl(lbl, 11)
	lbl.text = "%s: \"%s\"" % [str(prayer["requester"]), str(prayer["text"])]
	row.add_child(lbl)

	if _role_select.get_selected_id() == WorldState.Role.DIOS:
		var actions := HBoxContainer.new()
		actions.add_theme_constant_override("separation", 6)
		var ok_btn := Button.new()
		ok_btn.text = "Aceptar"
		_style_button(ok_btn, null, Color("#52b788"), 10)
		ok_btn.pressed.connect(func(): NetworkManager.resolve_prayer(pid, true))
		var no_btn := Button.new()
		no_btn.text = "Rechazar"
		_style_button(no_btn, null, Color("#e63946"), 10)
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
	_refresh_chronicle("[color=#ff595e][ERROR GEMINI][/color] " + err)
