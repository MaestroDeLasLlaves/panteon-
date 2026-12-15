extends Control
## Editor de Personajes Modular (Retrato 64x64 + Spritesheet 64x80 4-dir + Regla estricta max 2 prendas + Vista Agua/Fauna).

const GENETICS := preload("res://entities/character_editor/CharacterGenetics.gd")
const COMPOSER := preload("res://entities/character_editor/CharacterComposer.gd")
const WATER_FX := preload("res://entities/WaterFXHelper.gd")

const TEX_PIG  := preload("res://assets/sprites/characters/pig_hd.png")
const TEX_WOLF := preload("res://assets/sprites/characters/wolf_hd.png")
const TEX_DEER := preload("res://assets/sprites/characters/deer_hd.png")
const TEX_BIRD := preload("res://assets/sprites/characters/bird_hd.png")

const SKIN_NAMES := ["Claro", "Melocoton", "Bronceado", "Canela", "Oscuro", "Oliva"]
const HAIR_COLOR_NAMES := ["Castano", "Negro", "Pelirrojo", "Rubio", "Plata", "Indigo"]
const EYE_COLOR_NAMES := ["Avellana", "Ambar", "Esmeralda", "Zafiro", "Celeste", "Amatista"]

var genetics: Dictionary = GENETICS.create_default()
var locks: Dictionary = {
	"identidad": false,
	"cuerpo": false,
	"craneo": false,
	"ojos": false,
	"rasgos": false,
	"cabello_piel": false,
	"vestimenta": false,
}

var _env_depth: int = 0 # 0=Tierra, 1=Orilla, 2=Cintura, 3=Nadando, 4=Buceo
var _preview_entity: String = "pj" # pj, pig, wolf, deer, bird
var _facing_col: int = 0
var _anim_t: float = 0.0
var _walk_frame: float = 0.0

var _portrait_rect: TextureRect
var _sprite_preview: Sprite2D
var _water_bg: ColorRect
var _status_label: Label
var _cloth_label: Label
var _controls_box: VBoxContainer
var _selector_updaters: Dictionary = {}
var _cloth_buttons: Dictionary = {}
var _sex_btns: Array[Button] = []
var _env_btns: Array[Button] = []
var _dir_btns: Array[Button] = []
var _mob_btns: Array[Button] = []
var _last_portrait_img: Image
var _last_sheet_img: Image


func _ready() -> void:
	_build_ui()
	_rebuild_textures()


func _process(delta: float) -> void:
	_anim_t += delta
	_walk_frame = fmod(_walk_frame + delta * 5.0, 4.0)
	if _sprite_preview:
		var is_submerged := (_env_depth == 4)
		var eff_depth := 3 if is_submerged else _env_depth
		if _preview_entity == "pj":
			_sprite_preview.hframes = 4
			_sprite_preview.vframes = 22
			_sprite_preview.scale = Vector2(1.35, 1.35)
			var row := 20 + (int(floor(_anim_t * 4.0)) % 2) if eff_depth >= 3 else (19 if eff_depth == 2 else 1 + int(floor(_walk_frame)))
			_sprite_preview.frame_coords = Vector2i(_facing_col, row)
		else:
			_sprite_preview.hframes = 4
			_sprite_preview.vframes = 10
			_sprite_preview.scale = Vector2(1.45, 1.45)
			var crow := 8 + (int(floor(_anim_t * 4.0)) % 2) if eff_depth >= 2 else 1 + (int(floor(_walk_frame)) % 2)
			_sprite_preview.frame_coords = Vector2i(_facing_col, crow)
		WATER_FX.apply_depth_pose_2d(_sprite_preview, null, eff_depth, _anim_t, true, 78.0, Color.WHITE, is_submerged)
	queue_redraw()


