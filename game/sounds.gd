class_name Sounds
extends Node
## Plays what SoundStage decides, and keeps order: how many at once, who gives way,
## how far a sound carries, and that no loop goes on without its source.
##
## A loop has to be asked for again every frame with keep(). Nobody has to stop one:
## what is not asked for fades out by itself, also when the game stands still and
## nobody asks for anything.

enum Rank { SMALL, PLAIN, BIG }

const S := Rank.SMALL
const M := Rank.PLAIN
const B := Rank.BIG

## Every sound that is played once: how many versions there are, and its rank. How
## loud each one is was decided when it was made, see LOUD in tools/build_sounds.py.
const ONCE := {
	"word_gather": [3, S], "word_kindle": [3, S], "word_freeze": [3, S], "word_charge": [3, S], "word_chill": [3, S], "word_shell": [3, S],
	"word_pierce": [3, S], "word_split": [3, S], "word_push": [3, S], "word_pull": [3, S], "word_spin": [3, S], "word_root": [3, S],
	"gather_thin": [2, S], "gather_none": [1, M], "chill_done": [1, S], "hands_cool": [1, S], "burst": [1, B], "too_small": [1, S], "fizzle": [2, S],
	"release_small": [3, S], "release_mid": [2, M], "release_great": [1, B], "foe_great": [1, B],
	"pass": [2, M], "dash": [2, S], "land": [1, S], "planted": [1, M], "risen": [1, M], "shaken": [1, S], "swallowed": [1, S],
	"ignite": [2, S], "quench": [2, S], "drip": [1, S], "boil": [1, S], "freeze_over": [1, S], "shell_crack": [3, S], "clash": [1, M],
	"shield_raise": [1, M], "shield_draw": [1, M], "shield_mend": [1, M], "shield_lower": [1, S], "shield_hit": [3, M], "shield_break": [1, B],
	"hurt_small": [2, M], "hurt_mid": [2, B], "hurt_great": [1, B], "sear": [2, S], "strike": [3, M], "raw": [2, S],
	"fire_small": [3, S], "fire_mid": [3, M], "fire_great": [1, B], "ice_small": [3, S], "ice_mid": [2, M], "ice_great": [1, B],
	"bolt_tiny": [3, S], "bolt_small": [3, S], "bolt_mid": [3, M], "bolt_great": [1, B], "steam_small": [2, S], "steam_mid": [2, M], "steam_great": [1, B],
	"water_small": [2, S], "water_mid": [2, M], "water_great": [1, B], "plasma_mid": [2, M], "plasma_great": [1, B],
	"count": [1, M], "fight": [1, B], "round_won": [1, B], "round_lost": [1, B], "start_word": [1, S], "word_made": [1, M],
}

const LOOPS: Array[String] = ["hum", "tense", "howl", "beam", "spirit", "bed_fire", "bed_ice", "bed_bolt", "bed_water"]
const ROOM := "hall"

const LOUDEST := -6.0                       # the whole game at 100%
const LIFT := 3.0                            # dB for all of it, before the limiter. Only the greatest hits touch that
const REACH: Array[float] = [6.0, 9.0, 16.0]      # metres at full loudness, by rank. Twice as far is half as loud
const APART: Array[float] = [0.05, 0.07, 0.12]    # seconds between two of the same: twenty at once sound no better than one
const CROWD := 3                            # and no more than this many of them within CROWD_TIME
const CROWD_TIME := 0.45
const FADE_IN := 0.15
const FADE_OUT := 0.30
const ALONE := 0.1                          # a loop that nobody asked for this long goes out

class Voice:
	var player: Node
	var rank := 0
	var since := 0.0

class Loop:
	var key: Variant = null                 # what it belongs to. null: free
	var name := ""
	var player: Node
	var asked := false
	var alone := 0.0                        # seconds since somebody asked for it
	var here := 0.0                         # 0 to 1: fades in and out
	var want := 0.0                         # dB
	var volume := 0.0

