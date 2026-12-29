class_name Dummy
extends Node3D
## A training dummy. The rules move it; this shows it wobble, burn and freeze.

const HELMET_REST := Vector3(0.02, 1.90, 0.0)

var target: Target
var fx: Fx
var burning := 0.0

var _tilt := Spring.new(120.0, 4.2)         # x and z lean
var _flash := 0.0
var _hue := Color(1.0, 0.85, 0.5)
var _yaw := 0.0
var _was_high := false
var _owed := 0.0
var _helmet_speed := Vector3.ZERO
var _helmet_spin := Vector3.ZERO
var _helmet_time := -1.0

@onready var body: MeshInstance3D = $Pivot/Body
@onready var helmet: MeshInstance3D = $Pivot/Helmet
@onready var pivot: Node3D = $Pivot


func _ready() -> void:
	helmet.position = HELMET_REST


func hit(power: float, from: Vector3, state: SpellBody.State, slow: bool) -> void:
	_hue = Fx.GLOW[state].lerp(Color.WHITE, 0.3)
	if state == SpellBody.State.FIRE:
		burning = maxf(burning, 0.7 + minf(power, 12.0) * 0.22)
	if slow:                                    # a whirl or burning ground: no jolt
		_flash = maxf(_flash, 0.3)
		return
	var push := global_position - from
	push.y = 0.0
	push = push.normalized() if push.length() > 0.05 else Vector3.FORWARD
	var force := 3.0 + minf(power, 12.0) * 0.8
	_tilt.vel += push * force
	_flash = 1.0
	if power > 1.4 and _helmet_time < 0.0:
		_helmet_time = 0.0
		_helmet_speed = Vector3(push.x * 0.6, 4.5 + minf(power, 8.0) * 0.35, 0.8)
		_helmet_spin = Vector3(randf_range(-9, 9), randf_range(-5, 5), randf_range(-9, 9))


func _process(delta: float) -> void:
	if target != null:
		position = target.pos
		var high := target.pos.y > 0.25
		if high:
			_yaw += delta * 7.0
			_tilt.vel += Vector3(sin(_yaw), 0, cos(_yaw)) * delta * 14.0
		elif _was_high:
			_tilt.vel += Vector3(target.vel.x, 0, target.vel.z).limit_length(4.0)
		else:
			_yaw = lerp_angle(_yaw, 0.0, 1.0 - exp(-4.0 * delta))
		_was_high = high
	_tilt.stiffness = 600.0 if target != null and target.frozen > 0.0 else 120.0
	var lean := _tilt.follow(Vector3.ZERO, delta).limit_length(0.7)
	pivot.rotation = Vector3(lean.z, 0.0, -lean.x)
	body.rotation.y = _yaw
	helmet.visible = true

	_flash = move_toward(_flash, 0.0, delta * 4.0)
	burning = move_toward(burning, 0.0, delta)
	if target != null:
		burning = maxf(burning, minf(target.burning, 1.0))      # what the rules say, not only the last hit
	if burning > 0.0 and fx != null:
		_owed += delta * 26.0 * Fx.density
		while _owed >= 1.0:
			_owed -= 1.0
			var spot := Vector3(randf_range(-0.34, 0.34), randf_range(0.5, 1.7), randf_range(-0.2, 0.34))
			fx.puff(pivot.global_transform * spot, Vector3(0, 0.6, 0), randf_range(0.30, 0.62), 0.55, Fx.Look.FLAME, 2.6, 0.0, Vector2(0.9, 0.3))
	var frozen := target != null and target.frozen > 0.0
	var wet := target != null and target.wet > 0.0 and not frozen
	var glow := maxf(_flash, minf(burning, 1.0) * 0.22)
	var c := _hue.lerp(Color(1.0, 0.45, 0.16), 0.0 if _flash > 0.1 else 1.0)
	if wet and _flash <= 0.1 and burning <= 0.0:
		c = Color(0.08, 0.36, 0.95)
		glow = maxf(glow, minf(target.wet, 1.0) * 0.30)
	if wet and fx != null and randf() < delta * 14.0:              # dripping
		fx.streak(position + Vector3(randf_range(-0.45, 0.45), randf_range(0.5, 1.7), randf_range(-0.1, 0.4)), Vector3.ZERO, 0.35, 0.5, Fx.SPARK[5], -9.0)
	if frozen:
		c = Color(0.25, 0.75, 1.0)
		glow = maxf(glow, minf(target.frozen, 1.0) * 0.55)
	body.set_instance_shader_parameter("flash", Color(c, glow))
	helmet.set_instance_shader_parameter("flash", Color(c, glow * 0.6))
	if frozen and fx != null and randf() < delta * 9.0:
		fx.puff(position + Vector3(randf_range(-0.4, 0.4), randf_range(0.3, 1.6), 0.3), Vector3(0, -0.2, 0), 0.4, 0.8, Fx.Look.FROST)

	if _helmet_time >= 0.0:
		_helmet_time += delta
		_helmet_speed.y -= 13.0 * delta
		helmet.position += _helmet_speed * delta
		helmet.rotation += _helmet_spin * delta
		if _helmet_speed.y < 0.0 and helmet.position.y <= HELMET_REST.y:
			_helmet_time = -1.0
			helmet.position = HELMET_REST
			helmet.rotation = Vector3(0.0, randf_range(-0.6, 0.6), -0.12)
			_tilt.vel += Vector3(randf_range(-1, 1), 0.0, 1.0)
