extends RefCounted
## Modelo genetico, anatomico, biografico y de vestimenta (Regla estricta de maximo 2 prendas).

const CLOTHING_SLOTS := ["hat", "top", "pants", "gloves", "boots", "cape"]
const CLOTH_ITEMS := [
	{"id": "vest", "name": "Chaleco Cuero", "group": "torso"},
	{"id": "wrap", "name": "Vendas Tela", "group": "torso"},
	{"id": "tunic", "name": "Tunica Ligera", "group": "torso"},
	{"id": "trousers", "name": "Pantalon Viajero", "group": "legs"},
	{"id": "loincloth", "name": "Taparrabos", "group": "legs"},
	{"id": "sash", "name": "Cinturon Cuerda", "group": "waist"},
	{"id": "bracers", "name": "Brazaletes", "group": "arms"},
	{"id": "sandals", "name": "Sandalias", "group": "feet"},
	{"id": "boots", "name": "Botas", "group": "feet"},
]
const HAIR_NAMES := [
	"Rapado/Calvo", "Mono Samurai", "Corte Guerrero", "Pinchos Salvajes",
	"Trenzas Largas", "Rastas", "Flequillo Partido", "Coleta Alta", "Melena Salvaje"
]
const VILLAGE_NAMES := ["Aldea Central", "Bosque", "Montana", "Desierto", "Aldea Libre"]

const MALE_NAMES := ["Mateo", "Aldric", "Gael", "Kaelen", "Bruno", "Dorian", "Tadeo", "Orin", "Lucio", "Bram"]
const FEMALE_NAMES := ["Elena", "Lyra", "Sora", "Freya", "Nadia", "Clara", "Valeria", "Iris", "Mira", "Selene"]
const PROFESSIONS := ["Herrero", "Cazador", "Monje", "Mercader", "Labrador", "Guardia", "Herbolario", "Erudito", "Navegante", "Artista"]
const TRAITS := ["Valiente", "Devoto", "Astuto", "Sereno", "Obstinado", "Alegre", "Desconfiado"]

# 6 tonos base exactos (claro, melocoton, bronceado, canela, oscuro, oliva)
const SKIN_PALETTE := [
	Color("#fce0c8"), Color("#f2c29b"), Color("#d89c6a"),
	Color("#9a613a"), Color("#62402c"), Color("#8a9e62"),
]
# 6 colores de cabello exactos (castano, negro oscuro, pelirrojo, rubio, gris plata, azul indigo)
const HAIR_PALETTE := [
	Color("#6e482e"), Color("#2b2426"), Color("#cc5a28"),
	Color("#e4be56"), Color("#bfc8d6"), Color("#36448a"),
]
const EYE_PALETTE := [
	Color("#5a3b22"), Color("#d49c24"), Color("#3b8256"),
	Color("#3878a8"), Color("#56a8d8"), Color("#8c4488"),
]
const MODEL_IDS_M := ["Adventurer", "Warrior", "Ranger", "Rogue", "Cleric", "Monk", "Wizard", "King", "Farmer", "Worker"]
const MODEL_IDS_F := ["Woman_Adventurer", "Woman_Medieval", "Woman_Witch", "Woman_Worker"]
const CLOTH_PALETTE := [
	Color("#7c5438"), Color("#d6ccb8"), Color("#4f5d48"),
	Color("#b89c78"), Color("#3b6492"), Color("#8e3c42"),
]


