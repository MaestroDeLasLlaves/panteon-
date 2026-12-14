extends Node
## Gestor multijugador ENet: sincroniza jugadores, roles, plegarias y acciones Gemini.

signal players_updated(players: Dictionary)
signal connection_status_changed(status: String)

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 8

var players: Dictionary = {} # peer_id -> {"name": String, "role": int}
var local_name: String = "Jugador"
var local_role: int = WorldState.Role.MORTAL


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game(player_name: String, role: int, port: int = DEFAULT_PORT) -> Error:
	local_name = player_name
	local_role = role

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		connection_status_changed.emit("Error al crear servidor: %s" % error_string(err))
		return err

	multiplayer.multiplayer_peer = peer
	players.clear()
	players[1] = {"name": local_name, "role": local_role}
	players_updated.emit(players)
	connection_status_changed.emit("Servidor activo en puerto %d" % port)
	return OK


func join_game(address: String, player_name: String, role: int, port: int = DEFAULT_PORT) -> Error:
	local_name = player_name
	local_role = role

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		connection_status_changed.emit("Error al conectar: %s" % error_string(err))
		return err

	multiplayer.multiplayer_peer = peer
	connection_status_changed.emit("Conectando a %s:%d..." % [address, port])
	return OK


func update_local_profile(player_name: String, role: int) -> void:
	local_name = player_name
	local_role = role
	if not multiplayer.has_multiplayer_peer():
		players[1] = {"name": local_name, "role": local_role}
		players_updated.emit(players)
	elif multiplayer.is_server():
		players[1] = {"name": local_name, "role": local_role}
		_rpc_sync_players.rpc(players)
	else:
		_rpc_register_player.rpc_id(1, local_name, local_role)


func submit_free_action(text: String, action_mode: String = "libre") -> void:
	if text.strip_edges() == "":
		return
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		_process_action_on_host(local_name, local_role, text, action_mode)
	else:
		_rpc_request_free_action.rpc_id(1, local_name, local_role, text, action_mode)


func submit_prayer(text: String) -> void:
	if text.strip_edges() == "":
		return
	var my_id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		_rpc_broadcast_prayer(local_name, my_id, text)
	else:
		_rpc_send_prayer_to_host.rpc_id(1, local_name, text)


func resolve_prayer(prayer_id: int, accepted: bool) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		ContractManager.resolve_prayer(prayer_id, accepted)
	else:
		_rpc_resolve_prayer.rpc_id(1, prayer_id, accepted)


@rpc("any_peer", "reliable")
func _rpc_request_free_action(player_name: String, role: int, text: String, action_mode: String) -> void:
	if not multiplayer.is_server():
		return
	_process_action_on_host(player_name, role, text, action_mode)


func _process_action_on_host(player_name: String, role: int, text: String, action_mode: String) -> void:
	GeminiClient.send_player_intent(player_name, WorldState.role_to_string(role), text, action_mode)


@rpc("any_peer", "reliable")
func _rpc_send_prayer_to_host(player_name: String, text: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	_rpc_broadcast_prayer.rpc(player_name, sender_id, text)


@rpc("authority", "call_local", "reliable")
func _rpc_broadcast_prayer(player_name: String, peer_id: int, text: String) -> void:
	ContractManager.submit_prayer(player_name, peer_id, text)


@rpc("any_peer", "reliable")
func _rpc_resolve_prayer(prayer_id: int, accepted: bool) -> void:
	if not multiplayer.is_server():
		return
	ContractManager.resolve_prayer(prayer_id, accepted)


@rpc("authority", "call_local", "reliable")
func broadcast_gemini_result(json_text: String) -> void:
	var parsed = JSON.parse_string(json_text)
	if parsed is Dictionary:
		AtomicActions.execute_gemini_response(parsed)


@rpc("any_peer", "reliable")
func _rpc_register_player(player_name: String, role: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	players[sender_id] = {"name": player_name, "role": role}
	_rpc_sync_players.rpc(players)


@rpc("authority", "call_local", "reliable")
func _rpc_sync_players(synced_players: Dictionary) -> void:
	players = synced_players
	players_updated.emit(players)


func _on_peer_connected(_id: int) -> void:
	if multiplayer.is_server():
		_rpc_sync_players.rpc(players)


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server():
		players.erase(id)
		_rpc_sync_players.rpc(players)


func _on_connected_to_server() -> void:
	connection_status_changed.emit("Conectado al servidor")
	_rpc_register_player.rpc_id(1, local_name, local_role)


func _on_connection_failed() -> void:
	connection_status_changed.emit("Fallo la conexion con el servidor")


func _on_server_disconnected() -> void:
	connection_status_changed.emit("Desconectado del servidor")
	players.clear()
	players_updated.emit(players)
