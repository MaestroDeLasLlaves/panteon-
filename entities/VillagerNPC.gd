extends Node2D
## Aldeano NPC animado con sprites de Ninja Adventure y reaccion visual a Fe, Miedo y Herejia.

enum State {
	TRABAJANDO,
	REZANDO,
	HUYENDO,
	REBELDE,
}

const TEX_VILLAGER := preload("res://assets/sprites/characters/samurai_green.png")
const TEX_SHADOW := preload("res://assets/sprites/characters/shadow.png")

var entity_label: String = "Aldeano"
var body_color: Color = Color.WHITE
var move_speed: float = 48.0
var state: int = State.TRABAJANDO

var _sprite: Sprite2D
var _shadow: Sprite2D
var _target_pos: Vector2
var _wait_timer: float = 0.0
var _thought_timer: float = 0.0
var _walk_frame: float = 0.0
var _facing_col: int = 0


func _ready() -> void:
	_shadow = Sprite2D.new()
	_shadow.texture = TEX_SHADOW
	_shadow.scale = Vector2(1.9, 1.9)
	_shadow.position = Vector2(0, 10)
	add_child(_shadow)

	_sprite = Sprite2D.new()
	_sprite.texture = TEX_VILLAGER
	_sprite.hframes = 4
	_sprite.vframes = 7
	_sprite.scale = Vector2(2.1, 2.1)
	_sprite.position = Vector2(0, -3)
	_sprite.modulate = body_color
	add_child(_sprite)

	_pick_new_target()


func _process(delta: float) -> void:
	_thought_timer += delta
	if _thought_timer >= 3.0:
		_thought_timer = 0.0
		_evaluate_state()

	if _wait_timer > 0.0:
		_wait_timer -= delta
		_sprite.frame_coords = Vector2i(_facing_col, 0)
		queue_redraw()
		return

	var current_speed := move_speed * (1.8 if state == State.HUYENDO else 1.0)
	var dir := _target_pos - position
	if dir.length() < 10.0:
		_wait_timer = randf_range(0.6, 2.0)
		_pick_new_target()
	else:
		var n := dir.normalized()
		if abs(n.x) > abs(n.y):
			_facing_col = 3 if n.x > 0.0 else 2
		else:
			_facing_col = 0 if n.y > 0.0 else 1
		_walk_frame = fmod(_walk_frame + delta * 6.5, 4.0)
		_sprite.frame_coords = Vector2i(_facing_col, int(floor(_walk_frame)))
		position += n * current_speed * delta

	position.x = clampf(position.x, -400.0, 900.0)
	position.y = clampf(position.y, -400.0, 900.0)
	queue_redraw()


func _evaluate_state() -> void:
	if WorldState.miedo >= 65:
		state = State.HUYENDO
		_sprite.modulate = Color("#90e0ef")
	elif WorldState.herejia >= 55:
		state = State.REBELDE
		_sprite.modulate = Color("#ff8fa3")
	elif WorldState.fe >= 65 and randf() < 0.45:
		state = State.REZANDO
		_sprite.modulate = Color("#ffe699")
		_target_pos = Vector2(256 + randf_range(-60, 60), 256 + randf_range(-60, 60))
	else:
		state = State.TRABAJANDO
		_sprite.modulate = body_color


func _pick_new_target() -> void:
	if state == State.REZANDO:
		_target_pos = Vector2(256 + randf_range(-70, 70), 256 + randf_range(-70, 70))
		return
	_target_pos = Vector2(
		clampf(position.x + randf_range(-160, 160), 40.0, 470.0),
		clampf(position.y + randf_range(-160, 160), 40.0, 470.0)
	)


func _draw() -> void:
	if state == State.REZANDO:
		draw_circle(Vector2(0, -24), 5.0, Color.GOLD, false, 1.5)
	elif state == State.REBELDE:
		draw_line(Vector2(10, 4), Vector2(12, -16), Color("#f77f00"), 2.0)

	draw_string(ThemeDB.fallback_font, Vector2(-32, -26), entity_label, HORIZONTAL_ALIGNMENT_CENTER, 64, 9, Color("#edf2f4"))
