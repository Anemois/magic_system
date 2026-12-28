class_name Mage
extends Node3D
## The caster. Hands float and are moved by springs, so every word gets an
## instant, physical answer. The stitches down the back show the heat.

const STITCHES := 8
const COOL := Color(0.16, 0.13, 0.24)
const WARM := Color(1.0, 0.62, 0.16)
const DANGER := Color(1.0, 0.16, 0.08)
const FROST := Color(0.35, 0.95, 1.0)

var heat := 0.0
var frost := 0.0                            # 1 right after a chill, then falls
var holding := false

var _pos: Array[Vector3] = []
var _vel: Array[Vector3] = []
var _turn: Array[float] = [0.0, 0.0]
var _lean := 0.0
var _lean_speed := 0.0
var _time := 0.0
var _stitch: Array[StandardMaterial3D] = []

@onready var body: Node3D = $Body
@onready var head: Node3D = $Body/Head
@onready var book: Node3D = $Book
@onready var gloves: Array[Node3D] = [$GloveLeft, $GloveRight]


func _ready() -> void:
	for i in 2:
		_pos.append(_rest(i))
		_vel.append(Vector3.ZERO)
	var mesh: Mesh = load("res://game/art/heat_stitch.res")
	for i in STITCHES:
		var t := i / float(STITCHES - 1)
		var y := lerpf(0.55, 1.24, t)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = COOL
		_stitch.append(m)
		var s := MeshInstance3D.new()
		s.mesh = mesh
		s.material_override = m
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.position = Vector3(0.0, y, lerpf(0.505, 0.395, t))
		s.rotation.x = -0.24
		$Body.add_child(s)


## Where the hands wait. The spell hangs at the origin of the hall's caster spot.
func _rest(i: int) -> Vector3:
	var side := -1.0 if i == 0 else 1.0
	if holding:
		return Vector3(0.62 + side * 0.40, 1.16, -0.34 + (0.05 if i == 0 else -0.05))
	return Vector3(0.18 + side * 0.44, 1.02, -0.18)


func react(word: SpellSim.Word) -> void:
	var center := Vector3(0.62, 1.25, -0.5)
	match word:
		SpellSim.Word.GATHER:
			for i in 2:
				_vel[i] += (center - _pos[i]).normalized() * -5.0 + Vector3.UP * 1.2
			_lean_speed += 1.2
		SpellSim.Word.CHILL:
			_turn[0] += TAU * 0.5
			_vel[0] += Vector3(0.0, 2.6, 0.0)
		SpellSim.Word.KINDLE:
			_vel[1] += Vector3(1.6, 3.6, 0.0)
			_turn[1] += TAU
		SpellSim.Word.SHELL:
			for i in 2:
				_vel[i] += (center - _pos[i]).normalized() * 7.5
		SpellSim.Word.PUSH:
			for i in 2:
				_vel[i] += Vector3(0.0, 0.0, 4.5)
			_lean_speed += 2.2
		SpellSim.Word.SPLIT:
			_vel[0] += Vector3(-6.5, 0.6, 0.0)
			_vel[1] += Vector3(6.5, 0.6, 0.0)


func throw() -> void:
	for i in 2:
		_vel[i] += Vector3(0.0, 0.4, -13.0)
	_lean_speed -= 5.0


func recoil() -> void:
	for i in 2:
		_vel[i] += Vector3((-1.0 if i == 0 else 1.0) * 9.0, 7.0, 8.0)
	_lean_speed += 11.0


func _process(delta: float) -> void:
	_time += delta
	frost = move_toward(frost, 0.0, delta / 0.2)
	var tremble := smoothstep(0.62, 1.0, heat)
	for i in 2:
		var target := _rest(i) + Vector3(0.0, sin(_time * 2.1 + i * 1.7) * 0.025, 0.0)
		_vel[i] += ((target - _pos[i]) * 260.0 - _vel[i] * 21.0) * delta
		_pos[i] += _vel[i] * delta
		var shiver := Vector3(sin(_time * 83.0 + i), cos(_time * 97.0 + i), 0.0) * 0.014 * tremble
		gloves[i].position = _pos[i] + shiver
		_turn[i] = lerpf(_turn[i], 0.0, 1.0 - exp(-9.0 * delta))
		var side := -1.0 if i == 0 else 1.0
		gloves[i].rotation = Vector3(clampf(0.35 + _vel[i].z * 0.02, -0.2, 0.8), side * 0.45, side * (1.05 if holding else 0.35) + _turn[i])

	_lean_speed += (-_lean * 95.0 - _lean_speed * 11.0) * delta
	_lean += _lean_speed * delta
	body.rotation.x = _lean * 0.35
	head.rotation.x = -_lean * 0.25 + sin(_time * 0.9) * 0.02
	head.rotation.y = sin(_time * 0.37) * 0.05 - 0.12
	book.position = Vector3(-0.72, 1.12 + sin(_time * 1.3) * 0.04, -0.28)
	book.rotation = Vector3(0.75 + sin(_time * 1.1) * 0.05, 0.35, sin(_time * 0.7) * 0.06)

	for i in STITCHES:
		var lit := clampf(heat * STITCHES - i, 0.0, 1.0)
		var hue := WARM.lerp(DANGER, smoothstep(0.55, 0.95, i / float(STITCHES - 1)))
		hue = hue.lerp(FROST, frost)
		var c := COOL.lerp(hue * (0.9 + 1.0 * lit), lit)
		c.a = 1.0
		_stitch[i].albedo_color = c
