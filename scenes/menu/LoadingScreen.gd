extends Control
## Pantalla de carga de mundo estilo Diario de Viajero (Zelda: Spirit Tracks): mapa, cronica y senda viva.

const CHUNK_CLASS := preload("res://world/WorldChunk.gd")
const ZELDA_THEME := preload("res://ui/ZeldaTheme.gd")
const TEX_KEYART := preload("res://assets/sprites/ui/menu_keyart.jpg")
const TEX_NINJA := preload("res://assets/sprites/characters/ninja_hd.png")
const TEX_SAMURAI_GREEN := preload("res://assets/sprites/characters/samurai_green_hd.png")
const TEX_SAMURAI_BLUE := preload("res://assets/sprites/characters/samurai_blue_hd.png")
const TEX_ANOMALY := preload("res://assets/sprites/characters/anomaly_hd.png")
const TEX_PIG := preload("res://assets/sprites/characters/pig_hd.png")
const TEX_DEER := preload("res://assets/sprites/characters/deer_hd.png")

const MAIN_SCENE_PATH := "res://scenes/main/Main.tscn"

const TRAVEL_STEPS: Array[String] = [
	"Trazando senderos y rios de la region...",
	"Levantando los techos de la Aldea Central...",
	"Encendiendo las fogatas del valle...",
	"Ocultando secretos bajo el Velo de Hierro...",
	"Abriendo las puertas del mundo...",
]

const TIPS: Array[String] = [
	"Consejo: Dentro del Velo de Hierro ningun dios puede ver tus pasos.",
	"Consejo: Construye una Torreta con [2] antes del anochecer para defender tu campamento.",
	"Consejo: Acercate a la orilla de un rio y pulsa [5] para beber y llenar tu cantimplora.",
	"Consejo: En el Desierto Dorado la sed aprieta; en las Montanas busca una fogata o bebe Te Caliente.",
	"Consejo: Las reliquias y plegarias quedan escritas en las Cronicas del Mundo.",
	"Consejo: Recoge madera, piedra y oro golpeando arboles y vetas con [Click] o [F].",
]

var _bar: ProgressBar
var _status_lbl: Label
var _tip_lbl: Label
var _runner: Sprite2D
var _companion: Sprite2D
var _track: Control
var _fade_rect: ColorRect

var _elapsed: float = 0.0
var _tip_index: int = 0
var _tip_timer: float = 0.0
var _done_loading: bool = false
var _fireflies: Array[Dictionary] = []


func _ready() -> void:
	_tip_index = randi() % TIPS.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldState.world_seed
	for i in range(38):
		_fireflies.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"speed": rng.randf_range(0.015, 0.045),
			"phase": rng.randf_range(0.0, TAU),
			"sz": rng.randf_range(2.0, 3.5),
		})
	_build_ui()


