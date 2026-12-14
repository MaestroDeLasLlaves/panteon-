extends CanvasLayer
## HUD de gameplay primero: recursos, ciclo dia/noche, hotbar de accion/construccion, crafteo y panel Gemini opcional.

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
var _xp_bar: ProgressBar

var _left_panel: PanelContainer
var _craft_panel: PanelContainer
var _log_panel: PanelContainer
var _gemini_panel: PanelContainer

var _prayers_box: VBoxContainer
var _chronicle_log: RichTextLabel
var _intent_input: LineEdit

var _build_btn: Button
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
	_refresh_chronicle("[color=#90e0ef][CONTROLES][/color] WASD: Mover | Click/F: Talar/Picar/Atacar | E: Interactuar | Espacio: Dash | 1-3: Acciones")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is LineEdit or focus_owner is TextEdit:
			return
		if event.keycode == KEY_4:
			_craft_panel.visible = not _craft_panel.visible
		elif event.keycode == KEY_TAB:
			_gemini_panel.visible = not _gemini_panel.visible


func _make_panel_style(border_col: Color = Color(0.76, 0.60, 0.28, 0.72), bg_col: Color = Color(0.06, 0.07, 0.10, 0.88)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	return sb


func _style_button(btn: Button, accent: Color = Color(0.76, 0.60, 0.28, 0.85)) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.14, 0.19, 0.95)
	normal.border_color = accent
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5

	var hover := normal.duplicate()
	hover.bg_color = Color(0.20, 0.22, 0.29, 0.98)
	hover.border_width_bottom = 2

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_color_override("font_color", Color("#f8f9fa"))


func _make_bar(title_txt: String, fill_col: Color, parent: Node, w: int = 86) -> ProgressBar:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)

	var lbl := Label.new()
	lbl.text = title_txt
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color("#e9ecef"))
	box.add_child(lbl)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(w, 13)
	bar.show_percentage = true
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.04, 0.06, 0.9)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	box.add_child(bar)
	return bar


