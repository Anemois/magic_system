class_name Sounds
extends Node
## Plays sounds from a small fixed set of players, plus loops for the held spell.

var _files := {}
var _flat: Array[AudioStreamPlayer] = []
var _placed: Array[AudioStreamPlayer3D] = []
var _hum: AudioStreamPlayer
var _crackle: AudioStreamPlayer


func _ready() -> void:
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())   # a swarm's four booms must not distort
	for f: String in ["gather", "chill", "chill_done", "kindle", "shell", "push", "split", "throw", "boom_small", "boom_big", "crack", "fizzle", "clank"]:
		_files[f] = load("res://audio/%s.wav" % f)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat.append(p)
	for i in 8:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 14.0
		p.max_db = 3.0
		add_child(p)
		_placed.append(p)
	_hum = _loop("hum", -80.0)
	_crackle = _loop("crackle", -80.0)
	_loop("hall_wind", -21.0)


func play(name: String, pitch := 1.0, volume := 0.0) -> void:
	for p in _flat:
		if not p.playing:
			p.stream = _files[name]
			p.pitch_scale = pitch
			p.volume_db = volume
			p.play()
			return


func play_at(name: String, at: Vector3, pitch := 1.0, volume := 0.0) -> void:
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


func _loop(name: String, volume: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var s: AudioStreamWAV = load("res://audio/%s.wav" % name).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	p.stream = s
	p.volume_db = volume
	add_child(p)
	p.play()
	return p
