extends CanvasLayer
## HUD profesional estilo dark-fantasy: paneles obsidiana/oro, barras de progreso, banners y minimapa de rol.

var _name_input: LineEdit
var _ip_input: LineEdit
var _role_select: OptionButton
var _status_label: Label
var _era_label: Label
var _economy_label: Label

var _fe_bar: ProgressBar
var _miedo_bar: ProgressBar
var _herejia_bar: ProgressBar
var _mana_bar: ProgressBar

var _avatar_hp_bar: ProgressBar
var _avatar_zone_label: Label
var _avatar_inv_label: Label

var _left_panel: PanelContainer
var _log_panel: PanelContainer
var _prayers_box: VBoxContainer
var _god_quick_box: HBoxContainer
var _chronicle_log: RichTextLabel
var _intent_input: LineEdit

var _prayer_btn: Button
var _forge_btn: Button
var _speech_btn: Button

var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_body: Label
var _banner_tween: Tween


func _ready() -> void:
	layer = 10
	_build_ui()

	WorldState.stats_changed.connect(_on_stats_changed)
	WorldState.economy_changed.connect(_on_economy_changed)
	WorldState.era_changed.connect(_on_era_changed)
	WorldState.chronicle_added.connect(_on_chronicle_added)
	AtomicActions.announcement_received.connect(_show_banner)

	ContractManager.prayer_received.connect(_on_prayer_received)
	ContractManager.prayer_resolved.connect(_on_prayer_resolved)

	NetworkManager.connection_status_changed.connect(_on_connection_status)
	NetworkManager.players_updated.connect(_on_players_updated)
	GeminiClient.request_failed.connect(_on_gemini_error)

	_refresh_stats()
	_refresh_role_buttons()
	_refresh_chronicle("[color=#90e0ef][SISTEMA][/color] Bienvenido a PANTEON. Usa [b]WASD[/b] para moverte ([b]Espacio[/b] = Dash si eres mortal).")
	if not GeminiClient.has_valid_key():
		_refresh_chronicle("[color=#ffd166][AVISO][/color] Modo simulacion local activo (copia secrets.example.cfg a secrets.cfg para Gemini real).")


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
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5

	var hover := normal.duplicate()
	hover.bg_color = Color(0.20, 0.22, 0.29, 0.98)
	hover.border_width_bottom = 2

	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.08, 0.09, 0.13, 1.0)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_color_override("font_color", Color("#f8f9fa"))


