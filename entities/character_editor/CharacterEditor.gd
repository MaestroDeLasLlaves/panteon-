extends Control
## Estudio 3D de Creacion de Personaje (modelos Quaternius cel-shaded con animaciones,
## paleta personalizable en tiempo real, visor de fauna 3D y guardado para partida).

const GENETICS := preload("res://entities/character_editor/CharacterGenetics.gd")
const QUAT := preload("res://world/QuaterniusCatalog.gd")

const SKIN_NAMES := ["Claro", "Melocoton", "Bronceado", "Canela", "Oscuro", "Oliva"]
const HAIR_COLOR_NAMES := ["Castano", "Negro", "Pelirrojo", "Rubio", "Plata", "Indigo"]
const EYE_COLOR_NAMES := ["Avellana", "Ambar", "Esmeralda", "Zafiro", "Celeste", "Amatista"]
const CLOTH_COLOR_NAMES := ["Cuero", "Marfil", "Bosque", "Arena", "Zafiro", "Carmesi"]

var genetics: Dictionary = GENETICS.create_default()
var locks: Dictionary = {
	"identidad": false,
	"cuerpo": false,
	"cabello_piel": false,
	"vestimenta": false,
}

var _env_depth: int = 0 # 0=Tierra, 1=Orilla, 2=Agua
var _preview_entity: String = "pj" # pj, Cerdo, Lobo, Ciervo, Ave, Slime, Golem
var _anim_mode: String = "Idle"
var _target_yaw: float = 0.0
var _auto_spin: bool = true

var _viewport: SubViewport
var _stage_root: Node3D
var _model_holder: Node3D
var _pedestal_mat: StandardMaterial3D
var _model_inst: Node3D
var _anim_player: AnimationPlayer

var _name_input: LineEdit
var _model_lbl: Label
var _status_label: Label
var _cloth_label: Label
var _controls_box: VBoxContainer
var _selector_updaters: Dictionary = {}
var _sex_btns: Array[Button] = []
var _env_btns: Array[Button] = []
var _dir_btns: Array[Button] = []
var _anim_btns: Array[Button] = []
var _mob_btns: Array[Button] = []


func _ready() -> void:
	# Cargar apariencia actual de WorldState si existe
	var pa := WorldState.player_appearance
	if not pa.is_empty():
		genetics["model_id"] = str(pa.get("model_id", "Adventurer"))
		genetics["sex"] = int(pa.get("sex", 0))
		genetics["skin_tone"] = pa.get("skin_tone", genetics["skin_tone"])
		genetics["hair_color"] = pa.get("hair_color", genetics["hair_color"])
		genetics["cloth_color_a"] = pa.get("cloth_color_a", genetics["cloth_color_a"])
		genetics["cloth_color_b"] = pa.get("cloth_color_b", genetics["cloth_color_b"])
		genetics["left_eye_color"] = pa.get("left_eye_color", genetics["left_eye_color"])
		genetics["char_name"] = str(pa.get("char_name", NetworkManager.local_name))

	_build_ui()
	_rebuild_preview_3d()


func _process(delta: float) -> void:
	if _model_holder:
		if _auto_spin:
			_target_yaw += delta * 0.55
		_model_holder.rotation.y = lerp_angle(_model_holder.rotation.y, _target_yaw, clampf(delta * 8.0, 0.0, 1.0))


