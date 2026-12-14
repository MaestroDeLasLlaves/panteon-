extends CanvasLayer
## Interfaz principal adaptada al rol: conexion, plegarias/contratos, inventario y consola Gemini.

var _name_input: LineEdit
var _ip_input: LineEdit
var _role_select: OptionButton
var _status_label: Label
var _stats_label: Label
var _era_label: Label
var _avatar_label: Label
var _prayers_box: VBoxContainer
var _chronicle_log: RichTextLabel
var _intent_input: LineEdit

var _prayer_btn: Button
var _forge_btn: Button
var _speech_btn: Button


func _ready() -> void:
	layer = 10
	_build_ui()

	WorldState.stats_changed.connect(_on_stats_changed)
	WorldState.economy_changed.connect(_on_economy_changed)
	WorldState.era_changed.connect(_on_era_changed)
	WorldState.chronicle_added.connect(_on_chronicle_added)

	ContractManager.prayer_received.connect(_on_prayer_received)
	ContractManager.prayer_resolved.connect(_on_prayer_resolved)

	NetworkManager.connection_status_changed.connect(_on_connection_status)
	NetworkManager.players_updated.connect(_on_players_updated)
	GeminiClient.request_failed.connect(_on_gemini_error)

	_refresh_stats()
	_refresh_role_buttons()
	_refresh_chronicle("[SISTEMA] Bienvenido a PANTEON. Usa WASD para moverte (Espacio = Dash si eres mortal).")
	if not GeminiClient.has_valid_key():
		_refresh_chronicle("[AVISO] Modo simulacion local activo (agrega tu clave en secrets.cfg para usar Gemini real).")


func _build_ui() -> void:
	# Barra superior: Era + Emociones + Economia + Red
	var top_bar := PanelContainer.new()
	top_bar.position = Vector2(12, 12)
	top_bar.size = Vector2(1256, 46)
	add_child(top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 20)
	top_bar.add_child(top_hbox)

	_era_label = Label.new()
	_era_label.text = WorldState.ERA_NAMES[0]
	top_hbox.add_child(_era_label)

	_stats_label = Label.new()
	top_hbox.add_child(_stats_label)

	_status_label = Label.new()
	_status_label.text = "Modo Local"
	top_hbox.add_child(_status_label)

	# Panel izquierdo: Conexion, Rol, Avatar y Plegarias (si eres Dios)
	var left_panel := PanelContainer.new()
	left_panel.position = Vector2(12, 68)
	left_panel.size = Vector2(290, 560)
	add_child(left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 6)
	left_panel.add_child(left_vbox)

	var title := Label.new()
	title.text = "Multijugador y Rol"
	left_vbox.add_child(title)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Tu nombre"
	_name_input.text = "Jugador1"
	left_vbox.add_child(_name_input)

	_role_select = OptionButton.new()
	_role_select.add_item("Dios", WorldState.Role.DIOS)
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
	left_vbox.add_child(btn_hbox)

	var host_btn := Button.new()
	host_btn.text = "Hostear"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.pressed.connect(_on_host_pressed)
	btn_hbox.add_child(host_btn)

	var join_btn := Button.new()
	join_btn.text = "Unirse"
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_btn.pressed.connect(_on_join_pressed)
	btn_hbox.add_child(join_btn)

	left_vbox.add_child(HSeparator.new())

	_avatar_label = Label.new()
	_avatar_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_avatar_label.text = "Avatar: Listo (WASD para mover)"
	left_vbox.add_child(_avatar_label)

	left_vbox.add_child(HSeparator.new())

	var prayers_title := Label.new()
	prayers_title.text = "Plegarias / Contratos"
	left_vbox.add_child(prayers_title)

	_prayers_box = VBoxContainer.new()
	_prayers_box.add_theme_constant_override("separation", 4)
	left_vbox.add_child(_prayers_box)

	# Panel derecho: Cronicas del Mundo
	var log_panel := PanelContainer.new()
	log_panel.position = Vector2(880, 68)
	log_panel.size = Vector2(388, 560)
	add_child(log_panel)

	_chronicle_log = RichTextLabel.new()
	_chronicle_log.scroll_following = true
	log_panel.add_child(_chronicle_log)

	# Barra inferior: Consola libre + botones de accion por rol
	var bottom_bar := PanelContainer.new()
	bottom_bar.position = Vector2(12, 646)
	bottom_bar.size = Vector2(1256, 60)
	add_child(bottom_bar)

	var bottom_hbox := HBoxContainer.new()
	bottom_hbox.add_theme_constant_override("separation", 8)
	bottom_bar.add_child(bottom_hbox)

	_intent_input = LineEdit.new()
	_intent_input.placeholder_text = "Escribe un decreto, plegaria, discurso o receta de forja..."
	_intent_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intent_input.text_submitted.connect(func(t): _send_mode(t, "libre"))
	bottom_hbox.add_child(_intent_input)

	var send_btn := Button.new()
	send_btn.text = "Enviar (Gemini)"
	send_btn.pressed.connect(func(): _send_mode(_intent_input.text, "libre"))
	bottom_hbox.add_child(send_btn)

	_prayer_btn = Button.new()
	_prayer_btn.text = "Rezar al Dios"
	_prayer_btn.pressed.connect(_on_send_prayer_pressed)
	bottom_hbox.add_child(_prayer_btn)

	_forge_btn = Button.new()
	_forge_btn.text = "Forjar Objeto"
	_forge_btn.pressed.connect(func(): _send_mode(_intent_input.text, "forja"))
	bottom_hbox.add_child(_forge_btn)

	_speech_btn = Button.new()
	_speech_btn.text = "Discurso"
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
		var status_txt := "Vida: %d/%d | Zona: %s\nItems: %d" % [
			hp_val,
			max_hp_val,
			station if station != "" else "Campo abierto",
			inv.size(),
		]
		if blind:
			status_txt += "\n[OCULTO DEL DIOS]"
		_avatar_label.text = status_txt


