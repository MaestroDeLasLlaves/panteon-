extends Node2D
## Escena raiz que instancia el mundo infinito, la interfaz y la musica ambiental CC0.

const WORLD_MAP_SCRIPT := preload("res://world/WorldMap.gd")
const GAME_UI_SCRIPT := preload("res://ui/GameUI.gd")


func _ready() -> void:
	var world := Node2D.new()
	world.name = "WorldMap"
	world.set_script(WORLD_MAP_SCRIPT)
	add_child(world)

	var ui := CanvasLayer.new()
	ui.name = "GameUI"
	ui.set_script(GAME_UI_SCRIPT)
	add_child(ui)

	var bgm := AudioStreamPlayer.new()
	bgm.name = "AmbientMusic"
	bgm.stream = load("res://assets/audio/theme_plain.ogg")
	bgm.volume_db = WorldState.music_volume_db
	if bgm.stream is AudioStreamOggVorbis:
		bgm.stream.loop = true
	add_child(bgm)
	bgm.play()

	if WorldState.pending_auto_host:
		WorldState.pending_auto_host = false
		NetworkManager.host_game(NetworkManager.local_name, NetworkManager.local_role)
	elif WorldState.pending_join_ip != "":
		var ip := WorldState.pending_join_ip
		WorldState.pending_join_ip = ""
		NetworkManager.join_game(ip, NetworkManager.local_name, NetworkManager.local_role)