func _build_ui() -> void:
	var art_bg := TextureRect.new()
	art_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	art_bg.texture = TEX_KEYART
	art_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_bg.modulate = Color(0.32, 0.34, 0.42, 1.0)
	art_bg.z_index = -3
	add_child(art_bg)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.04, 0.07, 0.58)
	bg.z_index = -2
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(840, 430)
	card.add_theme_stylebox_override("panel", ZELDA_THEME.make_parchment_box(true))
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)

	# Cabecera: Carta del Cartografo + Info de la Region
	var hdr_h := HBoxContainer.new()
	hdr_h.add_theme_constant_override("separation", 20)
	v.add_child(hdr_h)

	var map_frame := PanelContainer.new()
	map_frame.add_theme_stylebox_override("panel", ZELDA_THEME.make_parchment_box(false))
	hdr_h.add_child(map_frame)

	var mini_rect := TextureRect.new()
	mini_rect.custom_minimum_size = Vector2(124, 124)
	mini_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mini_rect.texture = _generate_seed_preview(WorldState.world_seed)
	map_frame.add_child(mini_rect)

	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.alignment = BoxContainer.ALIGNMENT_CENTER
	info_v.add_theme_constant_override("separation", 6)
	hdr_h.add_child(info_v)

	var k_lbl := Label.new()
	k_lbl.text = "RUMBO A LA REGION"
	ZELDA_THEME.style_label(k_lbl, 11, Color("#c89b3c"))
	info_v.add_child(k_lbl)

	var title := Label.new()
	title.text = WorldState.world_name.to_upper()
	ZELDA_THEME.style_label(title, 28, Color("#ffd166"))
	info_v.add_child(title)

	var meta_lbl := Label.new()
	meta_lbl.text = "Viajero: %s (%s)   •   Clima inicial: %s" % [
		NetworkManager.local_name,
		WorldState.role_to_string(NetworkManager.local_role),
		WorldState.world_difficulty,
	]
	ZELDA_THEME.style_label(meta_lbl, 13, Color("#e5dfd3"))
	info_v.add_child(meta_lbl)

	var rule_lbl := Label.new()
	rule_lbl.text = WorldState.current_global_rule
	rule_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ZELDA_THEME.style_label(rule_lbl, 12, Color("#95d5b2"))
	info_v.add_child(rule_lbl)

	# Senda animada
	_track = Control.new()
	_track.custom_minimum_size = Vector2(0, 92)
	v.add_child(_track)

	var meadow := ColorRect.new()
	meadow.color = Color("#243f24")
	meadow.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	meadow.offset_top = -22
	_track.add_child(meadow)

	var road := ColorRect.new()
	road.color = Color("#614d38")
	road.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	road.offset_top = -15
	road.offset_bottom = -5
	_track.add_child(road)

	_runner = Sprite2D.new()
	_runner.texture = _get_runner_texture()
	_runner.hframes = 4
	_runner.vframes = 22
	_runner.scale = Vector2(0.95, 0.95)
	_runner.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_runner.position = Vector2(48, 38)
	_track.add_child(_runner)

	_companion = Sprite2D.new()
	_companion.texture = TEX_DEER if WorldState.world_difficulty == "Pacifico" else TEX_PIG
	_companion.hframes = 4
	_companion.vframes = 10
	_companion.scale = Vector2(0.82, 0.82)
	_companion.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_companion.position = Vector2(-24, 42)
	_track.add_child(_companion)

	# Barra dorada
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 14)
	_bar.max_value = 100.0
	_bar.show_percentage = false
	var b_bg := StyleBoxFlat.new()
	b_bg.bg_color = Color("#120d08")
	b_bg.border_color = Color("#6b4e2b")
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
	_status_lbl.text = TRAVEL_STEPS[0]
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ZELDA_THEME.style_label(_status_lbl, 13, Color("#fff6d6"))
	v.add_child(_status_lbl)

	_tip_lbl = Label.new()
	_tip_lbl.text = TIPS[_tip_index]
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ZELDA_THEME.style_label(_tip_lbl, 12, Color("#90e0ef"))
	v.add_child(_tip_lbl)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.03, 0.04, 0.07, 1.0)
	add_child(_fade_rect)

	var intro_tw := create_tween()
	intro_tw.tween_property(_fade_rect, "color:a", 0.0, 0.3)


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
	var sz := 62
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
	img.resize(124, 124, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	_elapsed += delta
	_tip_timer += delta
	if _tip_timer >= 1.5:
		_tip_timer = 0.0
		_tip_index = (_tip_index + 1) % TIPS.size()
		_tip_lbl.text = TIPS[_tip_index]

	for f in _fireflies:
		f["y"] = wrapf(float(f["y"]) - float(f["speed"]) * delta, 0.0, 1.0)
	queue_redraw()

	var shown_pct := clampf(_elapsed / 2.2 * 100.0, 0.0, 100.0)
	_bar.value = shown_pct

	var track_w: float = maxf(640.0, _track.size.x - 90.0)
	var run_x := 40.0 + (shown_pct / 100.0) * track_w
	_runner.position.x = run_x
	_runner.frame_coords = Vector2i(3, 5 + int(fmod(_elapsed * 10.0, 4.0)))
	_companion.position.x = run_x - 54.0
	_companion.frame_coords = Vector2i(3, 1 + int(fmod(_elapsed * 8.0, 2.0)))

	var step_idx := clampi(int((shown_pct / 100.0) * TRAVEL_STEPS.size()), 0, TRAVEL_STEPS.size() - 1)
	_status_lbl.text = TRAVEL_STEPS[step_idx]

	if not _done_loading and _elapsed >= 2.2:
		_done_loading = true
		var tw := create_tween()
		tw.tween_property(_fade_rect, "color:a", 1.0, 0.3)
		tw.tween_callback(func(): get_tree().change_scene_to_file(MAIN_SCENE_PATH))


func _draw() -> void:
	var vp := get_viewport_rect().size
	for f in _fireflies:
		var a: float = 0.2 + 0.65 * absf(sin(_elapsed * 1.8 + float(f["phase"])))
		draw_circle(Vector2(float(f["x"]) * vp.x, float(f["y"]) * vp.y), float(f["sz"]), Color(1.0, 0.85, 0.45, a))
