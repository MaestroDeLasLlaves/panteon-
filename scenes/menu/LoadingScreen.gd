extends Control
## Pantalla de carga responsiva con fondo atmosferico, minimapa de biomas, carrera HD y tips rotatorios.

const CHUNK_CLASS := preload("res://world/WorldChunk.gd")
const TEX_NINJA := preload("res://assets/sprites/characters/ninja_hd.png")
const TEX_SAMURAI_GREEN := preload("res://assets/sprites/characters/samurai_green_hd.png")
const TEX_SAMURAI_BLUE := preload("res://assets/sprites/characters/samurai_blue_hd.png")
const TEX_ANOMALY := preload("res://assets/sprites/characters/anomaly_hd.png")
const TEX_PIG := preload("res://assets/sprites/characters/pig_hd.png")
const TEX_WOLF := preload("res://assets/sprites/characters/wolf_hd.png")

const MAIN_SCENE_PATH := "res://scenes/main/Main.tscn"

const GENESIS_STEPS: Array[String] = [
	"Despertando los biomas y tallando rios continuos...",
	"Plantando bosques antiguos y vetas de oro...",
	"Construyendo la Aldea Central y fogatas...",
	"Ocultando secretos bajo el Velo de Hierro...",
	"Sincronizando clima, musica y leyes del mundo...",
]

const TIPS: Array[String] = [
	"TIP: Dentro del Velo de Hierro eres invisible para la camara del Dios.",
	"TIP: Construye Torretas automaticas (3 Madera, 4 Piedra) antes de que anochezca.",
	"TIP: Acercate a cualquier rio y pulsa [5] para beber y llenar tu cantimplora.",
	"TIP: En el Desierto Dorado sube la sed rapido; en Montanas necesitas fogatas o Te Caliente.",
	"TIP: Pulsa [TAB] en cualquier momento para invocar decretos o plegarias con Gemini.",
	"TIP: Si pides algo demasiado tramposo a Gemini, activaras la Pata de Mono.",
]

var _bar: ProgressBar
var _pct_lbl: Label
var _status_lbl: Label
var _tip_lbl: Label
var _runner: Sprite2D
var _pig: Sprite2D
var _wolf: Sprite2D
var _track: Control
var _fade_rect: ColorRect

var _elapsed: float = 0.0
var _tip_index: int = 0
var _tip_timer: float = 0.0
var _done_loading: bool = false
var _stars: Array[Dictionary] = []
var _embers: Array[Dictionary] = []


func _ready() -> void:
	_tip_index = randi() % TIPS.size()
	_init_backdrop_fx()
	_build_ui()


