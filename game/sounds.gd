class_name Sounds
extends Node
## Plays sounds from a small fixed set of players, plus loops for the held spell.

const FILES: Array[String] = ["gather", "chill", "chill_done", "kindle", "freeze", "charge", "shell", "push", "split", "rune", "brace", "whoosh", "throw", "dash",
	"splash", "thunder", "burst_plasma", "boom_small", "boom_big", "burst_ice", "burst_steam", "zap", "crack", "bounce", "fizzle", "clank"]

const LOUDEST := -6.0                       # the whole game at 100%

var _files := {}
var _flat: Array[AudioStreamPlayer] = []
var _placed: Array[AudioStreamPlayer3D] = []
var _hum: AudioStreamPlayer
var _crackle: AudioStreamPlayer
var _wind: AudioStreamPlayer3D
var _recent := {}                           # name -> when it last played


func _ready() -> void:
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())   # a swarm's four booms must not distort
	for bus: String in ["Effects", "Ambience"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	for f: String in FILES:
		_files[f] = load("res://audio/%s.wav" % f)
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_flat.append(p)
	for i in 8:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Effects"
		p.unit_size = 14.0
		p.max_db = 3.0
		add_child(p)
		_placed.append(p)
	_hum = _loop("hum", -80.0)
	_crackle = _loop("crackle", -80.0)
	_loop("hall_wind", -21.0)
	_wind = AudioStreamPlayer3D.new()
	_wind.stream = _looped("whirl")
	_wind.bus = "Effects"
	_wind.unit_size = 9.0
	_wind.volume_db = -80.0
	add_child(_wind)
	_wind.play()


## A slider position from 0 to 1. Half as far sounds about half as loud.
static func loudness(slider: float) -> float:
	return -80.0 if slider <= 0.001 else 33.2 * log(slider) / log(10.0)


func set_volume(bus: String, slider: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(i, loudness(slider) + (LOUDEST if bus == "Master" else 0.0))
	AudioServer.set_bus_mute(i, slider <= 0.001)


func play(name: String, pitch := 1.0, volume := 0.0) -> void:
	for p in _flat:
		if not p.playing:
			p.stream = _files[name]
			p.pitch_scale = pitch
			p.volume_db = volume
			p.play()
			return


func play_at(name: String, at: Vector3, pitch := 1.0, volume := 0.0) -> void:
	var now := Time.get_ticks_msec()
	if now - _recent.get(name, -1000) < 35:          # twenty at once sound no better than one
		return
	_recent[name] = now
	for p in _placed:
		if not p.playing:
			p.stream = _files[name]
			p.position = at
			p.pitch_scale = pitch
			p.volume_db = volume
			p.play()
			return


## The hum rises with heat; crackling warns that the spell is close to bursting.
func hold(heat: float, mana: float, fire: bool, delta: float) -> void:
	var k := 1.0 - exp(-14.0 * delta)
	var loud := -80.0 if mana <= 0.0 else -19.0 + 7.0 * heat
	_hum.volume_db = lerpf(_hum.volume_db, loud, k if loud < _hum.volume_db else 1.0 - exp(-30.0 * delta))
	_hum.pitch_scale = lerpf(_hum.pitch_scale, 0.75 + heat * 0.85, k)
	var warn := smoothstep(0.55, 1.0, heat)
	var crackle := -80.0 if mana <= 0.0 or (not fire and warn <= 0.0) else lerpf(-24.0, -5.0, warn)
	_crackle.volume_db = lerpf(_crackle.volume_db, crackle, k)
	_crackle.pitch_scale = 1.0 + warn * 0.7


## The howl of the strongest whirlwind, placed where it is.
func wind(at: Vector3, strength: float, delta: float) -> void:
	_wind.position = at if strength > 0.0 else _wind.position
	var loud := -80.0 if strength <= 0.0 else minf(-13.0 + strength * 1.6, -2.0)
	_wind.volume_db = lerpf(_wind.volume_db, loud, 1.0 - exp(-(9.0 if loud > _wind.volume_db else 3.0) * delta))


func _looped(name: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = load("res://audio/%s.wav" % name).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s


func _loop(name: String, volume: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _looped(name)
	p.volume_db = volume
	p.bus = "Ambience"
	add_child(p)
	p.play()
	return p
