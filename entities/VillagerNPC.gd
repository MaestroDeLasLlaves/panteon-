extends Node2D
## Entidad NPC basica con deambular autonomo y etiqueta visible.

var entity_label: String = "Aldeano"
var body_color: Color = Color("#e8c39e")
var move_speed: float = 42.0

var _target_pos: Vector2
var _wait_timer: float = 0.0


func _ready() -> void:
	_pick_new_target()


func _process(delta: float) -> void:
	if _wait_timer > 0.0:
		_wait_timer -= delta
		return

	var dir := _target_pos - position
	if dir.length() < 8.0:
		_wait_timer = randf_range(0.8, 2.5)
		_pick_new_target()
	else:
		position += dir.normalized() * move_speed * delta
	queue_redraw()


func _pick_new_target() -> void:
	_target_pos = Vector2(
		clampf(position.x + randf_range(-120, 120), 40, 1240),
		clampf(position.y + randf_range(-120, 120), 60, 680)
	)


func _draw() -> void:
	draw_circle(Vector2.ZERO, 9.0, body_color)
	draw_circle(Vector2.ZERO, 9.0, Color.BLACK, false, 1.5)
	draw_string(ThemeDB.fallback_font, Vector2(-24, -14), entity_label, HORIZONTAL_ALIGNMENT_CENTER, 60, 10, Color.WHITE)
