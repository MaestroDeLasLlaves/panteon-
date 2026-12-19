extends Node
## Estado global: cuerpo elegido, datos ficticios de personas/vehículos, normativa y utilidades.

signal notify(text: String, color: Color)
signal prompt_changed(text: String)
signal money_changed
signal document_requested(kind: String, data: Dictionary)

enum Corp { CNP, GC }

const CORP_NAMES := ["Policía Nacional", "Guardia Civil"]
const CORP_SHORT := ["CNP", "GC"]
const CORP_DISPATCH := ["Sala 091", "Sala 062"]
const BLUE := Color("#0088FF")

const FIRST_M := ["Antonio", "José", "Manuel", "Francisco", "David", "Juan", "Javier", "Daniel", "Carlos", "Miguel", "Rafael", "Pablo", "Sergio", "Jorge", "Alberto"]
const FIRST_F := ["María", "Carmen", "Ana", "Laura", "Marta", "Lucía", "Paula", "Elena", "Sara", "Cristina", "Isabel", "Raquel"]
const SURNAMES := ["García", "Rodríguez", "González", "Fernández", "López", "Martínez", "Sánchez", "Pérez", "Gómez", "Martín", "Jiménez", "Ruiz", "Hernández", "Díaz", "Moreno", "Álvarez", "Muñoz", "Romero", "Alonso", "Gutiérrez"]
const STREETS := ["C/ Mayor", "Av. de la Constitución", "C/ Real", "Paseo del Prado", "C/ Cervantes", "Av. de Andalucía", "C/ San Isidro", "Plaza de España"]
const DNI_LETTERS := "TRWAGMYFPDXBNJZSQVHLCKE"
const PLATE_LETTERS := "BCDFGHJKLMNPRSTVWXYZ"
const CAR_MODELS := [["SEAT", "León"], ["SEAT", "Ibiza"], ["Citroën", "C4"], ["Renault", "Clio"], ["Peugeot", "208"], ["Volkswagen", "Golf"], ["Toyota", "Corolla"], ["Dacia", "Sandero"], ["Opel", "Corsa"], ["Ford", "Focus"]]
const CAR_COLORS := [["Blanco", Color("#e8e8e8")], ["Negro", Color("#1b1b1f")], ["Gris", Color("#7d828a")], ["Rojo", Color("#b3262b")], ["Azul", Color("#2c4f9e")], ["Plata", Color("#b9bdc4")], ["Verde", Color("#2f6b45")]]
const ANTECEDENTES := ["Hurto (2019)", "Lesiones leves (2018)", "Conducción bajo la influencia del alcohol (2021)", "Daños (2020)", "Tráfico de drogas a pequeña escala (2017)", "Amenazas (2022)"]
const REQUISITORIAS := ["Orden de busca y captura del Juzgado de Instrucción nº 3", "Requisitoria judicial por quebrantamiento de condena", "Orden de detención por impago de pensión alimenticia (Juzgado de Familia)"]
const TRUNK_ITEMS := ["Rueda de repuesto y triángulos", "Herramientas de obra", "Bolsa de deporte", "Maletas", "Cajas de mercancía sin factura", "Una navaja de 14 cm (arma prohibida)", "Sustancia blanca en bolsitas (posible cocaína)", "Compras del supermercado"]
const FRISK_ITEMS := ["Cartera, móvil y llaves", "Navaja multiusos (legal)", "Un porro y papel de liar", "Bote de spray de defensa personal", "Nada de interés", "Bolsita con sustancia blanca"]

