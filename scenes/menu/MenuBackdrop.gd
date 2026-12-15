extends Node2D
## Diorama pixel-art vivo de fondo sincronizado con los nuevos terrenos, casas HD y personajes/fauna HD.

const TEX_HD_WORLD := preload("res://assets/sprites/tilesets/tileset_hd_world.png")
const TEX_PROPS_HD := preload("res://assets/sprites/tilesets/props_hd_world.png")
const TEX_HOUSE_HD := preload("res://assets/sprites/tilesets/village_house_hd.png")
const TEX_ANIM := preload("res://assets/sprites/tilesets/tileset_animated.png")

const TEX_NINJA := preload("res://assets/sprites/characters/ninja_hd.png")
const TEX_SAMURAI := preload("res://assets/sprites/characters/samurai_green_hd.png")
const TEX_SAMURAI_BLUE := preload("res://assets/sprites/characters/samurai_blue_hd.png")
const TEX_PIG := preload("res://assets/sprites/characters/pig_hd.png")
const TEX_DEER := preload("res://assets/sprites/characters/deer_hd.png")

var _t: float = 0.0
var _stars: Array[Dictionary] = []
var _clouds: Array[Vector2] = []
var _walkers: Array[Dictionary] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var rng := RandomNumberGenerator.new()
	rng.seed = 9091
	for i in range(54):
		_stars.append({
			"pos": Vector2(rng.randf_range(0, 1280), rng.randf_range(0, 310)),
			"phase": rng.randf_range(0.0, TAU),
			"sz": rng.randf_range(2.0, 4.0),
		})
	for i in range(6):
		_clouds.append(Vector2(rng.randf_range(0, 1280), rng.randf_range(40, 220)))

	_walkers = [
		{"tex": TEX_NINJA, "x": 160.0, "y": 510.0, "dir": 1.0, "speed": 48.0, "kind": "human"},
		{"tex": TEX_SAMURAI, "x": 960.0, "y": 538.0, "dir": -1.0, "speed": 36.0, "kind": "human"},
		{"tex": TEX_SAMURAI_BLUE, "x": 740.0, "y": 524.0, "dir": -1.0, "speed": 30.0, "kind": "human"},
		{"tex": TEX_PIG, "x": 520.0, "y": 572.0, "dir": 1.0, "speed": 26.0, "kind": "animal"},
		{"tex": TEX_DEER, "x": 330.0, "y": 608.0, "dir": 1.0, "speed": 42.0, "kind": "animal"},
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
	# Cielo crepuscular en bandas suaves
	draw_rect(Rect2(0, 0, 1280, 155), Color("#0a1022"))
	draw_rect(Rect2(0, 155, 1280, 145), Color("#16213e"))
	draw_rect(Rect2(0, 300, 1280, 130), Color("#263b59"))
	draw_rect(Rect2(0, 430, 1280, 290), Color("#2a4d29"))

	# Estrellas titilantes
	for s in _stars:
		var a: float = 0.35 + 0.65 * absf(sin(_t * 1.8 + float(s["phase"])))
		draw_rect(Rect2(s["pos"], Vector2(s["sz"], s["sz"])), Color(1.0, 0.96, 0.82, a))

	# Luna pixel-art
	draw_circle(Vector2(1070, 118), 52.0, Color(1.0, 0.92, 0.65, 0.14))
	draw_circle(Vector2(1070, 118), 32.0, Color("#f4e8c1"))
	draw_circle(Vector2(1058, 110), 6.0, Color("#dfd1a7"))

	# Nubes nocturnas
	for c in _clouds:
		draw_rect(Rect2(c, Vector2(96, 20)), Color(1, 1, 1, 0.10))
		draw_rect(Rect2(c + Vector2(20, -10), Vector2(54, 12)), Color(1, 1, 1, 0.12))

	# Pradera HD con flores dispersas (tiles 64x64 de tileset_hd_world)
	for gx in range(0, 1280, 32):
		for gy in range(430, 720, 32):
			var tx := 0
			var h := absi((gx * 7 + gy * 13) / 32)
			if h % 11 == 0:
				tx = 13 * 64
			elif h % 3 == 0:
				tx = 64
			draw_texture_rect_region(TEX_HD_WORLD, Rect2(gx, gy, 32, 32), Rect2(tx, 0, 64, 64))

	# Camino de tierra limpio horizontal
	for gx in range(0, 1280, 32):
		draw_texture_rect_region(TEX_HD_WORLD, Rect2(gx, 536, 32, 32), Rect2(5 * 64, 0, 64, 64))
		draw_texture_rect_region(TEX_HD_WORLD, Rect2(gx, 568, 32, 32), Rect2(5 * 64, 0, 64, 64))

	# Cabanas HD de aldea y arboles frondosos / pinos
	draw_texture_rect(TEX_HOUSE_HD, Rect2(140, 396, 128, 144), false)
	draw_texture_rect(TEX_HOUSE_HD, Rect2(1010, 396, 128, 144), false)
	for tx in [40, 390, 840, 1175]:
		draw_texture_rect_region(TEX_PROPS_HD, Rect2(tx, 412, 72, 72), Rect2(64, 0, 64, 64))
	for px in [310, 920]:
		draw_texture_rect_region(TEX_PROPS_HD, Rect2(px, 424, 64, 64), Rect2(0, 0, 64, 64))

	# Fogata animada en el centro del camino
	var flick := sin(_t * 11.0) * 2.0
	draw_circle(Vector2(640, 560), 68.0 + flick * 2.0, Color(1.0, 0.55, 0.1, 0.15))
	draw_rect(Rect2(624, 564, 32, 7), Color("#4a2e1b"))
	draw_rect(Rect2(628, 560, 24, 6), Color("#6b4423"))
	draw_rect(Rect2(630, 548 + flick * 0.4, 20, 14), Color("#ff6b1a"))
	draw_rect(Rect2(634, 544 - flick * 0.5, 12, 14), Color("#ffb703"))
	draw_rect(Rect2(637, 549 + flick * 0.3, 6, 8), Color("#fff3b0"))

	# Caminantes HD vivos (humanos 64x80 + fauna 64x64)
	for w in _walkers:
		var wx := float(w["x"])
		var wy := float(w["y"])
		var col := 3 if float(w["dir"]) > 0.0 else 2
		if str(w["kind"]) == "animal":
			var row := 1 + int(fmod(_t * 6.0, 2.0))
			draw_texture_rect_region(w["tex"], Rect2(wx, wy, 44, 44), Rect2(col * 64, row * 64, 64, 64))
		else:
			var row := 1 + int(fmod(_t * 7.0, 4.0))
			draw_texture_rect_region(w["tex"], Rect2(wx, wy, 42, 52), Rect2(col * 64, row * 80, 64, 80))