func _make_card_box(bg_col: Color = Color("#161b24"), border_col: Color = Color("#8c6d46"), pad_h: int = 12, pad_v: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _style_btn(btn: Button, bg: Color = Color("#242c3b"), border: Color = Color("#6b778d"), sz: int = 12) -> void:
	var n := _make_card_box(bg, border, 8, 5)
	n.set_border_width_all(1)
	var h := _make_card_box(bg.lightened(0.14), Color("#d4a359"), 8, 5)
	h.set_border_width_all(1)
	var p := _make_card_box(bg.darkened(0.18), Color("#ffd166"), 8, 5)
	p.set_border_width_all(1)
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_font_size_override("font_size", sz)
	btn.add_theme_color_override("font_color", Color("#f4f1ea"))
	btn.add_theme_color_override("font_hover_color", Color("#ffd166"))


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#0f131a")
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root_hbox := HBoxContainer.new()
	root_hbox.add_theme_constant_override("separation", 16)
	margin.add_child(root_hbox)

	# PANEL IZQUIERDO: RETRATO 64x64 + VISTA EN VIVO + FAUNA
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(390, 0)
	left_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#151a23"), Color("#9a7848"), 14, 14))
	root_hbox.add_child(left_panel)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_vb)

	var title := Label.new()
	title.text = "CREACION DE PERSONAJE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	left_vb.add_child(title)

	_add_divider(left_vb, Color("#5a4a32"), 1)

	# Selector Principal Sexo (Hombre / Mujer)
	var sex_hb := HBoxContainer.new()
	sex_hb.add_theme_constant_override("separation", 8)
	left_vb.add_child(sex_hb)
	for pair in [["Masculino", 0], ["Femenino", 1]]:
		var sb := Button.new()
		sb.text = pair[0]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(sb, Color("#202736"), Color("#78869c"), 13)
		var s_val: int = pair[1]
		sb.pressed.connect(func():
			genetics["sex"] = s_val
			_sync_all_selectors()
			_rebuild_textures()
		)
		sex_hb.add_child(sb)
		_sex_btns.append(sb)

	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 10)
	left_vb.add_child(preview_row)

	var portrait_panel := PanelContainer.new()
	portrait_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portrait_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#222836"), Color("#5f6c82"), 6, 6))
	preview_row.add_child(portrait_panel)

	var p_wrap := Control.new()
	p_wrap.custom_minimum_size = Vector2(148, 152)
	portrait_panel.add_child(p_wrap)

	_portrait_rect = TextureRect.new()
	_portrait_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p_wrap.add_child(_portrait_rect)

	var sprite_panel := PanelContainer.new()
	sprite_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sprite_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#1d2430"), Color("#5f6c82"), 6, 6))
	preview_row.add_child(sprite_panel)

	var sprite_box := Control.new()
	sprite_box.custom_minimum_size = Vector2(168, 152)
	sprite_box.clip_contents = true
	sprite_panel.add_child(sprite_box)

	_water_bg = ColorRect.new()
	_water_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_water_bg.color = Color("#598c3a")
	sprite_box.add_child(_water_bg)

	_sprite_preview = Sprite2D.new()
	_sprite_preview.hframes = 4
	_sprite_preview.vframes = 22
	_sprite_preview.scale = Vector2(1.35, 1.35)
	_sprite_preview.position = Vector2(84, 78)
	_sprite_preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite_box.add_child(_sprite_preview)
	WATER_FX.attach_water_shader(_sprite_preview)

	# Selector de 5 entornos de agua/tierra
	var env_hb := HBoxContainer.new()
	env_hb.add_theme_constant_override("separation", 4)
	left_vb.add_child(env_hb)
	for pair in [["Tierra", 0], ["Orilla", 1], ["Cintura", 2], ["Nado", 3], ["Buceo", 4]]:
		var b := Button.new()
		b.text = pair[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(b, Color("#202736"), Color("#59667d"), 11)
		var d: int = pair[1]
		b.pressed.connect(func(): _set_env(d))
		env_hb.add_child(b)
		_env_btns.append(b)

	# Selector de direccion y entidad (PJ o Fauna)
	var dir_hb := HBoxContainer.new()
	dir_hb.add_theme_constant_override("separation", 4)
	left_vb.add_child(dir_hb)
	for pair in [["Abajo", 0], ["Arriba", 1], ["Izquierda", 2], ["Derecha", 3]]:
		var b := Button.new()
		b.text = pair[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(b, Color("#202736"), Color("#59667d"), 11)
		var c: int = pair[1]
		b.pressed.connect(func():
			_facing_col = c
			_refresh_toggle_highlights()
		)
		dir_hb.add_child(b)
		_dir_btns.append(b)

	var mob_hb := HBoxContainer.new()
	mob_hb.add_theme_constant_override("separation", 4)
	left_vb.add_child(mob_hb)
	for pair in [["PJ", "pj"], ["Cerdo", "pig"], ["Lobo", "wolf"], ["Ciervo", "deer"], ["Ave", "bird"]]:
		var b := Button.new()
		b.text = pair[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(b, Color("#202736"), Color("#59667d"), 11)
		var mk: String = pair[1]
		b.pressed.connect(func(): _set_preview_entity(mk))
		mob_hb.add_child(b)
		_mob_btns.append(b)

	_add_divider(left_vb, Color("#465066"), 1)

	var bio_panel := PanelContainer.new()
	bio_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#11151d"), Color("#3e485c"), 10, 8))
	left_vb.add_child(bio_panel)

	_cloth_label = Label.new()
	_cloth_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cloth_label.add_theme_font_size_override("font_size", 12)
	_cloth_label.add_theme_color_override("font_color", Color("#e5dfd3"))
	bio_panel.add_child(_cloth_label)

	var gen_btn := Button.new()
	gen_btn.text = "GENERAR AUTOMATICAMENTE"
	_style_btn(gen_btn, Color("#3a4d2c"), Color("#89b45e"), 13)
	gen_btn.pressed.connect(_on_randomize_pressed)
	left_vb.add_child(gen_btn)

	var exp_hb := HBoxContainer.new()
	exp_hb.add_theme_constant_override("separation", 8)
	left_vb.add_child(exp_hb)
	var png_btn := Button.new()
	png_btn.text = "Exportar PNG"
	png_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(png_btn, Color("#253348"), Color("#6d94c9"), 12)
	png_btn.pressed.connect(_on_export_png)
	exp_hb.add_child(png_btn)

	var json_btn := Button.new()
	json_btn.text = "Exportar JSON"
	json_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(json_btn, Color("#253348"), Color("#6d94c9"), 12)
	json_btn.pressed.connect(_on_export_json)
	exp_hb.add_child(json_btn)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color("#ffd166"))
	left_vb.add_child(_status_label)

	var back_menu_btn := Button.new()
	back_menu_btn.text = "< Volver al Menu Principal"
	_style_btn(back_menu_btn, Color("#2c1d22"), Color("#a15966"), 12)
	back_menu_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/menu/MainMenu.tscn"))
	left_vb.add_child(back_menu_btn)

	# PANEL DERECHO: ANATOMIA POR CATEGORIAS + FLECHAS < > + SEPARADORES
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#151a23"), Color("#9a7848"), 14, 14))
	root_hbox.add_child(right_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_child(scroll)

	_controls_box = VBoxContainer.new()
	_controls_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_controls_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_controls_box)

	_add_section("IDENTIDAD Y ORIGEN", "identidad", [
		["Sexo", "sex", 0, 1, ["Masculino", "Femenino"]],
		["Edad", "age", 18, 72, []],
		["Fe Personal", "personal_faith", 0, 100, []],
		["Aldea de Origen", "village", 0, 4, GENETICS.VILLAGE_NAMES],
	], true)

	_add_section("CUERPO Y COMPLEXION", "cuerpo", [
		["Complexion General", "body_type", 0, 4, ["Seco", "Normal", "Atletico", "Robusto", "Voluminoso"]],
		["Busto / Pecho", "bust_size", 0, 3, ["Plano", "Medio", "Marcado", "Amplio"]],
		["Caderas / Gluteos", "hip_glute_size", 0, 3, ["Estrecho", "Normal", "Curvo", "Amplio"]],
		["Abdomen / Cintura", "belly_type", 0, 3, ["Plano", "Definido", "Suave", "Prominente"]],
		["Brazos", "arm_build", 0, 2, ["Finos", "Normales", "Musculosos"]],
		["Piernas", "leg_build", 0, 2, ["Finas", "Normales", "Robustas"]],
	])

	_add_section("CRANEO Y ROSTRO", "craneo", [
		["Altura Frente", "forehead_height", 0, 3, ["Baja", "Media", "Alta", "Cenuda"]],
		["Anchura Frente", "forehead_width", -2, 2, ["Muy Estrecha", "Estrecha", "Normal", "Ancha", "Muy Ancha"]],
		["Pomulos", "cheekbones", 0, 2, ["Suaves", "Medios", "Marcados"]],
		["Mejillas", "cheek_roundness", 0, 2, ["Finas", "Normales", "Redondas"]],
		["Forma Barbilla", "chin_shape", 0, 2, ["Redonda", "Cuadrada", "Afilada"]],
		["Tamano Barbilla", "chin_size", 0, 2, ["Corta", "Normal", "Fuerte"]],
	])

	_add_section("OJOS Y HETEROCROMIA", "ojos", [
		["Forma de Ojos", "eye_style", 0, 3, ["Redondos", "Entornados", "Abiertos", "Caidos"]],
		["Separacion", "eye_spacing", -2, 2, ["Muy Juntos", "Juntos", "Normal", "Separados", "Muy Separados"]],
		["Altura Ojos", "eye_height", -2, 2, ["Muy Bajos", "Bajos", "Normal", "Altos", "Muy Altos"]],
		["Tipo Cejas", "eyebrow_style", 0, 3, ["Finas", "Normales", "Gruesas", "Arqueadas"]],
	])
	_add_color_arrows("Color Ojo Izq.", "left_eye_color", GENETICS.EYE_PALETTE, EYE_COLOR_NAMES)
	_add_color_arrows("Color Ojo Der.", "right_eye_color", GENETICS.EYE_PALETTE, EYE_COLOR_NAMES)

	_add_section("NARIZ, OREJAS, BOCA Y VELLO", "rasgos", [
		["Forma Nariz", "nose_shape", 0, 3, ["Boton", "Ancha", "Larga", "Aguilena"]],
		["Altura Nariz", "nose_height", -2, 2, ["Muy Baja", "Baja", "Normal", "Alta", "Muy Alta"]],
		["Tipo Orejas", "ear_type", 0, 2, ["Humanas", "Grandes", "Elficas"]],
		["Altura Orejas", "ear_height", -2, 2, ["Muy Bajas", "Bajas", "Normal", "Altas", "Muy Altas"]],
		["Grosor Labios", "lip_thickness", 0, 2, ["Finos", "Normales", "Gruesos"]],
		["Expresion", "expression", 0, 2, ["Neutra", "Sonrisa Leve", "Serio"]],
		["Vello Facial", "beard_style", 0, 5, ["Afeitado", "3 Dias", "Perilla", "Guerrero", "Bigote+Barba", "Hendido"]],
	])

	_add_section("CABELLO, PIEL Y MARCAS", "cabello_piel", [
		["Peinado", "hair_style", 0, 8, GENETICS.HAIR_NAMES],
		["Marcas / Pecas", "freckles", 0, 2, ["Ninguna", "Pecas", "Manchas"]],
		["Cicatriz Cara", "face_scar", 0, 3, ["Ninguna", "Mejilla", "Ojo", "Cruzada"]],
		["Cicatriz Cuerpo", "body_scar", 0, 2, ["Ninguna", "Pecho", "Brazo"]],
		["Tatuaje", "tattoo", 0, 3, ["Ninguno", "Tribal", "Bandas", "Runas"]],
	])
	_add_color_arrows("Tono de Piel", "skin_tone", GENETICS.SKIN_PALETTE, SKIN_NAMES)
	_add_color_arrows("Color Cabello", "hair_color", GENETICS.HAIR_PALETTE, HAIR_COLOR_NAMES)
	_add_color_arrows("Mechas Cabello", "hair_highlight", GENETICS.HAIR_PALETTE, HAIR_COLOR_NAMES)

	_add_category_header("VESTIMENTA (Ropa interior -> Max. 2 prendas)", "vestimenta", false)
	var cloth_grid := GridContainer.new()
	cloth_grid.columns = 3
	cloth_grid.add_theme_constant_override("h_separation", 6)
	cloth_grid.add_theme_constant_override("v_separation", 6)
	for item in GENETICS.CLOTH_ITEMS:
		var item_id: String = item["id"]
		var item_name: String = item["name"]
		var cb := Button.new()
		cb.text = item_name
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(cb, Color("#202736"), Color("#5f6d85"), 12)
		cb.pressed.connect(func():
			if not GENETICS.toggle_cloth_item(genetics, item_id):
				_status_label.text = "Regla de 2 prendas: maximo 2 o conflicto en la misma zona."
			else:
				_status_label.text = ""
				_rebuild_textures()
		)
		cloth_grid.add_child(cb)
		_cloth_buttons[item_id] = cb

	var clear_b := Button.new()
	clear_b.text = "Desvestir (0/2)"
	clear_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(clear_b, Color("#3a2429"), Color("#a15966"), 12)
	clear_b.pressed.connect(func():
		genetics["use_village_outfit"] = false
		genetics["equipped_clothes"] = []
		GENETICS.sync_legacy_cloth_slots(genetics)
		_status_label.text = ""
		_rebuild_textures()
	)
	cloth_grid.add_child(clear_b)
	_controls_box.add_child(cloth_grid)

	_refresh_toggle_highlights()


func _add_divider(parent: Control, col: Color = Color("#6c5536"), thickness: int = 2) -> void:
	var line := ColorRect.new()
	line.color = col
	line.custom_minimum_size = Vector2(0, thickness)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(line)


func _add_category_header(title: String, lock_key: String, is_first: bool = false) -> void:
	if not is_first:
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(0, 6)
		_controls_box.add_child(spacer)
		_add_divider(_controls_box, Color("#8c6d46"), 2)

	var hdr_box := PanelContainer.new()
	hdr_box.add_theme_stylebox_override("panel", _make_card_box(Color("#1e2431"), Color("#56462e"), 10, 4))
	_controls_box.add_child(hdr_box)

	var hb := HBoxContainer.new()
	hdr_box.add_child(hb)
	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color("#ffd166"))
	hb.add_child(lbl)

	var cb := CheckBox.new()
	cb.text = "Bloquear"
	cb.add_theme_font_size_override("font_size", 11)
	cb.add_theme_color_override("font_color", Color("#d3cbb8"))
	cb.toggled.connect(func(v): locks[lock_key] = v)
	hb.add_child(cb)


func _add_section(title: String, lock_key: String, fields: Array, is_first: bool = false) -> void:
	_add_category_header(title, lock_key, is_first)
	for f in fields:
		_add_arrow_selector(f[0], f[1], f[2], f[3], f[4])


func _format_field_value(key: String, val: int, min_v: int, labels: Array) -> String:
	var idx := val - min_v
	if idx >= 0 and idx < labels.size():
		return str(labels[idx])
	if key == "age":
		return "%d anos" % val
	if key == "personal_faith":
		return "%d%%" % val
	return str(val)


func _add_arrow_selector(title: String, key: String, min_v: int, max_v: int, labels: Array) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)

	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color("#d9d4c7"))
	hb.add_child(lbl)

	var prev_btn := Button.new()
	prev_btn.text = "<"
	prev_btn.custom_minimum_size = Vector2(30, 26)
	_style_btn(prev_btn, Color("#242c3b"), Color("#7c623d"), 12)
	hb.add_child(prev_btn)

	var val_panel := PanelContainer.new()
	val_panel.custom_minimum_size = Vector2(142, 26)
	val_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#10141c"), Color("#3e4759"), 6, 2))
	hb.add_child(val_panel)

	var val_lbl := Label.new()
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 12)
	val_lbl.add_theme_color_override("font_color", Color("#fff8e7"))
	val_panel.add_child(val_lbl)

	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(30, 26)
	_style_btn(next_btn, Color("#242c3b"), Color("#7c623d"), 12)
	hb.add_child(next_btn)

	var update_fn := func():
		var cur := int(genetics.get(key, min_v))
		val_lbl.text = _format_field_value(key, cur, min_v, labels)

	var step_fn := func(delta_step: int):
		var cur := int(genetics.get(key, min_v))
		var nxt := cur + delta_step
		var span := max_v - min_v + 1
		if nxt < min_v:
			nxt = max_v if span <= 12 else min_v
		elif nxt > max_v:
			nxt = min_v if span <= 12 else max_v
		genetics[key] = nxt
		update_fn.call()
		_rebuild_textures()

	prev_btn.pressed.connect(func(): step_fn.call(-1))
	next_btn.pressed.connect(func(): step_fn.call(1))

	_selector_updaters[key] = update_fn
	update_fn.call()
	_controls_box.add_child(hb)


