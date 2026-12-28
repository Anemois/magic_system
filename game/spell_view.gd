class_name SpellView
extends Node3D
## Shows one spell body: loose mana, loose fire, or shells with things inside.

const MAX_SHELLS := 5
const FIRE := Color(1.0, 0.50, 0.17)
const MANA := Color(0.25, 0.55, 1.0)

var body_id := 0
var _size := 0.1
var _offset := Vector3.ZERO
var _shell_age: Array[float] = []
var _leaving := 0.0
var _seen_shells := 0
var _last := Vector3.ZERO

@onready var core: MeshInstance3D = $Core
@onready var mana: MeshInstance3D = $Mana
@onready var shells: Array[MeshInstance3D] = [$Shell1, $Shell2, $Shell3, $Shell4, $Shell5]
@onready var flames: GPUParticles3D = $Flames
@onready var embers: GPUParticles3D = $Embers


func _ready() -> void:
	_shell_age.resize(MAX_SHELLS)
	visible = false


func is_free() -> bool:
	return body_id == 0 and _leaving <= 0.0


func begin(b: SpellBody, at: Vector3, offset: Vector3) -> void:
	body_id = b.id
	_leaving = 0.0
	_seen_shells = 0
	_offset = offset
	_size = 0.02 if not b.is_shell else radius_of(b.total_mana()) * 0.8
	position = at + offset
	_last = position
	rotation = Vector3.ZERO
	visible = true


static func radius_of(amount: float) -> float:
	return 0.055 + 0.078 * sqrt(maxf(amount, 0.0))


## `drift` is where the view should sit relative to the rule position.
func follow(b: SpellBody, at: Vector3, drift: Vector3, held: bool, delta: float, lights: LightDirector) -> void:
	_offset = _offset.lerp(drift, 1.0 - exp(-(16.0 if held else 7.0) * delta))
	position = at + _offset
	var velocity := (position - _last) / maxf(delta, 0.001)
	_last = position

	var total := b.total_mana()
	var fire := b.burning_mana()
	var target := radius_of(total) * (1.0 if held else 1.45)
	_size = lerpf(_size, target, 1.0 - exp(-18.0 * delta))
	var speed := velocity.length()
	if not held and speed > 1.0:
		look_at(position + velocity, Vector3.UP if absf(velocity.normalized().y) < 0.95 else Vector3.RIGHT)

	var burning := fire > 0.02
	core.visible = burning
	mana.visible = not burning
	core.scale = Vector3.ONE * _size
	mana.scale = Vector3.ONE * _size * 0.72
	var tail := 0.0 if held else clampf(speed * 0.24, 0.0, 3.2)
	core.set_instance_shader_parameter("tail", tail)
	core.set_instance_shader_parameter("power", 1.0)
	mana.set_instance_shader_parameter("tail", tail * 0.5)
	mana.set_instance_shader_parameter("power", 0.55)

	_show_shells(b, held, delta)

	flames.emitting = burning
	flames.amount_ratio = clampf((0.22 if held else 1.0) * EffectPool.density, 0.05, 1.0)
	flames.scale = Vector3.ONE * _size * 2.0
	embers.emitting = burning
	embers.amount_ratio = clampf((0.3 if held else 1.0) * EffectPool.density, 0.05, 1.0)

	var flicker := 1.0 + 0.10 * sin(Time.get_ticks_msec() * 0.031 + body_id) + 0.07 * sin(Time.get_ticks_msec() * 0.053)
	if burning:
		lights.ask(body_id, position, FIRE, (1.5 + 0.85 * sqrt(fire)) * flicker * (0.9 if held else 1.25), 4.5 + 1.9 * sqrt(fire))
	else:
		lights.ask(body_id, position, MANA, 0.55 + 0.25 * sqrt(total), 3.2 + 0.5 * sqrt(total))


## The body is gone from the rules. Shrink away, or vanish at once.
func leave(softly: bool) -> void:
	body_id = 0
	_leaving = 0.14 if softly else 0.0
	flames.emitting = false
	embers.emitting = false
	for s in shells:
		s.visible = false
	if not softly:
		core.visible = false
		mana.visible = false
		_leaving = 0.5                       # let the trail die out before reuse


func _process(delta: float) -> void:
	if body_id != 0 or _leaving <= 0.0:
		return
	_leaving -= delta
	core.scale *= exp(-22.0 * delta)
	mana.scale *= exp(-22.0 * delta)
	if _leaving <= 0.0:
		visible = false


func _show_shells(b: SpellBody, held: bool, delta: float) -> void:
	var layer := b
	var stress: Array[float] = []
	while layer != null and layer.is_shell and stress.size() < MAX_SHELLS:
		stress.append(layer.stress())
		var next: SpellBody = null
		for k in layer.kids:
			if k.is_shell:
				next = k
				break
		layer = next
	var count := stress.size()
	if count > _seen_shells:
		for i in range(_seen_shells, count):
			_shell_age[i] = 0.0
	_seen_shells = count
	for i in MAX_SHELLS:
		var s := shells[i]
		s.visible = i < count
		if i >= count:
			continue
		_shell_age[i] += delta
		var closing := clampf(_shell_age[i] / 0.16, 0.0, 1.0)
		var pop := 1.0 + 0.35 * (1.0 - closing) * (1.0 - closing)
		s.scale = Vector3.ONE * (_size * 1.22 + 0.045 + i * 0.055) * pop
		s.rotation.y += delta * (0.7 + i * 0.5) * (1.0 if i % 2 == 0 else -1.0)
		# stress[0] is the outermost shell, which is the last one said.
		s.set_instance_shader_parameter("stress", stress[count - 1 - i])
		s.set_instance_shader_parameter("born", closing)
		s.set_instance_shader_parameter("clear", 1.0 if held else 0.45)
