extends Control
## Pantalla de carga tematica con heroe corriendo, cronica de genesis y tips del Panteon.

const FONT_PIXEL := preload("res://assets/theme/font_normal.ttf")
const TEX_PANEL := preload("res://assets/theme/theme_1/nine_path_panel.png")
const TEX_LIFE_BAR := preload("res://assets/theme/theme_1/life_bar.png")
const TEX_LIFE_BG := preload("res://assets/theme/theme_1/life_bar_bg.png")
const TEX_NINJA := preload("res://assets/sprites/characters/ninja_blue.png")
const TEX_PIG := preload("res://assets/sprites/characters/pig.png")

const MAIN_SCENE_PATH := "res://scenes/main/Main.tscn"

const GENESIS_STEPS: Array[String] = [
	"Despertando los biomas y tallando rios...",
	"Plantando bosques antiguos y vetas de oro...",
	"Construyendo la Aldea Central...",
	"Ocultando secretos bajo el Velo de Hierro...",
	"Sincronizando las leyes del mundo...",
]

const TIPS: Array[String] = [
	"TIP: Dentro del Velo de Hierro eres invisible para la camara del Dios.",
	"TIP: Construye Torretas automaticas (3 Madera, 4 Piedra) antes del anochecer.",
	"TIP: Los enemigos ven mucho mas lejos durante la noche.",
	"TIP: Pulsa [TAB] en cualquier momento para invocar decretos o plegarias con Gemini.",
	"TIP: Si pides algo demasiado tramposo a Gemini, activaras la Pata de Mono.",
]

var _bar: ProgressBar
var _status_lbl: Label
var _tip_lbl: Label
var _runner: Sprite2D
var _pig: Sprite2D

var _elapsed: float = 0.0
var _done_loading: bool = false


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#0b132b")
	add_child(bg)

	var card := PanelContainer.new()
	card.position = Vector2(260, 190)
	card.size = Vector2(760, 320)
	var sb := StyleBoxTexture.new()
	sb.texture = TEX_PANEL
	sb.texture_margin_left = 5
	sb.texture_margin_right = 5
	sb.texture_margin_top = 5
	sb.texture_margin_bottom = 5
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	card.add_child(v)

	var title := Label.new()
	title.text = "FORJANDO: %s" % WorldState.world_name.to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT_PIXEL)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#6b3e1b"))
	v.add_child(title)

	var seed_lbl := Label.new()
	seed_lbl.text = "Semilla: %d  •  Dificultad: %s" % [WorldState.world_seed, WorldState.world_difficulty]
	seed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seed_lbl.add_theme_font_override("font", FONT_PIXEL)
	seed_lbl.add_theme_font_size_override("font_size", 12)
	seed_lbl.add_theme_color_override("font_color", Color("#495057"))
	v.add_child(seed_lbl)

	# Pista para los sprites corriendo
	var track := Control.new()
	track.custom_minimum_size = Vector2(0, 56)
	v.add_child(track)

	_runner = Sprite2D.new()
	_runner.texture = TEX_NINJA
	_runner.hframes = 4
	_runner.vframes = 7
	_runner.scale = Vector2(2.6, 2.6)
	_runner.position = Vector2(40, 32)
	track.add_child(_runner)

	_pig = Sprite2D.new()
	_pig.texture = TEX_PIG
	_pig.hframes = 2
	_pig.vframes = 1
	_pig.scale = Vector2(2.2, 2.2)
	_pig.position = Vector2(-20, 36)
	track.add_child(_pig)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 22)
	_bar.max_value = 100.0
	_bar.add_theme_font_override("font", FONT_PIXEL)
	_bar.add_theme_font_size_override("font_size", 11)
	var b_bg := StyleBoxTexture.new()
	b_bg.texture = TEX_LIFE_BG
	b_bg.texture_margin_left = 3
	b_bg.texture_margin_right = 3
	b_bg.texture_margin_top = 1
	b_bg.texture_margin_bottom = 1
	var b_fill := StyleBoxTexture.new()
	b_fill.texture = TEX_LIFE_BAR
	b_fill.texture_margin_left = 3
	b_fill.texture_margin_right = 3
	b_fill.texture_margin_top = 1
	b_fill.texture_margin_bottom = 1
	b_fill.modulate_color = Color("#52b788")
	_bar.add_theme_stylebox_override("background", b_bg)
	_bar.add_theme_stylebox_override("fill", b_fill)
	v.add_child(_bar)

	_status_lbl = Label.new()
	_status_lbl.text = GENESIS_STEPS[0]
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_override("font", FONT_PIXEL)
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color("#2b2118"))
	v.add_child(_status_lbl)

	_tip_lbl = Label.new()
	_tip_lbl.text = TIPS[randi() % TIPS.size()]
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.add_theme_font_override("font", FONT_PIXEL)
	_tip_lbl.add_theme_font_size_override("font_size", 11)
	_tip_lbl.add_theme_color_override("font_color", Color("#1d3557"))
	v.add_child(_tip_lbl)


func _process(delta: float) -> void:
	_elapsed += delta
	var shown_pct := clampf(_elapsed / 1.8 * 100.0, 0.0, 100.0)
	_bar.value = shown_pct

	# Animacion de heroe y cerdito corriendo sobre la barra
	var run_x := 30.0 + (shown_pct / 100.0) * 630.0
	_runner.position.x = run_x
	_runner.frame_coords = Vector2i(3, int(fmod(_elapsed * 10.0, 4.0)))
	_pig.position.x = run_x - 52.0
	_pig.frame = int(fmod(_elapsed * 8.0, 2.0))

	var step_idx := clampi(int((shown_pct / 100.0) * GENESIS_STEPS.size()), 0, GENESIS_STEPS.size() - 1)
	_status_lbl.text = GENESIS_STEPS[step_idx]

	if not _done_loading and _elapsed >= 1.8:
		_done_loading = true
		get_tree().change_scene_to_file(MAIN_SCENE_PATH)
