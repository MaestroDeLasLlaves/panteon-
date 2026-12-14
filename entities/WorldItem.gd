extends Node2D
## Objeto fisico en el suelo generado por Gemini o la Forja Libre.

var item_name: String = "Reliquia"
var item_effect: String = "Efecto misterioso"
var item_color: Color = Color("#ffd166")
var _pulse: float = 0.0


func _process(delta: float) -> void:
	_pulse += delta * 4.0
	var players_node := get_parent().get_parent().get_node_or_null("Players") if get_parent() and get_parent().get_parent() else null
	if players_node:
		for p in players_node.get_children():
			if p.get("role") != WorldState.Role.DIOS and p.position.distance_to(position) < 28.0:
				if p.has_method("add_item"):
					p.add_item(item_name, item_effect, item_color.to_html())
					WorldState.add_chronicle("[BOTIN] %s recogio '%s'" % [p.get("player_name"), item_name])
				queue_free()
				return
	queue_redraw()


func _draw() -> void:
	var r := 8.0 + sin(_pulse) * 2.0
	draw_circle(Vector2.ZERO, r + 4.0, Color(item_color.r, item_color.g, item_color.b, 0.25))
	draw_rect(Rect2(Vector2(-6, -6), Vector2(12, 12)), item_color)
	draw_rect(Rect2(Vector2(-6, -6), Vector2(12, 12)), Color.WHITE, false, 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(-45, -14), item_name, HORIZONTAL_ALIGNMENT_CENTER, 90, 10, item_color)
