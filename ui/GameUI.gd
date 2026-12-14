extends CanvasLayer
## Interfaz principal: conexion multijugador, selector de rol, medidores del mundo y consola de Gemini.

var _name_input: LineEdit
var _ip_input: LineEdit
var _role_select: OptionButton
var _status_label: Label
var _stats_label: Label
var _era_label: Label
var _chronicle_log: RichTextLabel
var _intent_input: LineEdit
var _send_btn: Button


func _ready() -> void:
	_build_ui()
	WorldState.stats_changed.connect(_on_stats_changed)
	WorldState.era_changed.connect(_on_era_changed)
	WorldState.chronicle_added.connect(_on_chronicle_added)
	NetworkManager.connection_status_changed.connect(_on_connection_status)
	NetworkManager.players_updated.connect(_on_players_updated)
	GeminiClient.request_failed.connect(_on_gemini_error)

	_refresh_stats()
	_refresh_chronicle("[SISTEMA] Bienvenido a PANTEON. Hostea una partida o unete por IP.")
	if not GeminiClient.has_valid_key():
		_refresh_chronicle("[AVISO] No se detecto API Key en secrets.cfg. Usando modo simulacion local.")


func _build_ui() -> void:
	# Panel superior: Estado del mundo
	var top_bar := PanelContainer.new()
	top_bar.position = Vector2(12, 12)
	top_bar.size = Vector2(1256, 48)
	add_child(top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 24)
	top_bar.add_child(top_hbox)

	_era_label = Label.new()
	_era_label.text = WorldState.ERA_NAMES[0]
	top_hbox.add_child(_era_label)

	_stats_label = Label.new()
	top_hbox.add_child(_stats_label)

	_status_label = Label.new()
	_status_label.text = "Sin conexion (Modo local)"
	top_hbox.add_child(_status_label)

	# Panel izquierdo: Conexion y Rol
	var net_panel := PanelContainer.new()
	net_panel.position = Vector2(12, 70)
	net_panel.size = Vector2(280, 230)
	add_child(net_panel)

	var net_vbox := VBoxContainer.new()
	net_vbox.add_theme_constant_override("separation", 6)
	net_panel.add_child(net_vbox)

	var title := Label.new()
	title.text = "Multijugador y Rol"
	net_vbox.add_child(title)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Tu nombre"
	_name_input.text = "Jugador1"
	net_vbox.add_child(_name_input)

	_role_select = OptionButton.new()
	_role_select.add_item("Dios", WorldState.Role.DIOS)
	_role_select.add_item("Mortal / Rebelde", WorldState.Role.MORTAL)
	_role_select.add_item("Profeta", WorldState.Role.PROFETA)
	_role_select.add_item("Gobernante", WorldState.Role.GOBERNANTE)
	_role_select.add_item("Anomalia", WorldState.Role.ANOMALIA)
	net_vbox.add_child(_role_select)

	_ip_input = LineEdit.new()
	_ip_input.placeholder_text = "IP del Host (ej. 127.0.0.1)"
	_ip_input.text = "127.0.0.1"
	net_vbox.add_child(_ip_input)

	var btn_hbox := HBoxContainer.new()
	net_vbox.add_child(btn_hbox)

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

	# Panel derecho: Cronicas del Mundo
	var log_panel := PanelContainer.new()
	log_panel.position = Vector2(880, 70)
	log_panel.size = Vector2(388, 560)
	add_child(log_panel)

	_chronicle_log = RichTextLabel.new()
	_chronicle_log.scroll_following = true
	log_panel.add_child(_chronicle_log)

	# Barra inferior: Consola libre hacia Gemini
	var bottom_bar := PanelContainer.new()
	bottom_bar.position = Vector2(12, 650)
	bottom_bar.size = Vector2(1256, 54)
	add_child(bottom_bar)

	var bottom_hbox := HBoxContainer.new()
	bottom_bar.add_child(bottom_hbox)

	_intent_input = LineEdit.new()
	_intent_input.placeholder_text = "Escribe un decreto, plegaria, discurso o mutacion libre..."
	_intent_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intent_input.text_submitted.connect(_on_intent_submitted)
	bottom_hbox.add_child(_intent_input)

	_send_btn = Button.new()
	_send_btn.text = "Enviar a Gemini"
	_send_btn.pressed.connect(func(): _on_intent_submitted(_intent_input.text))
	bottom_hbox.add_child(_send_btn)


func _on_host_pressed() -> void:
	var role_id := _role_select.get_selected_id()
	NetworkManager.host_game(_name_input.text, role_id)


func _on_join_pressed() -> void:
	var role_id := _role_select.get_selected_id()
	NetworkManager.join_game(_ip_input.text, _name_input.text, role_id)


func _on_intent_submitted(text: String) -> void:
	var clean := text.strip_edges()
	if clean == "":
		return
	_intent_input.text = ""
	NetworkManager.local_name = _name_input.text
	NetworkManager.local_role = _role_select.get_selected_id()
	NetworkManager.submit_free_action(clean)


func _on_stats_changed(_fe: int, _miedo: int, _herejia: int) -> void:
	_refresh_stats()


func _refresh_stats() -> void:
	_stats_label.text = "Fe: %d%% | Miedo: %d%% | Herejia: %d%% | Mana Dios: %d" % [
		WorldState.fe,
		WorldState.miedo,
		WorldState.herejia,
		WorldState.god_mana,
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
	_status_label.text = "Jugadores conectados: %d" % players.size()


func _on_gemini_error(err: String) -> void:
	_refresh_chronicle("[ERROR GEMINI] " + err)
