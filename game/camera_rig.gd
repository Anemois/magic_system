class_name CameraRig
extends Node3D
## Looks over the mage's shoulder, stays inside the hall, and reacts to impacts.

const SHOULDER := Vector3(0.85, 0.45, 0.0)
const EYES := 2.0
const BACK := 4.9
const MAX_KICK := 7.0

@export var shake_amount := 1.0

var yaw := 0.0
var pitch := -0.13
var follow := Vector3.ZERO                  # where the mage stands
var near := 5.0                             # distance to the mage's head

var _shake := 0.0
var _kick := Spring.new(170.0, 17.0)
var _zoom := 0.0
var _noise := FastNoiseLite.new()
var _time := 0.0
var _back := BACK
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


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_time += delta
	_shake = move_toward(_shake, 0.0, delta * 1.9)
	var pushed := _kick.follow(Vector3.ZERO, delta)
	_zoom = lerpf(_zoom, 0.0, 1.0 - exp(-7.0 * delta))

	# With no room behind, come in beside the shoulder instead of into the hat.
	var tight := 1.0 - smoothstep(0.2, 0.65, _back)
	var turn := Basis.from_euler(Vector3(pitch - tight * 0.05, yaw, 0.0))
	var breathe := Vector3(sin(_time * 0.5) * 0.025, sin(_time * 0.8) * 0.018, 0.0)
	var pivot := follow + Vector3.UP * (EYES - tight * 0.1)
	var side := turn * SHOULDER
	var free := _free_way(pivot, pivot + side + turn * Vector3(0, 0, BACK))
	_back = lerpf(_back, free, 1.0 - exp(-(22.0 if free < _back else 3.5) * delta))
	var at := pivot + side * lerpf(_back, 1.15, tight) + turn * Vector3(0, 0, BACK * _back) + turn * (breathe + pushed)
	at.x = clampf(at.x, -HallPlan.SHELF_FACE + 0.25, HallPlan.SHELF_FACE - 0.25)
	at.z = clampf(at.z, -HallPlan.HALF_LONG + 0.9, HallPlan.HALF_LONG - 0.6)
	at.y = clampf(at.y, 0.35, HallPlan.GALLERY_Y - 0.5 if absf(at.x) > HallPlan.GALLERY_EDGE - 0.4 else HallPlan.HIGH - 2.0)

	near = at.distance_to(follow + Vector3.UP * 1.6)
	var s := _shake * _shake * shake_amount
	camera.global_position = at
	camera.global_basis = turn
	camera.rotate_object_local(Vector3.BACK, _noise.get_noise_2d(_time * 24.0, 0.0) * 0.05 * s)
	camera.rotate_object_local(Vector3.RIGHT, _noise.get_noise_2d(_time * 26.0, 40.0) * 0.045 * s)
	camera.rotate_object_local(Vector3.UP, _noise.get_noise_2d(_time * 25.0, 80.0) * 0.045 * s)
	camera.fov = 54.0 + _zoom + tight * 9.0


## How much of the way back is clear of walls and columns, 0 to 1.
func _free_way(from: Vector3, to: Vector3) -> float:
	var best := 1.0
	var way := to - from
	var limit := Vector2(HallPlan.SHELF_FACE - 0.3, HallPlan.HALF_LONG - 0.7)
	for axis: int in [0, 2]:
		var most := limit.x if axis == 0 else limit.y
		if absf(to[axis]) > most and absf(way[axis]) > 0.01:
			best = minf(best, (signf(to[axis]) * most - from[axis]) / way[axis])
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
