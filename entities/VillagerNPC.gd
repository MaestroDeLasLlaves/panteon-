extends Node2D
## Entidad NPC autonoma con sombra, cuerpo/cabeza y reaccion visual a Fe, Miedo y Herejia.

enum State {
	TRABAJANDO,
	REZANDO,
	HUYENDO,
	REBELDE,
}

var entity_label: String = "Aldeano"
var body_color: Color = Color("#c89f72")
var move_speed: float = 48.0
var state: int = State.TRABAJANDO

var _target_pos: Vector2
var _wait_timer: float = 0.0
var _thought_timer: float = 0.0
var _walk_t: float = 0.0


func _ready() -> void:
	_walk_t = randf() * 6.0
	_pick_new_target()


func _process(delta: float) -> void:
	_thought_timer += delta
	if _thought_timer >= 3.0:
		_thought_timer = 0.0
		_evaluate_state()

	if _wait_timer > 0.0:
		_wait_timer -= delta
		queue_redraw()
		return

	var current_speed := move_speed * (1.8 if state == State.HUYENDO else 1.0)
	var dir := _target_pos - position
	if dir.length() < 10.0:
		_wait_timer = randf_range(0.6, 2.0)
		_pick_new_target()
	else:
		_walk_t += delta * 9.0
		position += dir.normalized() * current_speed * delta

	position.x = clampf(position.x, 40.0, 2360.0)
	position.y = clampf(position.y, 40.0, 1560.0)
	queue_redraw()


func _evaluate_state() -> void:
	if WorldState.miedo >= 65:
		state = State.HUYENDO
	elif WorldState.herejia >= 55:
		state = State.REBELDE
	elif WorldState.fe >= 65 and randf() < 0.45:
		state = State.REZANDO
		_target_pos = Vector2(1440 + randf_range(-50, 50), 480 + randf_range(-50, 50))
	else:
		state = State.TRABAJANDO


func _pick_new_target() -> void:
	if state == State.REZANDO:
		_target_pos = Vector2(1440 + randf_range(-60, 60), 480 + randf_range(-60, 60))
		return
	_target_pos = Vector2(
		clampf(position.x + randf_range(-180, 180), 60.0, 2340.0),
		clampf(position.y + randf_range(-180, 180), 60.0, 1540.0)
	)


func _draw() -> void:
	var bob := sin(_walk_t) * 1.5 if _wait_timer <= 0.0 else 0.0
	var outline := Color(0, 0, 0, 0.7)
	var tunic_col := body_color
	if state == State.REBELDE:
		outline = Color("#e63946")
		tunic_col = Color("#8d2b3a")
	elif state == State.REZANDO:
		outline = Color.GOLD
	elif state == State.HUYENDO:
		outline = Color("#4cc9f0")

	draw_circle(Vector2(2, 9), 8.0, Color(0, 0, 0, 0.28))
	draw_circle(Vector2(0, 1 + bob * 0.4), 7.5, tunic_col)
	draw_circle(Vector2(0, 1 + bob * 0.4), 7.5, outline, false, 1.5)
	draw_circle(Vector2(0, -7 + bob), 5.0, Color("#f1d2b6"))
	draw_circle(Vector2(0, -7 + bob), 5.0, Color(0, 0, 0, 0.5), false, 1.0)

	if state == State.REZANDO:
		draw_circle(Vector2(0, -14 + bob), 4.0, Color.GOLD, false, 1.5)
	elif state == State.REBELDE:
		draw_line(Vector2(7, 2), Vector2(9, -11 + bob), Color("#f77f00"), 2.0)

	draw_string(ThemeDB.fallback_font, Vector2(-32, -16 + bob), entity_label, HORIZONTAL_ALIGNMENT_CENTER, 64, 9, Color("#edf2f4"))
