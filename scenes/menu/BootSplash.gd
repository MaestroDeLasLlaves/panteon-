extends Control
## Pantalla de carga inicial cinematografica al abrir el juego antes del Menu Principal.

const MAIN_MENU_PATH := "res://scenes/menu/MainMenu.tscn"

const BOOT_STEPS: Array[String] = [
	"Despertando el Panteon...",
	"Cargando biomas HD, rios y musica...",
	"Preparando motor de mundos...",
	"Listo para entrar.",
]

var _logo_box: VBoxContainer
var _bar: ProgressBar
var _status_lbl: Label
var _fade_rect: ColorRect

var _elapsed: float = 0.0
var _done: bool = false
var _stars: Array[Dictionary] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	for i in range(55):
		_stars.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"phase": rng.randf_range(0.0, TAU),
			"sz": rng.randf_range(2.0, 3.5),
		})
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if _done:
		return
	if (event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed):
		_elapsed = maxf(_elapsed, 2.1)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#080c14")
	bg.z_index = -2
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(540, 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 18)
	center.add_child(v)

	_logo_box = VBoxContainer.new()
	_logo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_logo_box.add_theme_constant_override("separation", 6)
	_logo_box.modulate.a = 0.0
	v.add_child(_logo_box)

	var title := Label.new()
	title.text = "PANTEON"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	title.add_theme_color_override("font_outline_color", Color("#05070b"))
	title.add_theme_constant_override("outline_size", 4)
	_logo_box.add_child(title)

	var sub := Label.new()
	sub.text = "MUNDO SIN GUION  •  DIOSES, MORTALES Y CAOS"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color("#b8c4d9"))
	_logo_box.add_child(sub)

	var tw := create_tween()
	tw.tween_property(_logo_box, "modulate:a", 1.0, 0.75)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 14)
	_bar.max_value = 100.0
	_bar.show_percentage = false
	var b_bg := StyleBoxFlat.new()
	b_bg.bg_color = Color("#101622")
	b_bg.border_color = Color("#394254")
	b_bg.set_border_width_all(1)
	b_bg.set_corner_radius_all(4)
	var b_fill := StyleBoxFlat.new()
	b_fill.bg_color = Color("#d4a359")
	b_fill.border_color = Color("#ffd166")
	b_fill.border_width_top = 1
	b_fill.set_corner_radius_all(3)
	_bar.add_theme_stylebox_override("background", b_bg)
	_bar.add_theme_stylebox_override("fill", b_fill)
	v.add_child(_bar)

	_status_lbl = Label.new()
	_status_lbl.text = BOOT_STEPS[0]
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color("#8d99ae"))
	v.add_child(_status_lbl)

	var skip_lbl := Label.new()
	skip_lbl.text = "Pulsa cualquier tecla o click para continuar"
	skip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skip_lbl.add_theme_font_size_override("font_size", 11)
	skip_lbl.add_theme_color_override("font_color", Color("#4b5870"))
	v.add_child(skip_lbl)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.03, 0.04, 0.07, 0.0)
	add_child(_fade_rect)


func _process(delta: float) -> void:
	_elapsed += delta
	queue_redraw()

	var pct := clampf(_elapsed / 2.2 * 100.0, 0.0, 100.0)
	_bar.value = pct
	var idx := clampi(int((pct / 100.0) * BOOT_STEPS.size()), 0, BOOT_STEPS.size() - 1)
	_status_lbl.text = BOOT_STEPS[idx]

	if not _done and _elapsed >= 2.2:
		_done = true
		var tw := create_tween()
		tw.tween_property(_fade_rect, "color:a", 1.0, 0.3)
		tw.tween_callback(func(): get_tree().change_scene_to_file(MAIN_MENU_PATH))


func _draw() -> void:
	var vp := get_viewport_rect().size
	for s in _stars:
		var a: float = 0.2 + 0.7 * absf(sin(_elapsed * 1.5 + float(s["phase"])))
		draw_rect(Rect2(float(s["x"]) * vp.x, float(s["y"]) * vp.y, float(s["sz"]), float(s["sz"])), Color(1.0, 0.94, 0.75, a))

	# Anillo runico dorado girando suavemente detras del titulo
	var c := vp * 0.5 + Vector2(0, -34)
	draw_circle(c, 120.0, Color(0.83, 0.64, 0.35, 0.06), false, 2.0)
	for k in range(8):
		var ang := _elapsed * 0.45 + k * TAU / 8.0
		draw_circle(c + Vector2(cos(ang), sin(ang)) * 120.0, 2.5, Color(1.0, 0.82, 0.4, 0.35))
