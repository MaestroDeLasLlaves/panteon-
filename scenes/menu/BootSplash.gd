extends Control
## Intro inicial cinematografica: fondo ilustrado vivo, emblema PANTEON, luciernagas doradas y acorde de inicio.

const MAIN_MENU_PATH := "res://scenes/menu/MainMenu.tscn"
const LOGO_TEX := preload("res://assets/sprites/ui/panteon_logo.png")
const KEYART_TEX := preload("res://assets/sprites/ui/menu_keyart.jpg")
const CHIME_SFX := preload("res://assets/audio/ui_open.wav")
const ZELDA_THEME := preload("res://ui/ZeldaTheme.gd")

var _bg_art: TextureRect
var _logo_holder: Control
var _logo_rect: TextureRect
var _sub_lbl: Label
var _bar: ProgressBar
var _skip_lbl: Label
var _fade_rect: ColorRect

var _elapsed: float = 0.0
var _done: bool = false
var _fireflies: Array[Dictionary] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	for i in range(46):
		_fireflies.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"vx": rng.randf_range(-0.015, 0.015),
			"vy": rng.randf_range(-0.032, -0.008),
			"phase": rng.randf_range(0.0, TAU),
			"sz": rng.randf_range(2.0, 4.0),
		})
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if _done:
		return
	if _elapsed >= 0.45 and ((event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed)):
		_finish_boot()


func _build_ui() -> void:
	# 1. Fondo ilustrado estilo Zelda atenuado con zoom suave cinematografico
	_bg_art = TextureRect.new()
	_bg_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_art.texture = KEYART_TEX
	_bg_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_art.modulate = Color(0.32, 0.34, 0.42, 0.0)
	_bg_art.pivot_offset = Vector2(640, 360)
	_bg_art.scale = Vector2(1.08, 1.08)
	_bg_art.z_index = -3
	add_child(_bg_art)

	var bg_tint := ColorRect.new()
	bg_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_tint.color = Color(0.03, 0.04, 0.07, 0.55)
	bg_tint.z_index = -2
	add_child(bg_tint)

	var chime := AudioStreamPlayer.new()
	chime.stream = CHIME_SFX
	chime.volume_db = -10.0 if not WorldState.music_muted else -80.0
	add_child(chime)
	chime.play()

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(600, 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	center.add_child(v)

	_logo_holder = Control.new()
	_logo_holder.custom_minimum_size = Vector2(580, 300)
	_logo_holder.modulate.a = 0.0
	v.add_child(_logo_holder)

	_logo_rect = TextureRect.new()
	_logo_rect.texture = LOGO_TEX
	_logo_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo_rect.pivot_offset = Vector2(290, 150)
	_logo_rect.scale = Vector2(0.90, 0.90)
	_logo_holder.add_child(_logo_rect)

	_sub_lbl = Label.new()
	_sub_lbl.text = "CRONICAS DE UN MUNDO SIN GUION"
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.modulate.a = 0.0
	ZELDA_THEME.style_label(_sub_lbl, 16, Color("#ffd166"))
	v.add_child(_sub_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	v.add_child(spacer)

	# Hilo luminoso dorado de carga
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(380, 5)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.max_value = 100.0
	_bar.show_percentage = false
	var b_bg := StyleBoxFlat.new()
	b_bg.bg_color = Color(0.08, 0.09, 0.12, 0.72)
	b_bg.set_corner_radius_all(3)
	var b_fill := StyleBoxFlat.new()
	b_fill.bg_color = Color("#ffd166")
	b_fill.set_corner_radius_all(3)
	_bar.add_theme_stylebox_override("background", b_bg)
	_bar.add_theme_stylebox_override("fill", b_fill)
	v.add_child(_bar)

	_skip_lbl = Label.new()
	_skip_lbl.text = "▾"
	_skip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip_lbl.modulate.a = 0.0
	ZELDA_THEME.style_label(_skip_lbl, 14, Color("#e5dfd3"))
	v.add_child(_skip_lbl)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.03, 0.04, 0.07, 0.0)
	add_child(_fade_rect)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_bg_art, "modulate:a", 1.0, 1.1).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(_bg_art, "scale", Vector2(1.02, 1.02), 2.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_logo_holder, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(_logo_rect, "scale", Vector2.ONE, 1.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_sub_lbl, "modulate:a", 1.0, 0.95).set_delay(0.4)
	tw.tween_property(_skip_lbl, "modulate:a", 0.75, 0.6).set_delay(1.0)


func _process(delta: float) -> void:
	_elapsed += delta
	for f in _fireflies:
		f["x"] = wrapf(float(f["x"]) + float(f["vx"]) * delta, 0.0, 1.0)
		f["y"] = wrapf(float(f["y"]) + float(f["vy"]) * delta, 0.0, 1.0)
	queue_redraw()

	_bar.value = clampf(_elapsed / 2.6 * 100.0, 0.0, 100.0)
	if not _done and _elapsed >= 2.6:
		_finish_boot()


func _finish_boot() -> void:
	if _done:
		return
	_done = true
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.35)
	tw.tween_callback(func(): get_tree().change_scene_to_file(MAIN_MENU_PATH))


func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_circle(vp * 0.5 + Vector2(0, -35), 220.0, Color(0.95, 0.75, 0.35, 0.07))
	for f in _fireflies:
		var a: float = 0.20 + 0.65 * absf(sin(_elapsed * 2.1 + float(f["phase"])))
		draw_circle(Vector2(float(f["x"]) * vp.x, float(f["y"]) * vp.y), float(f["sz"]), Color(1.0, 0.86, 0.45, a))
