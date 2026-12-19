class_name CharacterModel
extends Node3D
## Personaje modular (Char_Male / Char_Female, un solo esqueleto): aplica un perfil (cuerpo, cara,
## piel, pelo, ropa y marcas) sobre el modelo. Sirve para el jugador y para los NPC.

const PATHS := {"Male": "res://assets/models/Char_Male.glb", "Female": "res://assets/models/Char_Female.glb"}
const PROFILE_PATH := "user://character_profile.json"
const SKIN_SHADER := "res://scripts/characters/skin.gdshader"
## Tono con el que se pintó la textura de piel de cada sexo.
const SKIN_BASE := {"Male": Color(0.78, 0.565, 0.45), "Female": Color(0.80, 0.59, 0.48)}
const HEIGHT := {"Male": 1.0, "Female": 0.94}

const BODY_PARTS := [
	["Shoulders", "Hombros y deltoides"], ["Back_Width", "Anchura de espalda"], ["Chest_Size", "Volumen de pecho"],
	["Abdomen_Size", "Abdomen"], ["Waist", "Cintura"], ["Belly", "Barriga"], ["Hips", "Anchura de cadera"],
	["Glutes_Size", "Glúteos"], ["Arms", "Grosor de brazos"], ["Thighs", "Muslos"], ["Calves", "Gemelos"],
	["Legs_Thickness", "Grosor de piernas"], ["Neck", "Cuello"]]
## Nombres antiguos de perfiles guardados -> ShapeKey actual.
const MORPH_ALIASES := {"Bust": "Chest_Size", "Glutes": "Glutes_Size"}
const BUILDS := [["Body_Slim", "Delgado"], ["Body_Muscular", "Musculado"], ["Body_Heavy", "Robusto"], ["Female_Fit", "Tonificada"]]
const FACE_PARTS := [
	["Skull_Width", "Anchura del cráneo"], ["Forehead", "Frente"], ["Cheekbones", "Pómulos"],
	["Jaw_Width", "Anchura de mandíbula"], ["Jaw_Angle", "Ángulo de mandíbula"], ["Chin", "Mentón"],
	["Eyes_Open", "Apertura de ojos"], ["Eyes_Distance", "Separación de ojos"], ["Eye_Depth", "Profundidad de ojos"],
	["Lid_Tilt", "Inclinación de ojos"], ["Brow_Thick", "Grosor de cejas"], ["Brow_Arch", "Arco de cejas"],
	["Brow_Height", "Altura de cejas"], ["Brow_Tilt", "Inclinación de cejas"],
	["Nose_Bridge", "Puente de la nariz"], ["Nose_Tip", "Punta de la nariz"], ["Nose_Width", "Anchura de fosas"],
	["Nose_Length", "Longitud de nariz"], ["Lip_Upper", "Labio superior"], ["Lip_Lower", "Labio inferior"],
	["Lips_Full", "Volumen de labios"], ["Mouth_Corners", "Comisuras"], ["Mouth_Width", "Anchura de boca"],
	["Ear_Size", "Tamaño de orejas"], ["Ear_Out", "Separación de orejas"], ["Ear_Lobe", "Lóbulos"]]
## Primer rasgo de cada grupo -> título que lo encabeza en el editor.
const FACE_GROUPS := {"Skull_Width": "Cráneo y mandíbula", "Eyes_Open": "Ojos", "Brow_Thick": "Cejas", "Nose_Bridge": "Nariz", "Lip_Upper": "Boca", "Ear_Size": "Orejas"}
const HAIR_STYLES := [["none", "Sin pelo"], ["shaved", "Rapado"], ["fade", "Degradado policial"], ["textured", "Corto texturizado"],
	["part", "Raya al lado"], ["curly", "Rizado"], ["bob", "Media melena"], ["bob_long", "Melena larga"], ["ponytail", "Coleta alta"], ["bun", "Moño reglamentario"]]
const BEARDS := [["none", "Sin barba"], ["stubble", "Barba de 3 días"], ["full", "Barba completa"], ["goatee", "Perilla"], ["mustache", "Bigote"]]
const OVERLAYS := [["freckles", "Pecas y manchas"], ["moles", "Lunares"], ["wrinkles", "Arrugas de expresión"], ["scar_cheek", "Cicatriz en la mejilla"], ["scar_brow", "Cicatriz en la ceja"],
	["tattoo_arms", "Tatuaje en los brazos"], ["tattoo_neck", "Tatuaje en el cuello"], ["tattoo_torso", "Tatuaje en el torso"], ["tattoo_legs", "Tatuaje en las piernas"]]
