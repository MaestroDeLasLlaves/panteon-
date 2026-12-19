class_name SocialDirectorAI
extends Node
## Micro-IA social (reglas y tablas ponderadas, sin modelos): identidades irrepetibles coherentes con
## el barrio, respuestas según carácter y estado, e incidentes en la calle. Solo actúa por eventos y
## con un latido de 1 s.

const JOBS := {
	"financiero": ["ejecutivo/a de banca", "consultor/a", "abogado/a", "corredor/a de seguros", "programador/a"],
	"residencial": ["profesor/a", "enfermero/a", "dependiente/a", "funcionario/a", "autónomo/a", "jubilado/a"],
	"obrero": ["albañil", "repartidor/a", "en paro", "limpiador/a", "mecánico/a", "temporero/a"],
	"historico": ["camarero/a", "artesano/a", "guía turístico", "músico/a", "hostelero/a"],
	"puerto": ["estibador/a", "transportista", "marinero/a", "agente de aduanas", "gruista"],
	"poligono": ["transportista", "operario/a de nave", "carretillero/a", "soldador/a", "vigilante"],
	"centro": ["dependiente/a", "camarero/a", "funcionario/a", "estudiante", "comerciante"],
	"rural": ["agricultor/a", "ganadero/a", "panadero/a", "jubilado/a", "albañil"],
	"costa": ["turista", "socorrista", "hostelero/a", "pescador/a"],
}
const LINES := {
	"respetuoso": ["Buenos días, agente. ¿En qué puedo ayudarle?", "Claro, lo que necesite.", "Aquí tiene, sin problema."],
	"colaborador": ["Sí, yo le cuento lo que he visto.", "Encantado de colaborar, agente.", "Pregunte lo que quiera."],
	"nervioso": ["¿Yo? Yo no he hecho nada...", "Es que tengo un poco de prisa, ¿vale?", "¿Por qué me para a mí?"],
	"agresivo": ["¿Y ahora qué pasa? ¡Déjeme en paz!", "No tiene otra cosa que hacer, ¿no?", "A mí no me toque."],
	"embriagado": ["Agente... que no he bebido casi nada...", "¿Esto es la parada del autobús?", "Usted me cae muy bien, ¿sabe?"],
}
const PERSIST_MAX := 300

var world: WorldBuilder
var npcs: NPCManager
var callouts: CalloutManager
var used_names := {}
var citizens := {}          # dni -> ficha ligera (persistida)
var incident := {}          # {kind, a, b, t}
var _t := 0.0
var _cool := 35.0
var _path := ""


func setup(w: WorldBuilder, n: NPCManager, c: CalloutManager) -> void:
	world = w
	npcs = n
	callouts = c
	add_to_group("social")
	_path = "user://world_cache/%d/ciudadanos.json" % world.world_seed
	if FileAccess.file_exists(_path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if d is Dictionary:
			citizens = d
			for k in citizens:
				used_names[citizens[k].name] = true


func _exit_tree() -> void:
	if citizens.is_empty():
		return
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(citizens))


## Perfil del barrio donde está `pos`: {key, crime 0..100, wealth}.
func zone_profile(pos: Vector3) -> Dictionary:
	var z := world.chunks.settlements.zone_at(pos)
	var d: Dictionary = z.data
	if d.is_empty():
		return {"key": "rural", "crime": 12, "wealth": "medio"}
	var src: Dictionary = d.districts[z.district] if z.district != "" else d
	var key: String = z.district if z.district != "" else ("rural" if d.type in ["village", "isolated"] else "centro")
	return {"key": key, "crime": int(src.crime), "wealth": String(src.wealth)}


