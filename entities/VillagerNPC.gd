extends Node3D
## Aldeano NPC 3D animado con modelos Quaternius, paleta genetica y reaccion a Fe, Miedo y Herejia.

enum State {
	TRABAJANDO,
	REZANDO,
	HUYENDO,
	REBELDE,
}

const WATER_FX := preload("res://entities/WaterFXHelper.gd")
const TOON_3D := preload("res://world/ToonAssets3D.gd")
const QUAT := preload("res://world/QuaterniusCatalog.gd")
const GENETICS := preload("res://entities/character_editor/CharacterGenetics.gd")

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

var _model_root: Node3D
var _anim_player: AnimationPlayer
var _shadow: MeshInstance3D
var _label_3d: Label3D
var _halo_mesh: MeshInstance3D
var _target_pos: Vector3
var _wait_timer: float = 0.0
var _thought_timer: float = 0.0
var _anim_t: float = 0.0
var _water_depth: int = 0
var _water_particles: CPUParticles3D
var _desired_yaw: float = 0.0


func _ready() -> void:
	_shadow = TOON_3D.create_shadow_disc(0.36)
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

	var model_id := str(genetics.get("model_id", GENETICS.resolve_model_id(genetics)))
	_model_root = QUAT.spawn_character(model_id, genetics)
	add_child(_model_root)
	_anim_player = QUAT.find_animation_player(_model_root)
	var npc_wpn := "sword" if profession == "Guardia" else ("spear" if profession == "Cazador" else ("book" if profession in ["Erudito", "Monje"] else ("axe" if profession == "Herrero" else "")))
	if npc_wpn != "":
		QUAT.attach_equipment(_model_root, model_id, npc_wpn, profession == "Guardia")
	else:
		QUAT.hide_builtin_weapons(_model_root)

	_halo_mesh = TOON_3D._add_part(self, TOON_3D._cyl_mesh(0.22, 0.22, 0.05, 12), TOON_3D.mat("villager_halo", Color("#ffd166"), 0.2, 1.5), Vector3(0, 1.62, 0), Vector3.ZERO, false)
	_halo_mesh.visible = false

	_label_3d = Label3D.new()
	_label_3d.text = entity_label
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.font_size = 14
	_label_3d.pixel_size = 0.0058
	_label_3d.outline_size = 5
	_label_3d.outline_modulate = Color(0.05, 0.06, 0.09, 0.92)
	_label_3d.modulate = Color("#edf2f4")
	_label_3d.position = Vector3(0, 1.56, 0)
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

	var actual_spd := 0.0
	if _wait_timer > 0.0:
		_wait_timer -= delta
	else:
		var current_speed := move_speed * (1.85 if state == State.HUYENDO else 1.0) * water_factor
		var dir := _target_pos - position
		dir.y = 0.0
		if dir.length() < 0.35:
			_wait_timer = randf_range(0.6, 2.0)
			_pick_new_target()
		else:
			var n := dir.normalized()
			_desired_yaw = atan2(n.x, n.z)
			var step := n * current_speed * delta
			var moved := WATER_FX.move_with_world_collision(self, step, 0.28, false)
			actual_spd = Vector2(moved.x, moved.z).length() / maxf(delta, 0.001)
			is_moving = actual_spd > 0.20
			if moved.length() < step.length() * 0.25:
				_pick_new_target()

	if _model_root:
		_model_root.rotation.y = lerp_angle(_model_root.rotation.y, _desired_yaw, clampf(delta * 10.0, 0.0, 1.0))
		_model_root.position.y = -0.25 if _water_depth >= 3 else (-0.12 if _water_depth == 2 else 0.0)

	if _shadow:
		_shadow.visible = (_water_depth == 0)

	if _anim_player:
		if is_moving:
			if state == State.HUYENDO or actual_spd > 2.6:
				QUAT.play_anim(_anim_player, ["Run", "Walk"], clampf(actual_spd / 4.2, 0.65, 1.5), true)
			else:
				QUAT.play_anim(_anim_player, ["Walk", "Run"], clampf(actual_spd / 2.2, 0.55, 1.4), true)
		else:
			if state == State.REZANDO:
				QUAT.play_anim(_anim_player, ["Wave", "Idle", "Idle_Neutral"], 0.8, true)
			elif state == State.REBELDE and fmod(_anim_t, 2.5) < 0.5:
				QUAT.play_anim(_anim_player, ["Punch", "Punch_Left", "Idle"], 1.0, true)
			else:
				QUAT.play_anim(_anim_player, ["Idle", "Idle_Neutral"], 1.0, true)

	if _water_particles:
		_water_particles.emitting = (_water_depth > 0 and is_moving)

	if _halo_mesh:
		_halo_mesh.visible = (state == State.REZANDO)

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
