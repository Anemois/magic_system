class_name Player
extends Node
## Walking, dashing, looking and locking on. The left hand walks, the right hand
## casts, and lock-on keeps the aim, so the mouse is only needed to look around.

const PACE := 5.2
const PACE_CASTING := 3.7                   # slower with a spell in your hands
const DASH_SPEED := 17.0
const DASH_TIME := 0.20
const DASH_REST := 0.85
const MOUSE := 0.0022

signal dashed(way: Vector3)

var caster: Caster
var targets: Array[Target] = []
var rig: CameraRig
var mage: Mage
var locked := true
var target: Target
var velocity := Vector3.ZERO
var stick := Vector2.ZERO                   # set by tests and demos instead of the keys

var _dash_left := 0.0
var _dash_rest := 0.0
var _dash_way := Vector3.ZERO


func setup(from: Vector3) -> void:
	caster.pos = from
	rig.follow = from
	target = _best(func(t: Target) -> float: return _angle_to(t) * 4.0 + from.distance_to(t.pos) * 0.1)
	update(0.001)
	_face(1.0)


func look(by: Vector2) -> void:
	if locked and target != null:
		return
	rig.yaw -= by.x * MOUSE
	rig.pitch = clampf(rig.pitch - by.y * MOUSE, -1.1, 0.75)


## Next target to the left (-1) or right (1) of the one you are looking at.
func switch_target(side: float) -> void:
	locked = true
	var old := target
	var next := _best(func(t: Target) -> float:
		var turn := -_angle_from(t) * side
		return 99.0 if t == old or turn < 0.0 else turn + caster.pos.distance_to(t.pos) * 0.01)
	if next == null or next == old or -_angle_from(next) * side < 0.0:
		next = _best(func(t: Target) -> float: return 99.0 if t == old else -_angle_from(t) * side)    # wrap round
	target = next


func toggle_lock() -> void:
	locked = not locked
	if locked:
		target = _best(func(t: Target) -> float: return _angle_to(t) * 4.0 + caster.pos.distance_to(t.pos) * 0.08)


func dash() -> bool:
	if _dash_rest > 0.0:
		return false
	var way := _wish()
	_dash_way = way.normalized() if way.length() > 0.1 else -(Basis(Vector3.UP, rig.yaw) * Vector3.FORWARD)
	_dash_left = DASH_TIME
	_dash_rest = DASH_REST
	dashed.emit(_dash_way)
	return true


func update(delta: float) -> void:
	delta = minf(delta, 0.1)
	_dash_rest = maxf(0.0, _dash_rest - delta)
	var wish := _wish() * (PACE_CASTING if not caster.hand.is_empty() else PACE)
	if _dash_left > 0.0:
		_dash_left -= delta
		velocity = _dash_way * DASH_SPEED
	else:
		velocity = velocity.lerp(wish, 1.0 - exp(-13.0 * delta))
	var before := caster.pos
	caster.pos = HallPlan.keep_inside(caster.pos + velocity * delta, 0.4)
	for t in targets:                            # walk round the dummies, not through them
		if t.pos.y < 0.8:
			caster.pos = HallPlan._push_out(caster.pos, Vector2(t.pos.x, t.pos.z), 0.85)
	velocity = ((caster.pos - before) / delta).limit_length(DASH_SPEED)
	caster.moving = velocity.length() > 0.6
	_face(1.0 - exp(-9.0 * delta))
	rig.follow = rig.follow.lerp(caster.pos, 1.0 - exp(-16.0 * delta))

	caster.yaw = rig.yaw
	mage.position = caster.pos
	mage.visible = rig.near > 0.6
	mage.rotation.y = rig.yaw
	mage.walk = Basis(Vector3.UP, -rig.yaw) * velocity
	_aim()


func _wish() -> Vector3:
	var s := stick
	if s == Vector2.ZERO:
		s.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		s.y = float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	return (Basis(Vector3.UP, rig.yaw) * Vector3(s.x, 0.0, -s.y)).limit_length(1.0)


func _face(blend: float) -> void:
	if not locked or target == null:
		return
	var to := target.center() - (caster.pos + Vector3.UP * 1.9)
	var flat := Vector2(to.x, to.z).length()
	if flat < 0.7:
		return
	rig.yaw = lerp_angle(rig.yaw, atan2(-to.x, -to.z), blend)
	var tip := clampf(atan2(to.y, flat) * 0.6 - 0.09, -0.35, 0.45)
	rig.pitch = lerpf(rig.pitch, tip, blend * 0.7)


func _aim() -> void:
	var hand := caster.hand_pos()
	var at: Vector3
	if locked and target != null:
		at = target.center()
	else:
		var eye := rig.camera.global_position
		var way := rig.ahead()
		var far := 14.0
		for t in targets:                        # aim at what the middle of the screen covers
			var along := (t.center() - eye).dot(way)
			if along > 3.0 and t.distance(eye + way * along) < 0.35:
				far = minf(far, along)
		if way.y < -0.05:
			far = minf(far, (0.3 - eye.y) / way.y)
		at = eye + way * far
	var to := at - hand
	if to.length() > 0.4:
		caster.aim = to.normalized()
		caster.aim_distance = to.length()


func _angle_from(t: Target) -> float:
	return wrapf(atan2(-(t.pos.x - caster.pos.x), -(t.pos.z - caster.pos.z)) - rig.yaw, -PI, PI)


func _angle_to(t: Target) -> float:
	return absf(_angle_from(t))


func _best(cost: Callable) -> Target:
	var best: Target = null
	var least := 1e9
	for t in targets:
		var c: float = cost.call(t)
		if c < least:
			least = c
			best = t
	return best
