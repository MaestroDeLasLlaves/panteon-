class_name ELSController
extends Node3D
## Luces y sirenas españolas: solo azul homologado (#0088FF), sin rojo delantero.
## Modo 0 apagado | 1 crucero | 2 destellos LED alternos | 3 emergencia máxima + sirena.

signal state_changed

const BLUE := Color("#0088FF")
const MODE_NAMES := ["Apagado", "Crucero", "Destellos LED", "Emergencia"]

var mode := 0
var tone := 0
var vehicle: Node3D
var siren: SirenSynth
var horn_pressed := false
var _mats := {}
var _omnis: Array[OmniLight3D] = []
var _t := 0.0


func setup(veh: Node3D, model: Node3D, siren_node: SirenSynth) -> void:
	vehicle = veh
	siren = siren_node
	var bar := model.find_child("Lightbar", true, false) as Node3D
	var center := Vector3(0, 1.7, 0)
	if bar != null:
		var meshes: Array = bar.find_children("*", "MeshInstance3D", true, false)
		if bar is MeshInstance3D:
			meshes.append(bar)
		for m in meshes:
			var mi := m as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				if mat == null:
					continue
				var nm := String(mat.resource_name)
				var key := ""
				if nm.contains("LED_Left"):
					key = "L"
				elif nm.contains("LED_Right"):
					key = "R"
				elif nm.contains("LED_Center"):
					key = "C"
				if key == "" or not (mat is BaseMaterial3D):
					continue
				var dup := mat.duplicate() as BaseMaterial3D
				dup.emission_enabled = true
				dup.emission = BLUE
				dup.emission_energy_multiplier = 0.0
				mi.set_surface_override_material(s, dup)
				if not _mats.has(key):
					_mats[key] = []
				_mats[key].append(dup)
		center = (veh as Node3D).to_local(bar.global_position) if veh.is_inside_tree() else bar.position
	if siren != null:
		siren.position = center
	for sx in [-0.4, 0.4]:
		var o := OmniLight3D.new()
		o.light_color = BLUE
		o.omni_range = 8.5
		o.light_energy = 0.0
		o.position = center + Vector3(sx, 0.35, 0)
		veh.add_child(o)
		_omnis.append(o)


func set_mode(m: int) -> void:
	mode = clampi(m, 0, 3)
	state_changed.emit()


func cycle_mode() -> void:
	set_mode((mode + 1) % 4)


func cycle_tone() -> void:
	tone = (tone + 1) % 4
	state_changed.emit()


func tone_name() -> String:
	return SirenSynth.TONE_NAMES[tone]


func status_text() -> String:
	return "%s | Sirena: %s" % [MODE_NAMES[mode], tone_name() if mode == 3 else "off"]


func _set_led(key: String, v: float) -> void:
	if not _mats.has(key):
		return
	for mat in _mats[key]:
		(mat as BaseMaterial3D).emission_energy_multiplier = v * 7.0


func _process(delta: float) -> void:
	if vehicle != null and vehicle.get("human_driven") == true and GameState.ui_open == 0:
		if Input.is_action_just_pressed("els_mode"):
			cycle_mode()
		if Input.is_action_just_pressed("siren_tone"):
			cycle_tone()
		horn_pressed = Input.is_action_pressed("airhorn")
	_t += delta
	var l := 0.0
	var r := 0.0
	var c := 0.0
	match mode:
		1:
			c = 0.45 + 0.35 * sin(_t * 3.0)
		2:
			var alt := fmod(_t * 4.0, 2.0) < 1.0
			l = 1.0 if alt else 0.0
			r = 0.0 if alt else 1.0
			c = 0.3
		3:
			var ph := fmod(_t * 8.0, 4.0)
			l = 1.0 if (ph < 0.5 or (ph > 1.0 and ph < 1.5)) else 0.0
			r = 1.0 if ((ph > 2.0 and ph < 2.5) or (ph > 3.0 and ph < 3.5)) else 0.0
			c = 1.0 if fmod(_t * 6.0, 2.0) < 1.0 else 0.2
	_set_led("L", l)
	_set_led("R", r)
	_set_led("C", c)
	if _omnis.size() == 2:
		_omnis[0].light_energy = l * 1.4 + c * 0.25
		_omnis[1].light_energy = r * 1.4 + c * 0.25
	if siren != null:
		siren.siren_on = mode == 3
		siren.tone = tone
		siren.horn_on = horn_pressed
