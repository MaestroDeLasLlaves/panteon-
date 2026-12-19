class_name GaitLibrary
extends RefCounted
## Ciclos de andar generados sobre el esqueleto común: cada estilo cambia zancada, rodilla, braceo,
## balanceo de cadera, inclinación y cabeza. Los ángulos se dan en ejes del personaje (frente = -Z).

const STYLES := {
	"normal":   {"thigh": 27.0, "knee": 58.0, "arm": 20.0, "elbow": 18.0, "lean": 3.0, "bob": 0.022, "twist": 6.0, "roll": 2.5, "out": 4.0, "head": 0.0},
	"decidido": {"thigh": 33.0, "knee": 66.0, "arm": 34.0, "elbow": 34.0, "lean": 6.0, "bob": 0.028, "twist": 8.0, "roll": 2.0, "out": 5.0, "head": -3.0},
	"tranquilo": {"thigh": 21.0, "knee": 46.0, "arm": 11.0, "elbow": 14.0, "lean": 0.0, "bob": 0.014, "twist": 5.0, "roll": 3.0, "out": 5.0, "head": 3.0},
	"mayor":    {"thigh": 16.0, "knee": 34.0, "arm": 7.0, "elbow": 30.0, "lean": 13.0, "bob": 0.009, "twist": 2.5, "roll": 3.5, "out": 7.0, "head": -9.0},
	"chulo":    {"thigh": 25.0, "knee": 48.0, "arm": 26.0, "elbow": 20.0, "lean": -3.0, "bob": 0.03, "twist": 11.0, "roll": 5.0, "out": 13.0, "head": 4.0},
	"cadera":   {"thigh": 25.0, "knee": 56.0, "arm": 17.0, "elbow": 22.0, "lean": 1.0, "bob": 0.018, "twist": 9.0, "roll": 6.0, "out": 3.0, "head": 0.0},
	"movil":    {"thigh": 22.0, "knee": 50.0, "arm": 12.0, "elbow": 16.0, "lean": 6.0, "bob": 0.015, "twist": 3.0, "roll": 2.0, "out": 3.0, "head": -24.0},
}
const KEYS := 16

static var _cache := {}


static func pick(person_age: int, female: bool, rng: RandomNumberGenerator) -> String:
	if person_age >= 65:
		return "mayor"
	var list := ["normal", "normal", "decidido", "tranquilo", "movil", "cadera" if female else "chulo"]
	return list[rng.randi() % list.size()]


## Duración de un ciclo completo para que los pies no patinen a `speed` m/s.
static func period(style: String, speed: float) -> float:
	var stride := 4.0 * 0.9 * sin(deg_to_rad(STYLES[style].thigh))
	return clampf(stride / maxf(0.3, speed), 0.7, 2.2)


## Añade (una vez) la animación "gait/<estilo>" al personaje y devuelve su nombre.
static func ensure(model: CharacterModel, style: String) -> String:
	var name_ := "gait/" + style
	var ap := model.anim
	if ap == null or ap.has_animation(name_):
		return name_
	if not ap.has_animation_library("gait"):
		ap.add_animation_library("gait", AnimationLibrary.new())
	var key := [String(model.profile.sex), style]
	if not _cache.has(key):
		_cache[key] = _build(model, STYLES[style])
	if _cache[key] == null:
		return "Walk"
	ap.get_animation_library("gait").add_animation(style, _cache[key])
	return name_


static func _build(model: CharacterModel, s: Dictionary) -> Animation:
	var sk := model.skeleton
	if sk == null or not model.anim.has_animation("Walk"):
		return null
	var base := model.anim.get_animation("Walk")
	if base.get_track_count() == 0:
		return null
	# prefijo de las pistas, tal como lo escribe el importador
	var prefix := String(base.track_get_path(0)).get_slice(":", 0)
	var anim := Animation.new()
	anim.length = 1.0
	anim.loop_mode = Animation.LOOP_LINEAR
	for bone: String in ["Hips", "Spine", "Chest", "Head", "TH_R", "TH_L", "SH_R", "SH_L", "UA_R", "UA_L", "FA_R", "FA_L"]:
		var b := sk.find_bone(bone)
		if b < 0:
			continue
		var rest := sk.get_bone_rest(b)
		var global_rest := sk.get_bone_global_rest(b).basis.orthonormalized()
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath(prefix + ":" + bone))
		for k in KEYS + 1:
			var t := float(k % KEYS) / KEYS
			var angles := _pose(bone, t, s)   # x: hacia delante, y: giro, z: ladeo (grados)
			var world := Basis.from_euler(Vector3(deg_to_rad(angles.x), deg_to_rad(angles.y), deg_to_rad(angles.z)), EULER_ORDER_YXZ)
			var local := rest.basis.orthonormalized() * (global_rest.inverse() * world * global_rest)
			anim.rotation_track_insert_key(track, float(k) / KEYS, local.get_rotation_quaternion())
		if bone == "Hips":
			var parent := sk.get_bone_parent(b)
			var to_local := Basis.IDENTITY if parent < 0 else sk.get_bone_global_rest(parent).basis.inverse()
			var pos := anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(pos, NodePath(prefix + ":" + bone))
			for k in KEYS + 1:
				var t := float(k % KEYS) / KEYS
				var delta := Vector3(sin(TAU * t) * 0.018, -float(s.bob) * cos(TAU * 2.0 * t) - 0.008, 0.0)
				anim.position_track_insert_key(pos, float(k) / KEYS, rest.origin + to_local * delta)
	return anim


static func _pose(bone: String, t: float, s: Dictionary) -> Vector3:
	var side := 1.0 if bone.ends_with("_R") else -1.0
	var ph := t if side > 0.0 else fposmod(t + 0.5, 1.0)
	var c := cos(TAU * t)
	match bone.left(2):
		"Hi":
			return Vector3(0.0, float(s.twist) * c, -float(s.roll) * sin(TAU * t))
		"Sp":
			return Vector3(-float(s.lean), -float(s.twist) * c, float(s.roll) * 0.7 * sin(TAU * t))
		"Ch":
			return Vector3(0.0, -float(s.twist) * 0.8 * c, 0.0)
		"He":
			return Vector3(float(s.head) + float(s.lean) * 0.6, float(s.twist) * 0.8 * c, 0.0)
		"TH":
			return Vector3(float(s.thigh) * cos(TAU * ph) + 3.0, 0.0, 0.0)
		"SH":
			# flexión de la rodilla: pequeña al apoyar y grande en la fase de balanceo
			var swing := 0.0 if ph < 0.45 else pow(sin(PI * clampf((ph - 0.45) / 0.55, 0.0, 1.0)), 1.6)
			var contact := 0.0 if ph > 0.3 else sin(PI * ph / 0.3)
			return Vector3(-(float(s.knee) * swing + 13.0 * contact + 3.0), 0.0, 0.0)
		"UA":
			return Vector3(-float(s.arm) * cos(TAU * ph) + 2.0, 0.0, float(s.out) * side)
		"FA":
			return Vector3(float(s.elbow) * (0.55 + 0.45 * maxf(0.0, -cos(TAU * ph))), 0.0, 0.0)
	return Vector3.ZERO