func _make_bar(title_txt: String, fill_col: Color, parent: Node) -> ProgressBar:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)

	var lbl := Label.new()
	lbl.text = title_txt
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color("#e9ecef"))
	box.add_child(lbl)

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(95, 14)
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
	# 1. Barra superior profesional
	var top_bar := PanelContainer.new()
	top_bar.position = Vector2(12, 10)
	top_bar.size = Vector2(1256, 56)
	top_bar.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 14)
	top_bar.add_child(top_hbox)

	var toggle_left := Button.new()
	toggle_left.text = "Menu"
	_style_button(toggle_left)
	toggle_left.pressed.connect(func(): _left_panel.visible = not _left_panel.visible)
	top_hbox.add_child(toggle_left)

	_era_label = Label.new()
	_era_label.text = WorldState.ERA_NAMES[0]
	_era_label.add_theme_color_override("font_color", Color("#ffd166"))
	_era_label.add_theme_font_size_override("font_size", 14)
	top_hbox.add_child(_era_label)

	_fe_bar = _make_bar("FE", Color("#f4a261"), top_hbox)
	_miedo_bar = _make_bar("MIEDO", Color("#e63946"), top_hbox)
	_herejia_bar = _make_bar("HEREJIA", Color("#9d4edd"), top_hbox)
	_mana_bar = _make_bar("MANA DIOS", Color("#3a86ff"), top_hbox)
	_mana_bar.max_value = WorldState.max_god_mana

	_economy_label = Label.new()
	_economy_label.add_theme_font_size_override("font_size", 12)
	_economy_label.add_theme_color_override("font_color", Color("#e9c46a"))
	top_hbox.add_child(_economy_label)

	_status_label = Label.new()
	_status_label.text = "Local"
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color("#a8dadc"))
	top_hbox.add_child(_status_label)

	var toggle_log := Button.new()
	toggle_log.text = "Cronicas"
	_style_button(toggle_log)
	toggle_log.pressed.connect(func(): _log_panel.visible = not _log_panel.visible)
	top_hbox.add_child(toggle_log)

	# 2. Panel izquierdo: Red, Rol, Avatar y Plegarias
	_left_panel = PanelContainer.new()
	_left_panel.position = Vector2(12, 74)
	_left_panel.size = Vector2(296, 558)
	_left_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_left_panel)

	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left_panel.add_child(left_scroll)

	var left_vbox := VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.add_theme_constant_override("separation", 6)
	left_scroll.add_child(left_vbox)

	var net_title := Label.new()
	net_title.text = "IDENTIDAD Y MULTIJUGADOR"
	net_title.add_theme_font_size_override("font_size", 12)
	net_title.add_theme_color_override("font_color", Color("#ffd166"))
	left_vbox.add_child(net_title)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Tu nombre"
	_name_input.text = "Alan"
	left_vbox.add_child(_name_input)

	_role_select = OptionButton.new()
	_role_select.add_item("Dios (Camara Aerea)", WorldState.Role.DIOS)
	_role_select.add_item("Mortal / Rebelde", WorldState.Role.MORTAL)
	_role_select.add_item("Profeta", WorldState.Role.PROFETA)
	_role_select.add_item("Gobernante", WorldState.Role.GOBERNANTE)
	_role_select.add_item("Anomalia", WorldState.Role.ANOMALIA)
	_role_select.item_selected.connect(_on_role_selected)
	left_vbox.add_child(_role_select)

	_ip_input = LineEdit.new()
	_ip_input.placeholder_text = "IP del Host"
	_ip_input.text = "127.0.0.1"
	left_vbox.add_child(_ip_input)

	var btn_hbox := HBoxContainer.new()
	btn_hbox.add_theme_constant_override("separation", 6)
	left_vbox.add_child(btn_hbox)

	var host_btn := Button.new()
	host_btn.text = "Hostear"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(host_btn, Color("#52b788"))
	host_btn.pressed.connect(_on_host_pressed)
	btn_hbox.add_child(host_btn)

	var join_btn := Button.new()
	join_btn.text = "Unirse"
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(join_btn, Color("#4ea8de"))
	join_btn.pressed.connect(_on_join_pressed)
	btn_hbox.add_child(join_btn)

	left_vbox.add_child(HSeparator.new())

	var av_title := Label.new()
	av_title.text = "TU AVATAR"
	av_title.add_theme_font_size_override("font_size", 12)
	av_title.add_theme_color_override("font_color", Color("#ffd166"))
	left_vbox.add_child(av_title)

	_avatar_hp_bar = _make_bar("Salud", Color("#38b000"), left_vbox)
	_avatar_hp_bar.value = 100

	_avatar_zone_label = Label.new()
	_avatar_zone_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_avatar_zone_label.add_theme_font_size_override("font_size", 12)
	left_vbox.add_child(_avatar_zone_label)

	_avatar_inv_label = Label.new()
	_avatar_inv_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_avatar_inv_label.add_theme_font_size_override("font_size", 11)
	_avatar_inv_label.add_theme_color_override("font_color", Color("#adb5bd"))
	left_vbox.add_child(_avatar_inv_label)

	left_vbox.add_child(HSeparator.new())

	# Atajos rapidos solo para Dios
	_god_quick_box = HBoxContainer.new()
	_god_quick_box.add_theme_constant_override("separation", 4)
	left_vbox.add_child(_god_quick_box)
	for weather_opt in [["Lluvia", "lluvia"], ["Tormenta", "tormenta"], ["Eclipse", "eclipse"], ["Sol", "despejado"]]:
		var wb := Button.new()
		wb.text = weather_opt[0]
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_button(wb, Color("#ffd166"))
		var w_key: String = weather_opt[1]
		wb.pressed.connect(func(): NetworkManager.submit_free_action("Invoco clima: " + w_key, "decreto"))
		_god_quick_box.add_child(wb)

	var prayers_title := Label.new()
	prayers_title.text = "PLEGARIAS Y PACTOS"
	prayers_title.add_theme_font_size_override("font_size", 12)
	prayers_title.add_theme_color_override("font_color", Color("#ffd166"))
	left_vbox.add_child(prayers_title)

	_prayers_box = VBoxContainer.new()
	_prayers_box.add_theme_constant_override("separation", 6)
	left_vbox.add_child(_prayers_box)

	# 3. Panel derecho: Cronicas del Mundo
	_log_panel = PanelContainer.new()
	_log_panel.position = Vector2(900, 74)
	_log_panel.size = Vector2(368, 558)
	_log_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_log_panel)

	var log_vbox := VBoxContainer.new()
	_log_panel.add_child(log_vbox)

	var log_hdr := Label.new()
	log_hdr.text = "CRONICAS DEL MUNDO"
	log_hdr.add_theme_font_size_override("font_size", 12)
	log_hdr.add_theme_color_override("font_color", Color("#ffd166"))
	log_vbox.add_child(log_hdr)

	_chronicle_log = RichTextLabel.new()
	_chronicle_log.bbcode_enabled = true
	_chronicle_log.scroll_following = true
	_chronicle_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chronicle_log.add_theme_font_size_override("normal_font_size", 12)
	log_vbox.add_child(_chronicle_log)

	# 4. Banner de Evento Epico (Centro superior)
	_banner_panel = PanelContainer.new()
	_banner_panel.position = Vector2(360, 76)
	_banner_panel.size = Vector2(520, 82)
	_banner_panel.modulate.a = 0.0
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#ffd166"), Color(0.08, 0.05, 0.12, 0.94)))
	add_child(_banner_panel)

	var b_vbox := VBoxContainer.new()
	b_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_panel.add_child(b_vbox)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_color_override("font_color", Color("#ffd166"))
	_banner_title.add_theme_font_size_override("font_size", 14)
	b_vbox.add_child(_banner_title)

	_banner_body = Label.new()
	_banner_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_body.add_theme_font_size_override("font_size", 12)
	b_vbox.add_child(_banner_body)

	# 5. Barra inferior: Consola libre + botones de accion por rol
	var bottom_bar := PanelContainer.new()
	bottom_bar.position = Vector2(12, 646)
	bottom_bar.size = Vector2(1256, 62)
	bottom_bar.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(bottom_bar)

	var bottom_hbox := HBoxContainer.new()
	bottom_hbox.add_theme_constant_override("separation", 8)
	bottom_bar.add_child(bottom_hbox)

	_intent_input = LineEdit.new()
	_intent_input.placeholder_text = "Escribe un decreto divino, plegaria, discurso en la plaza o receta de forja..."
	_intent_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intent_input.text_submitted.connect(func(t): _send_mode(t, "libre"))
	bottom_hbox.add_child(_intent_input)

	var send_btn := Button.new()
	send_btn.text = "Ejecutar (Gemini)"
	_style_button(send_btn, Color("#ffd166"))
	send_btn.pressed.connect(func(): _send_mode(_intent_input.text, "libre"))
	bottom_hbox.add_child(send_btn)

	_prayer_btn = Button.new()
	_prayer_btn.text = "Rezar al Dios"
	_style_button( _prayer_btn, Color("#90e0ef"))
	_prayer_btn.pressed.connect(_on_send_prayer_pressed)
	bottom_hbox.add_child(_prayer_btn)

	_forge_btn = Button.new()
	_forge_btn.text = "Forjar Objeto"
	_style_button(_forge_btn, Color("#f77f00"))
	_forge_btn.pressed.connect(func(): _send_mode(_intent_input.text, "forja"))
	bottom_hbox.add_child(_forge_btn)

	_speech_btn = Button.new()
	_speech_btn.text = "Discurso"
	_style_button(_speech_btn, Color("#c77dff"))
	_speech_btn.pressed.connect(func(): _send_mode(_intent_input.text, "discurso"))
	bottom_hbox.add_child(_speech_btn)


