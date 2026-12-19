class_name EngineAudio
extends AudioStreamPlayer3D
## Motor de un vehículo: el tono sube con la velocidad y "cambia de marcha". Solo suena cerca.

var reach := 45.0
var idle_on := func() -> bool: return true
var _last := Vector3.ZERO
var _speed := 0.0
var _check := 0.0


func _ready() -> void:
	stream = AudioBank.engine()
	unit_size = 6.0
	max_distance = reach
	volume_db = -12.0
	position = Vector3(0, 0.7, -1.4)
	_last = global_position
	_check = randf() * 0.4


func _process(delta: float) -> void:
	var moved := global_position.distance_to(_last) / maxf(delta, 0.001)
	_last = global_position
	if moved < 80.0:  # los saltos al reaparecer no cuentan
		_speed = lerpf(_speed, moved, minf(1.0, delta * 5.0))
	_check -= delta
	if _check <= 0.0:
		_check = 0.4
		var cam := get_viewport().get_camera_3d()
		var want: bool = cam != null and cam.global_position.distance_to(global_position) < reach and idle_on.call()
		if want and not playing:
			play(randf() * 0.9)
		elif not want and playing:
			stop()
	if playing:
		var gear := clampi(int(_speed / 7.0), 0, 4)
		var revs := 1.0 + clampf((_speed - gear * 7.0) / 7.0, 0.0, 1.0) * (0.85 if gear == 0 else 0.6) + gear * 0.14
		pitch_scale = lerpf(pitch_scale, revs, minf(1.0, delta * 8.0))
		volume_db = -14.0 + minf(_speed, 30.0) * 0.25
