extends RefCounted
## Compositor modular basado directamente en los assets extraidos de la hoja de referencia (retrato 64x64 + spritesheet 64x80).

const OUTLINE := Color("#18121e")
const TEX_MALE_BASE   := preload("res://assets/sprites/characters/custom_parts/body_male_base.png")
const TEX_FEMALE_BASE := preload("res://assets/sprites/characters/custom_parts/body_female_base.png")
const TEX_REF_HAIRS   := preload("res://assets/sprites/characters/custom_parts/ref_hairs_9.png")
const TEX_REF_CLOTHES := preload("res://assets/sprites/characters/custom_parts/ref_clothes_9.png")
const TEX_REF_BODIES  := preload("res://assets/sprites/characters/custom_parts/ref_bodies_6.png")

const HAIR_BASE_RGB := Color("#4e3c32")


static func _shade(c: Color, factor: float) -> Color:
	return Color(clampf(c.r * factor, 0.0, 1.0), clampf(c.g * factor, 0.0, 1.0), clampf(c.b * factor, 0.0, 1.0), 1.0)


static func _rect(img: Image, x0: int, y0: int, x1: int, y1: int, col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in range(maxi(0, y0), mini(h, y1 + 1)):
		for x in range(maxi(0, x0), mini(w, x1 + 1)):
			img.set_pixel(x, y, col)


static func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, base: Color) -> void:
	var hi := _shade(base, 1.15)
	var sh := _shade(base, 0.80)
	var w := img.get_width()
	var h := img.get_height()
	for y in range(maxi(1, int(floor(cy - ry))), mini(h - 1, int(ceil(cy + ry)) + 1)):
		for x in range(maxi(1, int(floor(cx - rx))), mini(w - 1, int(ceil(cx + rx)) + 1)):
			var nx := (x - cx) / maxf(rx, 0.5)
			var ny := (y - cy) / maxf(ry, 0.5)
			if nx * nx + ny * ny <= 1.0:
				img.set_pixel(x, y, hi if (nx + ny < -0.35) else (sh if (nx + ny > 0.45) else base))


static func _tint_strip_piece(src_img: Image, region: Rect2i, hair_col: Color, skin_col: Color, tint_hair: bool) -> Image:
	var sub := src_img.get_region(region)
	sub.convert(Image.FORMAT_RGBA8)
	var b := sub.get_data()
	var w := sub.get_width()
	var h := sub.get_height()
	var count := w * h
	for i in range(count):
		var idx := i * 4
		if b[idx + 3] < 35:
			continue
		var r := float(b[idx]) / 255.0
		var g_c := float(b[idx + 1]) / 255.0
		var bl := float(b[idx + 2]) / 255.0
		var lum := 0.299 * r + 0.587 * g_c + 0.114 * bl
		if lum < 0.16:
			continue # conservar contorno oscuro 1px
		# Detectar pixeles de piel (calida durazno/canela en ref_hairs/ref_bodies) vs cabello
		var is_skin := (r > 0.58 and g_c > 0.36 and r > bl + 0.14 and lum > 0.42)
		if is_skin:
			var sc := _shade(skin_col, clampf(lum / 0.72, 0.65, 1.15))
			b[idx] = clampi(int(sc.r * 255.0), 0, 255)
			b[idx + 1] = clampi(int(sc.g * 255.0), 0, 255)
			b[idx + 2] = clampi(int(sc.b * 255.0), 0, 255)
		elif tint_hair:
			var hc := _shade(hair_col, clampf(lum / 0.32, 0.60, 1.45))
			b[idx] = clampi(int(hc.r * 255.0), 0, 255)
			b[idx + 1] = clampi(int(hc.g * 255.0), 0, 255)
			b[idx + 2] = clampi(int(hc.b * 255.0), 0, 255)
	sub.set_data(w, h, false, Image.FORMAT_RGBA8, b)
	return sub