func _init_backdrop_fx() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldState.world_seed
	for i in range(60):
		_stars.append({
			"x": rng.randf(),
			"y": rng.randf_range(0.0, 0.72),
			"phase": rng.randf_range(0.0, TAU),
			"sz": rng.randf_range(2.0, 3.5),
		})
	for i in range(26):
		_embers.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"speed": rng.randf_range(0.03, 0.08),
			"drift": rng.randf_range(-0.02, 0.02),
			"sz": rng.randf_range(2.0, 4.0),
		})


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#0b1019")
	bg.z_index = -2
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(820, 410)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.13, 0.94)
	sb.border_color = Color("#b38b4d")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	sb.shadow_color = Color(0, 0, 0, 0.65)
	sb.shadow_size = 12
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)

	# Cabecera con minimapa de la semilla + info del mundo
	var hdr_h := HBoxContainer.new()
	hdr_h.add_theme_constant_override("separation", 18)
	v.add_child(hdr_h)

	var map_frame := PanelContainer.new()
	var m_sb := StyleBoxFlat.new()
	m_sb.bg_color = Color("#0c1017")
	m_sb.border_color = Color("#7a603a")
	m_sb.set_border_width_all(2)
	m_sb.set_corner_radius_all(4)
	m_sb.content_margin_left = 4
	m_sb.content_margin_right = 4
	m_sb.content_margin_top = 4
	m_sb.content_margin_bottom = 4
	map_frame.add_theme_stylebox_override("panel", m_sb)
	hdr_h.add_child(map_frame)

	var mini_rect := TextureRect.new()
	mini_rect.custom_minimum_size = Vector2(96, 96)
	mini_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mini_rect.texture = _generate_seed_preview(WorldState.world_seed)
	map_frame.add_child(mini_rect)

	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.alignment = BoxContainer.ALIGNMENT_CENTER
	info_v.add_theme_constant_override("separation", 4)
	hdr_h.add_child(info_v)

	var title := Label.new()
	title.text = "FORJANDO: %s" % WorldState.world_name.to_upper()
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	info_v.add_child(title)

	var seed_lbl := Label.new()
	seed_lbl.text = "Semilla: %d   •   Dificultad: %s   •   Rol: %s" % [
		WorldState.world_seed,
		WorldState.world_difficulty,
		WorldState.role_to_string(NetworkManager.local_role),
	]
	seed_lbl.add_theme_font_size_override("font_size", 13)
	seed_lbl.add_theme_color_override("font_color", Color("#b8c4d9"))
	info_v.add_child(seed_lbl)

	var rule_lbl := Label.new()
	rule_lbl.text = WorldState.current_global_rule
	rule_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule_lbl.add_theme_font_size_override("font_size", 12)
	rule_lbl.add_theme_color_override("font_color", Color("#95d5b2"))
	info_v.add_child(rule_lbl)

	var line := ColorRect.new()
	line.color = Color("#5a472e")
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)

	# Pista de carrera con sendero verde y personajes HD
	_track = Control.new()
	_track.custom_minimum_size = Vector2(0, 86)
	v.add_child(_track)

	var ground := ColorRect.new()
	ground.color = Color("#243b24")
	ground.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	ground.offset_top = -18
	_track.add_child(ground)

	var path_strip := ColorRect.new()
	path_strip.color = Color("#524536")
	path_strip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	path_strip.offset_top = -12
	path_strip.offset_bottom = -4
	_track.add_child(path_strip)

	_runner = Sprite2D.new()
	_runner.texture = _get_runner_texture()
	_runner.hframes = 4
	_runner.vframes = 22
	_runner.scale = Vector2(0.9, 0.9)
	_runner.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_runner.position = Vector2(40, 40)
	_track.add_child(_runner)

	_pig = Sprite2D.new()
	_pig.texture = TEX_PIG
	_pig.hframes = 4
	_pig.vframes = 10
	_pig.scale = Vector2(0.8, 0.8)
	_pig.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pig.position = Vector2(-20, 44)
	_track.add_child(_pig)

	_wolf = Sprite2D.new()
	_wolf.texture = TEX_WOLF
	_wolf.hframes = 4
	_wolf.vframes = 8
	_wolf.scale = Vector2(0.85, 0.85)
	_wolf.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_wolf.position = Vector2(-75, 42)
	_track.add_child(_wolf)

	# Barra de progreso + porcentaje
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 10)
	v.add_child(bar_row)

	_bar = ProgressBar.new()
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.custom_minimum_size = Vector2(0, 22)
	_bar.max_value = 100.0
	_bar.show_percentage = false
	var b_bg := StyleBoxFlat.new()
	b_bg.bg_color = Color("#0b0e14")
	b_bg.border_color = Color("#394254")
	b_bg.set_border_width_all(1)
	b_bg.set_corner_radius_all(4)
	var b_fill := StyleBoxFlat.new()
	b_fill.bg_color = Color("#52b788")
	b_fill.border_color = Color("#b7e4c7")
	b_fill.border_width_top = 1
	b_fill.set_corner_radius_all(3)
	_bar.add_theme_stylebox_override("background", b_bg)
	_bar.add_theme_stylebox_override("fill", b_fill)
	bar_row.add_child(_bar)

	_pct_lbl = Label.new()
	_pct_lbl.text = "0%"
	_pct_lbl.custom_minimum_size = Vector2(46, 0)
	_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct_lbl.add_theme_font_size_override("font_size", 13)
	_pct_lbl.add_theme_color_override("font_color", Color("#ffd166"))
	bar_row.add_child(_pct_lbl)

	_status_lbl = Label.new()
	_status_lbl.text = GENESIS_STEPS[0]
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color("#f6f2e9"))
	v.add_child(_status_lbl)

	_tip_lbl = Label.new()
	_tip_lbl.text = TIPS[_tip_index]
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.add_theme_font_size_override("font_size", 12)
	_tip_lbl.add_theme_color_override("font_color", Color("#90e0ef"))
	v.add_child(_tip_lbl)

	var keys_lbl := Label.new()
	keys_lbl.text = "Controles: [WASD] Mover  •  [Click / F] Atacar y Picar  •  [1] Comer  •  [2] Construir  •  [4] Craft  •  [5] Beber/Rio  •  [TAB] Gemini"
	keys_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys_lbl.add_theme_font_size_override("font_size", 11)
	keys_lbl.add_theme_color_override("font_color", Color("#8d99ae"))
	v.add_child(keys_lbl)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.04, 0.05, 0.08, 0.0)
	add_child(_fade_rect)


