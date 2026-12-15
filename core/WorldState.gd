extends Node
## Estado global del mundo: ciclo dia/noche, emociones colectivas, economia, eras y cronicas.

signal stats_changed(fe: int, miedo: int, herejia: int, god_mana: int)
signal economy_changed(gold_value: float, bread_price: int)
signal time_changed(hour: float, is_night: bool, day_count: int)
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
var god_mana: int = 120
var max_god_mana: int = 200

var gold_value: float = 1.0
var bread_price: int = 5

# Ciclo dia/noche (0.0 a 24.0 horas; 1 dia completo = 3 minutos reales)
var time_of_day: float = 9.0
var day_count: int = 1
var is_night: bool = false

var current_era_index: int = 0
var era_elapsed_seconds: float = 0.0
var era_duration_seconds: float = 2100.0 # 35 minutos por era
var current_global_rule: String = "Regla inicial: Explora, recolecta, construye y sobrevive."
var current_weather: String = "despejado"

# Configuracion del mundo elegido en el Selector
var world_name: String = "Valhalla Verde"
var world_seed: int = 20261214
var world_difficulty: String = "Normal" # Pacifico, Normal, Caos
var mob_aggro_multiplier: float = 1.0
var pending_auto_host: bool = false
var pending_join_ip: String = ""
var music_volume_db: float = -14.0
var music_muted: bool = false
var vsync_enabled: bool = true

var player_appearance: Dictionary = {
	"model_id": "Adventurer",
	"sex": 0,
	"skin_tone": Color("#f2c29b"),
	"hair_color": Color("#6e482e"),
	"cloth_color_a": Color("#3b8256"),
	"cloth_color_b": Color("#7c5438"),
	"left_eye_color": Color("#2b2426"),
	"char_name": "Viajero",
}

const SETTINGS_PATH := "user://settings.cfg"

var chronicles: Array[String] = []
var relics: Array[Dictionary] = []

var _mana_regen_accum: float = 0.0
var _time_emit_accum: float = 0.0


func _ready() -> void:
	load_user_settings()


func load_user_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	music_volume_db = float(cfg.get_value("audio", "music_volume_db", -14.0))
	music_muted = bool(cfg.get_value("audio", "music_muted", false))
	vsync_enabled = bool(cfg.get_value("video", "vsync", true))
	var is_fs := bool(cfg.get_value("video", "fullscreen", false))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	if is_fs:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func save_user_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_volume_db", music_volume_db)
	cfg.set_value("audio", "music_muted", music_muted)
	cfg.set_value("video", "vsync", vsync_enabled)
	cfg.set_value("video", "fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	cfg.save(SETTINGS_PATH)


func _process(delta: float) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		# Avance del dia (24h cada 180s)
		time_of_day += delta * (24.0 / 180.0)
		if time_of_day >= 24.0:
			time_of_day -= 24.0
			day_count += 1
			add_chronicle("[AMANECER] Comienza el Dia %d en el mundo." % day_count)
		is_night = (time_of_day >= 20.0 or time_of_day < 6.0)

		_time_emit_accum += delta
		if _time_emit_accum >= 0.5:
			_time_emit_accum = 0.0
			time_changed.emit(time_of_day, is_night, day_count)

		era_elapsed_seconds += delta
		if era_elapsed_seconds >= era_duration_seconds and current_era_index < ERA_NAMES.size() - 1:
			advance_era("Paso del tiempo historico")

		_mana_regen_accum += delta
		if _mana_regen_accum >= 2.0:
			_mana_regen_accum = 0.0
			var regen := maxi(2, int((fe + miedo * 0.5) / 20.0))
			if god_mana < max_god_mana:
				god_mana = mini(max_god_mana, god_mana + regen)
				stats_changed.emit(fe, miedo, herejia, god_mana)


func modify_attitudes(fe_delta: int, miedo_delta: int, herejia_delta: int) -> void:
	fe = clampi(fe + fe_delta, 0, 100)
	miedo = clampi(miedo + miedo_delta, 0, 100)
	herejia = clampi(herejia + herejia_delta, 0, 100)
	stats_changed.emit(fe, miedo, herejia, god_mana)


func spend_god_mana(amount: int) -> bool:
	if god_mana < amount:
		return false
	god_mana -= amount
	stats_changed.emit(fe, miedo, herejia, god_mana)
	return true


func adjust_economy(gold_delta: float) -> void:
	gold_value = clampf(gold_value + gold_delta, 0.05, 5.0)
	bread_price = maxi(1, int(round(5.0 / gold_value)))
	economy_changed.emit(gold_value, bread_price)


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
	if chronicles.size() > 60:
		chronicles.pop_front()
	chronicle_added.emit(entry)


func add_relic(item_name: String, effect: String, creator: String = "Mundo") -> void:
	relics.append({"nombre": item_name, "efecto": effect, "creador": creator})
	add_chronicle("[RELIQUIA] %s creada por %s (%s)" % [item_name, creator, effect])


func get_summary_dict() -> Dictionary:
	return {
		"dia": day_count,
		"hora": snappedf(time_of_day, 0.1),
		"era": ERA_NAMES[current_era_index],
		"regla_global": current_global_rule,
		"clima": current_weather,
		"fe": fe,
		"miedo": miedo,
		"herejia": herejia,
		"mana_dios": god_mana,
		"precio_pan": bread_price,
		"cronicas_recientes": chronicles.slice(max(0, chronicles.size() - 5), chronicles.size()),
	}


func apply_world_preset(w_name: String, w_seed: int, diff: String, start_fe: int, start_herejia: int, start_hour: float, rule: String) -> void:
	world_name = w_name
	world_seed = w_seed
	world_difficulty = diff
	fe = start_fe
	miedo = 10
	herejia = start_herejia
	time_of_day = start_hour
	day_count = 1
	current_era_index = 0
	era_elapsed_seconds = 0.0
	current_global_rule = rule
	chronicles.clear()
	match diff:
		"Pacifico":
			mob_aggro_multiplier = 0.45
		"Caos":
			mob_aggro_multiplier = 1.5
		_:
			mob_aggro_multiplier = 1.0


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
