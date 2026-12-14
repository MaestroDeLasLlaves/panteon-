extends Node2D
## Mapa 2D vivo: gestiona el clima visual, aldeanos NPC y aparicion de entidades.

const VILLAGER_SCRIPT := preload("res://entities/VillagerNPC.gd")

var _weather_overlay: ColorRect
var _entities_container: Node2D


func _ready() -> void:
	AtomicActions.register_world_map(self)

	_entities_container = Node2D.new()
	_entities_container.name = "Entities"
	add_child(_entities_container)

	_weather_overlay = ColorRect.new()
	_weather_overlay.name = "WeatherOverlay"
	_weather_overlay.size = Vector2(1280, 720)
	_weather_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_overlay.color = Color(0, 0, 0, 0)
	add_child(_weather_overlay)

	_spawn_initial_village()


func _draw() -> void:
	# Pradera base
	draw_rect(Rect2(Vector2.ZERO, Vector2(1280, 720)), Color("#2b4c2f"))
	# Rio central
	draw_rect(Rect2(Vector2(0, 320), Vector2(1280, 64)), Color("#235f8c"))
	# Plaza de la aldea
	draw_rect(Rect2(Vector2(500, 140), Vector2(280, 150)), Color("#706452"))
	# Zona Ciega (Velo de Hierro) donde el Dios no ve
	draw_rect(Rect2(Vector2(80, 480), Vector2(220, 160)), Color("#1e1b26"))
	draw_rect(Rect2(Vector2(80, 480), Vector2(220, 160)), Color("#6b5b95"), false, 3.0)


func _spawn_initial_village() -> void:
	for i in range(10):
		var villager := Node2D.new()
		villager.set_script(VILLAGER_SCRIPT)
		villager.position = Vector2(randf_range(510, 770), randf_range(150, 280))
		villager.name = "Aldeano_%d" % (i + 1)
		_entities_container.add_child(villager)


func apply_weather(clima: String) -> void:
	match clima:
		"lluvia":
			_weather_overlay.color = Color(0.1, 0.25, 0.6, 0.22)
		"tormenta":
			_weather_overlay.color = Color(0.05, 0.05, 0.15, 0.42)
		"lluvia_acida":
			_weather_overlay.color = Color(0.15, 0.75, 0.15, 0.25)
		"nieve":
			_weather_overlay.color = Color(0.85, 0.92, 1.0, 0.25)
		"eclipse":
			_weather_overlay.color = Color(0.05, 0.0, 0.08, 0.6)
		_:
			_weather_overlay.color = Color(0, 0, 0, 0)


func spawn_custom_entity(entity_name: String, count: int, hex_color: String) -> void:
	var clamped_count := clampi(count, 1, 15)
	var col := Color.from_string(hex_color, Color.WHITE)
	for i in range(clamped_count):
		var mob := Node2D.new()
		mob.set_script(VILLAGER_SCRIPT)
		mob.set("entity_label", entity_name)
		mob.set("body_color", col)
		mob.position = Vector2(randf_range(150, 1100), randf_range(120, 620))
		_entities_container.add_child(mob)