func _on_role_selected(_idx: int) -> void:
	var role_id := _role_select.get_selected_id()
	NetworkManager.update_local_profile(_name_input.text, role_id)
	_refresh_role_buttons()


func _refresh_role_buttons() -> void:
	var is_god := (_role_select.get_selected_id() == WorldState.Role.DIOS)
	_prayer_btn.visible = not is_god
	_forge_btn.visible = not is_god
	_speech_btn.visible = not is_god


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
	var row := VBoxContainer.new()
	row.name = "Prayer_%d" % pid

	var lbl := Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.text = "%s: \"%s\"" % [str(prayer["requester"]), str(prayer["text"])]
	row.add_child(lbl)

	if _role_select.get_selected_id() == WorldState.Role.DIOS:
		var actions := HBoxContainer.new()
		var ok_btn := Button.new()
		ok_btn.text = "Aceptar"
		ok_btn.pressed.connect(func(): NetworkManager.resolve_prayer(pid, true))
		var no_btn := Button.new()
		no_btn.text = "Rechazar"
		no_btn.pressed.connect(func(): NetworkManager.resolve_prayer(pid, false))
		actions.add_child(ok_btn)
		actions.add_child(no_btn)
		row.add_child(actions)

	_prayers_box.add_child(row)


func _on_prayer_resolved(prayer_id: int, _accepted: bool) -> void:
	var row := _prayers_box.get_node_or_null("Prayer_%d" % prayer_id)
	if row:
		row.queue_free()


func _on_stats_changed(_fe: int, _miedo: int, _herejia: int, _mana: int) -> void:
	_refresh_stats()


func _on_economy_changed(_gold_value: float, _bread_price: int) -> void:
	_refresh_stats()


func _refresh_stats() -> void:
	_stats_label.text = "Fe: %d%% | Miedo: %d%% | Herejia: %d%% | Mana: %d | Pan: %d oro" % [
		WorldState.fe,
		WorldState.miedo,
		WorldState.herejia,
		WorldState.god_mana,
		WorldState.bread_price,
	]


func _on_era_changed(_idx: int, era_name: String, _rule: String) -> void:
	_era_label.text = era_name


func _on_chronicle_added(entry: String) -> void:
	_refresh_chronicle(entry)


func _refresh_chronicle(line: String) -> void:
	_chronicle_log.append_text(line + "\n\n")


func _on_connection_status(status: String) -> void:
	_status_label.text = status


func _on_players_updated(players: Dictionary) -> void:
	_status_label.text = "Conectados: %d" % players.size()


func _on_gemini_error(err: String) -> void:
	_refresh_chronicle("[ERROR GEMINI] " + err)
