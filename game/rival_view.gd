class_name RivalView
extends Node3D
## Shows the opponent: a mage in other colours, what happens to them, and the
## words they are saying, which you may read as well as they can read yours.

const DYE := Color(0.78, 0.13, 0.16, 0.86)
const WORDS_SHOWN := 9

var caster: Caster
var fx: Fx
var words: Array[int] = []                  # of the spell in their hands
var word_age := 9.0
var fallen := 0.0

var _was := Vector3.ZERO
var _flash := 0.0
var _hue := Color.WHITE
var _tilt := Spring.new(120.0, 7.0)
var _meshes: Array[GeometryInstance3D] = []

@onready var mage: Mage = $Mage


func _ready() -> void:
	for n in mage.find_children("*", "MeshInstance3D", true, false):
		if n.material_override == null:             # not the stitches that show the heat
			n.set_instance_shader_parameter("dye", DYE)
			_meshes.append(n)


func say(word: Words.Id) -> void:
	words.append(word)
	if words.size() > WORDS_SHOWN:
		words.pop_front()
	word_age = 0.0
	mage.react(word)


func let_go() -> void:
	words.clear()
	mage.throw()


func hit(power: float, from: Vector3, state: SpellBody.State, slow: bool) -> void:
	_hue = Fx.GLOW[state].lerp(Color.WHITE, 0.3)
	_flash = maxf(_flash, 0.3 if slow else 1.0)
	if not slow:
		var push := caster.pos - from
		push.y = 0.0
		_tilt.vel += push.normalized() * (2.0 + minf(power, 12.0) * 0.6)


func stand_up() -> void:
	fallen = 0.0
	words.clear()
	_was = caster.pos


func head() -> Vector3:
	return position + Vector3(0, 2.55 - fallen * 1.6, 0)


func update(delta: float) -> void:
	var walk := (caster.pos - _was) / maxf(delta, 0.001)
	_was = caster.pos
	word_age += delta
	position = caster.pos
	mage.rotation.y = caster.yaw
	mage.walk = Basis(Vector3.UP, -caster.yaw) * walk.limit_length(8.0) * Vector3(1, 0, 1)
	mage.heat = caster.heat_ratio()
	mage.holding = not caster.hand.is_empty()
	fallen = move_toward(fallen, 1.0 if caster.body.beaten() else 0.0, delta * 2.4)
	var lean := _tilt.follow(Vector3.ZERO, delta).limit_length(0.6)
	var down := fallen * fallen
	mage.basis = Basis(Vector3.RIGHT, lean.z) * Basis(Vector3.BACK, -lean.x) * Basis(Vector3.UP, caster.yaw) * Basis(Vector3.RIGHT, down * 1.45)
	mage.position.y = down * 0.35
	_flash = move_toward(_flash, 0.0, delta * 4.0)
	var glow := fx.wear(caster.body, Transform3D(Basis.IDENTITY, position), delta)
	if _flash > maxf(glow.a, 0.1):
		glow = Color(_hue, _flash)
	for m in _meshes:
		m.set_instance_shader_parameter("flash", glow)
