extends Node2D
## Escena raiz que instancia el mundo infinito, la interfaz y la musica ambiental CC0.

const WORLD_MAP_SCRIPT := preload("res://world/WorldMap.gd")
const GAME_UI_SCRIPT := preload("res://ui/GameUI.gd")
const MUSIC_PLAIN := preload("res://assets/audio/theme_plain.ogg")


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
	bgm.stream = MUSIC_PLAIN
	bgm.volume_db = -14.0
	if bgm.stream is AudioStreamOggVorbis:
		bgm.stream.loop = true
	add_child(bgm)
	bgm.play()
