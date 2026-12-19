class_name ShopSigns
extends RefCounted
## Comercios por zona: decide qué negocio cabe en cada local según el barrio y pinta su rótulo.
## Todos los rótulos comparten una textura atlas (se dibuja una vez), así no hay un texto suelto por local.

const COLS := 2
const ROWS := 32
const CELL := Vector2i(512, 64)

# nombre del rótulo -> [color del panel, color de la letra]
const STYLES := {
	"wine": ["#5a1f24", "#f1dfae"], "green": ["#1d4a37", "#f3efe0"], "blue": ["#16345c", "#ffffff"],
	"black": ["#17181a", "#e8c773"], "cream": ["#e9dfc6", "#3a2a1c"], "red": ["#a5261f", "#ffffff"],
	"pharma": ["#f4f6f2", "#0d7a3c"], "wood": ["#6a4526", "#f6ead0"], "orange": ["#d9731e", "#20140a"],
}

# barrio -> negocios posibles
const ZONES := {
	"centro": ["MODA NOVA", "CALZADOS RUIZ", "JOYERÍA AURORA", "BANCO ÁNCORA", "ÓPTICA VISIÓN", "CAFÉ CENTRAL", "LIBRERÍA ATENEO", "PERFUMES LIRIA", "FARMACIA", "HELADERÍA LA NUBE"],
	"historico": ["TABERNA EL ARCO", "MESÓN DON PACO", "ARTESANÍA LA VILLA", "PANADERÍA SAN JUAN", "BODEGA LA CUBA", "RECUERDOS", "ANTIGÜEDADES", "CAFÉ CENTRAL"],
	"residencial": ["FARMACIA", "SUPERMERCADO DÍA A DÍA", "PELUQUERÍA LOLA", "PANADERÍA SAN JUAN", "ESTANCO", "ACADEMIA SABER", "CLÍNICA DENTAL", "PAPELERÍA TINTA", "FRUTERÍA EL HUERTO"],
	"obrero": ["BAR MANOLO", "FRUTERÍA EL HUERTO", "ALIMENTACIÓN 24H", "LOCUTORIO", "CARNICERÍA PEPE", "BAZAR ORIENTE", "PELUQUERÍA LOLA", "FERRETERÍA"],
	"financiero": ["BANCO ÁNCORA", "SEGUROS ATLAS", "NOTARÍA", "CAFÉ CENTRAL", "ASESORÍA FISCAL"],
	"puerto": ["MARISQUERÍA EL FARO", "EFECTOS NAVALES", "BAR MANOLO", "LONJA"],
	"poligono": ["RECAMBIOS MOTOR", "NEUMÁTICOS", "SUMINISTROS IND.", "BAR MANOLO", "ALMACÉN"],
	"": ["BAR LA PLAZA", "ESTANCO", "PANADERÍA SAN JUAN", "ULTRAMARINOS", "FARMACIA", "PEÑA CULTURAL", "FERRETERÍA"],
}
const CLOSED := ["SE ALQUILA · 600 214 387", "SE VENDE · 655 902 114", "CERRADO POR JUBILACIÓN", "SE TRASPASA"]
const CLOSED_CHANCE := {"obrero": 0.24, "historico": 0.14, "": 0.18, "poligono": 0.16}

const LOOK := {
	"FARMACIA": "pharma", "BANCO ÁNCORA": "blue", "SEGUROS ATLAS": "blue", "NOTARÍA": "black", "ASESORÍA FISCAL": "black",
	"JOYERÍA AURORA": "black", "MODA NOVA": "black", "PERFUMES LIRIA": "cream", "CALZADOS RUIZ": "wood", "CAFÉ CENTRAL": "wine",
	"TABERNA EL ARCO": "wine", "MESÓN DON PACO": "wood", "BODEGA LA CUBA": "wine", "PANADERÍA SAN JUAN": "cream",
	"ANTIGÜEDADES": "wood", "ARTESANÍA LA VILLA": "cream", "RECUERDOS": "orange", "ESTANCO": "wine", "LIBRERÍA ATENEO": "green",
	"FRUTERÍA EL HUERTO": "green", "FERRETERÍA": "orange", "ALIMENTACIÓN 24H": "red", "CARNICERÍA PEPE": "red",
	"BAR MANOLO": "red", "BAR LA PLAZA": "green", "SUPERMERCADO DÍA A DÍA": "red", "MARISQUERÍA EL FARO": "blue",
}

