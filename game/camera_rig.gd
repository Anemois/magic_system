class_name CameraRig
extends Node3D
## Looks over the mage's shoulder, turns with the aim, and reacts to impacts.

const REST := Vector3(0.85, 2.45, 4.9)
const LOOK := Vector3(0.35, 0.62, -9.0)

@export var shake_amount := 1.0

var _shake := 0.0
var _kick := Vector3.ZERO
var _kick_speed := Vector3.ZERO
var _zoom := 0.0
var _noise := FastNoiseLite.new()
var _time := 0.0

@onready var camera: Camera3D = $Camera


func _ready() -> void:
	_noise.frequency = 1.0
	_place(0.0)


func shake(amount: float) -> void:
	_shake = minf(1.0, _shake + amount)


## Pushes the camera along a direction; it springs back.
func kick(push: Vector3) -> void:
	_kick_speed += push


func punch_zoom(amount: float) -> void:
	_zoom += amount


func _process(delta: float) -> void:
	_time += delta
	_shake = move_toward(_shake, 0.0, delta * 1.9)
	_kick_speed += (-_kick * 170.0 - _kick_speed * 17.0) * delta
	_kick += _kick_speed * delta
	_zoom = lerpf(_zoom, 0.0, 1.0 - exp(-7.0 * delta))
	_place(_shake * _shake * shake_amount)


func _place(s: float) -> void:
	var breathe := Vector3(sin(_time * 0.5) * 0.025, sin(_time * 0.8) * 0.018, 0.0)
	camera.position = REST + breathe + _kick
	camera.look_at_from_position(global_transform * camera.position, global_transform * (LOOK + breathe * 2.0))
	camera.rotate_object_local(Vector3.BACK, _noise.get_noise_2d(_time * 24.0, 0.0) * 0.05 * s)
	camera.rotate_object_local(Vector3.RIGHT, _noise.get_noise_2d(_time * 26.0, 40.0) * 0.045 * s)
	camera.rotate_object_local(Vector3.UP, _noise.get_noise_2d(_time * 25.0, 80.0) * 0.045 * s)
	camera.fov = 52.0 + _zoom