const FINES := [
	{"id": "vel_leve", "name": "Exceso de velocidad leve (hasta 20 km/h)", "amount": 100, "points": 0},
	{"id": "vel_grave", "name": "Exceso de velocidad grave (más de 20 km/h)", "amount": 300, "points": 2},
	{"id": "vel_muy", "name": "Exceso de velocidad muy grave (más de 50 km/h)", "amount": 600, "points": 4},
	{"id": "semaforo", "name": "No respetar semáforo en rojo", "amount": 200, "points": 4},
	{"id": "movil", "name": "Uso del teléfono móvil al conducir", "amount": 200, "points": 3},
	{"id": "cinturon", "name": "No utilizar el cinturón de seguridad", "amount": 200, "points": 3},
	{"id": "seguro", "name": "Circular sin seguro obligatorio", "amount": 1000, "points": 0},
	{"id": "itv", "name": "ITV caducada", "amount": 200, "points": 0},
	{"id": "docs", "name": "No portar la documentación", "amount": 80, "points": 0},
	{"id": "alcohol_leve", "name": "Alcoholemia 0,25 a 0,50 mg/L", "amount": 500, "points": 4},
	{"id": "alcohol_grave", "name": "Alcoholemia superior a 0,50 mg/L", "amount": 1000, "points": 6},
	{"id": "drogas", "name": "Conducir con presencia de drogas", "amount": 1000, "points": 6},
	{"id": "orden", "name": "Alteración del orden público (LO 4/2015)", "amount": 601, "points": 0},
]

var corp: int = Corp.CNP
var world_seed: int = 0
var rng := RandomNumberGenerator.new()
var fines_total: int = 0
var arrests: int = 0
var services_done: int = 0
var score: int = 0
var ui_open: int = 0
var manual_free := false
var people: Dictionary = {}
var vehicles: Dictionary = {}
var current_prompt := ""


func _ready() -> void:
	rng.randomize()
	_setup_input()
	process_mode = Node.PROCESS_MODE_ALWAYS


## Genera una semilla única e irrepetible para cada nueva partida (o usa --seed=<N> si se indica).
func generate_world_seed() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			var custom := int(a.substr(7))
			if custom > 0:
				world_seed = custom
				return world_seed
	var r := RandomNumberGenerator.new()
	r.randomize()
	var prev := world_seed
	var next_seed := 0
	for _i in 8:
		var t := int(Time.get_unix_time_from_system() * 1000.0) ^ int(Time.get_ticks_usec())
		next_seed = absi((int(r.randi()) ^ t ^ (prev * 1103515245 + 12345)) & 0x3FFFFFFF)
		if next_seed > 0 and next_seed != prev:
			break
	if next_seed <= 0 or next_seed == prev:
		next_seed = (prev + 104729) & 0x3FFFFFFF
		if next_seed <= 0:
			next_seed = 104729
	world_seed = next_seed
	return world_seed


func _setup_input() -> void:
	var map := {
		"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
		"sprint": KEY_SHIFT, "interact": KEY_E, "enter_exit": KEY_F, "toggle_view": KEY_V,
		"toggle_mdt": KEY_TAB, "els_mode": KEY_Q, "siren_tone": KEY_R, "airhorn": KEY_X,
		"handbrake": KEY_SPACE, "equipment": KEY_G, "pickup": KEY_T, "release_mouse": KEY_ESCAPE,
		"jump": KEY_SPACE, "crouch": KEY_CTRL, "reload": KEY_R, "salute": KEY_B, "signal_stop": KEY_N,
		"headlights": KEY_L, "vest": KEY_C, "close_doc": KEY_BACKSPACE,
		"weapon_1": KEY_1, "weapon_2": KEY_2, "weapon_3": KEY_3, "weapon_4": KEY_4, "weapon_5": KEY_5, "weapon_holster": KEY_H,
	}
	for a in map:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		var ev := InputEventKey.new()
		ev.physical_keycode = map[a]
		InputMap.action_add_event(a, ev)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("release_mouse"):
		manual_free = not manual_free
		refresh_mouse()


func open_ui() -> void:
	ui_open += 1
	refresh_mouse()


func close_ui() -> void:
	ui_open = maxi(0, ui_open - 1)
	refresh_mouse()


func refresh_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if ui_open > 0 or manual_free:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func say(text: String, color: Color = Color.WHITE) -> void:
	notify.emit(text, color)


func set_prompt(text: String) -> void:
	if text != current_prompt:
		current_prompt = text
		prompt_changed.emit(text)


func chance(p: float) -> bool:
	return rng.randf() < p