static var _names: Array = []
static var _material: ShaderMaterial
static var _mesh: QuadMesh


static func _catalog() -> Array:
	if _names.is_empty():
		for zone in ZONES:
			for n: String in ZONES[zone]:
				if not _names.has(n):
					_names.append(n)
		_names.append_array(CLOSED)
	return _names


static func index_of(name_: String) -> int:
	return maxi(0, _catalog().find(name_))


## Elige los negocios de una fachada: sin repetir vecino y con una sola farmacia o banco por tramo.
static func choose(zone: String, bays: int, rng: RandomNumberGenerator) -> Array:
	var pool: Array = ZONES.get(zone, ZONES[""])
	var out: Array = []
	for i in bays:
		if rng.randf() < float(CLOSED_CHANCE.get(zone, 0.07)):
			out.append(CLOSED[rng.randi() % CLOSED.size()])
			continue
		var pick: String = pool[rng.randi() % pool.size()]
		for attempt in 4:
			if not out.has(pick):
				break
			pick = pool[rng.randi() % pool.size()]
		out.append(pick)
	return out


static func mesh() -> QuadMesh:
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = Vector2(3.1, 0.44)
		_mesh.material = material()
	return _mesh


static func material() -> ShaderMaterial:
	if _material != null:
		return _material
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
varying flat float idx;
void vertex() { idx = INSTANCE_CUSTOM.r; }
void fragment() {
	float n = floor(idx + 0.5);
	vec2 cell = vec2(mod(n, %d.0), floor(n / %d.0));
	vec3 c = texture(atlas, (cell + UV) / vec2(%d.0, %d.0)).rgb;
	ALBEDO = c;
	EMISSION = c * 0.06;
	ROUGHNESS = 0.55;
}
""" % [COLS, COLS, COLS, ROWS]
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("atlas", _draw_atlas())
	return _material


static func _draw_atlas() -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(CELL.x * COLS, CELL.y * ROWS)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var font := ThemeDB.fallback_font
	var list := _catalog()
	for i in mini(list.size(), COLS * ROWS):
		var name_: String = list[i]
		var closed := CLOSED.has(name_)
		var look: Array = ["#f2e24b", "#b01812"] if closed else STYLES[LOOK.get(name_, ["green", "blue", "wood", "black", "cream"][i % 5])]
		var at := Vector2(i % COLS, i / COLS) * Vector2(CELL)
		var panel := ColorRect.new()
		panel.position = at
		panel.size = Vector2(CELL)
		panel.color = Color(look[0])
		vp.add_child(panel)
		var trim := ReferenceRect.new()
		trim.position = at + Vector2(5, 5)
		trim.size = Vector2(CELL) - Vector2(10, 10)
		trim.editor_only = false
		trim.border_color = Color(look[1])
		trim.border_width = 3.0
		vp.add_child(trim)
		var label := Label.new()
		label.text = name_
		var size := 40
		while size > 18 and font.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > CELL.x - 34:
			size -= 2
		label.add_theme_font_size_override("font_size", size)
		label.add_theme_color_override("font_color", Color(look[1]))
		label.add_theme_color_override("font_outline_color", Color(look[1]))
		label.add_theme_constant_override("outline_size", 1)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position = at
		label.size = Vector2(CELL)
		vp.add_child(label)
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(vp)
	return vp.get_texture()