static func render_portrait_64(g: Dictionary) -> Image:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var is_female := int(g.get("sex", 0)) == 1
	var skin: Color = g["skin_tone"]
	var skin_sh := _shade(skin, 0.78)
	var hair: Color = g["hair_color"]
	var fhair: Color = g.get("facial_hair_color", hair)

	# 1. Base de cuello/torso extraida de ref_bodies_6.png (sin duplicar la cabeza!)
	var bodies_img := TEX_REF_BODIES.get_image()
	bodies_img.convert(Image.FORMAT_RGBA8)
	var b_slot := 1 if is_female else 0
	var body_full := _tint_strip_piece(bodies_img, Rect2i(b_slot * 64, 0, 64, 64), hair, skin, false)
	var torso_crop := body_full.get_region(Rect2i(10, 29, 44, 27))
	torso_crop.resize(56, 33, Image.INTERPOLATE_NEAREST)
	img.blend_rect(torso_crop, Rect2i(0, 0, 56, 33), Vector2i(4, 31))

	# 2. Marcas corporales, cicatrices y tatuajes visibles sobre pecho/cara
	var mark := int(g.get("freckles", 0))
	if mark == 1:
		for px_p: Vector2i in [Vector2i(23, 25), Vector2i(25, 26), Vector2i(39, 25), Vector2i(41, 26)]:
			img.set_pixel(px_p.x, px_p.y, _shade(skin, 0.65))
	elif mark >= 2:
		_ellipse(img, 24, 48, 2.5, 2.0, _shade(skin, 0.72))
		_ellipse(img, 40, 22, 2.0, 1.8, _shade(skin, 0.72))

	if int(g.get("body_scar", 0)) == 1:
		for i in range(7):
			img.set_pixel(28 + i, 45 + i, Color("#b8545c"))
	elif int(g.get("body_scar", 0)) >= 2:
		for i in range(6):
			img.set_pixel(19 + i, 48 + i / 2, Color("#b8545c"))

	var tat := int(g.get("tattoo", 0))
	if tat == 1:
		_rect(img, 18, 46, 21, 52, Color("#245a7a"))
		_rect(img, 42, 46, 45, 52, Color("#245a7a"))
	elif tat >= 2:
		_rect(img, 17, 50, 22, 51, Color("#245a7a"))
		_rect(img, 41, 50, 46, 51, Color("#245a7a"))

	# 3. Cabello real extraido (0..8) superpuesto limpio sobre la cabeza con su tinte!
	var h_st := clampi(int(g.get("hair_style", 1)), 0, 8)
	var hairs_img := TEX_REF_HAIRS.get_image()
	hairs_img.convert(Image.FORMAT_RGBA8)
	var head_piece := _tint_strip_piece(hairs_img, Rect2i(h_st * 64, 0, 64, 64), hair, skin, true)
	head_piece.resize(40, 40, Image.INTERPOLATE_NEAREST)
	img.blend_rect(head_piece, Rect2i(0, 0, 40, 40), Vector2i(12, 0))

	# 4. Orejas elficas/grandes, frente cenuda, ojos heterocromia, nariz, boca y barba sobre el rostro
	var fh_idx := clampi(int(g.get("forehead_height", 1)), 0, 3)
	if fh_idx == 3:
		_rect(img, 24, 17, 39, 18, skin_sh)

	var ear_t := int(g.get("ear_type", 0))
	if ear_t == 2:
		for st_i in range(4):
			_rect(img, 18 - st_i, 20 - st_i / 2, 19 - st_i, 22 - st_i / 2, skin)
			_rect(img, 44 + st_i, 20 - st_i / 2, 45 + st_i, 22 - st_i / 2, skin)

	var ey := 22 + int(g.get("eye_height", 0))
	var sp := 4 + clampi(int(g.get("eye_spacing", 0)), -1, 2)
	var e_st := clampi(int(g.get("eye_style", 0)), 0, 3)
	for side: int in [-1, 1]:
		var ex: int = 32 + side * sp
		var ecol: Color = g["left_eye_color"] if side == -1 else g["right_eye_color"]
		if e_st == 1:
			_rect(img, ex - 1, ey, ex + 1, ey + 1, ecol)
			_rect(img, ex - 1, ey - 1, ex + 1, ey - 1, OUTLINE)
		elif e_st == 2:
			_rect(img, ex - 1, ey - 1, ex + 1, ey + 1, Color.WHITE)
			img.set_pixel(ex, ey, ecol)
		else:
			_rect(img, ex - 1, ey - 1, ex + 1, ey + 1, ecol)
			img.set_pixel(ex, ey - 1, Color.WHITE)
		if is_female:
			img.set_pixel(ex - 2 if side == -1 else ex + 2, ey - 1, OUTLINE)

	if int(g.get("face_scar", 0)) > 0:
		for i in range(5):
			img.set_pixel(35 + i / 2, 19 + i, Color("#b8545c"))

	var b_st := clampi(int(g.get("beard_style", 0)), 0, 5)
	if b_st == 1:
		for sx in range(27, 37, 2):
			img.set_pixel(sx, 29, _shade(fhair, 0.85))
	elif b_st == 2:
		_ellipse(img, 32, 30, 3.2, 2.2, fhair)
	elif b_st in [3, 4]:
		_ellipse(img, 32, 30, 6.2, 2.8, fhair)
	elif b_st == 5:
		img.set_pixel(32, 31, OUTLINE)

	# 5. Prenda equipada real extraida de ref_clothes_9.png mostrada en esquina inferior del retrato
	var eq: Array = g.get("equipped_clothes", [])
	if not eq.is_empty():
		var clothes_img := TEX_REF_CLOTHES.get_image()
		clothes_img.convert(Image.FORMAT_RGBA8)
		var id_order := ["vest", "wrap", "trousers", "loincloth", "tunic", "sash", "bracers", "sandals", "boots"]
		for k in range(mini(eq.size(), 2)):
			var ci := id_order.find(str(eq[k]))
			if ci >= 0:
				var icon := clothes_img.get_region(Rect2i(ci * 64, 0, 64, 64))
				icon.resize(24, 24, Image.INTERPOLATE_NEAREST)
				img.blend_rect(icon, Rect2i(0, 0, 24, 24), Vector2i(2 + k * 38, 39))

	return img


