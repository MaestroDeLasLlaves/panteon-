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
		WorldState.spend_god_mana(fe_cost)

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
			WorldState.modify_attitudes(
				int(action.get("fe", 0)),
				int(action.get("miedo", 0)),
				int(action.get("herejia", 0))
			)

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

		"create_area_effect":
			if world_map and world_map.has_method("spawn_area_effect"):
				world_map.spawn_area_effect(
					str(action.get("efecto", "fuego")),
					float(action.get("radio", 110.0)),
					float(action.get("duracion", 12.0)),
					int(action.get("intensidad", 8)),
					str(action.get("zona", "plaza"))
				)

		"world_announcement":
			announcement_received.emit(
				str(action.get("titulo", "Aviso")),
				str(action.get("texto", ""))
			)

		"create_custom_item":
			var item_name: String = str(action.get("nombre", "Reliquia Misteriosa"))
			var item_effect: String = str(action.get("efecto", "Poder desconocido"))
			var item_color: String = str(action.get("color", "#ffd166"))
			WorldState.add_relic(item_name, item_effect)
			if world_map and world_map.has_method("spawn_world_item"):
				world_map.spawn_world_item(item_name, item_effect, item_color)

		"modify_stat":
			var target: String = str(action.get("objetivo", "mundo"))
			var stat: String = str(action.get("stat", "poder"))
			var delta_val: int = int(action.get("delta", 0))
			if world_map and world_map.has_method("apply_stat_modifier"):
				world_map.apply_stat_modifier(target, stat, delta_val)
			WorldState.add_chronicle("[EFECTO] %s -> %s (%+d)" % [target, stat, delta_val])

		"economy_shift":
			WorldState.adjust_economy(float(action.get("valor_oro_delta", 0.0)))
			WorldState.add_chronicle("[ECONOMIA] Precio del pan ahora: %d oro" % WorldState.bread_price)

		"trigger_era_advance":
			WorldState.advance_era(
				str(action.get("motivo", "Hito historico")),
				str(action.get("nueva_regla", ""))
			)

	action_executed.emit(action_type, action)
