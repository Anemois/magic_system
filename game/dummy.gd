class_name Dummy
extends Node3D
## A training dummy. Wobbles, burns for a moment, and sometimes loses its helmet.

const HELMET_REST := Vector3(0.02, 1.90, 0.0)

var burning := 0.0

var _tilt := Vector2.ZERO
var _tilt_speed := Vector2.ZERO
var _flash := 0.0
var _helmet_speed := Vector3.ZERO
var _helmet_spin := Vector3.ZERO
var _helmet_time := -1.0

@onready var body: MeshInstance3D = $Pivot/Body
@onready var helmet: MeshInstance3D = $Pivot/Helmet
@onready var pivot: Node3D = $Pivot
@onready var flames: GPUParticles3D = $Pivot/Flames


func _ready() -> void:
	helmet.position = HELMET_REST


func hit(power: float, from: Vector3) -> void:
	var push := (global_position - from)
	push.y = 0.0
	push = push.normalized() if push.length() > 0.05 else Vector3.FORWARD
	var force := 3.0 + minf(power, 12.0) * 0.8
	_tilt_speed += Vector2(push.x, push.z - 0.6).normalized() * force
	_flash = 1.0
	burning = maxf(burning, 0.7 + power * 0.22)
	flames.amount_ratio = clampf(power / 6.0, 0.35, 1.0)
	flames.emitting = true
	if power > 1.4 and _helmet_time < 0.0:
		_helmet_time = 0.0
		_helmet_speed = Vector3(push.x * 0.6, 4.5 + minf(power, 8.0) * 0.35, 0.8)
		_helmet_spin = Vector3(randf_range(-9, 9), randf_range(-5, 5), randf_range(-9, 9))


func _process(delta: float) -> void:
	_tilt_speed += (-_tilt * 120.0 - _tilt_speed * 4.2) * delta
	_tilt += _tilt_speed * delta
	_tilt = _tilt.limit_length(0.7)
	pivot.rotation = Vector3(_tilt.y, 0.0, -_tilt.x)

	_flash = move_toward(_flash, 0.0, delta * 4.0)
	burning = move_toward(burning, 0.0, delta)
	if burning <= 0.0 and flames.emitting:
		flames.emitting = false
	var glow := maxf(_flash, minf(burning, 1.0) * 0.22)
	body.set_instance_shader_parameter("flash", Color(1.0, 0.45 + _flash * 0.4, 0.16 + _flash * 0.4, glow))
	helmet.set_instance_shader_parameter("flash", Color(1.0, 0.5, 0.2, _flash * 0.6))

	if _helmet_time >= 0.0:
		_helmet_time += delta
		_helmet_speed.y -= 13.0 * delta
		helmet.position += _helmet_speed * delta
		helmet.rotation += _helmet_spin * delta
		if _helmet_speed.y < 0.0 and helmet.position.y <= HELMET_REST.y:
			_helmet_time = -1.0
			helmet.position = HELMET_REST
			helmet.rotation = Vector3(0.0, randf_range(-0.6, 0.6), -0.12)
			_tilt_speed += Vector2(randf_range(-1, 1), 1.0)
