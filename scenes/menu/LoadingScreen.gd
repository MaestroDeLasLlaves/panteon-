extends Control
## Pantalla de carga tematica con heroe y cerdito HD corriendo, cronica de genesis y tips del Panteon.

const TEX_NINJA := preload("res://assets/sprites/characters/ninja_hd.png")
const TEX_PIG := preload("res://assets/sprites/characters/pig_hd.png")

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
	bg.color = Color("#0b1019")
	add_child(bg)

	var card := PanelContainer.new()
	card.position = Vector2(260, 185)
	card.size = Vector2(760, 340)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#141923")
	sb.border_color = Color("#9a7848")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)

	var title := Label.new()
	title.text = "FORJANDO: %s" % WorldState.world_name.to_upper()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	v.add_child(title)

	var seed_lbl := Label.new()
	seed_lbl.text = "Semilla: %d  •  Dificultad: %s" % [WorldState.world_seed, WorldState.world_difficulty]
	seed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seed_lbl.add_theme_font_size_override("font_size", 13)
	seed_lbl.add_theme_color_override("font_color", Color("#b8c4d9"))
	v.add_child(seed_lbl)

	var line := ColorRect.new()
	line.color = Color("#5a472e")
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)

	# Pista para los sprites HD corriendo
	var track := Control.new()
	track.custom_minimum_size = Vector2(0, 74)
	v.add_child(track)

	_runner = Sprite2D.new()
	_runner.texture = TEX_NINJA
	_runner.hframes = 4
	_runner.vframes = 22
	_runner.scale = Vector2(0.85, 0.85)
	_runner.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_runner.position = Vector2(40, 38)
	track.add_child(_runner)

	_pig = Sprite2D.new()
	_pig.texture = TEX_PIG
	_pig.hframes = 4
	_pig.vframes = 10
	_pig.scale = Vector2(0.85, 0.85)
	_pig.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pig.position = Vector2(-20, 42)
	track.add_child(_pig)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 22)
	_bar.max_value = 100.0
	_bar.add_theme_font_size_override("font_size", 12)
	var b_bg := StyleBoxFlat.new()
	b_bg.bg_color = Color("#0b0e14")
	b_bg.border_color = Color("#394254")
	b_bg.set_border_width_all(1)
	b_bg.set_corner_radius_all(4)
	var b_fill := StyleBoxFlat.new()
	b_fill.bg_color = Color("#52b788")
	b_fill.border_color = Color("#95d5b2")
	b_fill.border_width_top = 1
	b_fill.set_corner_radius_all(3)
	_bar.add_theme_stylebox_override("background", b_bg)
	_bar.add_theme_stylebox_override("fill", b_fill)
	v.add_child(_bar)

	_status_lbl = Label.new()
	_status_lbl.text = GENESIS_STEPS[0]
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color("#f6f2e9"))
	v.add_child(_status_lbl)

	_tip_lbl = Label.new()
	_tip_lbl.text = TIPS[randi() % TIPS.size()]
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.add_theme_font_size_override("font_size", 12)
	_tip_lbl.add_theme_color_override("font_color", Color("#90e0ef"))
	v.add_child(_tip_lbl)


func _process(delta: float) -> void:
	_elapsed += delta
	var shown_pct := clampf(_elapsed / 1.8 * 100.0, 0.0, 100.0)
	_bar.value = shown_pct

	# Animacion de heroe y cerdito HD corriendo sobre la barra
	var run_x := 30.0 + (shown_pct / 100.0) * 630.0
	_runner.position.x = run_x
	_runner.frame_coords = Vector2i(3, 5 + int(fmod(_elapsed * 10.0, 4.0)))
	_pig.position.x = run_x - 52.0
	_pig.frame_coords = Vector2i(3, 1 + int(fmod(_elapsed * 8.0, 2.0)))

	var step_idx := clampi(int((shown_pct / 100.0) * GENESIS_STEPS.size()), 0, GENESIS_STEPS.size() - 1)
	_status_lbl.text = GENESIS_STEPS[step_idx]

	if not _done_loading and _elapsed >= 1.8:
		_done_loading = true
		get_tree().change_scene_to_file(MAIN_SCENE_PATH)