static func create_default() -> Dictionary:
	return {
		"char_name": "Viajero",
		"age": 24,
		"sex": 0, # 0=Masculino, 1=Femenino
		"village": 0,
		"profession": "Labrador",
		"personality": "Sereno",
		"personal_faith": 55,
		"background": "Nacido en la aldea central.",
		"use_village_outfit": false,
		# Complexion corporal detallada
		"body_type": 1,
		"bust_size": 1,
		"hip_glute_size": 1,
		"belly_type": 0,
		"arm_build": 1,
		"leg_build": 1,
		# Craneo, frente y rostro
		"forehead_height": 1, # 0=Baja, 1=Media, 2=Alta, 3=Cenuda
		"forehead_width": 0,
		"cheekbones": 1,
		"cheek_roundness": 1,
		"chin_shape": 0,
		"chin_size": 1,
		# Ojos y heterocromia
		"eye_style": 0, # 0=Redondos, 1=Entornados, 2=Abiertos/Alerta, 3=Caidos
		"left_eye_color": EYE_PALETTE[0],
		"right_eye_color": EYE_PALETTE[0],
		"eye_spacing": 0,
		"eye_height": 0,
		"eye_openness": 2,
		"eyebrow_style": 1,
		# Nariz, orejas, boca y vello facial
		"nose_shape": 0, # 0=Boton, 1=Ancha, 2=Larga, 3=Aguilena
		"nose_height": 0,
		"ear_type": 0, # 0=Humanas, 1=Grandes, 2=Puntiagudas/Elficas
		"ear_height": 0,
		"lip_thickness": 1,
		"expression": 0, # 0=Neutra, 1=Sonrisa leve, 2=Serio
		"beard_style": 0, # 0=Ninguna, 1=3 Dias, 2=Perilla, 3=Guerrero, 4=Bigote+Barba, 5=Menton Hendido
		"mustache_style": 0,
		"facial_hair_color": HAIR_PALETTE[0],
		# Cabello, piel y marcas
		"hair_style": 1, # 0..8
		"bangs_style": 1,
		"hair_color": HAIR_PALETTE[0],
		"hair_highlight": HAIR_PALETTE[3],
		"skin_tone": SKIN_PALETTE[1],
		"freckles": 0, # 0=Nada, 1=Pecas, 2=Manchas Nacimiento
		"face_scar": 0, # 0..3
		"body_scar": 0, # 0..2
		"tattoo": 0, # 0=Nada, 1=Tribal, 2=Bandas Pixel, 3=Marcas Guerrero
		# Vestimenta: comienza en ropa interior basica neutra (0 prendas equipadas, max 2)
		"equipped_clothes": [],
		"hat": 0,
		"top": 0,
		"pants": 0,
		"gloves": 0,
		"boots": 0,
		"cape": 0,
		"cloth_color_a": CLOTH_PALETTE[0],
		"cloth_color_b": CLOTH_PALETTE[2],
		"model_id": "Adventurer",
	}


static func sync_legacy_cloth_slots(g: Dictionary) -> void:
	for s in CLOTHING_SLOTS:
		g[s] = 0
	var eq: Array = g.get("equipped_clothes", [])
	for item_id in eq:
		match str(item_id):
			"vest", "wrap", "tunic":
				g["top"] = 1
			"trousers", "loincloth":
				g["pants"] = 1
			"bracers":
				g["gloves"] = 1
			"sandals", "boots":
				g["boots"] = 1
			"sash":
				g["cape"] = 1


static func toggle_cloth_item(g: Dictionary, item_id: String) -> bool:
	g["use_village_outfit"] = false
	var eq: Array = g.get("equipped_clothes", []).duplicate()
	if eq.has(item_id):
		eq.erase(item_id)
		g["equipped_clothes"] = eq
		sync_legacy_cloth_slots(g)
		return true
	if eq.size() >= 2:
		return false
	# Reemplazar prenda del mismo grupo anatomico si ya existe, o bloquear si son >= 2
	var grp := ""
	for it in CLOTH_ITEMS:
		if it["id"] == item_id:
			grp = it["group"]
			break
	for existing in eq:
		for it in CLOTH_ITEMS:
			if it["id"] == existing and it["group"] == grp:
				return false
	eq.append(item_id)
	g["equipped_clothes"] = eq
	sync_legacy_cloth_slots(g)
	return true


static func toggle_cloth_strict(g: Dictionary, slot: String) -> bool:
	return toggle_cloth_item(g, slot)


