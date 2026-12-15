extends Node2D
## Aldeano NPC animado con sprites de Ninja Adventure y reaccion visual a Fe, Miedo y Herejia.

enum State {
	TRABAJANDO,
	REZANDO,
	HUYENDO,
	REBELDE,
}

const TEX_VILLAGER := preload("res://assets/sprites/characters/samurai_green_hd.png")
const TEX_SHADOW := preload("res://assets/sprites/characters/shadow.png")
const WATER_FX := preload("res://entities/WaterFXHelper.gd")
const GENETICS := preload("res://entities/character_editor/CharacterGenetics.gd")
const COMPOSER := preload("res://entities/character_editor/CharacterComposer.gd")

var entity_label: String = "Aldeano"
var village_id: int = 0 # 0=Central, 1=Bosque, 2=Montana, 3=Desierto, 4=Aldea Libre
var genetics: Dictionary = {}
var personal_faith: int = 50
var age: int = 25
var profession: String = "Labrador"
var personality: String = "Sereno"
var background: String = ""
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
var _anim_t: float = 0.0
var _water_depth: int = 0
var _ripple_timer: float = 0.0
var _ripples: Array[Dictionary] = []
var _water_particles: CPUParticles2D


func _ready() -> void:
	_shadow = Sprite2D.new()
	_shadow.texture = TEX_SHADOW
	_shadow.scale = Vector2(1.9, 1.9)
	_shadow.position = Vector2(0, 10)
	add_child(_shadow)

	_sprite = Sprite2D.new()
	if genetics.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(name + str(position))
		genetics = GENETICS.create_villager_genetics(village_id, rng)
	personal_faith = int(genetics.get("personal_faith", 50))
	age = int(genetics.get("age", 25))
	profession = str(genetics.get("profession", "Labrador"))
	personality = str(genetics.get("personality", "Sereno"))
	background = str(genetics.get("background", ""))
	if entity_label == "Aldeano":
		entity_label = "%s (%s)" % [str(genetics.get("char_name", "Aldeano")), profession]
	var custom_sheet := COMPOSER.render_world_sprite_sheet(genetics)
	_sprite.texture = ImageTexture.create_from_image(custom_sheet)
	_sprite.hframes = 4
	_sprite.vframes = 22
	_sprite.scale = Vector2(0.56, 0.56)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.position = Vector2(0, -13)
	_sprite.modulate = body_color
	add_child(_sprite)
	WATER_FX.attach_water_shader(_sprite)

	_water_particles = WATER_FX.create_splash_particles(self)

	_pick_new_target()


func _process(delta: float) -> void:
	_anim_t += delta
	_thought_timer += delta
	if _thought_timer >= 3.0:
		_thought_timer = 0.0
		_evaluate_state()

	WATER_FX.sync_elevation_depth(self, false)
	_water_depth = WATER_FX.query_water_depth(self)
	var water_factor := 0.62 if _water_depth >= 3 else (0.74 if _water_depth == 2 else (0.85 if _water_depth == 1 else 1.0))
	var is_moving := false

	if _wait_timer > 0.0:
		_wait_timer -= delta
		_sprite.frame_coords = Vector2i(_facing_col, 0)
	else:
		var current_speed := move_speed * (1.8 if state == State.HUYENDO else 1.0) * water_factor
		var dir := _target_pos - position
		if dir.length() < 10.0:
			_wait_timer = randf_range(0.6, 2.0)
			_pick_new_target()
		else:
			is_moving = true
			var n := dir.normalized()
			if abs(n.x) > abs(n.y):
				_facing_col = 3 if n.x > 0.0 else 2
			else:
				_facing_col = 0 if n.y > 0.0 else 1
			_walk_frame = fmod(_walk_frame + delta * 6.5, 4.0)
			_sprite.frame_coords = Vector2i(_facing_col, 7 if _water_depth >= 3 else int(floor(_walk_frame)))
			var step := n * current_speed * delta
			var moved := WATER_FX.move_with_world_collision(self, step, 9.0, false)
			if moved.length() < step.length() * 0.25:
				_pick_new_target()

	if _water_depth >= 3:
		_sprite.frame_coords = Vector2i(_facing_col, 20 + (int(floor(_anim_t * 5.0)) % 2))
	elif not is_moving:
		if state == State.REBELDE and fmod(_anim_t, 2.2) < 0.35:
			_sprite.frame_coords = Vector2i(_facing_col, 13 if fmod(_anim_t, 0.35) > 0.14 else 12)
		elif state == State.REZANDO:
			_sprite.frame_coords = Vector2i(_facing_col, 16)
		else:
			_sprite.frame_coords = Vector2i(_facing_col, 0)
	else:
		_walk_frame = fmod(_walk_frame + delta * (11.5 if state == State.HUYENDO else 6.5), 4.0)
		var f_idx := int(floor(_walk_frame))
		if _water_depth in [1, 2]:
			_sprite.frame_coords = Vector2i(_facing_col, 19 if f_idx % 2 == 0 else 1 + f_idx)
		elif state == State.HUYENDO:
			_sprite.frame_coords = Vector2i(_facing_col, 5 + f_idx)
		else:
			_sprite.frame_coords = Vector2i(_facing_col, 1 + f_idx)

	if _water_particles:
		_water_particles.emitting = (_water_depth > 0 and is_moving)
	_ripple_timer = WATER_FX.update_ripples(self, _ripples, _ripple_timer, _water_depth, is_moving, false, delta)
	var base_mod := body_color
	if state == State.HUYENDO:
		base_mod = Color("#90e0ef")
	elif state == State.REBELDE:
		base_mod = Color("#ff8fa3")
	elif state == State.REZANDO:
		base_mod = Color("#ffe699")
	WATER_FX.apply_depth_pose(_sprite, _shadow, _water_depth, _anim_t, is_moving, -13.0, base_mod, false)

	position.x = clampf(position.x, -400.0, 900.0)
	position.y = clampf(position.y, -400.0, 900.0)
	queue_redraw()


func _evaluate_state() -> void:
	var eff_faith := clampi(int((WorldState.fe + personal_faith) * 0.5), 0, 100)
	if WorldState.miedo >= 65 and personality != "Valiente":
		state = State.HUYENDO
		_sprite.modulate = Color("#90e0ef")
	elif WorldState.herejia >= 55 or (eff_faith < 25 and WorldState.herejia >= 30):
		state = State.REBELDE
		_sprite.modulate = Color("#ff8fa3")
	elif eff_faith >= 68 and randf() < 0.55:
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
	WATER_FX.draw_water_fx(self, _ripples, _water_depth)
	if state == State.REZANDO:
		draw_circle(Vector2(0, -24), 5.0, Color.GOLD, false, 1.5)
	elif state == State.REBELDE:
		draw_line(Vector2(10, 4), Vector2(12, -16), Color("#f77f00"), 2.0)

	draw_string(ThemeDB.fallback_font, Vector2(-32, -26), entity_label, HORIZONTAL_ALIGNMENT_CENTER, 64, 9, Color("#edf2f4"))
