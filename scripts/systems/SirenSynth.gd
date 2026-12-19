class_name SirenSynth
extends AudioStreamPlayer3D
## Sirenas europeas generadas por síntesis en tiempo real (Hi-Lo bitono, Wail, Yelp) y bocina.

enum Tone { HILO, WAIL, YELP, AIRHORN }

const RATE := 22050.0
const TONE_NAMES := ["Hi-Lo", "Wail", "Yelp", "Airhorn"]

var tone: int = Tone.HILO
var siren_on := false
var horn_on := false
var _pb: AudioStreamGeneratorPlayback
var _t := 0.0
var _p1 := 0.0
var _p2 := 0.0
var _real: AudioStreamPlayer3D   # grabación del tono actual, si existe


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.25
	stream = gen
	unit_size = 25.0
	max_distance = 260.0
	volume_db = -4.0
	play()
	_pb = get_stream_playback() as AudioStreamGeneratorPlayback


## Pone o quita la grabación; devuelve true si está sonando en lugar de la síntesis.
func _play_recording() -> bool:
	var names := {Tone.HILO: "siren_hilo", Tone.WAIL: "siren_wail", Tone.YELP: "siren_yelp"}
	var clip: AudioStream = AudioBank.file(names[tone]) if siren_on and names.has(tone) else null
	if clip == null:
		if _real != null and _real.playing:
			_real.stop()
		return false
	if _real == null:
		_real = AudioStreamPlayer3D.new()
		_real.unit_size = unit_size
		_real.max_distance = max_distance
		add_child(_real)
	if _real.stream != clip or not _real.playing:
		_real.stream = clip
		_real.play()
	return true


func _siren_freq() -> float:
	match tone:
		Tone.WAIL:
			return 700.0 + 520.0 * (0.5 - 0.5 * cos(TAU * _t / 4.5))
		Tone.YELP:
			return 650.0 + 650.0 * (0.5 - 0.5 * cos(TAU * _t / 0.36))
		_:
			return 435.0 if fmod(_t, 1.1) < 0.55 else 580.0


func _process(_delta: float) -> void:
	if _pb == null:
		return
	var frames := _pb.get_frames_available()
	var active := siren_on or horn_on
	if _play_recording():
		active = horn_on
	while frames > 0:
		frames -= 1
		if not active:
			_pb.push_frame(Vector2.ZERO)
			continue
		_t += 1.0 / RATE
		var s := 0.0
		if horn_on or (siren_on and tone == Tone.AIRHORN):
			_p1 = fmod(_p1 + 380.0 / RATE, 1.0)
			_p2 = fmod(_p2 + 470.0 / RATE, 1.0)
			s = (sin(_p1 * TAU) + 0.6 * sin(_p1 * TAU * 2.0) + sin(_p2 * TAU) * 0.8) * 0.3
		else:
			_p1 = fmod(_p1 + _siren_freq() / RATE, 1.0)
			s = (sin(_p1 * TAU) * 0.6 + sin(_p1 * TAU * 2.0) * 0.25 + sin(_p1 * TAU * 3.0) * 0.12) * 0.55
		_pb.push_frame(Vector2(s, s) * 0.5)
