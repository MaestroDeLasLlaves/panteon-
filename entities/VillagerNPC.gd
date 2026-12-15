extends Node3D
## Aldeano NPC animado en 3D (billboard Sprite3D con genetica 2D conservada) y reaccion a Fe, Miedo y Herejia.

enum State {
	TRABAJANDO,
	REZANDO,
	HUYENDO,
	REBELDE,
}

const WATER_FX := preload("res://entities/WaterFXHelper.gd")
const TOON_3D := preload("res://world/ToonAssets3D.gd")
const GENETICS := preload("res://entities/character_editor/CharacterGenetics.gd")
const COMPOSER := preload("res://entities/character_editor/CharacterComposer.gd")

var entity_label: String = "Aldeano"
var village_id: int = 0
var genetics: Dictionary = {}
var personal_faith: int = 50
var age: int = 25
var profession: String = "Labrador"
var personality: String = "Sereno"
var background: String = ""
var body_color: Color = Color.WHITE
var move_speed: float = 1.55
var state: int = State.TRABAJANDO

var _sprite: MeshInstance3D
var _shadow: MeshInstance3D
var _label_3d: Label3D
var _halo_mesh: MeshInstance3D
var _target_pos: Vector3
var _wait_timer: float = 0.0
var _thought_timer: float = 0.0
var _walk_frame: float = 0.0
var _facing_col: int = 0
var _anim_t: float = 0.0
var _water_depth: int = 0
var _water_particles: CPUParticles3D
var _sprite_h: float = 1.32


func _ready() -> void:
	_shadow = TOON_3D.create_shadow_disc(0.34)
	add_child(_shadow)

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
	var sheet_tex := ImageTexture.create_from_image(custom_sheet)
	_sprite = WATER_FX.create_sprite_billboard(sheet_tex, 4, 22, 1.32, _sprite_h, 0.72)
	add_child(_sprite)

	_halo_mesh = TOON_3D._add_part(self, TOON_3D._cyl_mesh(0.22, 0.22, 0.05, 12), TOON_3D.mat("villager_halo", Color("#ffd166"), 0.2, 1.5), Vector3(0, 1.52, 0), Vector3.ZERO, false)
	_halo_mesh.visible = false

	_label_3d = Label3D.new()
	_label_3d.text = entity_label
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.font_size = 14
	_label_3d.pixel_size = 0.0058
	_label_3d.outline_size = 5
	_label_3d.outline_modulate = Color(0.05, 0.06, 0.09, 0.92)
	_label_3d.modulate = Color("#edf2f4")
	_label_3d.position = Vector3(0, 1.48, 0)
	add_child(_label_3d)

	_water_particles = WATER_FX.create_splash_particles(self)
	_pick_new_target()


func _process(delta: float) -> void:
	_anim_t += delta
	_thought_timer += delta
	if _thought_timer >= 3.0:
		_thought_timer = 0.0
		_evaluate_state()

	WATER_FX.sync_ground_height(self, 0.0, false, delta)
	_water_depth = WATER_FX.query_water_depth(self)
	var water_factor := 0.62 if _water_depth >= 3 else (0.74 if _water_depth == 2 else (0.85 if _water_depth == 1 else 1.0))
	var is_moving := false
	var cur_row := 0

	if _wait_timer > 0.0:
		_wait_timer -= delta
	else:
		var current_speed := move_speed * (1.8 if state == State.HUYENDO else 1.0) * water_factor
		var dir := _target_pos - position
		dir.y = 0.0
		if dir.length() < 0.35:
			_wait_timer = randf_range(0.6, 2.0)
			_pick_new_target()
		else:
			is_moving = true
			var n := dir.normalized()
			if absf(n.x) > absf(n.z):
				_facing_col = 3 if n.x > 0.0 else 2
			else:
				_facing_col = 0 if n.z > 0.0 else 1
			var step := n * current_speed * delta
			var moved := WATER_FX.move_with_world_collision(self, step, 0.28, false)
			if moved.length() < step.length() * 0.25:
				_pick_new_target()

	if _water_depth >= 3:
		cur_row = 20 + (int(floor(_anim_t * 5.0)) % 2)
	elif not is_moving:
		if state == State.REBELDE and fmod(_anim_t, 2.2) < 0.35:
			cur_row = 13 if fmod(_anim_t, 0.35) > 0.14 else 12
		elif state == State.REZANDO:
			cur_row = 16
		else:
			cur_row = 0
	else:
		_walk_frame = fmod(_walk_frame + delta * (11.5 if state == State.HUYENDO else 6.5), 4.0)
		var f_idx := int(floor(_walk_frame))
		if _water_depth in [1, 2]:
			cur_row = 19 if f_idx % 2 == 0 else 1 + f_idx
		elif state == State.HUYENDO:
			cur_row = 5 + f_idx
		else:
			cur_row = 1 + f_idx

	if _water_particles:
		_water_particles.emitting = (_water_depth > 0 and is_moving)

	var base_mod := body_color
	if state == State.HUYENDO:
		base_mod = Color("#90e0ef")
	elif state == State.REBELDE:
		base_mod = Color("#ff8fa3")
	elif state == State.REZANDO:
		base_mod = Color("#ffe699")

	if _halo_mesh:
		_halo_mesh.visible = (state == State.REZANDO)

	WATER_FX.apply_depth_pose(_sprite, _shadow, _water_depth, _anim_t, is_moving, _sprite_h, base_mod, 0.0, _facing_col, cur_row, false, false)

	position.x = clampf(position.x, -12.0, 28.0)
	position.z = clampf(position.z, -12.0, 28.0)


func _evaluate_state() -> void:
	var eff_faith := clampi(int((WorldState.fe + personal_faith) * 0.5), 0, 100)
	if WorldState.miedo >= 65 and personality != "Valiente":
		state = State.HUYENDO
	elif WorldState.herejia >= 55 or (eff_faith < 25 and WorldState.herejia >= 30):
		state = State.REBELDE
	elif eff_faith >= 68 and randf() < 0.55:
		state = State.REZANDO
		_target_pos = Vector3(8.0 + randf_range(-2.0, 2.0), 0.0, 8.0 + randf_range(-2.0, 2.0))
	else:
		state = State.TRABAJANDO


func _pick_new_target() -> void:
	if state == State.REZANDO:
		_target_pos = Vector3(8.0 + randf_range(-2.2, 2.2), 0.0, 8.0 + randf_range(-2.2, 2.2))
		return
	_target_pos = Vector3(
		clampf(position.x + randf_range(-5.0, 5.0), 1.5, 14.5),
		0.0,
		clampf(position.z + randf_range(-5.0, 5.0), 1.5, 14.5)
	)
