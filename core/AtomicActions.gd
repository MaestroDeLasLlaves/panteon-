extends Node
## Ejecutor de acciones atomicas generadas por Gemini en JSON.

signal action_executed(action_type: String, payload: Dictionary)
signal announcement_received(title: String, message: String)

var world_map: Node = null


func register_world_map(map_node: Node) -> void:
	world_map = map_node


func execute_gemini_response(response_data: Dictionary) -> void:
	var narrative: String = str(response_data.get("narrativa", ""))
	var fe_cost: int = int(response_data.get("coste_fe", 0))
	var backlash: String = str(response_data.get("pata_de_mono", ""))

	if fe_cost > 0:
		WorldState.god_mana = max(0, WorldState.god_mana - fe_cost)

	if narrative != "":
		WorldState.add_chronicle(narrative)
		announcement_received.emit("Evento del Mundo", narrative)

	if backlash != "":
		WorldState.add_chronicle("[PATA DE MONO] " + backlash)
		announcement_received.emit("Efecto Secundario Ironico", backlash)

	var actions: Array = response_data.get("acciones", [])
	for action in actions:
		if action is Dictionary:
			_execute_single_action(action)


func _execute_single_action(action: Dictionary) -> void:
	var action_type: String = str(action.get("tipo", ""))
	match action_type:
		"change_npc_attitude":
			var fe_d: int = int(action.get("fe", 0))
			var miedo_d: int = int(action.get("miedo", 0))
			var herejia_d: int = int(action.get("herejia", 0))
			WorldState.modify_attitudes(fe_d, miedo_d, herejia_d)

		"set_weather":
			var clima: String = str(action.get("clima", "despejado"))
			WorldState.current_weather = clima
			if world_map and world_map.has_method("apply_weather"):
				world_map.apply_weather(clima)

		"spawn_entity":
			if world_map and world_map.has_method("spawn_custom_entity"):
				world_map.spawn_custom_entity(
					str(action.get("entidad", "criatura")),
					int(action.get("cantidad", 1)),
					str(action.get("color", "#ffffff"))
				)

		"world_announcement":
			announcement_received.emit(
				str(action.get("titulo", "Aviso")),
				str(action.get("texto", ""))
			)

		"create_custom_item":
			var item_name: String = str(action.get("nombre", "Reliquia Misteriosa"))
			var item_effect: String = str(action.get("efecto", "Sin efecto"))
			WorldState.add_chronicle("[RELIQUIA] %s (%s)" % [item_name, item_effect])

		"modify_stat":
			WorldState.add_chronicle(
				"[EFECTO] %s -> %s (%s)" % [
					str(action.get("objetivo", "mundo")),
					str(action.get("stat", "poder")),
					str(action.get("delta", 0)),
				]
			)

	action_executed.emit(action_type, action)
