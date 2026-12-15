class_name ZeldaTheme
extends RefCounted
## Tema tipografico y visual inspirado en Zelda: Spirit Tracks (pergamino calido, bronce y contorno oscuro).

static var _font: SystemFont = null


static func get_adventure_font() -> Font:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray([
			"Palatino Linotype",
			"Book Antiqua",
			"Georgia",
			"Gabriola",
			"Times New Roman",
		])
		_font.font_weight = 700
		_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	return _font


static func style_label(lbl: Label, size: int = 14, color: Color = Color("#fff6d6")) -> void:
	lbl.add_theme_font_override("font", get_adventure_font())
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color("#1c120a"))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.01, 0.75))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)


static func make_parchment_box(dark: bool = true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.11, 0.08, 0.94) if dark else Color("#f2e3c2")
	sb.border_color = Color("#c89b3c") if dark else Color("#7a4b24")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func style_button(btn: Button, size: int = 14, accent: Color = Color("#d4a359")) -> void:
	var n := make_parchment_box(true)
	n.bg_color = Color("#2b2117")
	n.border_color = accent
	n.set_border_width_all(2)
	n.content_margin_left = 12
	n.content_margin_right = 12
	n.content_margin_top = 7
	n.content_margin_bottom = 7

	var h := n.duplicate()
	h.bg_color = Color("#3d2f20")
	h.border_color = Color("#ffd166")

	var p := n.duplicate()
	p.bg_color = Color("#1c150e")
	p.shadow_size = 1

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_font_override("font", get_adventure_font())
	btn.add_theme_font_size_override("font_size", size)
	btn.add_theme_color_override("font_color", Color("#fff6d6"))
	btn.add_theme_color_override("font_hover_color", Color("#ffd166"))
	btn.add_theme_color_override("font_outline_color", Color("#1c120a"))
	btn.add_theme_constant_override("outline_size", 3)
