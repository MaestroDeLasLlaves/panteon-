extends Node
## Gestiona plegarias entre Mortales y Dioses, contratos activos y juramentos rotos.

signal prayer_received(prayer: Dictionary)
signal prayer_resolved(prayer_id: int, accepted: bool)
signal contracts_updated(contracts: Array)

var _next_id: int = 1
var pending_prayers: Array[Dictionary] = []
var active_contracts: Array[Dictionary] = []


func _process(delta: float) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return

	var changed := false
	for i in range(active_contracts.size() - 1, -1, -1):
		var c := active_contracts[i]
		c["time_left"] = float(c["time_left"]) - delta
		if float(c["time_left"]) <= 0.0:
			var culprit: String = str(c.get("requester", "Mortal"))
			WorldState.add_chronicle("[PERJURO] %s no cumplio su juramento ('%s'). El Dios gana un castigo!" % [culprit, str(c.get("text", ""))])
			WorldState.modify_attitudes(-5, 10, 5)
			active_contracts.remove_at(i)
			changed = true
	if changed:
		contracts_updated.emit(active_contracts)


func submit_prayer(requester_name: String, peer_id: int, text: String) -> void:
	var prayer := {
		"id": _next_id,
		"requester": requester_name,
		"peer_id": peer_id,
		"text": text,
	}
	_next_id += 1
	pending_prayers.append(prayer)
	WorldState.add_chronicle("[PLEGARIA] %s reza: \"%s\"" % [requester_name, text])
	prayer_received.emit(prayer)


func resolve_prayer(prayer_id: int, accepted: bool) -> void:
	for i in range(pending_prayers.size()):
		if int(pending_prayers[i]["id"]) == prayer_id:
			var p := pending_prayers[i]
			pending_prayers.remove_at(i)
			if accepted:
				var contract := {
					"id": prayer_id,
					"requester": p["requester"],
					"text": p["text"],
					"time_left": 180.0, # 3 minutos para cumplir la promesa
				}
				active_contracts.append(contract)
				contracts_updated.emit(active_contracts)
				WorldState.add_chronicle("[PACTO DIVINO] El Dios acepto la plegaria de %s." % p["requester"])
				GeminiClient.send_player_intent(
					str(p["requester"]),
					"Pacto Divino Aceptado",
					"El Dios acepto conceder esta plegaria: " + str(p["text"])
				)
			else:
				WorldState.add_chronicle("[PLEGARIA RECHAZADA] El Dios ignoro a %s." % p["requester"])
				WorldState.modify_attitudes(-3, 0, 6)
			prayer_resolved.emit(prayer_id, accepted)
			return


func complete_contract(contract_id: int) -> void:
	for i in range(active_contracts.size()):
		if int(active_contracts[i]["id"]) == contract_id:
			var c := active_contracts[i]
			active_contracts.remove_at(i)
			WorldState.add_chronicle("[PACTO CUMPLIDO] %s cumplio su promesa al Dios." % c["requester"])
			WorldState.modify_attitudes(10, 0, -5)
			contracts_updated.emit(active_contracts)
			return
