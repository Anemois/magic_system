class_name Mage
extends Node3D
## The caster. Hands float and are moved by springs, so every word gets an
## instant, physical answer. The stitches down the back show the heat.

const STITCHES := 8
const COOL := Color(0.16, 0.13, 0.24)
const WARM := Color(1.0, 0.62, 0.16)
const DANGER := Color(1.0, 0.16, 0.08)
const FROST := Color(0.35, 0.95, 1.0)
const GLOVE := 1.15
const PALMS_IN := 1.45                       # round a spell: palms to each other, thumbs up
const PALMS_DOWN := 2.55                     # empty: backs of the hands up, thumbs inside
const HAND_CENTER := Vector3(0.55, 1.25, -0.5)

var heat := 0.0
var frost := 0.0                            # 1 right after a chill, then falls
var holding := false
var shift := Vector3.ZERO                   # moves the hands into view in first person
var walk := Vector3.ZERO                    # velocity as the mage sees it, -Z ahead

var _hands: Array[Spring] = []
var _lean := Spring.new(95.0, 11.0)         # x tips forward and back, z sideways
var _turn: Array[float] = [0.0, 0.0]
var _time := 0.0
var _step := 0.0
var _stitch: Array[StandardMaterial3D] = []

@onready var body: Node3D = $Body
@onready var head: Node3D = $Body/Head
@onready var book: Node3D = $Book
@onready var gloves: Array[Node3D] = [$GloveLeft, $GloveRight]


func _ready() -> void:
	for i in 2:
		_hands.append(Spring.new(260.0, 21.0, _rest(i)))
	var mesh: Mesh = load("res://game/art/heat_stitch.res")
	for i in STITCHES:
		var t := i / float(STITCHES - 1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = COOL
		_stitch.append(m)
		var s := MeshInstance3D.new()
		s.mesh = mesh
		s.material_override = m
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.position = Vector3(0.0, lerpf(0.55, 1.24, t), lerpf(0.505, 0.395, t))
		s.rotation.x = -0.24
		$Body.add_child(s)


## Where the hands wait: around the spell, or low when there is none.
func _rest(i: int) -> Vector3:
	var side := -1.0 if i == 0 else 1.0
	if holding:
		return HAND_CENTER + shift + Vector3(side * 0.40, -0.09, 0.16 + (0.05 if i == 0 else -0.05))
	return Vector3(0.12 + side * 0.44, 1.02, -0.18) + shift


## In first person only the hands are left.
func look_through(on: bool) -> void:
	body.visible = not on
	book.visible = not on


func react(word: Words.Id) -> void:
	match word:
		Words.Id.PULL:                             # both hands drag it towards you
			for i in 2:
				_hands[i].vel += Vector3((1.0 if i == 0 else -1.0) * 2.4, 0.8, 7.0)
			_lean.vel.x += 2.6
		Words.Id.GATHER:
			for i in 2:
				_hands[i].vel += (HAND_CENTER - _hands[i].pos).normalized() * -5.0 + Vector3.UP * 1.2
			_lean.vel.x += 1.2
		Words.Id.CHILL, Words.Id.FREEZE:
			_turn[0] += PI
			_hands[0].vel.y += 2.6
		Words.Id.KINDLE, Words.Id.CHARGE:
			_hands[1].vel += Vector3(1.6, 3.6, 0.0)
			_turn[1] += TAU
		Words.Id.SHELL:
			for i in 2:
				_hands[i].vel += (HAND_CENTER - _hands[i].pos).normalized() * 7.5
		Words.Id.PUSH:
			for i in 2:
				_hands[i].vel.z -= 6.0
			_lean.vel.x -= 2.2
		Words.Id.ROOT:
			for i in 2:
				_hands[i].vel.y -= 5.0
		Words.Id.SPLIT:
			_hands[0].vel += Vector3(-6.5, 0.6, 0.0)
			_hands[1].vel += Vector3(6.5, 0.6, 0.0)
		Words.Id.SPIN:
			_hands[0].vel += Vector3(0.0, 4.0, -4.0)
			_hands[1].vel += Vector3(0.0, -4.0, 4.0)
			_turn[0] += PI
			_turn[1] += PI
		_:
			_hands[1].vel += Vector3(-2.0, 2.5, -2.0)
			_turn[1] += PI


func throw() -> void:
	for h in _hands:
		h.vel += Vector3(0.0, 0.4, -13.0)
	_lean.vel.x -= 5.0


func recoil() -> void:
	for i in 2:
		_hands[i].vel += Vector3((-1.0 if i == 0 else 1.0) * 9.0, 7.0, 8.0)
	_lean.vel.x += 11.0


func _process(delta: float) -> void:
	_time += delta
	frost = move_toward(frost, 0.0, delta / 0.2)
	var tremble := smoothstep(0.62, 1.0, heat)
	var pace := walk.length()
	_step += delta * minf(pace, 8.0) * 1.9
	var drag := -walk * 0.016                   # hands trail behind a little
	for i in 2:
		var target := _rest(i) + drag + Vector3(0.0, sin(_time * 2.1 + i * 1.7) * 0.025, 0.0)
		var p := _hands[i].follow(target, delta)
		var shiver := Vector3(sin(_time * 83.0 + i), cos(_time * 97.0 + i), 0.0) * 0.014 * tremble
		gloves[i].position = p + shiver
		_turn[i] = lerpf(_turn[i], 0.0, 1.0 - exp(-9.0 * delta))
		var side := -1.0 if i == 0 else 1.0
		# The whole basis, because setting only the rotation loses which hand is mirrored.
		var roll := side * (PALMS_IN if holding else PALMS_DOWN) + _turn[i]
		gloves[i].basis = Basis.from_euler(Vector3(clampf(0.30 + _hands[i].vel.z * 0.02, -0.2, 0.8), side * (0.30 if holding else 0.12), roll)) * Basis.from_scale(Vector3(side, 1.0, 1.0) * GLOVE)

	var tip := _lean.follow(Vector3(walk.z * 0.075, 0.0, -walk.x * 0.075), delta)
	var bounce := absf(sin(_step)) * minf(pace * 0.012, 0.06)
	body.position.y = bounce
	body.rotation = Vector3(tip.x * 0.35, -0.16, tip.z * 0.45 + sin(_step) * minf(pace * 0.008, 0.04))
	head.rotation.x = -tip.x * 0.25 + sin(_time * 0.9) * 0.02
	head.rotation.y = sin(_time * 0.37) * 0.05 - 0.12
	book.position = Vector3(-0.72, 1.12 + sin(_time * 1.3) * 0.04, -0.28) + drag * 1.6
	book.rotation = Vector3(0.75 + sin(_time * 1.1) * 0.05, 0.35, sin(_time * 0.7) * 0.06 - walk.x * 0.02)

	for i in STITCHES:
		var lit := clampf(heat * STITCHES - i, 0.0, 1.0)
		var hue := WARM.lerp(DANGER, smoothstep(0.55, 0.95, i / float(STITCHES - 1)))
		hue = hue.lerp(FROST, frost)
		var c := COOL.lerp(hue * (0.9 + 1.0 * lit), lit)
		c.a = 1.0
		_stitch[i].albedo_color = c
