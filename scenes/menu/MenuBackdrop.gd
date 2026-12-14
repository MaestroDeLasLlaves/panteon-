extends Node2D
## Diorama pixel-art vivo de fondo para el Menu Principal y Selector de Mundos.

const TEX_FLOOR := preload("res://assets/sprites/tilesets/tileset_floor.png")
const TEX_VILLAGE := preload("res://assets/sprites/tilesets/tileset_village_abandoned.png")
const TEX_ANIM := preload("res://assets/sprites/tilesets/tileset_animated.png")
const TEX_NINJA := preload("res://assets/sprites/characters/ninja_blue.png")
const TEX_SAMURAI := preload("res://assets/sprites/characters/samurai_green.png")
const TEX_PIG := preload("res://assets/sprites/characters/pig.png")

var _t: float = 0.0
var _stars: Array[Dictionary] = []
var _clouds: Array[Vector2] = []
var _walkers: Array[Dictionary] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9091
	for i in range(48):
		_stars.append({
			"pos": Vector2(rng.randf_range(0, 1280), rng.randf_range(0, 310)),
			"phase": rng.randf_range(0.0, TAU),
			"sz": rng.randf_range(2.0, 4.0),
		})
	for i in range(6):
		_clouds.append(Vector2(rng.randf_range(0, 1280), rng.randf_range(40, 220)))

	_walkers = [
		{"tex": TEX_NINJA, "x": 160.0, "y": 530.0, "dir": 1.0, "speed": 46.0, "is_pig": false},
		{"tex": TEX_SAMURAI, "x": 960.0, "y": 565.0, "dir": -1.0, "speed": 36.0, "is_pig": false},
		{"tex": TEX_PIG, "x": 520.0, "y": 590.0, "dir": 1.0, "speed": 28.0, "is_pig": true},
	]


func _process(delta: float) -> void:
	_t += delta
	for i in range(_clouds.size()):
		_clouds[i].x += (14.0 + i * 3.0) * delta
		if _clouds[i].x > 1380.0:
			_clouds[i].x = -140.0

	for w in _walkers:
		w["x"] = float(w["x"]) + float(w["dir"]) * float(w["speed"]) * delta
		if float(w["x"]) > 1220.0:
			w["dir"] = -1.0
		elif float(w["x"]) < 60.0:
			w["dir"] = 1.0

	queue_redraw()


func _draw() -> void:
	# Cielo crepuscular en bandas
	draw_rect(Rect2(0, 0, 1280, 160), Color("#0b132b"))
	draw_rect(Rect2(0, 160, 1280, 140), Color("#1c2541"))
	draw_rect(Rect2(0, 300, 1280, 130), Color("#3a506b"))
	draw_rect(Rect2(0, 430, 1280, 290), Color("#264027"))

	# Estrellas titilantes
	for s in _stars:
		var a: float = 0.35 + 0.65 * absf(sin(_t * 1.8 + float(s["phase"])))
		draw_rect(Rect2(s["pos"], Vector2(s["sz"], s["sz"])), Color(1.0, 0.96, 0.8, a))

	# Luna gigante pixel-art
	draw_circle(Vector2(1060, 120), 54.0, Color(1.0, 0.92, 0.65, 0.14))
	draw_circle(Vector2(1060, 120), 34.0, Color("#f4e8c1"))
	draw_circle(Vector2(1048, 112), 7.0, Color("#dfd1a7"))

	# Nubes pixeladas
	for c in _clouds:
		draw_rect(Rect2(c, Vector2(90, 22)), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(c + Vector2(18, -10), Vector2(54, 14)), Color(1, 1, 1, 0.14))

	# Suelo pixelado con tileset_floor.png
	for gx in range(0, 1280, 32):
		for gy in range(430, 720, 32):
			var tile_x := 0 if ((gx + gy) % 64 == 0) else 16
			draw_texture_rect_region(TEX_FLOOR, Rect2(gx, gy, 32, 32), Rect2(tile_x, 192, 16, 16))

	# Camino empedrado horizontal
	for gx in range(0, 1280, 32):
		draw_texture_rect_region(TEX_FLOOR, Rect2(gx, 528, 32, 32), Rect2(16, 128, 16, 16))
		draw_texture_rect_region(TEX_FLOOR, Rect2(gx, 560, 32, 32), Rect2(32, 128, 16, 16))

	# Casa de aldea y arboles del tileset
	draw_texture_rect_region(TEX_VILLAGE, Rect2(180, 345, 160, 200), Rect2(192, 96, 64, 80))
	draw_texture_rect_region(TEX_VILLAGE, Rect2(950, 355, 160, 200), Rect2(192, 96, 64, 80))
	for tx in [70, 420, 820, 1150]:
		draw_texture_rect_region(TEX_VILLAGE, Rect2(tx, 390, 96, 72), Rect2(0, 96, 64, 48))

	# Fogata animada central
	var fire_x := int(fmod(_t * 8.0, 4.0)) * 16
	draw_circle(Vector2(640, 560), 64.0, Color(1.0, 0.55, 0.1, 0.12))
	draw_texture_rect_region(TEX_ANIM, Rect2(620, 536, 40, 40), Rect2(fire_x, 0, 16, 16))

	# Caminantes vivos
	for w in _walkers:
		var wx := float(w["x"])
		var wy := float(w["y"])
		if bool(w["is_pig"]):
			var fx := int(fmod(_t * 6.0, 2.0)) * 16
			var flip_w := -36.0 if float(w["dir"]) < 0.0 else 36.0
			draw_texture_rect_region(w["tex"], Rect2(wx, wy, flip_w, 36), Rect2(fx, 0, 16, 16))
		else:
			var col := 3 if float(w["dir"]) > 0.0 else 2
			var row := int(fmod(_t * 7.0, 4.0))
			draw_texture_rect_region(w["tex"], Rect2(wx, wy, 40, 40), Rect2(col * 16, row * 16, 16, 16))
