class_name UIKit
extends RefCounted
## Utilidades para construir interfaces por código con un estilo táctico coherente.

const BG := Color(0.04, 0.06, 0.09, 0.84)
const BORDER := Color(0.0, 0.53, 1.0, 0.9)
const TEXT := Color(0.92, 0.95, 1.0)
const MUTED := Color(0.62, 0.68, 0.78)
const OK := Color(0.35, 0.9, 0.5)
const WARN := Color(1.0, 0.78, 0.25)
const BAD := Color(1.0, 0.35, 0.3)


static func style(bg: Color = BG, border: Color = BORDER, radius: int = 10, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	sb.anti_aliasing = true
	return sb


## Panel con una franja de color a la izquierda (avisos y mensajes).
static func accent_panel(accent: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := style(BG, accent, 8, 0)
	sb.border_width_left = 4
	sb.content_margin_left = 14
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func panel(bg: Color = BG, border: Color = BORDER) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(bg, border))
	return p


static func label(text: String, size: int = 16, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, size: int = 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", style(Color(0.10, 0.14, 0.2, 0.95), BORDER, 5))
	b.add_theme_stylebox_override("hover", style(Color(0.0, 0.35, 0.65, 0.95), Color.WHITE, 5))
	b.add_theme_stylebox_override("pressed", style(Color(0.0, 0.25, 0.5, 1.0), Color.WHITE, 5))
	b.add_theme_color_override("font_color", TEXT)
	b.focus_mode = Control.FOCUS_NONE
	return b


static func rich(size: int = 15) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.scroll_active = true
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", TEXT)
	return r
