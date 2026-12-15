extends Node2D
## Fondo vivo de portada: ilustracion panoramica estilo Zelda cel-shaded con movimiento suave y hojas doradas.

const TEX_KEYART := preload("res://assets/sprites/ui/menu_keyart.jpg")

var _t: float = 0.0
var _art_sprite: Sprite2D
var _leaves: Array[Dictionary] = []
var _motes: Array[Dictionary] = []


func _ready() -> void:
	_art_sprite = Sprite2D.new()
	_art_sprite.texture = TEX_KEYART
	_art_sprite.centered = true
	_art_sprite.position = Vector2(640, 360)
	_art_sprite.scale = Vector2(1.02, 1.02)
	add_child(_art_sprite)

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in range(28):
		_leaves.append({
			"x": rng.randf_range(-60.0, 1320.0),
			"y": rng.randf_range(-40.0, 720.0),
			"vx": rng.randf_range(22.0, 48.0),
			"vy": rng.randf_range(12.0, 28.0),
			"phase": rng.randf_range(0.0, TAU),
			"sz": rng.randf_range(4.0, 7.5),
			"col": Color("#ffd166") if rng.randf() < 0.6 else Color("#95d5b2"),
		})
	for i in range(36):
		_motes.append({
			"x": rng.randf_range(0.0, 1280.0),
			"y": rng.randf_range(0.0, 720.0),
			"vy": rng.randf_range(-18.0, -6.0),
			"phase": rng.randf_range(0.0, TAU),
			"r": rng.randf_range(1.5, 3.2),
		})


func _process(delta: float) -> void:
	_t += delta
	if _art_sprite and TEX_KEYART:
		var tex_sz := TEX_KEYART.get_size()
		if tex_sz.x > 0.0 and tex_sz.y > 0.0:
			var base_scale := maxf(1280.0 / tex_sz.x, 720.0 / tex_sz.y) * 1.04
			_art_sprite.scale = Vector2(base_scale, base_scale)
		_art_sprite.position = Vector2(640.0 + sin(_t * 0.22) * 14.0, 360.0 + cos(_t * 0.17) * 8.0)

	for lf in _leaves:
		lf["x"] = float(lf["x"]) + float(lf["vx"]) * delta
		lf["y"] = float(lf["y"]) + (float(lf["vy"]) + sin(_t * 2.4 + float(lf["phase"])) * 10.0) * delta
		if float(lf["x"]) > 1340.0 or float(lf["y"]) > 750.0:
			lf["x"] = randf_range(-80.0, 400.0)
			lf["y"] = -20.0

	for m in _motes:
		m["y"] = float(m["y"]) + float(m["vy"]) * delta
		if float(m["y"]) < -10.0:
			m["y"] = 730.0
			m["x"] = randf_range(0.0, 1280.0)

	queue_redraw()


func _draw() -> void:
	# Viñeta sutil abajo-izquierda para legibilidad limpia de la portada
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.03, 0.04, 0.07, 0.14))
	draw_rect(Rect2(0, 420, 580, 300), Color(0.02, 0.03, 0.05, 0.22))

	# Motas de luz solar
	for m in _motes:
		var a: float = 0.25 + 0.55 * absf(sin(_t * 2.0 + float(m["phase"])))
		draw_circle(Vector2(float(m["x"]), float(m["y"])), float(m["r"]), Color(1.0, 0.92, 0.65, a))

	# Hojas doradas flotando con el viento
	for lf in _leaves:
		var p := Vector2(float(lf["x"]), float(lf["y"]))
		var sz := float(lf["sz"])
		var tilt := sin(_t * 3.0 + float(lf["phase"])) * 0.6
		var p2 := p + Vector2(cos(tilt) * sz, sin(tilt) * sz * 0.6)
		var col: Color = lf["col"]
		draw_line(p, p2, Color(col.r, col.g, col.b, 0.78), 2.5)