const TOPS := [["tee", "Camiseta"], ["shirt", "Camisa"], ["hoodie", "Sudadera"], ["jacket", "Cazadora"], ["dress", "Vestido"]]
const BOTTOMS := [["jeans", "Vaqueros"], ["chinos", "Chinos"], ["shorts", "Pantalón corto"], ["skirt", "Falda"]]
const SHOES := [["boots", "Botas y zapatos"], ["sneakers", "Zapatillas"]]
const PATTERNS := [["plain", "Liso"], ["stripes", "Rayas"], ["checks", "Cuadros"], ["heather", "Jaspeado"], ["camo", "Camuflaje"]]
const SKIN_TONES := ["#F5D3BC", "#EBBB9C", "#D9A07E", "#C68863", "#AE7049", "#8E5636", "#6E3F28", "#4C2B1D"]
const HAIR_COLORS := ["#120E0C", "#2B1D13", "#4A2F1C", "#7A4A26", "#A8743C", "#D9B470", "#8C2F1B", "#8D8A86", "#E8E4DC", "#2E4A8C"]
const EYE_COLORS := ["#3B2416", "#5A3A22", "#8A6A2E", "#4E7A3A", "#3E78A8", "#7FA8C9", "#6E7680"]
const CLOTH_COLORS := ["#7A2F2A", "#2F3C55", "#1E2026", "#5C6B4A", "#B9B4A8", "#2E6B77", "#8A5A2E", "#6B3F6E", "#D8D8D8", "#C8952F"]

## Recoloreado del uniforme de la Guardia Civil (el CNP viene así en el modelo).
const GC_COLORS := {
	"MAT_Pants": "#1E3626", "MAT_Pants_Pocket": "#172A1D", "MAT_Shirt": "#46704A", "MAT_Shirt_Trim": "#2F4F34",
	"MAT_Stripe": "#C4D600", "MAT_Cap": "#0F3D24", "MAT_Cap_Trim": "#0A2818", "MAT_Vest_Antibalas": "#1E2D20"}

static var _anim_lib: AnimationLibrary

var profile: Dictionary
var outfit := "uniform"  # uniform | civil | swim
var corp := 0
var strip_hidden := false  # NPC: descarta las piezas que no usa
var body: Node3D
var anim: AnimationPlayer
var skeleton: Skeleton3D
var vest_on := false
var _meshes := {}


static func create(p: Dictionary, outfit_name: String, corp_id: int = 0, npc := false) -> CharacterModel:
	var c := CharacterModel.new()
	c.strip_hidden = npc
	c.apply(p, outfit_name, corp_id)
	return c


## Civil aleatorio acorde con la ficha de la persona (NPC de avisos y tráfico).
static func npc(person: Dictionary) -> CharacterModel:
	var sex := ""
	if person.has("sex"):
		sex = "Female" if person.sex == "F" else "Male"
	return create(random_profile(sex), "civil", 0, true)


static func default_profile(sex: String = "Male") -> Dictionary:
	return {
		"sex": sex, "height": HEIGHT[sex], "morphs": {},
		"outfit": "uniform", "skin": "#D9A07E", "eyes": "#5A3A22", "hair": "fade" if sex == "Male" else "ponytail",
		"hair_color": "#2B1D13", "beard": "none", "overlays": {}, "cap": true,
		"top": "tee", "top_color": "#7A2F2A", "pants_color": "#2F3C55", "shoes_color": "#4A3424",
		"bottom": "jeans", "shoe": "boots", "pattern": "plain", "wear": 0.0, "iris": 0.0}


static func random_profile(sex: String = "") -> Dictionary:
	if sex == "":
		sex = "Male" if randf() < 0.55 else "Female"
	var p := default_profile(sex)
	p.height = float(HEIGHT[sex]) * randf_range(0.95, 1.05)
	var m := {}
	for f in FACE_PARTS:
		m[f[0]] = clampf(snappedf(randfn(0.0, 0.3), 0.01), -0.8, 0.8)
	for b in BODY_PARTS:
		m[b[0]] = clampf(snappedf(randfn(0.0, 0.25), 0.01), -0.7, 0.7)
	var builds := ["Body_Slim", "Body_Muscular", "Body_Heavy", ""]
	var build: String = builds[randi() % builds.size()]
	if build != "":
		m[build] = snappedf(randf_range(0.2, 0.8), 0.01)
	p.morphs = m
	p.skin = SKIN_TONES[randi() % 6]
	p.eyes = EYE_COLORS[randi() % EYE_COLORS.size()]
	p.hair_color = HAIR_COLORS[randi() % 6]
	var styles: Array = ["none", "shaved", "fade", "textured", "part", "curly"] if sex == "Male" else ["part", "curly", "bob", "bob_long", "ponytail", "bun"]
	p.hair = styles[randi() % styles.size()]
	if sex == "Male" and randf() < 0.55:
		p.beard = BEARDS[1 + randi() % (BEARDS.size() - 1)][0]
	p.overlays = {"freckles": randf() < 0.15, "moles": randf() < 0.3, "wrinkles": randf() < 0.3, "scar_cheek": randf() < 0.05,
		"tattoo_arms": randf() < 0.15, "tattoo_neck": randf() < 0.05, "tattoo_legs": randf() < 0.1}
	var female := sex == "Female"
	p.top = TOPS[randi() % (TOPS.size() if female else TOPS.size() - 1)][0]
	p.bottom = BOTTOMS[randi() % (BOTTOMS.size() if female else BOTTOMS.size() - 1)][0]
	p.shoe = SHOES[randi() % SHOES.size()][0]
	p.pattern = PATTERNS[randi() % PATTERNS.size()][0] if randf() < 0.35 else "plain"
	p.wear = [0.0, 0.0, 0.3, 0.7][randi() % 4]
	p.iris = snappedf(randf_range(-0.4, 0.4), 0.1)
	p.top_color = CLOTH_COLORS[randi() % CLOTH_COLORS.size()]
	p.pants_color = ["#2F3C55", "#1E2026", "#5C6B4A", "#B9B4A8", "#3A4A66"][randi() % 5]
	p.shoes_color = ["#4A3424", "#1E2026", "#D8D8D8"][randi() % 3]
	p.cap = false
	return p