func _process(_delta: float) -> void:
	var map := get_parent().get_node_or_null("WorldMap") if get_parent() else null
	if map and map.get("local_player"):
		var lp = map.get("local_player")
		var hp_val := int(lp.get("hp"))
		var max_hp_val := int(lp.get("max_hp"))
		var blind: bool = bool(lp.get("in_blind_zone"))
		var station: String = str(lp.get("near_station"))
		var inv: Array = lp.get("inventory")

		_avatar_hp_bar.max_value = max_hp_val
		_avatar_hp_bar.value = hp_val
		_avatar_zone_label.text = "Ubicacion: %s%s" % [
			station if station != "" else "Campo abierto",
			" [OCULTO DEL DIOS]" if blind else "",
		]
		if inv.is_empty():
			_avatar_inv_label.text = "Inventario: vacio"
		else:
			var names: Array[String] = []
			for it in inv:
				names.append(str(it.get("nombre", "Objeto")))
			_avatar_inv_label.text = "Inventario: " + ", ".join(names)


func _show_banner(title_txt: String, msg_txt: String) -> void:
	_banner_title.text = title_txt.to_upper()
	_banner_body.text = msg_txt
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_panel.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_panel, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(4.0)
	_banner_tween.tween_property(_banner_panel, "modulate:a", 0.0, 0.6)


