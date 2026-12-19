class_name CityDetail
extends RefCounted
## Texturas PBR procedurales (fachadas, asfalto, césped, grava) y detalle arquitectónico.

const BAY := 3.2  # un vano de fachada: 3,2 x 3,2 m (una planta)

static var _cache := {}


static func _noise(freq: float, seed_: int, octaves: int = 4) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = octaves
	return n.get_seamless_image(512, 512)


static func _tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _normal_from_height(h: Image, strength: float) -> ImageTexture:
	var n := h.duplicate() as Image
	n.convert(Image.FORMAT_RF)
	n.bump_map_to_normal_map(strength)
	n.convert(Image.FORMAT_RGB8)
	return _tex(n)


static func _grain(key: String, base: Color, contrast: float, speck: float, freq: float, scale: float, rough: float, bump: float) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var big := _noise(freq * 0.18, hash(key), 3)
	var fine := _noise(freq, hash(key) + 7, 4)
	var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	for y in 512:
		for x in 512:
			var v := (big.get_pixel(x, y).r - 0.5) * contrast + (fine.get_pixel(x, y).r - 0.5) * contrast * 0.8
			if rng.randf() < speck:
				v += rng.randf_range(-0.18, 0.22)
			img.set_pixel(x, y, Color(clampf(base.r + v, 0, 1), clampf(base.g + v, 0, 1), clampf(base.b + v, 0, 1)))
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(img)
	m.roughness = rough
	m.normal_enabled = true
	m.normal_texture = _normal_from_height(fine, bump)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m


static func asphalt() -> ShaderMaterial:
	return PuddleSystem.wet(_grain("asphalt", Color("#3a3c41"), 0.10, 0.09, 0.09, 0.16, 0.86, 3.0), PuddleSystem.Surface.ASPHALT, "asphalt")


static func grass() -> StandardMaterial3D:
	return _grain("grass", Color("#57803a"), 0.24, 0.12, 0.06, 0.09, 0.97, 5.0)


static func gravel() -> ShaderMaterial:
	return PuddleSystem.wet(_grain("gravel", Color("#6d6a66"), 0.18, 0.2, 0.11, 0.3, 0.95, 4.0), PuddleSystem.Surface.MUD, "gravel")


static func facade(color: Color, brick: bool) -> StandardMaterial3D:
	var key := "facade_%s_%s" % [color.to_html(), brick]
	if _cache.has(key):
		return _cache[key]
	var n := 256
	var alb := Image.create(n, n, false, Image.FORMAT_RGB8)
	var orm := Image.create(n, n, false, Image.FORMAT_RGB8)
	var hgt := Image.create(n, n, false, Image.FORMAT_RF)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var fine := _noise(0.08, 5, 4)
	for y in n:
		for x in n:
			var u := float(x) / n
			var v := float(y) / n
			var grime := (fine.get_pixel(x, y).r - 0.5) * 0.13
			var c := color
			var rough := 0.9
			var metal := 0.0
			var h := 0.5
			if brick:
				var row := int(v * 40.0)
				var bx := fposmod(u * 12.0 + (0.5 if row % 2 == 1 else 0.0), 1.0)
				if fposmod(v * 40.0, 1.0) < 0.14 or bx < 0.05:
					c = color.lightened(0.28)
					h = 0.44
				else:
					c = color.darkened(0.04 * float((row * 7 + int(u * 12.0)) % 4))
			c = Color(c.r + grime, c.g + grime, c.b + grime)
			# forjado / imposta entre plantas
			if v > 0.93:
				c = color.lightened(0.22)
				h = 0.75
			var in_frame := u > 0.22 and u < 0.78 and v > 0.18 and v < 0.74
			if in_frame:
				var glass := u > 0.245 and u < 0.755 and v > 0.205 and v < 0.715 and absf(u - 0.5) > 0.012
				if glass:
					var sky := clampf(1.0 - (v - 0.2) * 1.7, 0.0, 1.0)
					c = Color(0.07, 0.10, 0.14).lerp(Color(0.34, 0.46, 0.58), sky * 0.55 + maxf(0.0, (u - v) * 0.35))
					if v < 0.33:
						c = Color(0.62, 0.64, 0.62)  # persiana a medio bajar
					rough = 0.07
					metal = 0.55 if v >= 0.33 else 0.0
					h = 0.12
				else:
					c = Color(0.82, 0.83, 0.82)
					rough = 0.55
					h = 0.3
			elif u > 0.19 and u < 0.81 and v >= 0.74 and v < 0.79:
				c = Color(0.72, 0.70, 0.66)  # alféizar
				h = 0.9
			alb.set_pixel(x, y, Color(clampf(c.r, 0, 1), clampf(c.g, 0, 1), clampf(c.b, 0, 1)))
			orm.set_pixel(x, y, Color(1.0, rough, metal))
			hgt.set_pixel(x, y, Color(h, h, h))
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(alb)
	var ot := _tex(orm)
	m.roughness_texture = ot
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = 1.0
	m.metallic_texture = ot
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.metallic = 1.0
	m.normal_enabled = true
	m.normal_texture = _normal_from_height(hgt, 7.0)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / BAY
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m


