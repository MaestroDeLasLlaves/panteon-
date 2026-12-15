extends Node3D
## Escena raiz que instancia el mundo 3D infinito, la interfaz y la musica ambiental CC0.

const WORLD_MAP_SCRIPT := preload("res://world/WorldMap.gd")
const GAME_UI_SCRIPT := preload("res://ui/GameUI.gd")
const MUSIC_DIRECTOR_SCRIPT := preload("res://world/MusicDirector.gd")


func _ready() -> void:
	var world := Node3D.new()
	world.name = "WorldMap"
	world.set_script(WORLD_MAP_SCRIPT)
	add_child(world)

	var ui := CanvasLayer.new()
	ui.name = "GameUI"
	ui.set_script(GAME_UI_SCRIPT)
	add_child(ui)

	var music_dir := Node.new()
	music_dir.name = "MusicDirector"
	music_dir.set_script(MUSIC_DIRECTOR_SCRIPT)
	add_child(music_dir)

	if WorldState.pending_auto_host:
		WorldState.pending_auto_host = false
		NetworkManager.host_game(NetworkManager.local_name, NetworkManager.local_role)
	elif WorldState.pending_join_ip != "":
		var ip := WorldState.pending_join_ip
		WorldState.pending_join_ip = ""
		NetworkManager.join_game(ip, NetworkManager.local_name, NetworkManager.local_role)
