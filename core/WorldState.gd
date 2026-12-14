extends Node
## Estado global del mundo: emociones colectivas, eras historicas y cronicas.

signal stats_changed(fe: int, miedo: int, herejia: int)
signal era_changed(era_index: int, era_name: String, global_rule: String)
signal chronicle_added(entry: String)

enum Role {
	DIOS,
	MORTAL,
	PROFETA,
	GOBERNANTE,
	ANOMALIA,
}

const ERA_NAMES: Array[String] = [
	"Era I: El Despertar",
	"Era II: Los Reinos y los Mitos",
	"Era III: La Fractura",
	"Era IV: La Singularidad",
]

var fe: int = 50
var miedo: int = 10
var herejia: int = 5
var god_mana: int = 100

var current_era_index: int = 0
var era_elapsed_seconds: float = 0.0
var era_duration_seconds: float = 2100.0 # 35 minutos por era
var current_global_rule: String = "Regla inicial: El mundo es joven y teme lo desconocido."
var current_weather: String = "despejado"

var chronicles: Array[String] = []


func _process(delta: float) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		era_elapsed_seconds += delta
		if era_elapsed_seconds >= era_duration_seconds and current_era_index < ERA_NAMES.size() - 1:
			advance_era("Paso del tiempo historico")


func modify_attitudes(fe_delta: int, miedo_delta: int, herejia_delta: int) -> void:
	fe = clampi(fe + fe_delta, 0, 100)
	miedo = clampi(miedo + miedo_delta, 0, 100)
	herejia = clampi(herejia + herejia_delta, 0, 100)
	stats_changed.emit(fe, miedo, herejia)


func advance_era(reason: String, custom_rule: String = "") -> void:
	if current_era_index >= ERA_NAMES.size() - 1:
		return
	current_era_index += 1
	era_elapsed_seconds = 0.0
	if custom_rule != "":
		current_global_rule = custom_rule
	var era_name := ERA_NAMES[current_era_index]
	add_chronicle("[CAMBIO DE ERA] %s (%s)" % [era_name, reason])
	era_changed.emit(current_era_index, era_name, current_global_rule)


func add_chronicle(entry: String) -> void:
	chronicles.append(entry)
	if chronicles.size() > 50:
		chronicles.pop_front()
	chronicle_added.emit(entry)


func get_summary_dict() -> Dictionary:
	return {
		"era": ERA_NAMES[current_era_index],
		"regla_global": current_global_rule,
		"clima": current_weather,
		"fe": fe,
		"miedo": miedo,
		"herejia": herejia,
		"mana_dios": god_mana,
		"cronicas_recientes": chronicles.slice(max(0, chronicles.size() - 5), chronicles.size()),
	}


static func role_to_string(role: int) -> String:
	match role:
		Role.DIOS:
			return "Dios"
		Role.MORTAL:
			return "Mortal"
		Role.PROFETA:
			return "Profeta"
		Role.GOBERNANTE:
			return "Gobernante"
		Role.ANOMALIA:
			return "Anomalia"
	return "Desconocido"