func _get_runner_texture() -> Texture2D:
	match NetworkManager.local_role:
		WorldState.Role.PROFETA:
			return TEX_SAMURAI_GREEN
		WorldState.Role.DIOS, WorldState.Role.GOBERNANTE:
			return TEX_SAMURAI_BLUE
		WorldState.Role.ANOMALIA:
			return TEX_ANOMALY
	return TEX_NINJA


func _generate_seed_preview(seed_val: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 0.015
	var sz := 48
	var half := sz / 2
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for px in range(sz):
		for py in range(sz):
			var tb := CHUNK_CLASS.sample_tile_biome((px - half) * 2, (py - half) * 2, noise)
			var col := Color("#52b788")
			match tb:
				"Aldea Central":
					col = Color("#ffd166")
				"Rio":
					col = Color("#3a86ff")
				"Orilla":
					col = Color("#c89f72")
				"Bosque Denso":
					col = Color("#1b4332")
				"Montana Rocosa":
					col = Color("#6c757d")
				"Desierto Dorado":
					col = Color("#e9c46a")
				"Pantano Arcano":
					col = Color("#3c5a5a")
			img.set_pixel(px, py, col)
	img.resize(96, 96, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	_elapsed += delta
	_tip_timer += delta
	if _tip_timer >= 1.35:
		_tip_timer = 0.0
		_tip_index = (_tip_index + 1) % TIPS.size()
		_tip_lbl.text = TIPS[_tip_index]

	for e in _embers:
		e["y"] = float(e["y"]) - float(e["speed"]) * delta
		e["x"] = float(e["x"]) + float(e["drift"]) * delta
		if float(e["y"]) < -0.02:
			e["y"] = 1.02
	queue_redraw()

	var shown_pct := clampf(_elapsed / 2.2 * 100.0, 0.0, 100.0)
	_bar.value = shown_pct
	_pct_lbl.text = "%d%%" % int(round(shown_pct))

	var track_w: float = maxf(640.0, _track.size.x - 90.0)
	var run_x := 40.0 + (shown_pct / 100.0) * track_w
	_runner.position.x = run_x
	_runner.frame_coords = Vector2i(3, 5 + int(fmod(_elapsed * 10.0, 4.0)))
	_pig.position.x = run_x - 52.0
	_pig.frame_coords = Vector2i(3, 1 + int(fmod(_elapsed * 8.0, 2.0)))
	_wolf.position.x = run_x - 104.0
	_wolf.frame_coords = Vector2i(3, 1 + int(fmod(_elapsed * 9.0, 3.0)))

	var step_idx := clampi(int((shown_pct / 100.0) * GENESIS_STEPS.size()), 0, GENESIS_STEPS.size() - 1)
	_status_lbl.text = GENESIS_STEPS[step_idx]

	if not _done_loading and _elapsed >= 2.2:
		_done_loading = true
		var tw := create_tween()
		tw.tween_property(_fade_rect, "color:a", 1.0, 0.28)
		tw.tween_callback(func(): get_tree().change_scene_to_file(MAIN_SCENE_PATH))


func _draw() -> void:
	var vp := get_viewport_rect().size
	for s in _stars:
		var a: float = 0.25 + 0.75 * absf(sin(_elapsed * 1.6 + float(s["phase"])))
		draw_rect(Rect2(float(s["x"]) * vp.x, float(s["y"]) * vp.y, float(s["sz"]), float(s["sz"])), Color(0.95, 0.92, 0.8, a))
	for e in _embers:
		draw_rect(Rect2(float(e["x"]) * vp.x, float(e["y"]) * vp.y, float(e["sz"]), float(e["sz"])), Color(1.0, 0.72, 0.28, 0.5))