func _make_card_box(bg_col: Color = Color("#161b24"), border_col: Color = Color("#8c6d46"), pad_h: int = 12, pad_v: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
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

	# PANEL IZQUIERDO: ESTUDIO 3D EN VIVO
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(430, 0)
	left_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#151a23"), Color("#9a7848"), 14, 14))
	root_hbox.add_child(left_panel)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_vb)

	var title := Label.new()
	title.text = "ESTUDIO 3D DE PERSONAJE"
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
			var pool := GENETICS.MODEL_IDS_F if s_val == 1 else GENETICS.MODEL_IDS_M
			if not pool.has(str(genetics.get("model_id", ""))):
				genetics["model_id"] = pool[0]
			_sync_all_selectors()
			_rebuild_preview_3d()
		)
		sex_hb.add_child(sb)
		_sex_btns.append(sb)

	# Visor 3D en SubViewport propio
	var stage_panel := PanelContainer.new()
	stage_panel.custom_minimum_size = Vector2(0, 260)
	stage_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#0c1119"), Color("#5f6c82"), 4, 4))
	left_vb.add_child(stage_panel)

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_panel.add_child(svc)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_2X
	svc.add_child(_viewport)
	_build_3d_stage()

	# Controles de Suelo, Orientacion y Animacion
	var env_hb := HBoxContainer.new()
	env_hb.add_theme_constant_override("separation", 4)
	left_vb.add_child(env_hb)
	for pair in [["Pradera", 0], ["Orilla", 1], ["Agua", 2]]:
		var b := Button.new()
		b.text = pair[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(b, Color("#202736"), Color("#59667d"), 11)
		var d: int = pair[1]
		b.pressed.connect(func(): _set_env(d))
		env_hb.add_child(b)
		_env_btns.append(b)

	var dir_hb := HBoxContainer.new()
	dir_hb.add_theme_constant_override("separation", 4)
	left_vb.add_child(dir_hb)
	for pair in [["Girar", -1.0], ["Frente", 0.0], ["Espalda", PI], ["Perfil", PI * 0.5]]:
		var b := Button.new()
		b.text = pair[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(b, Color("#202736"), Color("#59667d"), 11)
		var ang: float = pair[1]
		b.pressed.connect(func():
			if ang < 0.0:
				_auto_spin = not _auto_spin
			else:
				_auto_spin = false
				_target_yaw = ang
			_refresh_toggle_highlights()
		)
		dir_hb.add_child(b)
		_dir_btns.append(b)

	var anim_hb := HBoxContainer.new()
	anim_hb.add_theme_constant_override("separation", 4)
	left_vb.add_child(anim_hb)
	for an in ["Idle", "Walk", "Run", "Attack"]:
		var b := Button.new()
		b.text = an
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(b, Color("#202736"), Color("#59667d"), 11)
		var mode: String = an
		b.pressed.connect(func():
			_anim_mode = mode
			_play_preview_anim()
			_refresh_toggle_highlights()
		)
		anim_hb.add_child(b)
		_anim_btns.append(b)

	var mob_hb := HBoxContainer.new()
	mob_hb.add_theme_constant_override("separation", 4)
	left_vb.add_child(mob_hb)
	for pair in [["PJ", "pj"], ["Cerdo", "Cerdo"], ["Lobo", "Lobo"], ["Ciervo", "Ciervo"], ["Ave", "Ave"], ["Slime", "Slime"], ["Golem", "Golem"]]:
		var b := Button.new()
		b.text = pair[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(b, Color("#202736"), Color("#59667d"), 10)
		var mk: String = pair[1]
		b.pressed.connect(func():
			_preview_entity = mk
			_rebuild_preview_3d()
		)
		mob_hb.add_child(b)
		_mob_btns.append(b)

	var bio_panel := PanelContainer.new()
	bio_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#11151d"), Color("#3e485c"), 10, 6))
	left_vb.add_child(bio_panel)

	_cloth_label = Label.new()
	_cloth_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cloth_label.add_theme_font_size_override("font_size", 11)
	_cloth_label.add_theme_color_override("font_color", Color("#e5dfd3"))
	bio_panel.add_child(_cloth_label)

	var apply_btn := Button.new()
	apply_btn.text = "GUARDAR Y USAR EN PARTIDA"
	_style_btn(apply_btn, Color("#2d5a3b"), Color("#74c69d"), 13)
	apply_btn.pressed.connect(_on_apply_to_game)
	left_vb.add_child(apply_btn)

	var actions_hb := HBoxContainer.new()
	actions_hb.add_theme_constant_override("separation", 8)
	left_vb.add_child(actions_hb)

	var gen_btn := Button.new()
	gen_btn.text = "Aleatorio"
	gen_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(gen_btn, Color("#3a4d2c"), Color("#89b45e"), 12)
	gen_btn.pressed.connect(_on_randomize_pressed)
	actions_hb.add_child(gen_btn)

	var json_btn := Button.new()
	json_btn.text = "Exportar JSON"
	json_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(json_btn, Color("#253348"), Color("#6d94c9"), 12)
	json_btn.pressed.connect(_on_export_json)
	actions_hb.add_child(json_btn)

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

	# PANEL DERECHO: ARQUETIPO 3D + PALETA + IDENTIDAD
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

	# Selector de Arquetipo 3D Quaternius
	_add_category_header("MODELO Y CLASE 3D (Quaternius Zelda Style)", "vestimenta", true)
	var name_hb := HBoxContainer.new()
	name_hb.add_theme_constant_override("separation", 8)
	var nl := Label.new()
	nl.text = "Nombre del Heroe"
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.add_theme_font_size_override("font_size", 12)
	nl.add_theme_color_override("font_color", Color("#d9d4c7"))
	name_hb.add_child(nl)
	_name_input = LineEdit.new()
	_name_input.custom_minimum_size = Vector2(210, 28)
	_name_input.text = str(genetics.get("char_name", "Viajero"))
	_name_input.text_changed.connect(func(t: String):
		genetics["char_name"] = t
		_update_bio_label()
	)
	name_hb.add_child(_name_input)
	_controls_box.add_child(name_hb)

	_add_model_selector()

	_add_category_header("COLORES DEL PERSONAJE 3D", "cabello_piel", false)
	_add_color_arrows("Tono de Piel", "skin_tone", GENETICS.SKIN_PALETTE, SKIN_NAMES)
	_add_color_arrows("Color Cabello", "hair_color", GENETICS.HAIR_PALETTE, HAIR_COLOR_NAMES)
	_add_color_arrows("Color Ojos", "left_eye_color", GENETICS.EYE_PALETTE, EYE_COLOR_NAMES)
	_add_color_arrows("Atuendo Principal", "cloth_color_a", GENETICS.CLOTH_PALETTE, CLOTH_COLOR_NAMES)
	_add_color_arrows("Atuendo Secundario", "cloth_color_b", GENETICS.CLOTH_PALETTE, CLOTH_COLOR_NAMES)

	_add_section("IDENTIDAD Y RASGOS", "identidad", [
		["Edad", "age", 18, 72, []],
		["Fe Personal", "personal_faith", 0, 100, []],
		["Aldea de Origen", "village", 0, 4, GENETICS.VILLAGE_NAMES],
	], false)

	_add_section("ATRIBUTOS DE COMPLEXION", "cuerpo", [
		["Complexion General", "body_type", 0, 4, ["Seco", "Normal", "Atletico", "Robusto", "Voluminoso"]],
		["Brazos", "arm_build", 0, 2, ["Finos", "Normales", "Musculosos"]],
		["Piernas", "leg_build", 0, 2, ["Finas", "Normales", "Robustas"]],
	], false)

	_refresh_toggle_highlights()


func _build_3d_stage() -> void:
	_stage_root = Node3D.new()
	_viewport.add_child(_stage_root)

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#2f74c0")
	sky_mat.sky_horizon_color = Color("#9fd4ff")
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#5b7aa1")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	_stage_root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	sun.light_color = Color("#fff2d4")
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	_stage_root.add_child(sun)

	var cam := Camera3D.new()
	cam.fov = 36.0
	_stage_root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.45, 3.1), Vector3(0.0, 0.72, 0.0), Vector3.UP)

	_pedestal_mat = StandardMaterial3D.new()
	_pedestal_mat.albedo_color = Color("#4a8b3f")
	_pedestal_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	_pedestal_mat.roughness = 0.92
	var ped := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.15
	cyl.bottom_radius = 1.25
	cyl.height = 0.22
	ped.mesh = cyl
	ped.material_override = _pedestal_mat
	ped.position = Vector3(0.0, -0.11, 0.0)
	_stage_root.add_child(ped)

	_model_holder = Node3D.new()
	_stage_root.add_child(_model_holder)


func _rebuild_preview_3d() -> void:
	if _model_holder == null:
		return
	for ch in _model_holder.get_children():
		ch.queue_free()

	if _preview_entity == "pj":
		var mid := str(genetics.get("model_id", "Adventurer"))
		_model_inst = QUAT.spawn_character(mid, genetics)
		QUAT.attach_equipment(_model_inst, mid, "sword", true)
	else:
		_model_inst = QUAT.spawn_mob(_preview_entity)
	_model_holder.add_child(_model_inst)
	_anim_player = QUAT.find_animation_player(_model_inst)
	_play_preview_anim()
	_sync_all_selectors()
	_update_bio_label()
	_refresh_toggle_highlights()


func _play_preview_anim() -> void:
	if _anim_player == null:
		return
	match _anim_mode:
		"Walk":
			QUAT.play_anim(_anim_player, ["Walk"], 1.0, true)
		"Run":
			QUAT.play_anim(_anim_player, ["Run", "Gallop", "Run_Weapon", "Walk"], 1.0, true)
		"Attack":
			QUAT.play_anim(_anim_player, ["Sword_Slash", "Sword_Attack", "Dagger_Attack", "Staff_Attack", "Attack", "Punch", "Bite_Front", "Bow_Shoot", "Jump"], 1.0, true)
		_:
			QUAT.play_anim(_anim_player, ["Idle", "Idle_Neutral"], 1.0, true)


func _add_model_selector() -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)

	var lbl := Label.new()
	lbl.text = "Arquetipo 3D"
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
	val_panel.custom_minimum_size = Vector2(156, 26)
	val_panel.add_theme_stylebox_override("panel", _make_card_box(Color("#10141c"), Color("#3e4759"), 6, 2))
	hb.add_child(val_panel)

	_model_lbl = Label.new()
	_model_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_model_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_model_lbl.add_theme_font_size_override("font_size", 12)
	_model_lbl.add_theme_color_override("font_color", Color("#ffd166"))
	val_panel.add_child(_model_lbl)

	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(30, 26)
	_style_btn(next_btn, Color("#242c3b"), Color("#7c623d"), 12)
	hb.add_child(next_btn)

	var all_keys: Array = QUAT.CHARACTER_MODELS.keys()
	var update_fn := func():
		var cur_id := str(genetics.get("model_id", "Adventurer"))
		var cfg: Dictionary = QUAT.CHARACTER_MODELS.get(cur_id, {})
		_model_lbl.text = str(cfg.get("label", cur_id))

	var step_fn := func(delta_step: int):
		var cur_id := str(genetics.get("model_id", "Adventurer"))
		var idx := all_keys.find(cur_id)
		if idx < 0:
			idx = 0
		var next_id := str(all_keys[(idx + delta_step + all_keys.size()) % all_keys.size()])
		genetics["model_id"] = next_id
		genetics["sex"] = int(QUAT.CHARACTER_MODELS[next_id].get("sex", 0))
		_preview_entity = "pj"
		_rebuild_preview_3d()

	prev_btn.pressed.connect(func(): step_fn.call(-1))
	next_btn.pressed.connect(func(): step_fn.call(1))

	_selector_updaters["model_id"] = update_fn
	update_fn.call()
	_controls_box.add_child(hb)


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
	val_panel.custom_minimum_size = Vector2(156, 26)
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
		_update_bio_label()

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
	val_panel.custom_minimum_size = Vector2(156, 26)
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
		if _preview_entity == "pj" and _model_inst:
			QUAT.apply_character_palette(_model_inst, genetics)

	prev_btn.pressed.connect(func(): step_fn.call(-1))
	next_btn.pressed.connect(func(): step_fn.call(1))

	_selector_updaters[key] = update_fn
	update_fn.call()
	_controls_box.add_child(hb)


