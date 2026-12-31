class_name CameraRig
extends Node3D
## One camera with two places to be: high up behind the mage for walking, and
## low for aiming, behind the shoulder or in first person. It also stays inside the hall and reacts
## to impacts. Player calls update() after the mage has moved.

const HIGH_UP := 9.4
const HIGH_BACK := 8.6
const HIGH_AHEAD := 1.9                     # looks a little past the mage
const SHOULDER := Vector3(0.85, 0.45, 0.0)
const EYES := 2.0
const BACK := 4.9
const FIRST_EYES := 1.74
const DROP_TURN := 0.16                     # extra time for turning right round
const MAX_KICK := 7.0

# From the settings
var shake_amount := 1.0
var high_fov := 50.0
var shoulder_fov := 54.0
var first_fov := 75.0
var drop_time := 0.20
var rise_time := 0.42
var first_person := false
var left_shoulder := false
var turn_back := false
var always := false                         # first person all the time, the camera never goes up

var yaw := 0.0                              # shared by both places, so rising never turns
var pitch := -0.13                          # only used low
var follow := Vector3.ZERO                  # where the mage stands
var want_low := false
var low := 0.0                              # 0 is high, 1 is behind the shoulder
var height := 1.0                           # the mouse wheel changes this
var open := 1.0                             # how far the hall has made way for the high view
var columns_down := 1.0                     # columns stay down until the camera has landed
var near := 5.0                             # distance to the mage's head

var _drop_time := 0.20
var _slip_time := 0.20
var _yaw_before := 0.0
var _slip := 0.0                            # how far the view still has to turn while dropping
var _slip_left := 0.0
var _shake := 0.0
var _kick := Spring.new(170.0, 17.0)
var _zoom := 0.0
var _noise := FastNoiseLite.new()
var _time := 0.0
var _back := 1.0
var _high_back := 1.0
var _pillars := HallPlan.pillars()

@onready var camera: Camera3D = $Camera


func _ready() -> void:
	_noise.frequency = 1.0


## Shakes and kicks take the strongest, not the sum, so a swarm of explosions
## cannot throw the camera around.
func shake(amount: float) -> void:
	_shake = maxf(_shake, minf(amount, 1.0))


func kick(push: Vector3) -> void:
	_kick.vel = (_kick.vel * 0.6 + push).limit_length(MAX_KICK)


func punch_zoom(amount: float) -> void:
	_zoom = maxf(_zoom, amount)


func ahead() -> Vector3:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD


## Goes down behind the shoulder so that the middle of the screen covers `at`.
func drop_to(at: Vector3) -> void:
	var before := yaw + _slip * _slip_share()
	_yaw_before = yaw
	var to := at - (follow + Vector3.UP * EYES)
	yaw = atan2(-to.x, -to.z)
	pitch = 0.0
	for i in 5:                                 # the camera moves as it turns, so close in on it
		_back = _free_way(follow + Vector3.UP * EYES, yaw, pitch)
		to = at - _low_place(yaw, pitch)
		yaw = atan2(-to.x, -to.z)
		pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.1, 0.75)
	_slip = wrapf(before - yaw, -PI, PI)
	_slip_left = 1.0
	_drop_time = drop_time * (1.0 + DROP_TURN * 5.0 * absf(_slip) / PI)
	_slip_time = _drop_time
	want_low = true


## Shows the aiming view where you stand, for the settings page.
func show_low(on: bool) -> void:
	if always:
		return
	want_low = on
	_drop_time = drop_time


## First person for good, or back to the high camera.
func stay_low(on: bool) -> void:
	always = on
	want_low = on
	if on:
		low = 1.0
		pitch = -0.04


func rise() -> void:
	if always:
		return
	if turn_back and want_low:
		_slip = wrapf(yaw - _yaw_before, -PI, PI)
		_slip_left = 1.0
		_slip_time = rise_time * (1.0 + DROP_TURN * 5.0 * absf(_slip) / PI)
		yaw = _yaw_before
	want_low = false


func is_down() -> bool:
	return want_low and low >= 1.0


## Where a spot in the hall will be on the screen once the camera is up again.
func high_screen(at: Vector3, screen: Vector2) -> Vector2:
	var pose := _high_pose(_high_way())
	var p := pose.affine_inverse() * at
	if p.z > -0.1:
		return screen / 2.0
	var half := tan(deg_to_rad(high_fov) / 2.0)
	var flat := Vector2(p.x / (-p.z * half * screen.x / screen.y), -p.y / (-p.z * half))
	return (flat * 0.5 + Vector2(0.5, 0.5)) * screen