var _files := {}
var _flat: Array[Voice] = []
var _placed: Array[Voice] = []
var _loops: Array[Loop] = []
var _room: AudioStreamPlayer
var _began := {}                            # name -> when it was played lately
var _last := {}                             # name -> which version came last
var _clock := 0.0                           # real seconds, also while the game stands still
var _ticks := 0
var _frame := 0.0
var _dip := 0.0                             # dB that loops and the hall step back after a big hit
var _dip_hold := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_effect_count(0) == 0:
		var top := AudioEffectHardLimiter.new()    # a swarm's four booms must not distort
		top.pre_gain_db = LIFT
		AudioServer.add_bus_effect(0, top)
	for bus: String in ["Effects", "Ambience"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var effects := AudioServer.get_bus_index("Effects")
	if AudioServer.get_bus_effect_count(effects) == 0:
		var stone := AudioEffectReverb.new()      # a little of the hall round everything; large sounds bring their own
		stone.room_size = 0.82
		stone.damping = 0.62
		stone.predelay_msec = 32.0
		stone.hipass = 0.3
		stone.spread = 1.0
		stone.wet = 0.10
		AudioServer.add_bus_effect(effects, stone)
	for f: String in ONCE:
		var many: int = ONCE[f][0]
		var all: Array[AudioStream] = []
		for i in many:
			all.append(load("res://audio/%s.wav" % file_of(f, i)))
		_files[f] = all
	for f in LOOPS:
		_files[f] = _looped(f)
	for i in 12:
		_flat.append(_voice(AudioStreamPlayer.new()))
	for i in 14:
		_placed.append(_voice(_in_space()))
	for i in 5:
		_loops.append(_loop(AudioStreamPlayer.new()))
	for i in 10:
		_loops.append(_loop(_in_space()))
	_room = AudioStreamPlayer.new()
	_room.stream = _looped(ROOM)
	_room.bus = "Ambience"
	add_child(_room)
	_room.play()
	_ticks = Time.get_ticks_usec()


## gather_thin_2, or only planted if there is one of it.
static func file_of(name: String, which: int) -> String:
	return name if ONCE.has(name) and ONCE[name][0] == 1 or not ONCE.has(name) else "%s_%d" % [name, which + 1]


func _in_space() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.attenuation_filter_cutoff_hz = 3800.0       # what is far is dull as well as quiet
	p.attenuation_filter_db = -15.0
	p.panning_strength = 1.2
	return p


func _voice(player: Node) -> Voice:
	var v := Voice.new()
	v.player = player
	player.bus = "Effects"
	add_child(player)
	return v


func _loop(player: Node) -> Loop:
	var l := Loop.new()
	l.player = player
	player.bus = "Effects"
	add_child(player)
	return l


func _looped(name: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = load("res://audio/%s.wav" % name).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = roundi(s.get_length() * s.mix_rate)
	return s


## A slider position from 0 to 1. Half as far sounds about half as loud.
static func loudness(slider: float) -> float:
	return -80.0 if slider <= 0.001 else 33.2 * log(slider) / log(10.0)


func set_volume(bus: String, slider: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(i, loudness(slider) + (LOUDEST if bus == "Master" else 0.0))
	AudioServer.set_bus_mute(i, slider <= 0.001)


# --- once ------------------------------------------------------------------

## In your own head and hands: no place in the room. `which` picks a version, or a
## random one that was not the last.
func play(name: String, volume := 0.0, pitch := 1.0, which := -1) -> bool:
	return _start(name, _flat, Vector3.ZERO, volume, pitch, which)


## Somewhere in the hall.
func play_at(name: String, at: Vector3, volume := 0.0, pitch := 1.0, which := -1) -> bool:
	return _start(name, _placed, at, volume, pitch, which)


func _start(name: String, among: Array[Voice], at: Vector3, volume: float, pitch: float, which: int) -> bool:
	var rank: int = ONCE[name][1]
	var lately: Array = _began.get_or_add(name, [])
	while not lately.is_empty() and _clock - lately[0] > CROWD_TIME:
		lately.pop_front()
	if lately.size() >= CROWD or not lately.is_empty() and _clock - lately[-1] < APART[rank]:
		return false
	var v := _free_voice(among, rank)
	if v == null:
		return false
	volume -= 2.5 * lately.size()
	lately.append(_clock)
	v.rank = rank
	v.since = _clock
	v.player.stream = _files[name][_version(name) if which < 0 else which]
	v.player.pitch_scale = pitch
	v.player.volume_db = volume
	if v.player is AudioStreamPlayer3D:
		v.player.position = at
		v.player.unit_size = REACH[rank]
		v.player.max_db = volume                  # near is as loud as planned, not louder
	v.player.play()
	return true


func _version(name: String) -> int:
	var many: int = ONCE[name][0]
	if many == 1:
		return 0
	var last: int = _last.get(name, -1)
	var now := randi() % many
	if now == last:
		now = (now + 1 + randi() % (many - 1)) % many
	_last[name] = now
	return now


## A player that is idle, or the oldest of the least important ones.
func _free_voice(among: Array[Voice], rank: int) -> Voice:
	var least: Voice = null
	for v in among:
		if not v.player.playing:
			return v
		if v.rank <= rank and (least == null or v.rank < least.rank or v.rank == least.rank and v.since < least.since):
			least = v
	return least


## After a big hit the hum of things steps back for a moment, so that the hit is big.
func dip(by: float, hold := 0.2) -> void:
	_dip = maxf(_dip, by)
	_dip_hold = maxf(_dip_hold, hold)


# --- as long as something is there -----------------------------------------

## Asks for a loop for this frame. `key` says what it belongs to, so that two storms
## have two howls. Without a place it is in your hands.
func keep(key: Variant, name: String, volume: float, pitch := 1.0, at := Vector3.INF, reach := 6.0) -> void:
	var placed := at != Vector3.INF
	var mine: Loop = null
	var idle: Loop = null
	for l in _loops:
		if l.player is AudioStreamPlayer3D != placed:
			continue
		if l.key == null:
			idle = l if idle == null else idle
		elif is_same(l.key, key) and l.name == name:
			mine = l
			break
	if mine == null:
		if idle == null:
			return
		mine = idle
		mine.key = key
		mine.name = name
		mine.here = 0.0
		mine.volume = volume
		mine.player.stream = _files[name]
		mine.player.volume_db = -80.0
		if placed:
			mine.player.max_db = -80.0
			mine.player.position = at
		mine.player.play(randf() * mine.player.stream.get_length())
	mine.asked = true
	mine.want = volume
	mine.player.pitch_scale = pitch
	if placed:
		mine.player.position = at
		mine.player.unit_size = reach


## What nobody asked for since the last call starts to fade now.
func end_of_round() -> void:
	for l in _loops:
		if l.key != null and not l.asked:
			l.alone = maxf(l.alone, ALONE)


func _process(delta: float) -> void:
	var real := _real(delta)
	_clock += real
	if _dip_hold > 0.0:
		_dip_hold -= real
	else:
		_dip = move_toward(_dip, 0.0, real * 9.0)
	for l in _loops:
		if l.key != null:
			_run_loop(l, real)
	_room.volume_db = -_dip


func _run_loop(l: Loop, real: float) -> void:
	l.alone = 0.0 if l.asked else l.alone + real
	l.asked = false
	if l.alone >= ALONE:
		l.here = move_toward(l.here, 0.0, real / FADE_OUT)
		if l.here <= 0.0:
			l.player.stop()
			l.key = null
			return
	else:
		l.here = move_toward(l.here, 1.0, real / FADE_IN)
	l.volume = lerpf(l.volume, l.want, 1.0 - exp(-12.0 * real))
	var db := linear_to_db(maxf(l.here, 0.0001)) + l.volume - _dip
	l.player.volume_db = db
	if l.player is AudioStreamPlayer3D:
		l.player.max_db = db


## Seconds that really went by. The game may run slower, or not at all while a page is
## open. A recording has its own time.
func _real(delta: float) -> float:
	if OS.has_feature("movie"):
		if Engine.time_scale > 0.0:
			_frame = delta / Engine.time_scale
		return _frame
	var now := Time.get_ticks_usec()
	var gone := (now - _ticks) / 1e6
	_ticks = now
	return gone


## Silence at once: the hall was emptied.
func hush() -> void:
	for v: Voice in _flat + _placed:
		v.player.stop()
	for l in _loops:
		l.player.stop()
		l.key = null
	_began.clear()
	_dip = 0.0


## The loops that can still be heard, for the tests.
func sounding() -> Array[String]:
	var out: Array[String] = []
	for l in _loops:
		if l.key != null or l.player.playing:
			out.append(l.name)
	return out
