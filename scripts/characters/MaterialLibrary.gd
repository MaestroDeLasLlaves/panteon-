class_name MaterialLibrary
extends RefCounted
## Sustituye los materiales lisos del modelo por materiales con tejido, grano, brillo y oclusión
## (la oclusión viene en el color de vértice). Se cachean por nombre y color.

const DIR := "res://assets/textures/mat/"
## nombre -> [textura, metros por repetición, rugosidad, metálico, fuerza del relieve, especular]
const KINDS := {
	"MAT_Pants": ["twill", 0.16, 0.86, 0.0, 0.9, 0.3], "MAT_Pants_Pocket": ["twill", 0.16, 0.86, 0.0, 0.9, 0.3],
	"MAT_Shirt": ["twill", 0.14, 0.82, 0.0, 0.75, 0.32], "MAT_Shirt_Trim": ["twill", 0.14, 0.82, 0.0, 0.75, 0.32],
	"MAT_Stripe": ["twill", 0.10, 0.55, 0.0, 0.5, 0.45], "MAT_Cap": ["twill", 0.12, 0.85, 0.0, 0.8, 0.3],
	"MAT_Cap_Trim": ["leather", 0.10, 0.5, 0.0, 0.6, 0.45],
	"MAT_Vest_Antibalas": ["canvas", 0.11, 0.84, 0.0, 1.0, 0.3], "MAT_Cordura": ["canvas", 0.09, 0.8, 0.0, 1.0, 0.35],
	"MAT_Vest": ["canvas", 0.13, 0.62, 0.0, 0.6, 0.45], "MAT_Vest_Reflect": ["knit", 0.06, 0.2, 0.75, 0.4, 0.6],
	"MAT_Leather_Black": ["leather", 0.09, 0.42, 0.0, 0.8, 0.5], "MAT_Boots": ["leather", 0.11, 0.34, 0.0, 0.8, 0.55],
	"MAT_Boots_Civ": ["leather", 0.11, 0.46, 0.0, 0.9, 0.5], "MAT_Sole": ["polymer", 0.07, 0.92, 0.0, 1.0, 0.2],
	"MAT_Lace": ["canvas", 0.04, 0.8, 0.0, 1.0, 0.3], "MAT_Polymer": ["polymer", 0.08, 0.42, 0.0, 0.7, 0.5],
	"MAT_Pistol": ["polymer", 0.06, 0.34, 0.7, 0.5, 0.5], "MAT_Metal": ["metal", 0.07, 0.28, 0.95, 0.5, 0.5],
	"MAT_Badge": ["metal", 0.05, 0.24, 0.95, 0.4, 0.5],
	"MAT_Civ_Top": ["knit", 0.11, 0.9, 0.0, 0.9, 0.25], "MAT_Civ_Pants": ["denim", 0.19, 0.88, 0.0, 1.0, 0.25],
	"MAT_Civ_Trim": ["leather", 0.08, 0.55, 0.0, 0.7, 0.45], "MAT_Swim": ["knit", 0.07, 0.55, 0.0, 0.5, 0.45],
	"MAT_Civ_Sneaker": ["canvas", 0.07, 0.75, 0.0, 0.8, 0.3], "MAT_Civ_SoleW": ["polymer", 0.07, 0.8, 0.0, 0.8, 0.3],
}
## Materiales de pelo: [recorte de alfa, brillo]
const HAIR := {"MAT_Hair": [0.32, 1.0], "MAT_Beard": [0.17, 0.45], "MAT_Brow": [0.30, 0.2], "MAT_Lash": [0.12, 0.1]}
const STRANDS := "res://assets/textures/chars/hair_strands.png"
const PATTERNS := ["plain", "stripes", "checks", "heather", "camo"]

static var _cache := {}
static var _patterns := {}