func pick(arr: Array) -> Variant:
	return arr[rng.randi() % arr.size()]


func _date(year_offset: int) -> String:
	var y := int(Time.get_date_dict_from_system().year) + year_offset
	return "%02d/%02d/%d" % [rng.randi_range(1, 28), rng.randi_range(1, 12), y]


func dni_letter(num: int) -> String:
	return DNI_LETTERS[num % 23]


func make_person(force: Dictionary = {}) -> Dictionary:
	var male := chance(0.6)
	var num := rng.randi_range(10000000, 79999999)
	var year := int(Time.get_date_dict_from_system().year) - rng.randi_range(19, 72)
	var p := {
		"name": "%s %s %s" % [pick(FIRST_M if male else FIRST_F), pick(SURNAMES), pick(SURNAMES)],
		"sex": "M" if male else "F",
		"dni": "%d%s" % [num, dni_letter(num)],
		"birth": "%02d/%02d/%d" % [rng.randi_range(1, 28), rng.randi_range(1, 12), year],
		"age": int(Time.get_date_dict_from_system().year) - year,
		"address": "%s %d" % [pick(STREETS), rng.randi_range(1, 90)],
		"points": rng.randi_range(6, 15),
		"license_valid": not chance(0.04),
		"carries_documents": not chance(0.07),
		"antecedentes": [],
		"requisitoria": "",
		"alcohol": 0.0,
		"drugs": false,
		"frisk": [pick(FRISK_ITEMS)],
		"doc_tampered": chance(0.04),
		"nervous": false,
	}
	if chance(0.12):
		p.antecedentes.append(pick(ANTECEDENTES))
	if chance(0.05):
		p.requisitoria = pick(REQUISITORIAS)
		p.nervous = true
	if chance(0.10):
		p.alcohol = snappedf(rng.randf_range(0.12, 0.85), 0.01)
	if chance(0.05):
		p.drugs = true
	for k in force:
		p[k] = force[k]
	people[p.dni] = p
	return p


func make_plate() -> String:
	var s := "%04d " % rng.randi_range(0, 9999)
	for i in 3:
		s += PLATE_LETTERS[rng.randi() % PLATE_LETTERS.length()]
	return s


func make_vehicle(owner: Dictionary, force: Dictionary = {}) -> Dictionary:
	var mm: Array = pick(CAR_MODELS)
	var col: Array = pick(CAR_COLORS)
	var ins_ok := not chance(0.08)
	var itv_ok := not chance(0.10)
	var v := {
		"plate": make_plate(),
		"make": mm[0], "model": mm[1],
		"color_name": col[0], "color": col[1],
		"owner_dni": owner.dni, "owner_name": owner.name,
		"insurance_ok": ins_ok, "insurance_until": _date(1 if ins_ok else -1),
		"itv_ok": itv_ok, "itv_until": _date(1 if itv_ok else -1),
		"stolen": chance(0.04),
		"year": int(Time.get_date_dict_from_system().year) - rng.randi_range(1, 14),
		"trunk_items": [pick(TRUNK_ITEMS)],
	}
	for k in force:
		v[k] = force[k]
	vehicles[v.plate] = v
	return v


func apply_fine(person: Dictionary, fine: Dictionary) -> String:
	fines_total += int(fine.amount)
	person.points = maxi(0, int(person.points) - int(fine.points))
	score += 10
	money_changed.emit()
	return "Denuncia formulada: %s — %d € y %d puntos. Puntos restantes del conductor: %d." % [fine.name, fine.amount, fine.points, person.points]


func register_arrest(bonus: int = 100) -> void:
	arrests += 1
	score += bonus
	money_changed.emit()


func add_score(n: int) -> void:
	score += n
	money_changed.emit()


func show_document(kind: String, data: Dictionary) -> void:
	document_requested.emit(kind, data)


func normalize_plate(s: String) -> String:
	var t := s.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if t.length() == 7:
		return t.substr(0, 4) + " " + t.substr(4)
	return s.strip_edges().to_upper()