func _on_role_selected(_idx: int) -> void:
	var role_id := _role_select.get_selected_id()
	NetworkManager.update_local_profile(_name_input.text, role_id)
	_refresh_role_buttons()


func _refresh_role_buttons() -> void:
	var is_god := (_role_select.get_selected_id() == WorldState.Role.DIOS)
	_prayer_btn.visible = not is_god
	_forge_btn.visible = not is_god
	_speech_btn.visible = not is_god
	_god_quick_box.visible = is_god


func _on_host_pressed() -> void:
	NetworkManager.host_game(_name_input.text, _role_select.get_selected_id())


func _on_join_pressed() -> void:
	NetworkManager.join_game(_ip_input.text, _name_input.text, _role_select.get_selected_id())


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


func _on_economy_changed(_gold_value: float, _bread_price: int) -> void:
	_refresh_stats()


func _refresh_stats() -> void:
	_fe_bar.value = WorldState.fe
	_miedo_bar.value = WorldState.miedo
	_herejia_bar.value = WorldState.herejia
	_mana_bar.max_value = WorldState.max_god_mana
	_mana_bar.value = WorldState.god_mana
	_economy_label.text = "Pan: %d oro" % WorldState.bread_price


func _on_era_changed(_idx: int, era_name: String, _rule: String) -> void:
	_era_label.text = era_name


func _on_chronicle_added(entry: String) -> void:
	var colored := entry
	if entry.begins_with("[PATA DE MONO]"):
		colored = "[color=#ff595e]" + entry + "[/color]"
	elif entry.begins_with("[RELIQUIA]"):
		colored = "[color=#ffd166]" + entry + "[/color]"
	elif entry.begins_with("[PLEGARIA") or entry.begins_with("[PACTO"):
		colored = "[color=#90e0ef]" + entry + "[/color]"
	_refresh_chronicle(colored)


func _refresh_chronicle(line: String) -> void:
	_chronicle_log.append_text(line + "\n\n")


func _on_connection_status(status: String) -> void:
	_status_label.text = status


func _on_players_updated(players: Dictionary) -> void:
	_status_label.text = "Jugadores: %d" % players.size()


func _on_gemini_error(err: String) -> void:
	_refresh_chronicle("[color=#ff595e][ERROR GEMINI][/color] " + err)
