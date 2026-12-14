extends Node2D
## Zona de efecto temporal en el mapa (fuego, curacion, veneno, hielo) con tick real.

var effect_type: String = "fuego"
var radius: float = 110.0
var duration: float = 12.0
var intensity: int = 8

var _tick_timer: float = 0.0
var _pulse: float = 0.0


func _process(delta: float) -> void:
	duration -= delta
	_pulse += delta * 5.0
	if duration <= 0.0:
		queue_free()
		return

	_tick_timer += delta
	if _tick_timer >= 1.0:
		_tick_timer = 0.0
		_apply_tick_to_players()

	queue_redraw()


func _apply_tick_to_players() -> void:
	var map := get_parent().get_parent() if get_parent() else null
	if map == null:
		return
	var players_node := map.get_node_or_null("Players")
	if players_node == null:
		return

	for p in players_node.get_children():
		if p.position.distance_to(position) <= radius:
			match effect_type:
				"fuego", "veneno":
					if p.has_method("apply_damage"):
						p.apply_damage(intensity)
				"curacion":
					if p.has_method("apply_heal"):
						p.apply_heal(intensity)
				"hielo":
					p.set("speed_multiplier", 0.55)


func _draw() -> void:
	var col := Color("#ff595e")
	match effect_type:
		"curacion":
			col = Color("#8ac926")
		"veneno":
			col = Color("#9b5de5")
		"hielo":
			col = Color("#00bbf9")

	var alpha := clampf(0.18 + sin(_pulse) * 0.06, 0.08, 0.35)
	draw_circle(Vector2.ZERO, radius, Color(col.r, col.g, col.b, alpha))
	draw_circle(Vector2.ZERO, radius, col, false, 2.5)
	draw_string(ThemeDB.fallback_font, Vector2(-36, 4), effect_type.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 72, 11, Color.WHITE)
