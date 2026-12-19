class_name TrafficLight
extends Node3D
## Semáforo con ciclo verde/ámbar/rojo. Controla el flujo de tráfico en la dirección `flow_dir`.

const CYCLE := 24.0
const GREEN_END := 12.0
const AMBER_END := 15.0

var flow_dir := Vector3(0, 0, -1)
var stop_pos := Vector3.ZERO
var offset := 0.0
var _lamps: Array[MeshInstance3D] = []
var _mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	add_to_group("traffic_lights")
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.09
	pm.bottom_radius = 0.09
	pm.height = 4.2
	pole.mesh = pm
	pole.position.y = 2.1
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color("#2b2e33")
	pole.material_override = pmat
	add_child(pole)
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.4, 1.1, 0.3)
	head.mesh = hm
	head.position = Vector3(0, 4.0, 0)
	head.material_override = pmat
	add_child(head)
	var cols := [Color("#ff2a1a"), Color("#ffb300"), Color("#27e063")]
	for i in 3:
		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.11
		sm.height = 0.22
		lamp.mesh = sm
		lamp.position = Vector3(0, 4.3 - i * 0.33, 0.17)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = cols[i]
		mat.emission_enabled = true
		mat.emission = cols[i]
		lamp.material_override = mat
		add_child(lamp)
		_mats.append(mat)
		_lamps.append(lamp)
	rotation.y = atan2(-flow_dir.x, -flow_dir.z)


func phase() -> int:
	## 0 verde, 1 ámbar, 2 rojo
	var t := fmod(Time.get_ticks_msec() / 1000.0 + offset, CYCLE)
	if t < GREEN_END:
		return 0
	return 1 if t < AMBER_END else 2


func is_red() -> bool:
	return phase() == 2


func controls(heading: Vector3) -> bool:
	return heading.dot(flow_dir) > 0.8


func _process(_delta: float) -> void:
	var ph := phase()
	for i in 3:
		var on := (ph == 2 and i == 0) or (ph == 1 and i == 1) or (ph == 0 and i == 2)
		_mats[i].emission_energy_multiplier = 3.0 if on else 0.05