static func render_world_sprite_sheet(g: Dictionary) -> Image:
	# Compone sobre el spritesheet autentico 256x1760 (4x22 de 64x80) extrayendo paleta original y recolorando limpiamente
	var base_tex: Texture2D = TEX_FEMALE_BASE if int(g.get("sex", 0)) == 1 else TEX_MALE_BASE
	var sheet := base_tex.get_image()
	sheet.convert(Image.FORMAT_RGBA8)

	var W := 64
	var H := 80
	var ROWS := 22
	var sheet_w := 4 * W
	var sheet_h := ROWS * H
	var skin: Color = g["skin_tone"]
	var hair: Color = g["hair_color"]
	var col_a: Color = g.get("cloth_color_a", Color("#7c5438"))
	var col_b: Color = g.get("cloth_color_b", Color("#4f5d48"))

	var use_vil := bool(g.get("use_village_outfit", false))
	var v_id := clampi(int(g.get("village", 0)), 0, 4)
	if use_vil:
		match v_id:
			0: col_a = Color("#4c863e"); col_b = Color("#5a4432")
			1: col_a = Color("#36723a"); col_b = Color("#48382a")
			2: col_a = Color("#6c8098"); col_b = Color("#3e4654")
			3: col_a = Color("#d4ae60"); col_b = Color("#8e6c38")

	var eq: Array = g.get("equipped_clothes", [])
	var has_torso := use_vil or eq.has("tunic") or eq.has("vest") or eq.has("wrap") or int(g.get("top", 0)) > 0
	var has_legs := use_vil or eq.has("trousers") or eq.has("loincloth") or int(g.get("pants", 0)) > 0
	if not use_vil:
		if eq.has("vest"): col_a = Color("#7c5438")
		elif eq.has("wrap"): col_a = Color("#dfd7c4")
		elif eq.has("tunic"): col_a = Color("#cfc6b2")
		if eq.has("loincloth"): col_b = Color("#c8b694")
		elif eq.has("trousers"): col_b = Color("#58604c")

	var target_torso := col_a if has_torso else skin
	var target_legs := col_b if has_legs else Color("#4e4652") # ropa interior neutra si no hay pantalon

	var b := sheet.get_data()
	var total := sheet_w * sheet_h
	for i in range(total):
		var idx := i * 4
		if b[idx + 3] < 30:
			continue
		var r := float(b[idx]) / 255.0
		var gc := float(b[idx + 1]) / 255.0
		var bl := float(b[idx + 2]) / 255.0
		var lum := 0.299 * r + 0.587 * gc + 0.114 * bl
		if lum < 0.17:
			continue

		if r > gc + 0.06 and gc > bl + 0.05 and r < 0.72 and r > 0.26:
			# Cabello castano original
			var hc := _shade(hair, clampf(lum / 0.45, 0.55, 1.38))
			b[idx] = clampi(int(hc.r * 255.0), 0, 255)
			b[idx + 1] = clampi(int(hc.g * 255.0), 0, 255)
			b[idx + 2] = clampi(int(hc.b * 255.0), 0, 255)
		elif r > 0.54 and gc > 0.50 and bl > 0.36 and (r - bl) < 0.22:
			# Tunica crema original
			var tc := _shade(target_torso, clampf(lum / 0.72, 0.60, 1.25))
			b[idx] = clampi(int(tc.r * 255.0), 0, 255)
			b[idx + 1] = clampi(int(tc.g * 255.0), 0, 255)
			b[idx + 2] = clampi(int(tc.b * 255.0), 0, 255)
		elif r > 0.20 and r < 0.52 and r > bl + 0.04 and gc < 0.42:
			# Pantalon/botas oscuras originales
			var lc := _shade(target_legs, clampf(lum / 0.36, 0.55, 1.35))
			b[idx] = clampi(int(lc.r * 255.0), 0, 255)
			b[idx + 1] = clampi(int(lc.g * 255.0), 0, 255)
			b[idx + 2] = clampi(int(lc.b * 255.0), 0, 255)
		elif r > 0.65 and gc > 0.42 and r > bl + 0.14:
			# Piel durazno original -> 6 tonos piel
			var sc := _shade(skin, clampf(lum / 0.74, 0.62, 1.16))
			b[idx] = clampi(int(sc.r * 255.0), 0, 255)
			b[idx + 1] = clampi(int(sc.g * 255.0), 0, 255)
			b[idx + 2] = clampi(int(sc.b * 255.0), 0, 255)

	sheet.set_data(sheet_w, sheet_h, false, Image.FORMAT_RGBA8, b)
	return sheet