func update(delta: float) -> void:
	delta = minf(delta, 0.1)
	_time += delta
	_shake = move_toward(_shake, 0.0, delta * 1.9)
	var pushed := _kick.follow(Vector3.ZERO, delta)
	_zoom = lerpf(_zoom, 0.0, 1.0 - exp(-7.0 * delta))
	low = move_toward(low, 1.0 if want_low else 0.0, delta / (_drop_time if want_low else rise_time))
	_slip_left = move_toward(_slip_left, 0.0, delta / _slip_time)
	var t := low * low * (3.0 - 2.0 * low)

	var free := _free_way(follow + Vector3.UP * EYES, yaw, pitch)
	_back = lerpf(_back, free, 1.0 - exp(-(22.0 if free < _back else 3.5) * delta))
	var room := _high_way()
	_high_back = lerpf(_high_back, room, 1.0 - exp(-6.0 * delta))
	var high := _high_pose(_high_back)

	var tight := _tight()
	var turn := Basis.from_euler(Vector3(lerpf(high.basis.get_euler().x, pitch - tight * 0.05, t), yaw + _slip * _slip_share(), 0.0))
	var at := high.origin.lerp(_low_place(yaw, pitch), t)
	var breathe := Vector3(sin(_time * 0.5) * 0.025, sin(_time * 0.8) * 0.018, 0.0) * t
	at += turn * (breathe + pushed * lerpf(0.45, 1.0, t))
	at.x = clampf(at.x, -HallPlan.SHELF_FACE + 0.4, HallPlan.SHELF_FACE - 0.4)
	at.z = clampf(at.z, -HallPlan.HALF_LONG + 0.7, HallPlan.HALF_LONG - 0.6)
	at.y = maxf(at.y, 0.35)

	open = 1.0 - smoothstep(0.1, 0.7, low)
	columns_down = 1.0 - smoothstep(0.75, 1.0, low)
	near = at.distance_to(follow + Vector3.UP * 1.6)
	var s := _shake * _shake * shake_amount * lerpf(0.55, 1.0, t)
	camera.global_position = at
	camera.global_basis = turn
	camera.rotate_object_local(Vector3.BACK, _noise.get_noise_2d(_time * 24.0, 0.0) * 0.05 * s)
	camera.rotate_object_local(Vector3.RIGHT, _noise.get_noise_2d(_time * 26.0, 40.0) * 0.045 * s)
	camera.rotate_object_local(Vector3.UP, _noise.get_noise_2d(_time * 25.0, 80.0) * 0.045 * s)
	camera.fov = lerpf(high_fov, first_fov if first_person else shoulder_fov + tight * 9.0, t) + _zoom * lerpf(0.4, 1.0, t)


func _slip_share() -> float:
	return _slip_left * _slip_left * (3.0 - 2.0 * _slip_left)


# --- high ------------------------------------------------------------------

func _high_pose(share: float) -> Transform3D:
	var turn := Basis(Vector3.UP, yaw)
	# With a wall behind, climb a little instead of backing into it.
	var at := follow + turn * Vector3(0, 0, HIGH_BACK * height * share) + Vector3.UP * (HIGH_UP * height + (1.0 - share) * 1.6)
	var to := follow + turn * Vector3(0, 0.6, -HIGH_AHEAD) - at
	var tip := atan2(to.y, maxf(-(turn.inverse() * to).z, 0.01))
	return Transform3D(Basis.from_euler(Vector3(tip, yaw, 0.0)), at)


## How much of the way back is inside the walls, 0 to 1.
func _high_way() -> float:
	return clampf(_inside(follow, follow + Basis(Vector3.UP, yaw) * Vector3(0, 0, HIGH_BACK * height)), 0.12, 1.0)


# --- low -------------------------------------------------------------------

## With no room behind, come in beside the shoulder instead of into the hat.
func _tight() -> float:
	return 0.0 if first_person else 1.0 - smoothstep(0.2, 0.65, _back)


func _low_place(facing: float, tip: float) -> Vector3:
	if first_person:
		return follow + Vector3.UP * FIRST_EYES
	var tight := _tight()
	var turn := Basis.from_euler(Vector3(tip - tight * 0.05, facing, 0.0))
	return follow + Vector3.UP * (EYES - tight * 0.1) + turn * _shoulder() * lerpf(_back, 1.15, tight) + turn * Vector3(0, 0, BACK * _back)


func _shoulder() -> Vector3:
	return Vector3(-SHOULDER.x if left_shoulder else SHOULDER.x, SHOULDER.y, SHOULDER.z)


## How much of the way back is clear of walls and columns, 0 to 1.
func _free_way(from: Vector3, facing: float, tip: float) -> float:
	var way := Basis.from_euler(Vector3(tip, facing, 0.0)) * (_shoulder() + Vector3(0, 0, BACK))
	var best := _inside(from, from + way)
	var a := Vector2(from.x, from.z)
	var d := Vector2(way.x, way.z)
	var length2 := maxf(d.length_squared(), 0.001)
	for p in _pillars:
		var c := Vector2(p.x, p.y) - a
		var t := clampf(c.dot(d) / length2, 0.0, 1.0)
		var gap := (c - d * t).length()
		var wide := p.z + 0.22
		if gap < wide:
			best = minf(best, t - sqrt(wide * wide - gap * gap) / sqrt(length2))
	return clampf(best, 0.09, 1.0)


func _inside(from: Vector3, to: Vector3) -> float:
	var best := 1.0
	var way := to - from
	for axis: int in [0, 2]:
		var most := HallPlan.SHELF_FACE - 0.6 if axis == 0 else HallPlan.HALF_LONG - 0.8
		if absf(to[axis]) > most and absf(way[axis]) > 0.01:
			best = minf(best, (signf(to[axis]) * most - from[axis]) / way[axis])
	return maxf(best, 0.0)