func _set_env(d: int) -> void:
	_env_depth = d
	if _pedestal_mat:
		match d:
			0: _pedestal_mat.albedo_color = Color("#4a8b3f")
			1: _pedestal_mat.albedo_color = Color("#c49e5c")
			2: _pedestal_mat.albedo_color = Color("#1e7aa8")
	_refresh_toggle_highlights()


func _refresh_toggle_highlights() -> void:
	for i in range(_env_btns.size()):
		_env_btns[i].modulate = Color("#ffd166") if i == _env_depth else Color.WHITE
	if _dir_btns.size() > 0:
		_dir_btns[0].modulate = Color("#90e0ef") if _auto_spin else Color.WHITE
	for i in range(_anim_btns.size()):
		_anim_btns[i].modulate = Color("#ffd166") if _anim_btns[i].text == _anim_mode else Color.WHITE
	var mobs := ["pj", "Cerdo", "Lobo", "Ciervo", "Ave", "Slime", "Golem"]
	for i in range(mini(_mob_btns.size(), mobs.size())):
		_mob_btns[i].modulate = Color("#95d5b2") if mobs[i] == _preview_entity else Color.WHITE
	if _sex_btns.size() == 2:
		var is_f := int(genetics.get("sex", 0)) == 1
		_sex_btns[0].modulate = Color.WHITE if is_f else Color("#8ecae6")
		_sex_btns[1].modulate = Color("#ffb3c6") if is_f else Color.WHITE


