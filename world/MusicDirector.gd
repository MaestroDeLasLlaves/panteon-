extends Node
## Director musical dinamico con transiciones suaves segun bioma, dia/noche, clima y combate.

const TRACKS := {
	"aldea": "res://assets/audio/town_rpg.mp3",
	"combate": "res://assets/audio/battle_rpg.mp3",
	"misterio": "res://assets/audio/cave_crystal.mp3",
	"pradera": "res://assets/audio/theme_plain.ogg",
	"pantano": "res://assets/audio/theme_swamp.ogg",
	"desierto": "res://assets/audio/theme_lost_village.ogg",
}

var _player: AudioStreamPlayer
var _current_key: String = ""
var _check_timer: float = 0.0
var _combat_hold_timer: float = 0.0
var _fade_tween: Tween


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "DynamicBGM"
	_player.volume_db = WorldState.music_volume_db
	add_child(_player)
	_switch_to("aldea")


func _process(delta: float) -> void:
	if _combat_hold_timer > 0.0:
		_combat_hold_timer -= delta

	_check_timer += delta
	if _check_timer < 1.0:
		return
	_check_timer = 0.0

	var desired := _evaluate_desired_track()
	if desired != _current_key:
		_switch_to(desired)


func _evaluate_desired_track() -> String:
	var map := get_parent().get_node_or_null("WorldMap") if get_parent() else null
	if map == null:
		return "aldea"

	var lp = map.get("local_player")
	if lp == null:
		return "aldea"

	var lp_pos: Vector2 = lp.global_position

	# 1. Detectar enemigos cercanos (combate) si el jugador no es Dios
	if int(lp.get("role")) != WorldState.Role.DIOS:
		var mobs_node := map.get_node_or_null("Mobs")
		if mobs_node:
			for m in mobs_node.get_children():
				var m_node := m as Node2D
				if m_node and m_node.global_position.distance_to(lp_pos) <= 230.0:
					_combat_hold_timer = 4.5
					return "combate"
		if _combat_hold_timer > 0.0:
			return "combate"

	# 2. Climas extremos / eclipse / noche tensa
	if WorldState.current_weather in ["tormenta", "eclipse"]:
		return "combate"

	# 3. Segun zona o bioma
	var zone := str(lp.get("near_station"))
	if bool(lp.get("in_blind_zone")) or zone == "Velo de Hierro":
		return "misterio"

	match zone:
		"Aldea Central":
			return "aldea"
		"Montana Rocosa":
			return "misterio"
		"Pantano Arcano":
			return "pantano"
		"Desierto Dorado":
			return "desierto"
		_:
			return "misterio" if WorldState.is_night else "pradera"


func _switch_to(key: String) -> void:
	if not TRACKS.has(key):
		return
	_current_key = key
	var stream: AudioStream = load(TRACKS[key])
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamMP3:
		stream.loop = true

	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()

	var target_vol := -80.0 if WorldState.music_muted else WorldState.music_volume_db
	if _player.playing:
		_fade_tween = create_tween()
		_fade_tween.tween_property(_player, "volume_db", -36.0, 0.55)
		_fade_tween.tween_callback(func():
			_player.stream = stream
			_player.play()
		)
		_fade_tween.tween_property(_player, "volume_db", target_vol, 0.75)
	else:
		_player.stream = stream
		_player.volume_db = -30.0
		_player.play()
		_fade_tween = create_tween()
		_fade_tween.tween_property(_player, "volume_db", target_vol, 0.8)