static func load_profile() -> Dictionary:
	var p := default_profile()
	if FileAccess.file_exists(PROFILE_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
		if data is Dictionary:
			if data.get("sex", "Male") == "Female":
				p = default_profile("Female")
			p.merge(data, true)
	return p


static func save_profile(p: Dictionary) -> bool:
	var f := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(p, "  "))
	return true


## Aplica el perfil. Devuelve true si se ha cambiado el modelo (hay que volver a enganchar armas, etc.).
func apply(p: Dictionary, outfit_name: String = "", corp_id: int = -1) -> bool:
	var rebuilt := body == null or String(p.sex) != String(profile.get("sex", ""))
	profile = p.duplicate(true)
	var morphs: Dictionary = profile.get("morphs", {})
	for old in MORPH_ALIASES:
		if morphs.has(old) and not morphs.has(MORPH_ALIASES[old]):
			morphs[MORPH_ALIASES[old]] = morphs[old]
	if outfit_name != "":
		outfit = outfit_name
	if corp_id >= 0:
		corp = corp_id
	if rebuilt:
		_build()
	body.scale = Vector3.ONE * float(profile.height)
	_apply_morphs()
	_apply_materials()
	_apply_visibility()
	return rebuilt


func set_vest(on: bool) -> void:
	vest_on = on
	_apply_visibility()


func set_part(part: String, on: bool) -> void:
	if _meshes.has(part):
		(_meshes[part] as MeshInstance3D).visible = on


func _build() -> void:
	if body != null:
		remove_child(body)
		body.queue_free()
	body = (load(PATHS[profile.sex]) as PackedScene).instantiate() as Node3D
	add_child(body)
	_meshes = {}
	for n in body.find_children("*", "MeshInstance3D", true, false):
		_meshes[String(n.name)] = n
	skeleton = body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var found := body.find_children("*", "AnimationPlayer", true, false)
	if found.size() > 0:
		anim = found[0] as AnimationPlayer
	else:
		# la mujer comparte esqueleto: reutiliza las animaciones del modelo masculino
		anim = AnimationPlayer.new()
		body.add_child(anim)
		anim.add_animation_library("", _animations())


static func _animations() -> AnimationLibrary:
	if _anim_lib == null:
		var src := (load(PATHS.Male) as PackedScene).instantiate()
		var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		_anim_lib = ap.get_animation_library("")
		src.free()
	return _anim_lib


func _apply_morphs() -> void:
	var m: Dictionary = profile.get("morphs", {})
	for mi: MeshInstance3D in _meshes.values():
		var mesh := mi.mesh as ArrayMesh
		for i in mi.get_blend_shape_count():
			mi.set_blend_shape_value(i, float(m.get(String(mesh.get_blend_shape_name(i)), 0.0)))


