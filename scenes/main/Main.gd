extends Node2D
## Escena raiz que instancia el mundo 2D y la interfaz de usuario.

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