func _add_color_arrows(title: String, key: String, palette: Array, color_names: Array) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)

	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color("#d9d4c7"))
	hb.add_child(lbl)

	var prev_btn := Button.new()
	prev_btn.text = "<"
	prev_btn.custom_minimum_size = Vector2(30, 26)
	_style_btn(prev_btn, Color("#242c3b"), Color("#7c623d"), 12)
	hb.add_child(prev_btn)

	var val_panel := PanelContainer.new()
	val_panel.custom_minimum_size = Vector2(142, 26)
	val_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#10141c"), Color("#3e4759"), 6, 2))
	hb.add_child(val_panel)

	var inner_hb := HBoxContainer.new()
	inner_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	inner_hb.add_theme_constant_override("separation", 6)
	val_panel.add_child(inner_hb)

	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(14, 14)
	inner_hb.add_child(swatch)

	var cname_lbl := Label.new()
	cname_lbl.add_theme_font_size_override("font_size", 12)
	cname_lbl.add_theme_color_override("font_color", Color("#fff8e7"))
	inner_hb.add_child(cname_lbl)

	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(30, 26)
	_style_btn(next_btn, Color("#242c3b"), Color("#7c623d"), 12)
	hb.add_child(next_btn)

	var update_fn := func():
		var col: Color = genetics.get(key, palette[0])
		swatch.color = col
		var idx := palette.find(col)
		if idx >= 0 and idx < color_names.size():
			cname_lbl.text = color_names[idx]
		else:
			cname_lbl.text = "Color #%d" % (maxi(0, idx) + 1)

	var step_fn := func(delta_step: int):
		var idx := palette.find(genetics.get(key, palette[0]))
		if idx < 0:
			idx = 0
		var next_idx := (idx + delta_step + palette.size()) % palette.size()
		genetics[key] = palette[next_idx]
		update_fn.call()
		_rebuild_textures()

	prev_btn.pressed.connect(func(): step_fn.call(-1))
	next_btn.pressed.connect(func(): step_fn.call(1))

	_selector_updaters[key] = update_fn
	update_fn.call()
	_controls_box.add_child(hb)