func _build_ui() -> void:
	# 1. Barra superior compacta: Salud, Nivel, Recursos, Tiempo, Emociones y Botones
	var top_bar := PanelContainer.new()
	top_bar.position = Vector2(12, 10)
	top_bar.size = Vector2(1256, 58)
	top_bar.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 10)
	top_bar.add_child(top_hbox)

	var menu_btn := Button.new()
	menu_btn.text = "Red/Rol"
	_style_button(menu_btn)
	menu_btn.pressed.connect(func(): _left_panel.visible = not _left_panel.visible)
	top_hbox.add_child(menu_btn)

	_hp_bar = _make_bar("SALUD", Color("#38b000"), top_hbox, 90)
	_hp_bar.value = 100
	_xp_bar = _make_bar("NV.1 XP", Color("#4cc9f0"), top_hbox, 80)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(info_vbox)

	var line1 := HBoxContainer.new()
	line1.add_theme_constant_override("separation", 14)
	info_vbox.add_child(line1)

	_time_label = Label.new()
	_time_label.text = "Dia 1 - 09:00"
	_time_label.add_theme_font_size_override("font_size", 12)
	_time_label.add_theme_color_override("font_color", Color("#ffd166"))
	line1.add_child(_time_label)

	_biome_label = Label.new()
	_biome_label.text = "Aldea Central"
	_biome_label.add_theme_font_size_override("font_size", 12)
	_biome_label.add_theme_color_override("font_color", Color("#90e0ef"))
	line1.add_child(_biome_label)

	_status_label = Label.new()
	_status_label.text = "Local"
	_status_label.add_theme_font_size_override("font_size", 11)
	line1.add_child(_status_label)

	_resources_label = Label.new()
	_resources_label.text = "Madera: 6 | Piedra: 4 | Oro: 5 | Comida: 3 | Esencia: 0"
	_resources_label.add_theme_font_size_override("font_size", 12)
	_resources_label.add_theme_color_override("font_color", Color("#f8f9fa"))
	info_vbox.add_child(_resources_label)

	_fe_bar = _make_bar("FE", Color("#f4a261"), top_hbox, 66)
	_miedo_bar = _make_bar("MIEDO", Color("#e63946"), top_hbox, 66)
	_herejia_bar = _make_bar("HEREJIA", Color("#9d4edd"), top_hbox, 66)
	_mana_bar = _make_bar("MANA", Color("#3a86ff"), top_hbox, 66)
	_mana_bar.max_value = WorldState.max_god_mana

	var craft_btn := Button.new()
	craft_btn.text = "[4] Craft"
	_style_button(craft_btn, Color("#f77f00"))
	craft_btn.pressed.connect(func(): _craft_panel.visible = not _craft_panel.visible)
	top_hbox.add_child(craft_btn)

	var log_btn := Button.new()
	log_btn.text = "Cronicas"
	_style_button(log_btn)
	log_btn.pressed.connect(func(): _log_panel.visible = not _log_panel.visible)
	top_hbox.add_child(log_btn)

	# 2. Panel izquierdo (colapsado al inicio para vista despejada!)
	_left_panel = PanelContainer.new()
	_left_panel.position = Vector2(12, 76)
	_left_panel.size = Vector2(280, 480)
	_left_panel.visible = false
	_left_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 6)
	_left_panel.add_child(left_vbox)

	var net_title := Label.new()
	net_title.text = "ROL Y MULTIJUGADOR"
	net_title.add_theme_color_override("font_color", Color("#ffd166"))
	left_vbox.add_child(net_title)

	_name_input = LineEdit.new()
	_name_input.text = "Alan"
	left_vbox.add_child(_name_input)

	_role_select = OptionButton.new()
	_role_select.add_item("Dios (Rayo y Camara)", WorldState.Role.DIOS)
	_role_select.add_item("Mortal / Explorador", WorldState.Role.MORTAL)
	_role_select.add_item("Profeta", WorldState.Role.PROFETA)
	_role_select.add_item("Gobernante", WorldState.Role.GOBERNANTE)
	_role_select.add_item("Anomalia", WorldState.Role.ANOMALIA)
	_role_select.select(1) # Mortal por defecto para explorar y jugar
	_role_select.item_selected.connect(_on_role_selected)
	left_vbox.add_child(_role_select)

	_ip_input = LineEdit.new()
	_ip_input.text = "127.0.0.1"
	left_vbox.add_child(_ip_input)

	var btn_hbox := HBoxContainer.new()
	left_vbox.add_child(btn_hbox)

	var host_btn := Button.new()
	host_btn.text = "Hostear"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(host_btn, Color("#52b788"))
	host_btn.pressed.connect(func(): NetworkManager.host_game(_name_input.text, _role_select.get_selected_id()))
	btn_hbox.add_child(host_btn)

	var join_btn := Button.new()
	join_btn.text = "Unirse"
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(join_btn, Color("#4ea8de"))
	join_btn.pressed.connect(func(): NetworkManager.join_game(_ip_input.text, _name_input.text, _role_select.get_selected_id()))
	btn_hbox.add_child(join_btn)

	left_vbox.add_child(HSeparator.new())
	var prayers_title := Label.new()
	prayers_title.text = "PLEGARIAS ENTRANTES"
	prayers_title.add_theme_color_override("font_color", Color("#ffd166"))
	left_vbox.add_child(prayers_title)

	_prayers_box = VBoxContainer.new()
	left_vbox.add_child(_prayers_box)

	# 3. Panel de Crafteo Rapido (sin IA)
	_craft_panel = PanelContainer.new()
	_craft_panel.position = Vector2(460, 180)
	_craft_panel.size = Vector2(360, 230)
	_craft_panel.visible = false
	_craft_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#f77f00")))
	add_child(_craft_panel)

	var c_vbox := VBoxContainer.new()
	c_vbox.add_theme_constant_override("separation", 8)
	_craft_panel.add_child(c_vbox)

	var c_title := Label.new()
	c_title.text = "CRAFTEO RAPIDO (Mesa de Trabajo)"
	c_title.add_theme_color_override("font_color", Color("#ffb703"))
	c_vbox.add_child(c_title)

	var sword_btn := Button.new()
	sword_btn.text = "Espada Reforzada (+10 ATK) [2 Mad, 4 Pie]"
	_style_button(sword_btn)
	sword_btn.pressed.connect(func(): _do_craft("espada"))
	c_vbox.add_child(sword_btn)

	var armor_btn := Button.new()
	armor_btn.text = "Coraza de Piedra (+4 DEF, +25 HP) [5 Pie, 2 Oro]"
	_style_button(armor_btn)
	armor_btn.pressed.connect(func(): _do_craft("armadura"))
	c_vbox.add_child(armor_btn)

	var bread_btn := Button.new()
	bread_btn.text = "Comprar Comida (+2 Comida) [Usa Oro]"
	_style_button(bread_btn)
	bread_btn.pressed.connect(func(): _do_craft("pan"))
	c_vbox.add_child(bread_btn)

	var close_craft := Button.new()
	close_craft.text = "Cerrar"
	_style_button(close_craft, Color("#adb5bd"))
	close_craft.pressed.connect(func(): _craft_panel.visible = false)
	c_vbox.add_child(close_craft)

	# 4. Panel de Cronicas (colapsado por defecto para no tapar el mapa)
	_log_panel = PanelContainer.new()
	_log_panel.position = Vector2(900, 76)
	_log_panel.size = Vector2(368, 490)
	_log_panel.visible = false
	_log_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_log_panel)

	_chronicle_log = RichTextLabel.new()
	_chronicle_log.bbcode_enabled = true
	_chronicle_log.scroll_following = true
	_chronicle_log.add_theme_font_size_override("normal_font_size", 12)
	_log_panel.add_child(_chronicle_log)

	# 5. Panel secundario de Gemini (oculto hasta que pulses [IA / Gemini] o TAB)
	_gemini_panel = PanelContainer.new()
	_gemini_panel.position = Vector2(120, 588)
	_gemini_panel.size = Vector2(1040, 54)
	_gemini_panel.visible = false
	_gemini_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#9d4edd")))
	add_child(_gemini_panel)

	var g_hbox := HBoxContainer.new()
	g_hbox.add_theme_constant_override("separation", 6)
	_gemini_panel.add_child(g_hbox)

	_intent_input = LineEdit.new()
	_intent_input.placeholder_text = "Opcional (IA): escribe un decreto, plegaria, discurso o receta magica..."
	_intent_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intent_input.text_submitted.connect(func(t): _send_mode(t, "libre"))
	g_hbox.add_child(_intent_input)

	var send_btn := Button.new()
	send_btn.text = "Enviar"
	_style_button(send_btn, Color("#ffd166"))
	send_btn.pressed.connect(func(): _send_mode(_intent_input.text, "libre"))
	g_hbox.add_child(send_btn)

	_prayer_btn = Button.new()
	_prayer_btn.text = "Rezar"
	_style_button(_prayer_btn, Color("#90e0ef"))
	_prayer_btn.pressed.connect(_on_send_prayer_pressed)
	g_hbox.add_child(_prayer_btn)

	_forge_btn = Button.new()
	_forge_btn.text = "Forja IA"
	_style_button(_forge_btn, Color("#f77f00"))
	_forge_btn.pressed.connect(func(): _send_mode(_intent_input.text, "forja"))
	g_hbox.add_child(_forge_btn)

	_speech_btn = Button.new()
	_speech_btn.text = "Discurso"
	_style_button(_speech_btn, Color("#c77dff"))
	_speech_btn.pressed.connect(func(): _send_mode(_intent_input.text, "discurso"))
	g_hbox.add_child(_speech_btn)

	# 6. Banner Epico Central
	_banner_panel = PanelContainer.new()
	_banner_panel.position = Vector2(380, 78)
	_banner_panel.size = Vector2(520, 74)
	_banner_panel.modulate.a = 0.0
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#ffd166"), Color(0.08, 0.05, 0.12, 0.92)))
	add_child(_banner_panel)

	var b_vbox := VBoxContainer.new()
	_banner_panel.add_child(b_vbox)
	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_color_override("font_color", Color("#ffd166"))
	b_vbox.add_child(_banner_title)
	_banner_body = Label.new()
	_banner_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b_vbox.add_child(_banner_body)

	# 7. Hotbar de Juego (siempre visible abajo)
	var hotbar := PanelContainer.new()
	hotbar.position = Vector2(210, 650)
	hotbar.size = Vector2(860, 56)
	hotbar.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(hotbar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	hotbar.add_child(hbox)

	var atk_btn := Button.new()
	atk_btn.text = "[Click/F] Atacar / Picar"
	_style_button(atk_btn, Color("#e63946"))
	atk_btn.pressed.connect(_trigger_attack)
	hbox.add_child(atk_btn)

	var eat_btn := Button.new()
	eat_btn.text = "[1] Comer (+25 HP)"
	_style_button(eat_btn, Color("#52b788"))
	eat_btn.pressed.connect(_trigger_eat)
	hbox.add_child(eat_btn)

	_build_btn = Button.new()
	_build_btn.text = "[2] Construir: Fogata"
	_style_button(_build_btn, Color("#f77f00"))
	_build_btn.pressed.connect(_cycle_and_build)
	hbox.add_child(_build_btn)

	_skill_btn = Button.new()
	_skill_btn.text = "[3] Habilidad de Rol"
	_style_button(_skill_btn, Color("#4ea8de"))
	_skill_btn.pressed.connect(_trigger_skill)
	hbox.add_child(_skill_btn)

	var ai_toggle := Button.new()
	ai_toggle.text = "[TAB] IA / Gemini"
	_style_button(ai_toggle, Color("#9d4edd"))
	ai_toggle.pressed.connect(func(): _gemini_panel.visible = not _gemini_panel.visible)
	hbox.add_child(ai_toggle)


func _process(_delta: float) -> void:
	var lp := _get_local_player()
	if lp and lp.get("max_hp") != null:
		_hp_bar.max_value = int(lp.get("max_hp"))
		_hp_bar.value = int(lp.get("hp"))
		var lvl := int(lp.get("level"))
		_xp_bar.max_value = int(lp.get("xp_next"))
		_xp_bar.value = int(lp.get("xp"))
		var res: Dictionary = lp.get("resources")
		_resources_label.text = "Nv.%d | Madera: %d | Piedra: %d | Oro: %d | Comida: %d | Esencia: %d" % [
			lvl,
			int(res.get("madera", 0)),
			int(res.get("piedra", 0)),
			int(res.get("oro", 0)),
			int(res.get("comida", 0)),
			int(res.get("esencia", 0)),
		]
		var st := str(lp.get("near_station"))
		var blind := bool(lp.get("in_blind_zone"))
		_biome_label.text = "%s%s" % [st if st != "" else "Explorando", " [OCULTO]" if blind else ""]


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


func _cycle_and_build() -> void:
	var lp := _get_local_player()
	if lp and lp.has_method("build_structure"):
		var kind := _build_options[_build_idx]
		if not lp.build_structure(kind):
			_build_idx = (_build_idx + 1) % _build_options.size()
			var next_kind := _build_options[_build_idx]
			lp.set("selected_build", next_kind)
			_build_btn.text = "[2] Construir: " + next_kind.capitalize()
		else:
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
	_skill_btn.text = "[3] Rayo Divino" if is_god else "[3] Habilidad de Rol"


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
	card.add_theme_stylebox_override("panel", _make_panel_style(Color("#4ea8de"), Color(0.10, 0.12, 0.18, 0.92)))

	var row := VBoxContainer.new()
	card.add_child(row)

	var lbl := Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.text = "%s: \"%s\"" % [str(prayer["requester"]), str(prayer["text"])]
	row.add_child(lbl)

	if _role_select.get_selected_id() == WorldState.Role.DIOS:
		var actions := HBoxContainer.new()
		var ok_btn := Button.new()
		ok_btn.text = "Aceptar"
		_style_button(ok_btn, Color("#52b788"))
		ok_btn.pressed.connect(func(): NetworkManager.resolve_prayer(pid, true))
		var no_btn := Button.new()
		no_btn.text = "Rechazar"
		_style_button(no_btn, Color("#e63946"))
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