static func _apply_profession_physique(g: Dictionary, prof: String, rng: RandomNumberGenerator) -> void:
	match prof:
		"Herrero", "Guardia":
			g["body_type"] = 2
			g["arm_build"] = 2
			g["leg_build"] = 2
			g["belly_type"] = 0
			g["bust_size"] = rng.randi_range(1, 2)
			g["hip_glute_size"] = rng.randi_range(1, 2)
			if rng.randf() < 0.45:
				g["face_scar"] = rng.randi_range(1, 3)
		"Cazador", "Navegante":
			g["body_type"] = 2 if rng.randf() < 0.6 else 0
			g["arm_build"] = rng.randi_range(1, 2)
			g["leg_build"] = 2
			g["belly_type"] = 0
			g["bust_size"] = rng.randi_range(0, 2)
			g["hip_glute_size"] = rng.randi_range(1, 2)
		"Monje", "Erudito":
			g["body_type"] = 0
			g["arm_build"] = 0
			g["leg_build"] = 0
			g["belly_type"] = 0
			g["personal_faith"] = rng.randi_range(68, 98) if prof == "Monje" else rng.randi_range(25, 70)
		"Mercader":
			g["body_type"] = 3
			g["belly_type"] = rng.randi_range(2, 3)
			g["arm_build"] = 1
			g["leg_build"] = 2
			g["hip_glute_size"] = rng.randi_range(2, 3)
		_:
			g["body_type"] = rng.randi_range(0, 4)
			g["bust_size"] = rng.randi_range(0, 3)
			g["hip_glute_size"] = rng.randi_range(0, 3)
			g["belly_type"] = rng.randi_range(0, 3)
			g["arm_build"] = rng.randi_range(0, 2)
			g["leg_build"] = rng.randi_range(0, 2)


static func _pick_two_compatible_clothes(rng: RandomNumberGenerator) -> Array:
	var groups := {"torso": ["vest", "wrap", "tunic"], "legs": ["trousers", "loincloth"], "waist": ["sash"], "arms": ["bracers"], "feet": ["sandals", "boots"]}
	var gkeys := groups.keys()
	gkeys.shuffle()
	var picked: Array = []
	for i in range(2):
		var opts: Array = groups[gkeys[i]]
		picked.append(opts[rng.randi() % opts.size()])
	return picked


static func create_villager_genetics(village_id: int, rng: RandomNumberGenerator) -> Dictionary:
	var g := create_default()
	g["village"] = clampi(village_id, 0, 4)
	g["sex"] = 1 if rng.randf() < 0.5 else 0
	g["age"] = rng.randi_range(18, 72)
	g["char_name"] = FEMALE_NAMES[rng.randi() % FEMALE_NAMES.size()] if g["sex"] == 1 else MALE_NAMES[rng.randi() % MALE_NAMES.size()]
	var prof: String = PROFESSIONS[rng.randi() % PROFESSIONS.size()]
	g["profession"] = prof
	g["personality"] = TRAITS[rng.randi() % TRAITS.size()]
	g["personal_faith"] = rng.randi_range(15, 95)
	g["background"] = "%s de %s (%d anos, %s)." % [prof, VILLAGE_NAMES[g["village"]], g["age"], g["personality"]]

	g["skin_tone"] = SKIN_PALETTE[rng.randi() % SKIN_PALETTE.size()]
	g["hair_color"] = HAIR_PALETTE[4] if int(g["age"]) >= 58 and rng.randf() < 0.7 else HAIR_PALETTE[rng.randi() % HAIR_PALETTE.size()]
	g["hair_highlight"] = HAIR_PALETTE[rng.randi() % HAIR_PALETTE.size()]
	g["facial_hair_color"] = g["hair_color"]
	g["left_eye_color"] = EYE_PALETTE[rng.randi() % EYE_PALETTE.size()]
	g["right_eye_color"] = EYE_PALETTE[rng.randi() % EYE_PALETTE.size()] if rng.randf() < 0.18 else g["left_eye_color"]
	g["eye_style"] = rng.randi_range(0, 3)
	g["forehead_height"] = rng.randi_range(0, 3)
	g["nose_shape"] = rng.randi_range(0, 3)
	g["freckles"] = rng.randi_range(0, 2) if rng.randf() < 0.45 else 0
	g["face_scar"] = rng.randi_range(1, 3) if rng.randf() < 0.25 else 0
	g["body_scar"] = rng.randi_range(1, 2) if rng.randf() < 0.20 else 0
	g["tattoo"] = rng.randi_range(1, 3) if rng.randf() < 0.25 else 0
	g["ear_type"] = 2 if rng.randf() < 0.18 else (1 if rng.randf() < 0.18 else 0)

	_apply_profession_physique(g, prof, rng)
	if int(g["sex"]) == 1:
		var f_hairs := [4, 6, 7, 8, 1]
		g["hair_style"] = f_hairs[rng.randi() % f_hairs.size()]
		g["beard_style"] = 0
		g["mustache_style"] = 0
	else:
		g["hair_style"] = rng.randi_range(0, 8)
		g["beard_style"] = rng.randi_range(1, 5) if rng.randf() < 0.45 else 0
		g["mustache_style"] = rng.randi_range(0, 2) if rng.randf() < 0.30 else 0

	if g["village"] == 4:
		g["use_village_outfit"] = false
		g["equipped_clothes"] = _pick_two_compatible_clothes(rng)
		sync_legacy_cloth_slots(g)
	else:
		g["use_village_outfit"] = true
		g["equipped_clothes"] = ["tunic", "trousers"]
		sync_legacy_cloth_slots(g)

	g["cloth_color_a"] = CLOTH_PALETTE[rng.randi() % CLOTH_PALETTE.size()]
	g["cloth_color_b"] = CLOTH_PALETTE[rng.randi() % CLOTH_PALETTE.size()]
	g["model_id"] = resolve_model_id(g, rng)
	return g