func _set_env(d: int) -> void:
	_env_depth = d
	match d:
		0: _water_bg.color = Color("#598c3a")
		1: _water_bg.color = Color("#6ab4bd")
		2: _water_bg.color = Color("#4692ac")
		3: _water_bg.color = Color("#265a82")
		4: _water_bg.color = Color("#163854")
	_refresh_toggle_highlights()


func _set_preview_entity(mk: String) -> void:
	_preview_entity = mk
	match mk:
		"pig":  _sprite_preview.texture = TEX_PIG
		"wolf": _sprite_preview.texture = TEX_WOLF
		"deer": _sprite_preview.texture = TEX_DEER
		"bird": _sprite_preview.texture = TEX_BIRD
		_:      _rebuild_textures()
	_refresh_toggle_highlights()


func _refresh_toggle_highlights() -> void:
	for i in range(_env_btns.size()):
		_env_btns[i].modulate = Color("#ffd166") if i == _env_depth else Color.WHITE
	for i in range(_dir_btns.size()):
		_dir_btns[i].modulate = Color("#90e0ef") if i == _facing_col else Color.WHITE
	var mobs := ["pj", "pig", "wolf", "deer", "bird"]
	for i in range(mini(_mob_btns.size(), mobs.size())):
		_mob_btns[i].modulate = Color("#95d5b2") if mobs[i] == _preview_entity else Color.WHITE