static func flat(color: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var key := "flat_%s_%.2f_%.2f" % [color.to_html(), rough, metal]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metal
		_cache[key] = m
	return _cache[key]


static var _boxes := {}   # tamaño -> BoxMesh compartido (las cajas iguales usan la misma malla)


static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm: BoxMesh = _boxes.get(size)
	if bm == null:
		bm = BoxMesh.new()
		bm.size = size
		if _boxes.size() > 4000:
			_boxes.clear()
		_boxes[size] = bm
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _multi(parent: Node3D, size: Vector3, xforms: Array, mat: Material) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = size
	mm.mesh = bm
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	parent.add_child(mmi)


## Remata un edificio: cubierta con peto, casetones, bajos comerciales con toldos y balcones.
static func dress_building(body: Node3D, size: Vector3, color: Color, seed_: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var hy := size.y * 0.5
	var trim := flat(color.darkened(0.25), 0.85)
	box(body, Vector3(size.x - 0.2, 0.12, size.z - 0.2), Vector3(0, hy + 0.05, 0), gravel())
	for s in [-1.0, 1.0]:
		box(body, Vector3(size.x + 0.35, 0.7, 0.3), Vector3(0, hy + 0.2, s * (size.z * 0.5)), trim)
		box(body, Vector3(0.3, 0.7, size.z + 0.35), Vector3(s * (size.x * 0.5), hy + 0.2, 0), trim)
	for i in rng.randi_range(2, 5):
		var u := Vector3(rng.randf_range(1.2, 3.0), rng.randf_range(0.7, 1.8), rng.randf_range(1.2, 2.6))
		box(body, u, Vector3(rng.randf_range(-size.x * 0.3, size.x * 0.3), hy + u.y * 0.5 + 0.1, rng.randf_range(-size.z * 0.3, size.z * 0.3)), flat(Color("#9a9c9e"), 0.5, 0.5))
	# bajos: zócalo comercial acristalado y toldos
	var glass := flat(Color("#1a2733"), 0.08, 0.7)
	var frame := flat(Color("#2b2d30"), 0.4, 0.6)
	var awnings := [Color("#8e2f2a"), Color("#23507a"), Color("#2f6b45"), Color("#b98a2c")]
	box(body, Vector3(size.x + 0.12, 3.0, size.z + 0.12), Vector3(0, -hy + 1.5, 0), glass)
	box(body, Vector3(size.x + 0.45, 0.35, size.z + 0.45), Vector3(0, -hy + 3.15, 0), trim)
	box(body, Vector3(size.x + 0.2, 0.45, size.z + 0.2), Vector3(0, -hy + 0.22, 0), trim)
	var posts: Array = []
	var balc: Array = []
	var rails: Array = []
	var floors := int(size.y / BAY)
	for face in 4:
		var along_x := face < 2
		var sg := 1.0 if face % 2 == 0 else -1.0
		var w := size.x if along_x else size.z
		var off := (size.z if along_x else size.x) * 0.5
		var centre := body.position.x if along_x else body.position.z
		var rot := Basis() if along_x else Basis(Vector3.UP, PI * 0.5)
		var place := func(t: float, y: float, out: float) -> Vector3:
			return Vector3(t, y, sg * (off + out)) if along_x else Vector3(sg * (off + out), y, t)
		var k := -int(w / 2.0)
		while k <= int(w / 2.0):
			posts.append(Transform3D(rot, place.call(float(k), -hy + 1.5, 0.08)))
			k += 3
		var bay_i := ceili((centre - w * 0.5 + 0.3) / BAY - 0.5)
		while (bay_i + 0.5) * BAY < centre + w * 0.5 - 1.2:
			var t := (bay_i + 0.5) * BAY - centre
			bay_i += 1
			if absf(t) > w * 0.5 - 1.2:
				continue
			if rng.randf() < 0.22:
				var aw := box(body, Vector3(2.4, 0.08, 1.0) if along_x else Vector3(1.0, 0.08, 2.4), place.call(t, -hy + 2.7, 0.55), flat(awnings[rng.randi() % awnings.size()], 0.75))
				aw.rotation = Vector3(sg * 0.25, 0, 0) if along_x else Vector3(0, 0, -sg * 0.25)
			for f in range(1, floors):
				if rng.randf() < 0.28:
					var y := -hy + f * BAY + 0.72
					balc.append(Transform3D(rot, place.call(t, y, 0.42)))
					rails.append(Transform3D(rot, place.call(t, y + 1.0, 0.82)))
					for bar in range(-4, 5):
						rails.append(Transform3D(Basis().scaled(Vector3(0.02, 18.0, 0.7)), place.call(t + bar * 0.24, y + 0.52, 0.82)))
	_multi(body, Vector3(0.12, 3.0, 0.12), posts, frame)
	_multi(body, Vector3(2.2, 0.14, 0.85), balc, trim)
	_multi(body, Vector3(2.2, 0.05, 0.05), rails, frame)