func _apply_materials() -> void:
	var colors := {}
	if corp == 1:
		for k in GC_COLORS:
			colors[k] = Color(GC_COLORS[k])
	var hair := Color(profile.hair_color)
	var hairs := {"MAT_Hair": hair, "MAT_HairBase": hair, "MAT_Beard": hair, "MAT_Brow": hair.darkened(0.08), "MAT_Lash": Color("#0d0907")}
	colors["MAT_Civ_Top"] = Color(profile.top_color)
	colors["MAT_Civ_Pants"] = Color(profile.pants_color)
	colors["MAT_Boots_Civ"] = Color(profile.shoes_color)

	var skin := _skin_material()
	for mi: MeshInstance3D in _meshes.values():
		for s in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if base == null:
				continue
			var key := base.resource_name
			if key.begins_with("MAT_Skin"):
				mi.set_surface_override_material(s, skin)
			elif hairs.has(key):
				mi.set_surface_override_material(s, MaterialLibrary.hair_material(key, hairs[key]))
			elif key == "MAT_Eye":
				mi.set_surface_override_material(s, MaterialLibrary.eye_material(Color(profile.eyes), float(profile.get("iris", 0.0))))
			else:
				var civil := key.begins_with("MAT_Civ") or key == "MAT_Boots_Civ"
				var kind := "twill" if key == "MAT_Civ_Pants" and profile.get("bottom", "jeans") != "jeans" else ""
				var pattern := String(profile.get("pattern", "plain")) if key == "MAT_Civ_Top" else "plain"
				mi.set_surface_override_material(s, MaterialLibrary.get_material(base, colors.get(key, base.albedo_color), kind, pattern, float(profile.get("wear", 0.0)) if civil else 0.0))


func _skin_material() -> ShaderMaterial:
	var sex := String(profile.sex)
	var mat := ShaderMaterial.new()
	mat.shader = load(SKIN_SHADER)
	mat.set_shader_parameter("detail_n", load("res://assets/textures/mat/skin_n.png"))
	mat.set_shader_parameter("detail_a", load("res://assets/textures/mat/skin_a.png"))
	mat.set_shader_parameter("base_tex", load("res://assets/textures/chars/%s_skin.png" % sex))
	var want := Color(profile.skin).srgb_to_linear()
	var had: Color = (SKIN_BASE[sex] as Color).srgb_to_linear()
	mat.set_shader_parameter("tint", Vector3(want.r / had.r, want.g / had.g, want.b / had.b))
	var ov: Dictionary = profile.get("overlays", {}).duplicate()
	if sex == "Male" and profile.get("beard", "none") != "none":
		ov["stubble"] = true  # tambien bajo la barba, para que no se vea la piel entre mechones
		mat.set_shader_parameter("stubble_color", Color(profile.hair_color))
	for o in OVERLAYS + [["stubble", ""]]:
		var on := bool(ov.get(o[0], false))
		mat.set_shader_parameter("use_" + o[0], 1.0 if on else 0.0)
		if on:
			mat.set_shader_parameter("tex_" + o[0], load("res://assets/textures/chars/%s_%s.png" % [sex, o[0]]))
	return mat


func _visible_parts() -> Array:
	var cap := bool(profile.get("cap", true)) and outfit == "uniform"
	var short := "GC" if corp == 1 else "CNP"
	var parts := ["Skin_Head", "Eyes", "Brows", "Lashes"]
	match outfit:
		"uniform":
			parts += ["U_Body", "U_Boots", "U_Belt", "Belt_Pistol", "Vest", "Insignia_" + short]
			parts += ["Vest_Reflectante", "VestText_" + short] if vest_on else ["Chaleco_Bolsillos"]
			if cap:
				parts.append("Cap")
		"civil":
			var female: bool = profile.sex == "Female"
			var top := String(profile.get("top", "tee"))
			if top == "dress" and not female:
				top = "tee"
			var bottom := String(profile.get("bottom", "jeans"))
			if bottom == "skirt" and not female:
				bottom = "jeans"
			parts.append("C_Sneakers" if profile.get("shoe", "boots") == "sneakers" else "C_Shoes")
			parts.append({"tee": "C_Tee", "shirt": "C_Shirt", "hoodie": "C_Hoodie", "jacket": "C_Jacket", "dress": "C_Dress"}.get(top, "C_Tee"))
			if top in ["tee", "dress"]:
				parts.append("Skin_Arms")
			if top == "dress":
				parts.append("Skin_Legs")
			else:
				parts.append({"shorts": "C_Shorts", "skirt": "C_Skirt"}.get(bottom, "C_Pants"))
				if bottom in ["shorts", "skirt"]:
					parts.append("Skin_Legs")
		"swim":
			parts += ["S_Swim", "Skin_Arms", "Skin_Torso", "Skin_Thighs", "Skin_Legs", "Skin_Feet"]
	if profile.hair != "none":
		var prefix := "HairHat" if cap else "Hair"
		parts += [prefix + "_" + String(profile.hair), prefix + "Base_" + String(profile.hair)]
	if profile.sex == "Male" and not profile.get("beard", "none") in ["none", "stubble"]:
		parts.append("Beard_" + String(profile.beard))
	return parts


func _apply_visibility() -> void:
	var parts := _visible_parts()
	for n in _meshes.keys():
		var mi := _meshes[n] as MeshInstance3D
		mi.visible = parts.has(n)
		if strip_hidden and not mi.visible:
			_meshes.erase(n)
			mi.free()
