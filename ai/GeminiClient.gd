extends Node
## Cliente HTTP para conectar Godot con la API de Gemini (solo el Host llama a la API).

const PromptBuilderScript := preload("res://ai/PromptBuilder.gd")

signal response_ready(parsed_json: Dictionary)
signal request_failed(error_message: String)

var api_key: String = ""
var model: String = "gemini-2.5-flash"
var _http: HTTPRequest
var _is_busy: bool = false


func _ready() -> void:
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	_load_credentials()


func _load_credentials() -> void:
	var env_key := OS.get_environment("GEMINI_API_KEY")
	if env_key != "":
		api_key = env_key

	var cfg := ConfigFile.new()
	if cfg.load("res://secrets.cfg") == OK:
		var file_key := str(cfg.get_value("gemini", "api_key", ""))
		if file_key != "" and file_key != "REEMPLAZA_CON_TU_API_KEY":
			api_key = file_key
		model = str(cfg.get_value("gemini", "model", model))


func has_valid_key() -> bool:
	return api_key.strip_edges() != ""


func reload_credentials() -> void:
	_load_credentials()


func send_player_intent(player_name: String, role_name: String, intent: String, action_mode: String = "libre") -> void:
	if not has_valid_key():
		_emit_and_sync(_build_local_simulation(player_name, role_name, intent, action_mode))
		return

	if _is_busy:
		request_failed.emit("Gemini ya esta procesando otra accion, espera un segundo.")
		return

	_is_busy = true
	var url := "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s" % [model, api_key]
	var headers := ["Content-Type: application/json"]

	var body := {
		"system_instruction": {
			"parts": [{"text": PromptBuilderScript.build_system_instruction()}]
		},
		"contents": [
			{
				"role": "user",
				"parts": [{
					"text": PromptBuilderScript.build_user_prompt(
						player_name,
						role_name,
						intent,
						action_mode,
						WorldState.get_summary_dict()
					)
				}]
			}
		],
		"generationConfig": {
			"responseMimeType": "application/json",
			"temperature": 0.9,
		}
	}

	var err := _http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		_is_busy = false
		request_failed.emit("No se pudo enviar la peticion HTTP: %s" % error_string(err))


func _build_local_simulation(player_name: String, role_name: String, intent: String, action_mode: String) -> Dictionary:
	match action_mode:
		"forja":
			return {
				"narrativa": "[SIMULACION FORJA] %s forjo un artefacto inspirado en '%s'." % [player_name, intent],
				"coste_fe": 0,
				"pata_de_mono": "",
				"acciones": [
					{"tipo": "create_custom_item", "nombre": "Reliquia de %s" % player_name, "efecto": intent, "color": "#ffb703"}
				],
			}
		"discurso":
			return {
				"narrativa": "[SIMULACION DISCURSO] %s (%s) grito en la plaza: '%s'" % [player_name, role_name, intent],
				"coste_fe": 0,
				"pata_de_mono": "",
				"acciones": [
					{"tipo": "change_npc_attitude", "fe": -5, "miedo": 0, "herejia": 12}
				],
			}
		_:
			return {
				"narrativa": "[SIMULACION] %s (%s) ejecuto: '%s'" % [player_name, role_name, intent],
				"coste_fe": 15 if role_name == "Dios" else 0,
				"pata_de_mono": "",
				"acciones": [
					{"tipo": "change_npc_attitude", "fe": 5, "miedo": 5, "herejia": 0},
					{"tipo": "create_area_effect", "efecto": "curacion", "radio": 100, "duracion": 10, "intensidad": 5, "zona": "plaza"},
					{"tipo": "spawn_entity", "entidad": "espiritu", "cantidad": 2, "color": "#66ccff"},
				],
			}


func _on_request_completed(_result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_is_busy = false
	var raw_text := body.get_string_from_utf8()

	if response_code < 200 or response_code >= 300:
		request_failed.emit("Error HTTP %d de Gemini: %s" % [response_code, raw_text])
		return

	var envelope = JSON.parse_string(raw_text)
	if not (envelope is Dictionary):
		request_failed.emit("Respuesta invalida de Gemini.")
		return

	var candidates: Array = envelope.get("candidates", [])
	if candidates.is_empty():
		request_failed.emit("Gemini no devolvio candidatos.")
		return

	var parts: Array = candidates[0].get("content", {}).get("parts", [])
	if parts.is_empty():
		request_failed.emit("Respuesta vacia de Gemini.")
		return

	var model_text: String = str(parts[0].get("text", "{}"))
	var action_json = JSON.parse_string(model_text)
	if not (action_json is Dictionary):
		request_failed.emit("Gemini no devolvio un JSON valido: " + model_text)
		return

	_emit_and_sync(action_json)


func _emit_and_sync(data: Dictionary) -> void:
	response_ready.emit(data)
	var serialized := JSON.stringify(data)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		NetworkManager.broadcast_gemini_result.rpc(serialized)
	else:
		AtomicActions.execute_gemini_response(data)