func _sync_all_selectors() -> void:
	for k in _selector_updaters.keys():
		(_selector_updaters[k] as Callable).call()


func _update_bio_label() -> void:
	var mid := str(genetics.get("model_id", "Adventurer"))
	var m_lbl := str(QUAT.CHARACTER_MODELS.get(mid, {}).get("label", mid))
	_cloth_label.text = "%s  •  Clase 3D: %s  •  %d a.  •  Fe %d%%\n%s" % [
		str(genetics.get("char_name", "Viajero")),
		m_lbl,
		int(genetics.get("age", 24)),
		int(genetics.get("personal_faith", 55)),
		str(genetics.get("background", "")),
	]


func _on_randomize_pressed() -> void:
	genetics = GENETICS.randomize_with_locks(genetics, locks)
	if _name_input:
		_name_input.text = str(genetics.get("char_name", "Viajero"))
	_preview_entity = "pj"
	_rebuild_preview_3d()


func _on_apply_to_game() -> void:
	var chosen_name := str(genetics.get("char_name", "Viajero")).strip_edges()
	if chosen_name == "":
		chosen_name = "Viajero"
	WorldState.player_appearance = {
		"model_id": str(genetics.get("model_id", "Adventurer")),
		"sex": int(genetics.get("sex", 0)),
		"skin_tone": genetics.get("skin_tone", Color("#f2c29b")),
		"hair_color": genetics.get("hair_color", Color("#6e482e")),
		"cloth_color_a": genetics.get("cloth_color_a", Color("#3b8256")),
		"cloth_color_b": genetics.get("cloth_color_b", Color("#7c5438")),
		"left_eye_color": genetics.get("left_eye_color", Color("#2b2426")),
		"char_name": chosen_name,
	}
	NetworkManager.local_name = chosen_name
	_status_label.text = "Guardado: %s (%s). Listo para entrar a la partida." % [chosen_name, str(QUAT.CHARACTER_MODELS.get(WorldState.player_appearance["model_id"], {}).get("label", "Heroe"))]


func _on_export_json() -> void:
	var dir_path := ProjectSettings.globalize_path("res://assets/exports")
	DirAccess.make_dir_recursive_absolute(dir_path)
	var j_path := dir_path.path_join("genetics_%s.json" % str(Time.get_unix_time_from_system()))
	var f := FileAccess.open(j_path, FileAccess.WRITE)
	if f:
		f.store_string(GENETICS.to_json_string(genetics))
		f.close()
	_status_label.text = "JSON guardado en assets/exports/"
