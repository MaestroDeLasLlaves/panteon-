extends Node2D
## Entidad NPC autonoma que reacciona a Fe, Miedo, Herejia y zonas de peligro.

enum State {
	TRABAJANDO,
	REZANDO,
	HUYENDO,
	REBELDE,
}

var entity_label: String = "Aldeano"
var body_color: Color = Color("#e8c39e")
var move_speed: float = 48.0
var state: int = State.TRABAJANDO

var _target_pos: Vector2
var _wait_timer: float = 0.0
var _thought_timer: float = 0.0


func _ready() -> void:
	_pick_new_target()


func _process(delta: float) -> void:
	_thought_timer += delta
	if _thought_timer >= 3.0:
		_thought_timer = 0.0
		_evaluate_state()

	if _wait_timer > 0.0:
		_wait_timer -= delta
		return

	var current_speed := move_speed * (1.8 if state == State.HUYENDO else 1.0)
	var dir := _target_pos - position
	if dir.length() < 10.0:
		_wait_timer = randf_range(0.6, 2.0)
		_pick_new_target()
	else:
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
		_target_pos = Vector2(1420 + randf_range(-50, 50), 560 + randf_range(-50, 50)) # Templo
	else:
		state = State.TRABAJANDO


func _pick_new_target() -> void:
	if state == State.REZANDO:
		_target_pos = Vector2(1420 + randf_range(-60, 60), 560 + randf_range(-60, 60))
		return
	_target_pos = Vector2(
		clampf(position.x + randf_range(-180, 180), 60.0, 2340.0),
		clampf(position.y + randf_range(-180, 180), 60.0, 1540.0)
	)


func _draw() -> void:
	var outline := Color.BLACK
	if state == State.REBELDE:
		outline = Color.RED
	elif state == State.REZANDO:
		outline = Color.GOLD
	elif state == State.HUYENDO:
		outline = Color.CYAN

	draw_circle(Vector2.ZERO, 9.0, body_color)
	draw_circle(Vector2.ZERO, 9.0, outline, false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(-28, -14), entity_label, HORIZONTAL_ALIGNMENT_CENTER, 70, 10, Color.WHITE)