func _sync_all_selectors() -> void:
	for k in _selector_updaters.keys():
		(_selector_updaters[k] as Callable).call()


func _on_randomize_pressed() -> void:
	genetics = GENETICS.randomize_with_locks(genetics, locks)
	_sync_all_selectors()
	_rebuild_textures()


func _rebuild_textures() -> void:
	_last_portrait_img = COMPOSER.render_portrait_64(genetics)
	_last_sheet_img = COMPOSER.render_world_sprite_sheet(genetics)
	_portrait_rect.texture = ImageTexture.create_from_image(_last_portrait_img)
	if _preview_entity == "pj":
		_sprite_preview.texture = ImageTexture.create_from_image(_last_sheet_img)

	_sync_all_selectors()

	var eq: Array = genetics.get("equipped_clothes", [])
	for item_id in _cloth_buttons.keys():
		var b: Button = _cloth_buttons[item_id]
		var active := eq.has(item_id)
		b.modulate = Color("#ffd166") if active else Color.WHITE

	if _sex_btns.size() == 2:
		var is_f := int(genetics.get("sex", 0)) == 1
		_sex_btns[0].modulate = Color.WHITE if is_f else Color("#8ecae6")
		_sex_btns[1].modulate = Color("#ffb3c6") if is_f else Color.WHITE

	var equipped := GENETICS.get_equipped_summary(genetics)
	_cloth_label.text = "%s  •  %d a.  •  Fe %d%%  •  %s\n%s\nVestimenta (%d/2): %s" % [
		str(genetics.get("char_name", "Viajero")),
		int(genetics.get("age", 24)),
		int(genetics.get("personal_faith", 55)),
		str(genetics.get("profession", "Labrador")),
		str(genetics.get("background", "")),
		eq.size(),
		", ".join(equipped),
	]


func _on_export_png() -> void:
	var dir_path := ProjectSettings.globalize_path("res://assets/exports")
	DirAccess.make_dir_recursive_absolute(dir_path)
	var stamp := str(Time.get_unix_time_from_system())
	var p_path := dir_path.path_join("portrait_64_%s.png" % stamp)
	var s_path := dir_path.path_join("spritesheet_hd_4dir_%s.png" % stamp)
	_last_portrait_img.save_png(p_path)
	_last_sheet_img.save_png(s_path)
	_status_label.text = "PNG guardado en assets/exports/"


func _on_export_json() -> void:
	var dir_path := ProjectSettings.globalize_path("res://assets/exports")
	DirAccess.make_dir_recursive_absolute(dir_path)
	var j_path := dir_path.path_join("genetics_%s.json" % str(Time.get_unix_time_from_system()))
	var f := FileAccess.open(j_path, FileAccess.WRITE)
	if f:
		f.store_string(GENETICS.to_json_string(genetics))
		f.close()
	_status_label.text = "JSON guardado en assets/exports/"