## Persona nueva, con nombre que no se repite, acorde con el barrio. `sex` debe casar con el modelo.
func make_citizen(pos: Vector3, sex: String) -> Dictionary:
	var zp := zone_profile(pos)
	var crime := float(zp.crime) / 100.0
	var male := sex == "M"
	var full := ""
	for i in 12:
		full = "%s %s %s" % [GameState.pick(GameState.FIRST_M if male else GameState.FIRST_F), GameState.pick(GameState.SURNAMES), GameState.pick(GameState.SURNAMES)]
		if not used_names.has(full):
			break
	while used_names.has(full):
		full += " " + String(GameState.pick(GameState.SURNAMES))
	used_names[full] = true
	var roll := GameState.rng.randf()
	var trait_ := "respetuoso"
	if roll < crime * 0.16:
		trait_ = "agresivo"
	elif roll < crime * 0.34:
		trait_ = "embriagado"
	elif roll < crime * 0.34 + 0.18:
		trait_ = "nervioso"
	elif roll < 0.75:
		trait_ = "colaborador"
	var record: Array = []
	if GameState.chance(crime * 0.22):
		record.append(GameState.pick(GameState.ANTECEDENTES))
	var p := GameState.make_person({"name": full, "sex": sex, "antecedentes": record,
		"alcohol": snappedf(GameState.rng.randf_range(0.4, 0.9), 0.01) if trait_ == "embriagado" else 0.0,
		"drugs": GameState.chance(crime * 0.1), "nervous": trait_ == "nervioso" or trait_ == "agresivo"})
	var jobs: Array = JOBS.get(zp.key, JOBS.centro)
	p.job = String(GameState.pick(jobs))
	p.wealth = zp.wealth
	p.trait = trait_
	p.zone = zp.key
	return p


## Primera frase al darle el alto; a partir de ahí queda en el registro ciudadano.
func greet(person: Dictionary) -> void:
	var trait_: String = person.get("trait", "respetuoso")
	var line: String = GameState.pick(LINES.get(trait_, LINES.respetuoso))
	GameState.say("«%s»  (%s, %s)" % [line, person.get("job", "vecino/a"), trait_], UIKit.MUTED)
	if citizens.size() < PERSIST_MAX:
		var seen: int = int(citizens.get(person.dni, {}).get("contactos", 0))
		citizens[person.dni] = {"name": person.name, "job": person.get("job", ""), "trait": trait_, "zone": person.get("zone", ""), "contactos": seen + 1}


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or npcs == null:
		return
	_t = 1.0
	_cool -= 1.0
	if not incident.is_empty():
		_follow_incident()
	elif _cool <= 0.0 and callouts.active.is_empty():
		_try_incident()


func _try_incident() -> void:
	var around: Array = npcs.nearby(npcs.player.global_position, 45.0)
	if around.size() < 2:
		return
	var zp := zone_profile(npcs.player.global_position)
	_cool = 20.0
	if not GameState.chance(float(zp.crime) / 140.0):
		return
	var a: Node3D = around[GameState.rng.randi() % around.size()]
	if GameState.chance(0.6):
		var b: Node3D = null
		for n: Node3D in around:
			if n != a and n.global_position.distance_to(a.global_position) < 25.0:
				b = n
		if b == null:
			return
		incident = {"kind": "reyerta", "a": a, "b": b, "t": 0}
		npcs.command(a, "fight", b)
		npcs.command(b, "fight", a)
		GameState.say("Ves una pelea en plena calle. Acércate e identifica a los implicados.", UIKit.WARN)
	else:
		incident = {"kind": "hurto", "a": a, "b": null, "t": 0}
		npcs.command(a, "flee", npcs.player)
		GameState.say("«¡Al ladrón!» Alguien sale corriendo. Alcánzalo.", UIKit.WARN)


func _follow_incident() -> void:
	incident.t += 1
	var a = incident.a
	if not is_instance_valid(a) or incident.t > 60 or a.global_position.distance_to(npcs.player.global_position) > 90.0:
		_end_incident()
		return
	if a.global_position.distance_to(npcs.player.global_position) < 3.0:
		npcs.command(a, "surrender", null)
		if is_instance_valid(incident.b):
			npcs.command(incident.b, "surrender", null)
		GameState.add_score(100)
		GameState.say("%s controlada. Identifica y procede según corresponda (+100)." % ("Reyerta" if incident.kind == "reyerta" else "Situación"), UIKit.OK)
		incident = {}
		_cool = 60.0


func _end_incident() -> void:
	for k in ["a", "b"]:
		if is_instance_valid(incident.get(k)):
			npcs.command(incident[k], "walk", null)
	incident = {}
	_cool = 45.0