static func resolve_model_id(g: Dictionary, rng: RandomNumberGenerator = null) -> String:
	var is_f := int(g.get("sex", 0)) == 1
	if is_f:
		var prof := str(g.get("profession", ""))
		if prof in ["Erudito", "Artista"] and randf() < 0.5:
			return "Woman_Witch"
		var pool_f := MODEL_IDS_F
		return pool_f[rng.randi() % pool_f.size()] if rng else pool_f[0]
	var prof_m := str(g.get("profession", ""))
	match prof_m:
		"Guardia": return "Warrior"
		"Cazador": return "Ranger"
		"Astuto": return "Rogue"
		"Monje": return "Monk"
		"Erudito": return "Wizard"
		"Herrero", "Mercader": return "Worker"
		"Labrador": return "Farmer"
		_: return "Adventurer"


static func randomize_with_locks(current: Dictionary, locks: Dictionary) -> Dictionary:
	var g := current.duplicate(true)
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	if not locks.get("identidad", false):
		g["sex"] = rng.randi_range(0, 1)
		g["village"] = rng.randi_range(0, 4)
		g["age"] = rng.randi_range(18, 72)
		g["char_name"] = FEMALE_NAMES[rng.randi() % FEMALE_NAMES.size()] if g["sex"] == 1 else MALE_NAMES[rng.randi() % MALE_NAMES.size()]
		g["profession"] = PROFESSIONS[rng.randi() % PROFESSIONS.size()]
		g["personality"] = TRAITS[rng.randi() % TRAITS.size()]
		g["personal_faith"] = rng.randi_range(10, 100)
		g["background"] = "%s de %s (%d anos, %s)." % [g["profession"], VILLAGE_NAMES[g["village"]], g["age"], g["personality"]]

	if not locks.get("cuerpo", false):
		g["body_type"] = rng.randi_range(0, 4)
		g["bust_size"] = rng.randi_range(0, 3)
		g["hip_glute_size"] = rng.randi_range(0, 3)
		g["belly_type"] = rng.randi_range(0, 3)
		g["arm_build"] = rng.randi_range(0, 2)
		g["leg_build"] = rng.randi_range(0, 2)

	if not locks.get("craneo", false):
		g["forehead_height"] = rng.randi_range(0, 3)
		g["forehead_width"] = rng.randi_range(-2, 2)
		g["cheekbones"] = rng.randi_range(0, 2)
		g["cheek_roundness"] = rng.randi_range(0, 2)
		g["chin_shape"] = rng.randi_range(0, 2)
		g["chin_size"] = rng.randi_range(0, 2)

	if not locks.get("ojos", false):
		g["eye_style"] = rng.randi_range(0, 3)
		g["left_eye_color"] = EYE_PALETTE[rng.randi() % EYE_PALETTE.size()]
		g["right_eye_color"] = EYE_PALETTE[rng.randi() % EYE_PALETTE.size()] if rng.randf() < 0.35 else g["left_eye_color"]
		g["eye_spacing"] = rng.randi_range(-2, 2)
		g["eye_height"] = rng.randi_range(-2, 2)
		g["eye_openness"] = rng.randi_range(1, 3)
		g["eyebrow_style"] = rng.randi_range(0, 3)

	if not locks.get("rasgos", false):
		g["nose_shape"] = rng.randi_range(0, 3)
		g["nose_height"] = rng.randi_range(-2, 2)
		g["ear_type"] = rng.randi_range(0, 2)
		g["ear_height"] = rng.randi_range(-2, 2)
		g["lip_thickness"] = rng.randi_range(0, 2)
		g["expression"] = rng.randi_range(0, 2)
		g["beard_style"] = 0 if (int(g["sex"]) == 1 and rng.randf() > 0.10) else rng.randi_range(0, 5)
		g["mustache_style"] = 0 if int(g["sex"]) == 1 else rng.randi_range(0, 2)

	if not locks.get("cabello_piel", false):
		g["skin_tone"] = SKIN_PALETTE[rng.randi() % SKIN_PALETTE.size()]
		g["hair_style"] = rng.randi_range(0, 8)
		g["bangs_style"] = rng.randi_range(0, 3)
		g["hair_color"] = HAIR_PALETTE[4] if int(g["age"]) >= 58 and rng.randf() < 0.6 else HAIR_PALETTE[rng.randi() % HAIR_PALETTE.size()]
		g["hair_highlight"] = HAIR_PALETTE[rng.randi() % HAIR_PALETTE.size()]
		g["facial_hair_color"] = g["hair_color"]
		g["freckles"] = rng.randi_range(0, 2)
		g["face_scar"] = rng.randi_range(0, 3)
		g["body_scar"] = rng.randi_range(0, 2)
		g["tattoo"] = rng.randi_range(0, 3)

	# REGLA ESTRICTA DE EXACTAMENTE 2 PRENDAS al azar (respetando candado)
	if not locks.get("vestimenta", false):
		g["use_village_outfit"] = false
		g["equipped_clothes"] = _pick_two_compatible_clothes(rng)
		sync_legacy_cloth_slots(g)
		g["cloth_color_a"] = CLOTH_PALETTE[rng.randi() % CLOTH_PALETTE.size()]
		g["cloth_color_b"] = CLOTH_PALETTE[rng.randi() % CLOTH_PALETTE.size()]
		var pool_all := MODEL_IDS_F if int(g.get("sex", 0)) == 1 else MODEL_IDS_M
		g["model_id"] = pool_all[rng.randi() % pool_all.size()]

	return g


static func get_equipped_summary(g: Dictionary) -> Array[String]:
	if bool(g.get("use_village_outfit", false)):
		return ["Traje: " + VILLAGE_NAMES[clampi(int(g.get("village", 0)), 0, 4)]]
	var eq: Array = g.get("equipped_clothes", [])
	if eq.is_empty():
		return ["Ropa interior basica (0/2)"]
	var out: Array[String] = []
	for id_str in eq:
		var lbl := str(id_str)
		for it in CLOTH_ITEMS:
			if it["id"] == id_str:
				lbl = it["name"]
				break
		out.append(lbl)
	return out


static func to_json_string(g: Dictionary) -> String:
	var out := {}
	for k in g.keys():
		var v = g[k]
		out[k] = v.to_html() if v is Color else v
	return JSON.stringify(out, "\t")