static func hair_material(name: String, color: Color) -> ShaderMaterial:
	var key := name + color.to_html()
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	if name == "MAT_HairBase":
		m.shader = load("res://scripts/characters/hairbase.gdshader")
	else:
		m.shader = load("res://scripts/characters/hair.gdshader")
		m.set_shader_parameter("cutoff", HAIR[name][0])
		m.set_shader_parameter("shine", HAIR[name][1])
	m.set_shader_parameter("strands", load(STRANDS))
	m.set_shader_parameter("hair_color", color)
	_cache[key] = m
	return m


static func eye_material(color: Color, iris: float) -> ShaderMaterial:
	var key := "eye%s%.2f" % [color.to_html(), iris]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/characters/eye.gdshader")
	m.set_shader_parameter("iris_color", color)
	m.set_shader_parameter("iris_radius", 0.46 * (1.0 + iris * 0.16))
	_cache[key] = m
	return m


## Estampado de la ropa de paisano: trama de la tela multiplicada por un dibujo repetible.
static func _pattern(kind: String, pattern: String) -> Texture2D:
	var key := kind + pattern
	if _patterns.has(key):
		return _patterns[key]
	var base := (load(DIR + kind + "_a.png") as Texture2D).get_image()
	if base.is_compressed():
		base.decompress()
	base.resize(256, 256)
	base.convert(Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.022
	for y in 256:
		for x in 256:
			var k := 1.0
			match pattern:
				"stripes": k = 1.0 if (y / 32) % 2 == 0 else 0.55
				"checks": k = 1.0 - 0.28 * float((x / 32) % 2) - 0.28 * float((y / 32) % 2)
				"heather": k = 0.72 + 0.38 * float(hash(Vector2i(x / 2, y / 2)) % 100) / 100.0
				"camo":
					var v := noise.get_noise_2d(x, y)
					k = 0.42 if v < -0.12 else (0.68 if v < 0.10 else 1.0)
			var c := base.get_pixel(x, y)
			base.set_pixel(x, y, Color(c.r * k, c.g * k, c.b * k))
	base.generate_mipmaps()
	var tex := ImageTexture.create_from_image(base)
	_patterns[key] = tex
	return tex


static func get_material(base: BaseMaterial3D, color: Color, kind := "", pattern := "plain", wear := 0.0) -> Material:
	var key := "%s%s%s%s%.1f" % [base.resource_name, color.to_html(), kind, pattern, wear]
	if _cache.has(key):
		return _cache[key]
	var m := base.duplicate() as BaseMaterial3D
	m.albedo_color = color
	m.vertex_color_use_as_albedo = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var n := base.resource_name
	if KINDS.has(n):
		var k: Array = KINDS[n]
		if kind != "":
			k = [kind, k[1], k[2], k[3], k[4], k[5]]
		m.albedo_texture = load(DIR + String(k[0]) + "_a.png")
		if pattern != "plain":
			m.albedo_texture = _pattern(String(k[0]), pattern)
		m.normal_enabled = true
		m.normal_texture = load(DIR + String(k[0]) + "_n.png")
		m.normal_scale = float(k[4]) * 0.65
		m.uv1_scale = Vector3.ONE / float(k[1])
		m.roughness = k[2]
		m.metallic = k[3]
		m.metallic_specular = k[5]
		if float(k[2]) > 0.75:  # tela: pelusa que recoge la luz en el borde
			m.rim_enabled = true
			m.rim = 0.05
			m.rim_tint = 0.85
	if pattern != "plain":
		m.uv1_scale = Vector3.ONE * 4.0
	if wear > 0.0:  # prenda usada: apagada, clara y sin brillo
		var grey := m.albedo_color.get_luminance()
		m.albedo_color = m.albedo_color.lerp(Color(grey, grey, grey).lightened(0.12), wear * 0.55)
		m.roughness = minf(1.0, m.roughness + wear * 0.1)
		m.normal_scale *= 1.0 + wear * 0.8
	_cache[key] = m
	return m
